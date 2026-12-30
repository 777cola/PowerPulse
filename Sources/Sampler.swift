import Darwin
import Foundation
import IOKit
import IOKit.ps

// MARK: - 硬件采样器（单队列串行采样，统一发布完整 TelemetrySnapshot）

final class Sampler {
    static let shared = Sampler()

    private let queue = DispatchQueue(label: "com.autumnpants.powerpulse.sampler", qos: .utility)
    private let timerLock = NSLock()
    private var timer: DispatchSourceTimer?
    private var started = false
    private var pausedForScreenSleep = false
    private var activeInterval: Double = 1.0

    private let sm = Smoother()
    private var lastSystemW: Double?
    private var lastSystemAt = Date.distantPast
    private var lastWallDCW: Double?
    private var lastWallDCAt = Date.distantPast
    private var lastDesktopW: Double?
    private var lastDesktopAt = Date.distantPast
    private var lastDesktopSource = "PSTR"
    private var lastPlugged: Bool?
    private var lastChargingState = false
    private var lastDrainingState = false

    private var lastCPU: (user: Double, system: Double, nice: Double, idle: Double)?
    private var energyPrev: [Int32: (nj: UInt64, at: Date)] = [:]
    private var energyLive: [ProcessEnergy] = []
    private var lastEnergyAt = Date.distantPast
    private var curveBuffer: [CurveSample] = []

    /// 统一主线程回调：每拍交付一份完整的不可变遥测快照
    var onTelemetry: ((TelemetrySnapshot) -> Void)?

    private init() {}

    func start(interval: Double = 1.0) {
        timerLock.lock()
        defer { timerLock.unlock() }
        started = true
        activeInterval = interval
        _stop()
        if pausedForScreenSleep {
            _armTimer(interval: max(interval, 15.0), leeway: .seconds(5))
        } else {
            _armTimer(interval: interval, leeway: .milliseconds(120))
        }
    }

    func stop() {
        timerLock.lock()
        defer { timerLock.unlock() }
        started = false
        _stop()
    }

    /// 息屏降频采样：既省电，又能保住息屏/合盖充电历史与充满/高温提醒
    func setScreenAsleep(_ asleep: Bool) {
        timerLock.lock()
        pausedForScreenSleep = asleep
        if started {
            _stop()
            if asleep {
                _armTimer(interval: max(activeInterval, 15.0), leeway: .seconds(5))
            } else {
                _armTimer(interval: activeInterval, leeway: .milliseconds(120))
            }
        }
        timerLock.unlock()
    }

    private func _stop() {
        timer?.cancel()
        timer = nil
    }

    private func _armTimer(interval: Double, leeway: DispatchTimeInterval) {
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now(), repeating: interval, leeway: leeway)
        t.setEventHandler { [weak self] in self?.tick() }
        timer = t
        t.resume()
    }

    /// 同步取一次（仅用于自检/截图）
    func sampleOnce() -> (PowerSnapshot, AdapterInfo?) { readPower() }
    func systemOnce() -> SystemStats { readSystem() }

    /// 立刻异步采样一次（插拔事件、打开弹窗时用）
    func refreshNow() { queue.async { [weak self] in self?.tick() } }

    /// 睡眠唤醒：重置 SMC 句柄、平滑器与能耗基线，并立刻采样刷新
    func wake() {
        queue.async { [weak self] in
            guard let self else { return }
            SMCPower.reset()
            self.lastSystemW = nil
            self.lastSystemAt = .distantPast
            self.lastWallDCW = nil
            self.lastWallDCAt = .distantPast
            self.lastDesktopW = nil
            self.lastDesktopAt = .distantPast
            self.lastPlugged = nil
            self.lastChargingState = false
            self.lastDrainingState = false
            self.lastCPU = nil
            self.energyPrev.removeAll()
            self.lastEnergyAt = .distantPast
            self.sm.reset()
            self.tick()
        }
    }

    private func tick() {
        let (power, adapter) = readPower()
        let stats = readSystem()

        let energyInterval: TimeInterval = (energyLive.isEmpty && !energyPrev.isEmpty) ? 1.5 : 5.0
        if Date().timeIntervalSince(lastEnergyAt) >= energyInterval {
            readEnergy()
        }

        // 5 分钟功耗/CPU 环形缓冲留在数据层（与 UI 生命周期彻底解耦）
        let now = power.timestamp
        curveBuffer.append(CurveSample(ts: now, systemW: power.systemUsageW, cpu: stats.cpu))
        let cutoff = now.addingTimeInterval(-300)
        if let firstValid = curveBuffer.firstIndex(where: { $0.ts >= cutoff }) {
            if firstValid > 0 { curveBuffer.removeFirst(firstValid) }
        } else {
            curveBuffer.removeAll()
        }
        if curveBuffer.count > 600 {
            curveBuffer.removeFirst(curveBuffer.count - 600)
        }

        let snapshot = TelemetrySnapshot(
            power: power,
            adapter: adapter,
            stats: stats,
            energy: energyLive,
            curve: curveBuffer
        )
        DispatchQueue.main.async { [weak self] in
            self?.onTelemetry?(snapshot)
        }
    }

    // MARK: 电源采样

    private func readPower() -> (PowerSnapshot, AdapterInfo?) {
        var snap = PowerSnapshot()
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != IO_OBJECT_NULL else {
            // 台式机：没有电池，整机瓦数问 SMC，同样带 3 秒保质期 + 平滑
            snap.hasBattery = false
            snap.isPluggedIn = true
            if let r = SMCPower.systemWattsReading() {
                lastDesktopW = r.watts
                lastDesktopAt = Date()
                lastDesktopSource = r.key
            }
            if let raw = PowerMath.sticky(lastDesktopW, since: lastDesktopAt) {
                let w = sm.smooth("desk", raw)
                snap.desktopW = w
                snap.desktopSource = lastDesktopSource
                snap.wallW = w
                snap.systemLoadW = w
            } else {
                sm.reset("desk")
            }
            return (snap, nil)
        }
        defer { IOObjectRelease(service) }
        snap.hasBattery = true

        var props: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let dict = props?.takeRetainedValue() as? [String: Any] else { return (snap, nil) }

        let bd = dict["BatteryData"] as? [String: Any] ?? [:]
        let tel = dict["PowerTelemetryData"] as? [String: Any] ?? [:]
        func telMW(_ k: String) -> Double { (tel[k] as? NSNumber).map { $0.doubleValue } ?? 0 }

        snap.isPluggedIn = dict["ExternalConnected"] as? Bool ?? false

        let smc = SMCPower.readPowerBundle(includeDCIn: snap.isPluggedIn)
        let now = Date()
        if let p = PowerMath.sanePositive(smc.system) {
            lastSystemW = p
            lastSystemAt = now
        }
        if snap.isPluggedIn, let d = PowerMath.sanePositive(smc.dcIn, limit: 400) {
            lastWallDCW = d
            lastWallDCAt = now
        }

        let amp = (dict["Amperage"] as? NSNumber).map { Double(Int64(bitPattern: $0.uint64Value)) } ?? 0
        let volt = (dict["Voltage"] as? NSNumber)?.doubleValue ?? 0
        let battDataRaw = (bd["BatteryPower"] as? NSNumber)?.uint64Value
            ?? (dict["BatteryPower"] as? NSNumber)?.uint64Value
        let battDataW = battDataRaw.map { Double(Int64(bitPattern: $0)) / 1000.0 }
        let battAmpW: Double? = volt > 0 ? (amp * volt / 1_000_000) : nil
        let telRaw = (tel["BatteryPower"] as? NSNumber)?.uint64Value
        let battTelW = telRaw.map { Double(Int64(bitPattern: $0)) / 1000.0 }
        let ioBatW = PowerMath.pickBattery(top: battDataW, ampereVolt: battAmpW, telemetry: battTelW)
        let liveBatW = PowerMath.sane(smc.battery) ?? ioBatW

        let pstrW = PowerMath.sticky(lastSystemW, since: lastSystemAt, now: now)
        let dcInW = snap.isPluggedIn ? PowerMath.sticky(lastWallDCW, since: lastWallDCAt, now: now) : nil
        let telLoad = PowerMath.sanePositive(telMW("SystemLoad") / 1000)
        let sysInW = PowerMath.sanePositive(telMW("SystemPowerIn") / 1000, limit: 400)
        let adapter = snap.isPluggedIn ? AdapterInfo.parse(dict["AdapterDetails"]) : nil
        let adapterCap = max(adapter?.maxW ?? 0, adapter?.negotiatedW ?? 0)

        let rawFlag = dict["IsCharging"] as? Bool ?? false
        let rawTriplet = PowerMath.reconcile(
            plugged: snap.isPluggedIn,
            dcIn: dcInW,
            pstr: pstrW,
            smcBat: PowerMath.sane(smc.battery),
            ioBat: ioBatW,
            telIn: sysInW,
            telLoad: telLoad,
            adapterMax: adapterCap
        )

        let curCap = (dict["CurrentCapacity"] as? NSNumber)?.intValue ?? 0
        let maxCap = (dict["MaxCapacity"] as? NSNumber)?.intValue ?? 100
        snap.percent = PowerMath.batteryPercent(current: curCap, max: maxCap)
        snap.cycleCount = (dict["CycleCount"] as? NSNumber)?.intValue ?? 0
        let rawAvgTimeToFull = (dict["AvgTimeToFull"] as? NSNumber)?.intValue ?? 0

        snap.currentCapacity = (bd["AppleRawCurrentCapacity"] as? NSNumber)?.intValue ?? 0
        snap.fullCapacity = (bd["FullChargeCapacity"] as? NSNumber)?.intValue ?? 0
        snap.designCapacity = (bd["DesignCapacity"] as? NSNumber)?.intValue ?? 0

        if lastPlugged != snap.isPluggedIn {
            sm.reset()
            lastWallDCW = nil
            lastWallDCAt = .distantPast
            lastChargingState = false
            lastDrainingState = false
        }
        lastPlugged = snap.isPluggedIn

        if snap.isPluggedIn,
           let prevBat = sm.peek("bat"),
           abs(rawTriplet.signedBat) <= 0.25 && !rawFlag && abs(prevBat) > 0.5 {
            sm.reset()
            lastChargingState = false
            lastDrainingState = false
        }

        let smoothWall = sm.smooth("wall", rawTriplet.wall)
        let smoothSys = sm.smooth("sys", rawTriplet.system)
        let smoothBat = sm.smooth("bat", rawTriplet.signedBat)

        let state = PowerMath.chargeState(signedBatteryW: smoothBat, flag: rawFlag,
                                          wasCharging: lastChargingState, wasDraining: lastDrainingState)
        lastChargingState = snap.isPluggedIn ? state.charging : false
        lastDrainingState = snap.isPluggedIn ? state.draining : false
        snap.wallW = max(smoothWall, 0)
        if snap.isPluggedIn {
            if let v = smc.dcVolts, v.isFinite, v > 3, v < 55 {
                snap.dcInVolts = sm.smooth("dcv", v)
            }
            if let i = smc.dcAmps, i.isFinite, i >= 0, i < 15 {
                snap.dcInAmps = sm.smooth("dca", i)
            }
        }
        snap.systemLoadW = max(smoothSys, 0)
        snap.isCharging = lastChargingState
        snap.batteryDraining = snap.isPluggedIn ? lastDrainingState : (abs(smoothBat) > 0.1 || (liveBatW ?? 0) < 0)
        snap.batteryW = abs(smoothBat)

        let bdEmpty = (bd["AvgTimeToEmpty"] as? NSNumber)?.intValue ?? 0
        let topEmpty = (dict["AvgTimeToEmpty"] as? NSNumber)?.intValue ?? 0
        let remEmpty = (dict["TimeRemaining"] as? NSNumber)?.intValue ?? 0
        if bdEmpty > 0 && bdEmpty < 1440 {
            snap.timeToEmpty = bdEmpty
        } else if topEmpty > 0 && topEmpty < 1440 {
            snap.timeToEmpty = topEmpty
        } else if !snap.isCharging && !snap.isPluggedIn && remEmpty > 0 && remEmpty < 1440 {
            snap.timeToEmpty = remEmpty
        } else {
            snap.timeToEmpty = bdEmpty
        }

        snap.temperature = Self.packTemperature(fallbackDict: dict)

        let cd = dict["ChargerData"] as? [String: Any] ?? [:]
        snap.slowChargingReason = (cd["SlowChargingReason"] as? NSNumber)?.intValue ?? 0
        snap.notChargingReason = (cd["NotChargingReason"] as? NSNumber)?.intValue ?? 0
        snap.thermallyLimited = (cd["TimeChargingThermallyLimited"] as? NSNumber)?.intValue ?? 0

        snap.timeToFull = PowerMath.estimateTimeToFull(
            isCharging: snap.isCharging,
            percent: snap.percent,
            batteryW: snap.batteryW,
            currentMah: snap.currentCapacity,
            fullMah: snap.fullCapacity,
            voltageMV: volt,
            systemAvgToFull: rawAvgTimeToFull
        )

        return (snap, adapter)
    }

    /// 解析 IORegistry 的 0.01 ℃ 整型温度（支持 0 ℃ 及补码负温，过滤 -273.15 ℃、0xFFFF 等无效哨兵）
    static func parseCentiCelsius(_ raw: Any?) -> Double? {
        guard let num = raw as? NSNumber else { return nil }
        let signed = Int64(bitPattern: num.uint64Value)
        let centi: Int64
        if signed >= 0x8000 && signed <= 0xFFFE {
            centi = Int64(Int16(bitPattern: UInt16(signed)))
        } else {
            centi = signed
        }
        guard centi >= -2500 && centi <= 12000 else { return nil }
        return Double(centi) / 100.0
    }

    private static func packTemperature(fallbackDict: [String: Any] = [:]) -> Double? {
        let svc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBatteryPack"))
        if svc != IO_OBJECT_NULL {
            defer { IOObjectRelease(svc) }
            var props: Unmanaged<CFMutableDictionary>?
            if IORegistryEntryCreateCFProperties(svc, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
               let d = props?.takeRetainedValue() as? [String: Any],
               let bd = d["BatteryData"] as? [String: Any],
               let t = Self.parseCentiCelsius(bd["Temperature"]) {
                return t
            }
        }
        if let tb0t = SMCPower.read("TB0T")?.value, tb0t.isFinite, tb0t >= -25, tb0t <= 110 {
            return tb0t
        }
        if let t = Self.parseCentiCelsius(fallbackDict["Temperature"]) {
            return t
        }
        return nil
    }

    // MARK: 系统负载采样

    private func readSystem() -> SystemStats {
        var st = SystemStats()
        st.cpu = readCPU()
        st.gpu = readGPU()
        let (used, total, pct) = readMemory()
        st.memUsedGB = used
        st.memTotalGB = total
        st.memPercent = pct
        st.pressure = readPressure()
        return st
    }

    private func readCPU() -> Double {
        var count: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        guard host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &count, &info, &infoCount) == KERN_SUCCESS,
              let info else { return 0 }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info),
                          vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.size))
        }
        var user = 0.0, system = 0.0, nice = 0.0, idle = 0.0
        for i in 0..<Int(count) {
            let o = Int(CPU_STATE_MAX) * i
            user += Double(UInt32(bitPattern: info[o + Int(CPU_STATE_USER)]))
            system += Double(UInt32(bitPattern: info[o + Int(CPU_STATE_SYSTEM)]))
            nice += Double(UInt32(bitPattern: info[o + Int(CPU_STATE_NICE)]))
            idle += Double(UInt32(bitPattern: info[o + Int(CPU_STATE_IDLE)]))
        }
        defer { lastCPU = (user, system, nice, idle) }
        guard let last = lastCPU else { return 0 }
        guard user >= last.user, system >= last.system, nice >= last.nice, idle >= last.idle else {
            return 0
        }
        let dUsed = (user - last.user) + (system - last.system) + (nice - last.nice)
        let dTotal = dUsed + (idle - last.idle)
        guard dUsed >= 0, dTotal > 0 else { return 0 }
        return min(max(dUsed / dTotal * 100, 0), 100)
    }

    private func readGPU() -> Double {
        var iter: io_iterator_t = IO_OBJECT_NULL
        let kr = IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iter)
        guard kr == KERN_SUCCESS, iter != IO_OBJECT_NULL else { return 0 }
        defer { IOObjectRelease(iter) }

        var maxUtil = 0.0
        while true {
            let svc = IOIteratorNext(iter)
            guard svc != IO_OBJECT_NULL else { break }
            defer { IOObjectRelease(svc) }
            var props: Unmanaged<CFMutableDictionary>?
            guard IORegistryEntryCreateCFProperties(svc, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
                  let dict = props?.takeRetainedValue() as? [String: Any] else { continue }
            let stats = dict["PerformanceStatistics"] as? [String: Any] ?? [:]
            if let v = (stats["Device Utilization %"] as? NSNumber)?.doubleValue, v.isFinite {
                maxUtil = max(maxUtil, min(max(v, 0), 100))
            } else if let v = (stats["GPU Busy"] as? NSNumber)?.doubleValue, v.isFinite {
                maxUtil = max(maxUtil, min(max(v, 0), 100))
            }
        }
        return maxUtil
    }

    /// 与活动监视器口径一致：App 内存(internal - purgeable) + 联动内存 + 压缩内存
    private func readMemory() -> (Double, Double, Double) {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let kr = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard kr == KERN_SUCCESS else { return (0, 0, 0) }
        let page = Double(vm_kernel_page_size)
        let total = Double(ProcessInfo.processInfo.physicalMemory)
        guard total > 0 else { return (0, 0, 0) }
        let internalPages = Double(stats.internal_page_count) * page
        let wired = Double(stats.wire_count) * page
        let compressed = Double(stats.compressor_page_count) * page
        let purgeable = Double(stats.purgeable_count) * page
        let used = max(internalPages - purgeable, 0) + wired + compressed
        return (used / 1_073_741_824, total / 1_073_741_824, min(max(used / total * 100, 0), 100))
    }

    private func readPressure() -> Int {
        var level: Int32 = 0
        var size = MemoryLayout<Int32>.size
        if sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 {
            return Int(level)
        }
        return 1
    }

    // MARK: 进程能耗排行（与自检共享同一实现，消除重复 ProbeEnergy）

    static func sampleProcessEnergy(prev: inout [Int32: (nj: UInt64, at: Date)], now: Date = Date(), limit: Int = 4) -> [ProcessEnergy] {
        let maxPids = 4096
        var pids = [pid_t](repeating: 0, count: maxPids)
        let bytes = proc_listpids(UInt32(PROC_ALL_PIDS), 0, &pids, Int32(maxPids * MemoryLayout<pid_t>.size))
        let n = Int(bytes) / MemoryLayout<pid_t>.size
        guard n > 1 else { return [] }

        var next: [Int32: (nj: UInt64, at: Date)] = [:]
        var rawItems: [(name: String, path: String?, mw: Double)] = []
        let hadBaseline = !prev.isEmpty

        for i in 0..<n {
            let pid = pids[i]
            if pid <= 0 { continue }
            var info = rusage_info_v6()
            let ok = withUnsafeMutablePointer(to: &info) { p -> Bool in
                p.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { pp in
                    proc_pid_rusage(pid, RUSAGE_INFO_V6, pp) == 0
                }
            }
            guard ok else { continue }
            let nj = info.ri_energy_nj
            if nj == 0 { continue }
            next[pid] = (nj, now)
            if hadBaseline, let p0 = prev[pid],
               let mw = PowerMath.energyDeltaMW(prevNJ: p0.nj, prevAt: p0.at, currNJ: nj, now: now),
               mw >= 1 {
                rawItems.append((Self.processName(of: pid), Self.processPath(of: pid), mw))
            }
        }
        prev = next
        guard hadBaseline else { return [] }
        return PowerMath.groupProcessEnergyWithPaths(rawItems, limit: limit)
    }

    private func readEnergy() {
        let now = Date()
        energyLive = Self.sampleProcessEnergy(prev: &energyPrev, now: now, limit: 4)
        lastEnergyAt = now
    }

    private static func processPath(of pid: Int32) -> String? {
        var buf = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        let len = proc_pidpath(pid, &buf, UInt32(buf.count))
        guard len > 0 else { return nil }
        return String(cString: buf)
    }

    private static func processName(of pid: Int32) -> String {
        var buf = [CChar](repeating: 0, count: 256)
        let len = proc_name(pid, &buf, UInt32(buf.count))
        if len > 0 {
            return (String(cString: buf) as NSString).lastPathComponent
        }
        return "pid \(pid)"
    }
}
