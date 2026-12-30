import Foundation

// MARK: - 能量流向与采样快照

/// 三种能量流向：充电器喂系统和电池 / 充电器和电池一起喂系统 / 只有电池
enum FlowMode { case charging, supplementing, discharging }

struct PowerSnapshot {
    var wallW: Double = 0          // 墙插输入（SMC PDTR）
    var dcInVolts: Double = 0      // 端口实时电压（SMC VD0R）
    var dcInAmps: Double = 0       // 端口实时电流（SMC ID0R）
    var systemLoadW: Double = 0    // 系统负载（SMC PSTR）
    var batteryW: Double = 0       // 电池功率绝对值
    var batteryDraining = false    // 电池在放电
    var isCharging = false
    var isPluggedIn = false
    var percent = 0
    var hasBattery = false         // 台式机（Mac Studio / mini / Pro）没有 AppleSmartBattery
    var desktopW: Double = 0       // 台式机整机功率（SMC PSTR/PDTR），0 = 读不到
    var desktopSource = "PSTR"     // 台式机 SMC 读数来源键（PSTR / PDTR）
    var currentCapacity = 0        // mAh
    var fullCapacity = 0
    var designCapacity = 0
    var cycleCount = 0
    var temperature: Double? = nil // °C，nil 表示读不到（支持 0 ℃ 及零下低温）
    var timeToEmpty: Int = 0       // 分钟
    var timeToFull: Int = 0
    var slowChargingReason = 0
    var notChargingReason = 0
    var thermallyLimited = 0
    var timestamp = Date()

    /// 系统功耗。未插电时直接等于电池输出；插电时信 SMC PSTR（回退 SystemLoad），
    /// 读不到时绝不拿充电功率冒充系统功耗。
    var systemUsageW: Double {
        if !isPluggedIn && hasBattery { return batteryW }
        if systemLoadW > 0.2 { return systemLoadW }
        if hasBattery && !isCharging && batteryDraining { return batteryW }
        return 0
    }

    var isTrickleFull: Bool { isCharging && percent >= 100 && batteryW < 1 }
    var batteryChargeW: Double { isCharging ? batteryW : 0 }
    var batteryDischargeW: Double { (!isCharging && (batteryDraining || !isPluggedIn)) ? batteryW : 0 }
    var healthPercent: Double {
        designCapacity > 0 ? Double(fullCapacity) / Double(designCapacity) * 100 : 0
    }

    /// 电从哪来、到哪去
    var flowMode: FlowMode {
        if !isPluggedIn { return .discharging }
        if isCharging && !batteryDraining { return .charging }
        if batteryDraining && batteryW > 0.3 { return .supplementing }
        return .charging // 插着但静置（电量满、没有净流入）
    }

    var statusTextKey: Tri {
        if isTrickleFull { return S.full }
        if isCharging { return S.charging }
        if flowMode == .supplementing { return S.supplementShort }
        if isPluggedIn { return percent >= 99 ? S.full : S.plugged }
        return S.discharging
    }

    /// 系统监控页标为「偏低」的温度上限（℃，对应 Apple 标称 10~35 ℃ 工作区间）
    static let coldMonitorC: Double = 10

    /// 电池温度分级：-1 偏低 / 0 正常 / 1 偏热 / 2 过热
    var thermalLevel: Int {
        guard let t = temperature else { return 0 }
        if t < Self.coldMonitorC { return -1 }
        if t >= 40 { return 2 }
        if t >= 35 { return 1 }
        return 0
    }
}

// MARK: - 充电器

struct AdapterPDO {
    var volts: Double
    var amps: Double
    var watts: Double { volts * amps }
}

struct AdapterInfo {
    var negotiatedW: Double = 0
    var volts: Double = 0
    var amps: Double = 0
    var maxW: Double = 0
    var pdos: [AdapterPDO] = []
    var name: String = ""
    var tier = 0
    var isWireless = false
    var familyCode: UInt32 = 0
    var adapterDescription = ""

    var utilization: Double { maxW > 0 ? min(negotiatedW / maxW, 1) : 0 }

    /// 实际负载率：实时墙插取电 / 充电器套装上限（不会像静态协商档位那样永远锁死 100%）
    func loadRatio(wallW: Double) -> Double {
        let cap = max(maxW, negotiatedW)
        guard cap > 0 else { return 0 }
        return min(max(wallW / cap, 0), 1)
    }

    /// 仅在充电器真实上报了有效型号/名称时显示；过滤空串与内核通用占位词（如 "pd charger"）
    var displayName: String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let low = trimmed.lowercased()
        if low == "pd charger" || low == "usb-c" || low == "unknown" { return nil }
        return trimmed
    }

    /// 系统报温度限充时的冷热分界（℃）：< 15 判偏低，>= 35 判偏高，中间区间或读不到给中性温控提示
    static let coldChargeC: Double = 15
    static let hotChargeC: Double = 35
    /// 无系统限充标记时，低温且系统明确拒充（NotChargingReason != 0）的兜底低温阈值（℃）
    static let coldPauseC: Double = 10
    /// 即使系统未置限充标记，电池达到此温度也直接按过热警告（℃）
    static let hotOverrideC: Double = 42

    /// 体检结论：把"为什么没跑满"翻译成人话（level: 0 正常 1 提示 2 警告）
    func verdict(snap: PowerSnapshot) -> (text: String, level: Int) {
        let lang = Settings.shared.lang
        if isWireless { return (S.wirelessCharging.v(lang), 1) }
        if snap.flowMode == .supplementing {
            let missing = max(snap.batteryW, 0)
            return (String(format: S.vShort.v(lang), missing), 2)
        }
        // 电池本身已达高温阈值，无论系统限充标记是否置位都报过热
        if let temp = snap.temperature, temp >= Self.hotOverrideC {
            return (S.vThermal.v(lang), 2)
        }
        // 系统的温度限充冷热都会报，按冷 / 温控中 / 热三路分开；温度读不到或处于常温区间时不猜冷热
        if snap.thermallyLimited != 0 {
            if let temp = snap.temperature {
                if temp < Self.coldChargeC {
                    return (S.vCold.v(lang), 1)
                }
                if temp >= Self.hotChargeC {
                    return (S.vThermal.v(lang), 2)
                }
            }
            return (S.vThermalGeneric.v(lang), 1)
        }
        // 极低温完全暂停充电：系统未置 TimeChargingThermallyLimited，但明确拒充且电量低于 80%（避开满电与优化充电区间）
        if snap.isPluggedIn && !snap.isCharging && snap.notChargingReason != 0
            && snap.percent < 80,
           let temp = snap.temperature, temp < Self.coldPauseC {
            return (S.vColdPaused.v(lang), 1)
        }
        if snap.slowChargingReason != 0 {
            return (S.vSlow.v(lang), 1)
        }
        if snap.percent >= 95 {
            return (S.vFull.v(lang), 0)
        }
        if snap.percent >= 80 {
            return (S.vTaper.v(lang), 0)
        }
        if maxW > 0 && negotiatedW + 0.5 < maxW {
            return (String(format: S.vLimited.v(lang), negotiatedW, maxW), 1)
        }
        return (S.vGood.v(lang), 0)
    }

    static func parse(_ any: Any?) -> AdapterInfo? {
        guard let d = any as? [String: Any] else { return nil }
        let watts = (d["Watts"] as? NSNumber)?.doubleValue ?? 0
        guard watts > 0 || d["UsbHvcMenu"] != nil else { return nil }

        var a = AdapterInfo()
        a.negotiatedW = watts
        a.volts = (d["AdapterVoltage"] as? NSNumber).map { $0.doubleValue / 1000 } ?? 0
        a.amps = (d["Current"] as? NSNumber).map { $0.doubleValue / 1000 } ?? 0
        a.tier = (d["AdapterPowerTier"] as? NSNumber)?.intValue ?? 0
        a.isWireless = d["IsWireless"] as? Bool ?? false
        a.adapterDescription = d["Description"] as? String ?? ""
        if let fc = d["FamilyCode"] as? NSNumber { a.familyCode = UInt32(truncatingIfNeeded: fc.uint64Value) }

        for k in ["Name", "Model", "Manufacturer"] {
            if let s = d[k] as? String, !s.isEmpty { a.name = s; break }
        }

        if let menu = d["UsbHvcMenu"] as? [[String: Any]] {
            a.pdos = menu.compactMap { item in
                let v = (item["MaxVoltage"] as? NSNumber).map { $0.doubleValue / 1000 } ?? 0
                let c = (item["MaxCurrent"] as? NSNumber).map { $0.doubleValue / 1000 } ?? 0
                guard v > 0, c > 0 else { return nil }
                return AdapterPDO(volts: v, amps: c)
            }.sorted { $0.volts < $1.volts }
            a.maxW = a.pdos.map(\.watts).max() ?? watts
        } else {
            a.maxW = watts
        }
        return a
    }
}

// MARK: - 系统状态与统一遥测快照

struct SystemStats {
    var cpu: Double = 0
    var gpu: Double = 0
    var memPercent: Double = 0
    var memUsedGB: Double = 0
    var memTotalGB: Double = 0
    var pressure: Int = 1 // 1 正常 2 警告 4 紧急
}

struct ProcessEnergy: Identifiable {
    let id: String
    let name: String
    let milliwatts: Double
    let processCount: Int

    init(id: Int32, name: String, milliwatts: Double, processCount: Int = 1) {
        self.id = "\(id)-\(name)"
        self.name = name
        self.milliwatts = milliwatts
        self.processCount = processCount
    }

    init(groupName: String, milliwatts: Double, processCount: Int) {
        self.id = groupName
        self.name = groupName
        self.milliwatts = milliwatts
        self.processCount = processCount
    }
}

struct CurveSample {
    let ts: Date
    let systemW: Double
    let cpu: Double
}

/// 单次采样的完整不可变状态包（彻底消除 AppDelegate 与 PopoverController 之间的多路回调竞态）
struct TelemetrySnapshot {
    var power = PowerSnapshot()
    var adapter: AdapterInfo? = nil
    var stats = SystemStats()
    var energy: [ProcessEnergy] = []
    var curve: [CurveSample] = []
}

// MARK: - 自检 / 演示用假数据

extension PowerSnapshot {
    static func demoPlugged() -> PowerSnapshot {
        var d = PowerSnapshot()
        d.hasBattery = true
        d.isPluggedIn = true
        d.isCharging = true
        d.percent = 87
        d.wallW = 52.3
        d.dcInVolts = 19.8
        d.dcInAmps = 2.64
        d.systemLoadW = 12.8
        d.batteryW = 39.5
        d.currentCapacity = 3738
        d.fullCapacity = 4297
        d.designCapacity = 4629
        d.cycleCount = 176
        d.temperature = 33.2
        d.timeToFull = 38
        d.timeToEmpty = 192
        return d
    }

    static func demoSupplement() -> PowerSnapshot {
        var d = PowerSnapshot()
        d.hasBattery = true
        d.isPluggedIn = true
        d.isCharging = false
        d.batteryDraining = true
        d.percent = 73
        d.wallW = 16.2
        d.dcInVolts = 14.8
        d.dcInAmps = 1.09
        d.systemLoadW = 21.0
        d.batteryW = 4.8
        d.currentCapacity = 3018
        d.fullCapacity = 4103
        d.designCapacity = 4629
        d.cycleCount = 214
        d.temperature = 33.8
        d.timeToFull = 65535
        d.timeToEmpty = 182
        return d
    }
}

extension AdapterInfo {
    static func demoAdapter() -> AdapterInfo {
        var a = AdapterInfo()
        a.negotiatedW = 52
        a.volts = 20
        a.amps = 2.6
        a.maxW = 60
        a.tier = 2
        a.name = "60W USB-C Power Adapter"
        a.pdos = [5.0, 9.0, 12.0, 15.0, 20.0].map { AdapterPDO(volts: $0, amps: 3.0) }
        return a
    }

    static func demoWeakAdapter() -> AdapterInfo {
        var a = AdapterInfo()
        a.negotiatedW = 18
        a.volts = 15
        a.amps = 1.2
        a.maxW = 18
        a.tier = 0
        a.name = "18W USB-C Power Adapter"
        a.pdos = [AdapterPDO(volts: 5.0, amps: 3.0), AdapterPDO(volts: 9.0, amps: 2.0), AdapterPDO(volts: 15.0, amps: 1.2)]
        return a
    }
}
