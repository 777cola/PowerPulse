import Foundation
import IOKit

/// AppleSMC 的电源相关读数。
///
/// 台式机（Mac Studio / mini / Pro）没有 AppleSmartBattery，拿不到
/// PowerTelemetryData；SMC 是另一条路，不需要 root。键是否存在、单位是什么，
/// 每代机器不一样，所以这里只做"读到就用、读不到就算了"。
enum SMCPower {
    private static let selector: UInt32 = 2
    private static let structSize = 80
    private static let cmdReadKeyInfo: UInt8 = 9
    private static let cmdReadBytes: UInt8 = 5

    private static let lock = NSLock()
    private static var connection: io_connect_t = 0
    private static var failures = 0
    private static var retryAfter = Date.distantPast

    private static func fourCC(_ s: String) -> UInt32 { s.utf8.reduce(0) { ($0 << 8) | UInt32($1) } }

    private static func str4(_ v: UInt32) -> String {
        let b = [UInt8((v >> 24) & 0xff), UInt8((v >> 16) & 0xff), UInt8((v >> 8) & 0xff), UInt8(v & 0xff)]
        return String(bytes: b, encoding: .ascii) ?? "????"
    }

    private static func put(_ b: inout [UInt8], _ off: Int, _ v: UInt32) {
        b[off] = UInt8(v & 0xff); b[off + 1] = UInt8((v >> 8) & 0xff)
        b[off + 2] = UInt8((v >> 16) & 0xff); b[off + 3] = UInt8((v >> 24) & 0xff)
    }

    private static func get(_ b: [UInt8], _ off: Int) -> UInt32 {
        UInt32(b[off]) | UInt32(b[off + 1]) << 8 | UInt32(b[off + 2]) << 16 | UInt32(b[off + 3]) << 24
    }

    /// 句柄只在真用得上时开，坏了能就地重开（需在持有 lock 时调用）。
    /// 早先用一个 `opened` 布尔把首次结果锁死：SMC 在休眠唤醒后失效时，
    /// `connection` 仍非 0，`open()` 一直返回 true，之后每次调用都失败、
    /// 整个进程再也读不到 PSTR，只能重启 App —— GitHub issue #1 的现场。
    private static func _open() -> Bool {
        if connection != 0 { return true }
        guard Date() >= retryAfter else { return false }
        let svc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard svc != IO_OBJECT_NULL else {
            retryAfter = Date().addingTimeInterval(2)
            return false
        }
        defer { IOObjectRelease(svc) }
        guard IOServiceOpen(svc, mach_task_self_, 0, &connection) == KERN_SUCCESS else {
            connection = 0
            retryAfter = Date().addingTimeInterval(2)   // 忙的时候别每秒硬开
            return false
        }
        failures = 0
        return true
    }

    private static func _reset() {
        if connection != 0 { IOServiceClose(connection); connection = 0 }
        failures = 0
        retryAfter = .distantPast
    }

    /// 丢掉句柄，下次调用重新开。唤醒时也会主动调一次。
    static func reset() {
        lock.lock()
        defer { lock.unlock() }
        _reset()
    }

    private enum CallResult { case ok([UInt8]), keyError, broken }

    private static func call(_ input: [UInt8]) -> CallResult {
        guard connection != 0 else { return .broken }
        var out = [UInt8](repeating: 0, count: structSize)
        var outSize = structSize
        let kr = input.withUnsafeBytes { ip in
            out.withUnsafeMutableBytes { op in
                IOConnectCallStructMethod(connection, selector, ip.baseAddress!, structSize, op.baseAddress!, &outSize)
            }
        }
        guard kr == KERN_SUCCESS else { return .broken }
        return out[40] == 0 ? .ok(out) : .keyError
    }

    /// 取字节；只有传输层失败才累计，键不存在不算句柄坏（需在持有 lock 时调用）
    private static func payload(_ r: CallResult) -> [UInt8]? {
        switch r {
        case .ok(let b): failures = 0; return b
        case .keyError: failures = 0; return nil
        case .broken:
            failures += 1
            if failures >= 3 { _reset(); retryAfter = Date().addingTimeInterval(1) }
            return nil
        }
    }

    private static func _read(_ name: String) -> (type: String, value: Double)? {
        guard _open() else { return nil }

        var info = [UInt8](repeating: 0, count: structSize)
        put(&info, 0, fourCC(name))
        info[42] = cmdReadKeyInfo
        guard let r1 = payload(call(info)) else { return nil }
        let size = get(r1, 28)
        let type = str4(get(r1, 32))

        var rd = [UInt8](repeating: 0, count: structSize)
        put(&rd, 0, fourCC(name))
        put(&rd, 28, size)
        rd[42] = cmdReadBytes
        guard let r2 = payload(call(rd)) else { return nil }

        let bytes = Array(r2[48..<(48 + max(4, Int(min(size, 32))))])
        switch type {
        case "flt ":
            return (type, Double(bytes.withUnsafeBytes { $0.load(as: Float.self) }))
        case "sp78":
            let raw = Int16(bitPattern: UInt16(bytes[0]) << 8 | UInt16(bytes[1]))
            return (type, Double(raw) / 256.0)
        case "si16":
            #if arch(arm64)
            let raw = Int16(bitPattern: UInt16(bytes[0]) | (UInt16(bytes[1]) << 8))
            #else
            let raw = Int16(bitPattern: UInt16(bytes[0]) << 8 | UInt16(bytes[1]))
            #endif
            return (type, Double(raw))
        case "ui8 ": return (type, Double(bytes[0]))
        case "ui16": return (type, Double(UInt16(bytes[0]) << 8 | UInt16(bytes[1])))
        case "ui32":
            let v = UInt32(bytes[0]) << 24 | UInt32(bytes[1]) << 16 | UInt32(bytes[2]) << 8 | UInt32(bytes[3])
            return (type, Double(v))
        default:
            return nil
        }
    }

    /// 读取 SMC 原始字节（需在持有 lock 时调用）
    private static func _readRaw(_ name: String) -> (type: String, bytes: [UInt8])? {
        guard _open() else { return nil }

        var info = [UInt8](repeating: 0, count: structSize)
        put(&info, 0, fourCC(name))
        info[42] = cmdReadKeyInfo
        guard let r1 = payload(call(info)) else { return nil }
        let size = get(r1, 28)
        let type = str4(get(r1, 32))

        var rd = [UInt8](repeating: 0, count: structSize)
        put(&rd, 0, fourCC(name))
        put(&rd, 28, size)
        rd[42] = cmdReadBytes
        guard let r2 = payload(call(rd)) else { return nil }
        return (type, Array(r2[48..<(48 + max(4, Int(min(size, 32))))]))
    }

    /// 1Hz 实时电池功率（SMC B0AC × B0AV，正=充，负=放；Apple Silicon 上 SBS 寄存器为小端）。
    /// IORegistry 的 BatteryData.BatteryPower / Amperage 每 30~60 秒才轮询一次，
    /// 与 1Hz 的 PSTR/PDTR 混用会在负载跳变时出现十几瓦的假差值。
    private static func _batteryWatts() -> Double? {
        guard let ac = _readRaw("B0AC"), ac.type == "si16", ac.bytes.count >= 2,
              let av = _readRaw("B0AV"), av.type == "ui16", av.bytes.count >= 2 else { return nil }
        #if arch(arm64)
        let ma = Int16(bitPattern: UInt16(ac.bytes[0]) | (UInt16(ac.bytes[1]) << 8))
        let mv = UInt16(av.bytes[0]) | (UInt16(av.bytes[1]) << 8)
        #else
        let ma = Int16(bitPattern: UInt16(ac.bytes[0]) << 8 | UInt16(ac.bytes[1]))
        let mv = UInt16(av.bytes[0]) << 8 | UInt16(av.bytes[1])
        #endif
        guard mv > 5000, mv < 30000 else { return nil }
        let w = Double(ma) * Double(mv) / 1_000_000.0
        return (w.isFinite && abs(w) <= 200) ? w : nil
    }

    /// 单次加锁连读 PDTR / VD0R / ID0R / PSTR / B0W，保证同拍采样（微秒级间隔）
    static func readPowerBundle(includeDCIn: Bool) -> (dcIn: Double?, dcVolts: Double?, dcAmps: Double?, system: Double?, battery: Double?) {
        lock.lock()
        defer { lock.unlock() }
        let dc = includeDCIn ? _read("PDTR")?.value : nil
        let v = includeDCIn ? _read("VD0R")?.value : nil
        let i = includeDCIn ? _read("ID0R")?.value : nil
        let sys = _read("PSTR")?.value
        let bat = _batteryWatts()
        return (dc, v, i, sys, bat)
    }

    /// 读一个键，返回 (数据类型, 数值)。读不到返回 nil。
    static func read(_ name: String) -> (type: String, value: Double)? {
        lock.lock()
        defer { lock.unlock() }
        return _read(name)
    }

    /// 台式机整机功率（含来源键名）：先试 PSTR，再试 PDTR。
    /// 都是 Watt 量级的浮点；读不到就返回 nil，让界面显示 —（宁可空着也不写错的数）。
    static func systemWattsReading() -> (key: String, watts: Double)? {
        lock.lock()
        defer { lock.unlock() }
        for key in ["PSTR", "PDTR"] {
            if let v = _read(key)?.value, v.isFinite, v > 0.2, v < 500 { return (key, v) }
        }
        return nil
    }

    static func systemWatts() -> Double? {
        systemWattsReading()?.watts
    }

    /// 诊断用：把候选键逐个读一遍
    static func probe() -> [String] {
        lock.lock()
        defer { lock.unlock() }
        let keys = ["#KEY", "PSTR", "PDTR", "PC0C", "PCPC", "PS0P",
                    "PMP0", "PMP1", "AC-W", "VD0R", "ID0R", "B0AC", "TB0T"]
        var lines: [String] = []
        let bat = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        let hasBattery = bat != IO_OBJECT_NULL
        if bat != IO_OBJECT_NULL { IOObjectRelease(bat) }
        lines.append("AppleSmartBattery: " + (hasBattery ? "有（笔记本）" : "没有（台式机）"))
        lines.append("AppleSMC 可打开: " + (_open() ? "是" : "否"))
        for k in keys {
            if let r = _read(k) {
                lines.append(String(format: "%-5@ type=%@ value=%@", k as NSString, r.type, String(format: "%.3f", r.value)))
            } else {
                lines.append("\(k) 读不到")
            }
        }
        if let bw = _batteryWatts() {
            lines.append(String(format: "B0W   derived B0AC×B0AV=%.3f W", bw))
        }
        return lines
    }
}
