import Foundation

// MARK: - 指数平滑

/// 线性指数平滑。三路功率共用同一 alpha，保证 smooth(wall) - smooth(sys) == smooth(bat) 严格守恒。
final class Smoother {
    private var state: [String: Double] = [:]
    private let alpha: Double

    init(alpha: Double = 0.55) { self.alpha = alpha }

    func smooth(_ key: String, _ v: Double, alpha: Double? = nil) -> Double {
        guard let last = state[key] else { state[key] = v; return v }
        let a = alpha ?? self.alpha
        let next = last + (v - last) * a
        state[key] = next
        return next
    }

    func peek(_ key: String) -> Double? { state[key] }
    func reset(_ key: String) { state.removeValue(forKey: key) }
    func reset() { state.removeAll() }
}

// MARK: - 纯函数功率计算（全量可离线单元测试）

enum PowerMath {
    /// 瓦数范围校验：拦截遥测 uint64 回绕（1.8e16）与 NaN/Inf
    static func sane(_ v: Double?, limit: Double = 200) -> Double? {
        guard let v, v.isFinite, abs(v) <= limit else { return nil }
        return v
    }

    /// 正数有效读数（拦截偶发负 PSTR / 0 哨兵值）
    static func sanePositive(_ v: Double?, limit: Double = 200) -> Double? {
        guard let v = sane(v, limit: limit), v > 0.2 else { return nil }
        return v
    }

    /// 坏样本短暂沿用，默认 3 秒过期——防止 SMC 断连后永久卡在旧值（Issue #1）
    static func sticky(_ last: Double?, since: Date, now: Date = Date(), ttl: TimeInterval = 3) -> Double? {
        guard let last, now.timeIntervalSince(since) <= ttl else { return nil }
        return last
    }

    /// IOKit 电池功率三级回退（带符号，正=充，负=放）
    static func pickBattery(top: Double?, ampereVolt: Double?, telemetry: Double?) -> Double? {
        for c in [top, ampereVolt, telemetry] {
            if let v = sane(c) { return v }
        }
        return nil
    }

    /// 充/放电方向（带迟滞防抖）。
    /// 电流符号比 IsCharging 标志可靠；离死区进入充/放需越过 ±0.75W，退出阈值 ±0.30W，避免在临界点反复变色。
    static func chargeState(signedBatteryW: Double, flag: Bool,
                            wasCharging: Bool = false, wasDraining: Bool = false) -> (charging: Bool, draining: Bool) {
        let drainEnter = -0.75
        let drainExit = -0.30
        let chgEnter = 0.75
        let chgExit = 0.30

        let draining = wasDraining ? (signedBatteryW < drainExit) : (signedBatteryW < drainEnter)
        if draining { return (false, true) }

        if flag {
            let charging = signedBatteryW >= -0.1
            return (charging, false)
        }
        let charging = wasCharging ? (signedBatteryW > chgExit) : (signedBatteryW > chgEnter)
        return (charging, false)
    }

    /// 墙插功率：优先取实测实时 DC-in（SMC PDTR = VD0R × ID0R）；
    /// 次选与系统±电池口径一致的遥测 SystemPowerIn；最后兜底 系统 ± 电池。
    static func pickWall(dcIn: Double?, telemetry: Double?, plugged: Bool,
                         system: Double, battery: Double, draining: Bool,
                         adapterMax: Double = 0) -> Double {
        guard plugged else { return 0 }
        if let d = sanePositive(dcIn, limit: 400) {
            return d
        }
        let cap = adapterMax > 0 ? adapterMax : 400
        let sum = max(system + (draining ? -battery : battery), 0)
        if let t = sanePositive(telemetry, limit: 400) {
            let consistent = sum <= 0.3 || abs(t - sum) <= max(sum * 0.45, 5.0)
            if consistent {
                return min(t, cap)
            }
        }
        return adapterMax > 0 ? min(sum, adapterMax) : sum
    }

    /// 统一同拍三元组（墙插、系统、带符号电池功率：正=充，负=放）。
    ///
    /// Apple Silicon 实机 0.000W 精度验证：
    /// - `PDTR`（DC-in 墙插）与 `B0W = B0AC × B0AV`（电池检流电阻）是两路直接实时物理采样；
    /// - `PSTR` 是 SMC 固件在下一拍（延迟约 1.0~1.4 秒）用 `PDTR_prev - B0W_prev` 算出的派生值。
    ///   因此插电时绝不能用 `PDTR - PSTR` 反推电池功率——否则负载每波动 1W（如点击菜单栏），
    ///   1 秒相位差会凭空制造出正/负 1~2W 的假充放电，导致图标在紫/绿/橙之间来回跳变！
    /// - IORegistry 的 `BatteryData.BatteryPower` / `Amperage` 每 30~60 秒才轮询一次，
    ///   仅在 SMC `B0AC/B0AV` 不可用时作兜底。
    static func reconcile(plugged: Bool,
                          dcIn: Double?,
                          pstr: Double?,
                          smcBat: Double?,
                          ioBat: Double?,
                          telIn: Double?,
                          telLoad: Double?,
                          adapterMax: Double = 0) -> (wall: Double, system: Double, signedBat: Double) {
        let validDC = sanePositive(dcIn, limit: 400)
        let validPS = sanePositive(pstr, limit: 200)
        let validSmcBat = sane(smcBat)
        let measuredBat = validSmcBat ?? sane(ioBat) ?? 0

        if !plugged {
            let outW: Double
            if let b = validSmcBat, b < -0.1 {
                outW = -b
            } else if let ps = validPS {
                outW = ps
            } else {
                outW = abs(measuredBat)
            }
            return (wall: 0, system: outW, signedBat: -outW)
        }

        // 插电主路径（Apple Silicon）：PDTR 与 1Hz SMC B0W 均直接实测，系统功耗 = PDTR - B0W
        // 既避免 PSTR 1 秒相位滞后制造假充放，又彻底摆脱 IOKit 30~60 秒旧值，且每拍严格守恒
        if let dc = validDC, let bat = validSmcBat {
            let clampedBat = min(bat, dc)
            return (wall: dc, system: max(dc - clampedBat, 0), signedBat: clampedBat)
        }

        // 兜底 1：有 PDTR 和 PSTR 但机型无 B0AC/B0AV → 用同源 SMC 残差
        if let dc = validDC, let ps = validPS {
            return (wall: dc, system: ps, signedBat: dc - ps)
        }

        // 兜底 2：有 PSTR 无 PDTR → 用电池功率推出墙插
        if let ps = validPS {
            let draining = measuredBat < -0.5
            let activeBat = (measuredBat > 0.5 || draining) ? abs(measuredBat) : 0
            let wall = pickWall(dcIn: nil, telemetry: telIn, plugged: true,
                                system: ps, battery: activeBat, draining: draining, adapterMax: adapterMax)
            return (wall: wall, system: ps, signedBat: measuredBat)
        }

        // 兜底 3：有 PDTR 无 PSTR → 用 PDTR - 电池 反推系统功耗，绝不拿充电功率当系统负载
        if let dc = validDC {
            let clampedBat = min(measuredBat, dc)
            return (wall: dc, system: max(dc - clampedBat, 0), signedBat: clampedBat)
        }

        // 兜底 4：SMC 不可读 → 回退 IOKit 遥测块
        let sys = sanePositive(telLoad) ?? (measuredBat < -0.5 ? abs(measuredBat) : 0)
        let draining = measuredBat < -0.5
        let activeBat = (measuredBat > 0.5 || draining) ? abs(measuredBat) : 0
        let wall = pickWall(dcIn: nil, telemetry: telIn, plugged: true,
                            system: sys, battery: activeBat, draining: draining, adapterMax: adapterMax)
        return (wall: wall, system: sys, signedBat: measuredBat)
    }

    /// 电量百分比换算：兼容 MaxCapacity != 100 的机型
    static func batteryPercent(current: Int, max: Int) -> Int {
        max > 0
            ? Swift.min(Swift.max(Int((Double(current) / Double(max) * 100).rounded()), 0), 100)
            : Swift.min(Swift.max(current, 0), 100)
    }

    /// 充满时间估算：仅在充电且未满 100% 时计算，>= 1440 分钟视作无效归 0
    static func estimateTimeToFull(isCharging: Bool, percent: Int, batteryW: Double,
                                   currentMah: Int, fullMah: Int, voltageMV: Double,
                                   systemAvgToFull: Int) -> Int {
        guard isCharging, percent < 100 else { return 0 }
        let cellV = voltageMV / 1000
        if batteryW > 0.5, fullMah > currentMah, cellV > 5 {
            let wh = Double(fullMah - currentMah) * cellV / 1000
            let mins = max(Int((wh / batteryW * 60).rounded()), 1)
            return mins < 1440 ? mins : 0
        }
        return (systemAvgToFull > 0 && systemAvgToFull < 1440) ? systemAvgToFull : 0
    }

    /// 进程能耗差分（mW）：要求能量单调递增且各自时间差 > 0.5 秒
    static func energyDeltaMW(prevNJ: UInt64, prevAt: Date, currNJ: UInt64, now: Date) -> Double? {
        guard currNJ > prevNJ else { return nil }
        let dt = now.timeIntervalSince(prevAt)
        guard dt > 0.5 else { return nil }
        return Double(currNJ - prevNJ) / 1_000_000.0 / dt
    }

    /// 按所属应用聚合多进程（同一 .app 下的 Helper / Renderer / CLI 自动合并，常见系统后台服务归类为可读名称）
    static func groupProcessEnergy(_ raw: [(name: String, mw: Double)], limit: Int = 4) -> [ProcessEnergy] {
        groupProcessEnergyWithPaths(raw.map { ($0.name, nil, $0.mw) }, limit: limit)
    }

    static func groupProcessEnergyWithPaths(_ raw: [(name: String, path: String?, mw: Double)], limit: Int = 4) -> [ProcessEnergy] {
        var sums: [String: (mw: Double, count: Int)] = [:]
        for item in raw where item.mw >= 1 {
            let key = canonicalAppName(rawName: item.name, path: item.path)
            let prev = sums[key] ?? (0, 0)
            sums[key] = (prev.mw + item.mw, prev.count + 1)
        }
        return sums
            .map { ProcessEnergy(groupName: $0.key, milliwatts: $0.value.mw, processCount: $0.value.count) }
            .sorted { $0.milliwatts > $1.milliwatts }
            .prefix(limit)
            .map { $0 }
    }

    /// 把进程路径或进程名归一化到所属应用（例如 Foo.app/.../Foo Helper (Renderer) → Foo）
    static func canonicalAppName(rawName: String, path: String? = nil) -> String {
        if let path, !path.isEmpty {
            for part in path.split(separator: "/") {
                if part.hasSuffix(".app") {
                    let app = String(part.dropLast(4))
                    if !app.isEmpty { return mapKnownDaemon(app) }
                }
            }
        }
        let cleaned = cleanProcessName(rawName)
        return mapKnownDaemon(cleaned)
    }

    private static func mapKnownDaemon(_ name: String) -> String {
        let low = name.lowercased()
        if low.hasPrefix("webkit.") || low.contains("webkit.") { return "@webkit" }
        if low == "bird" || low == "cloudd" || low == "fileproviderd" || low == "cloudphotod" { return "@icloud" }
        if low.hasPrefix("spotlight") || low == "mds_stores" || low.hasPrefix("mdworker") || low == "corespotlightd" { return "@spotlight" }
        if low == "photolibraryd" || low == "photoanalysisd" || low == "mediaanalysisd" { return "@photos" }
        if low == "windowmanager" { return "@windowmgr" }
        if low == "notificationcenter" { return "@notifcenter" }
        if low == "chronod" || low == "widgetkit_simulator" { return "@widgets" }
        if low == "nsurlsessiond" { return "@bgtransfer" }
        if low.hasPrefix("python3") || low == "python" { return "Python" }
        if let r = name.range(of: " Helper") {
            let parent = String(name[..<r.lowerBound]).trimmingCharacters(in: .whitespaces)
            if !parent.isEmpty { return parent }
        }
        return name
    }

    static func displayAppName(_ canonical: String, lang: Lang = Settings.shared.lang) -> String {
        switch canonical {
        case "@webkit":      return S.appWebKit.v(lang)
        case "@icloud":      return S.appICloud.v(lang)
        case "@spotlight":   return S.appSpotlight.v(lang)
        case "@photos":      return S.appPhotos.v(lang)
        case "@windowmgr":   return S.appWindowMgr.v(lang)
        case "@notifcenter": return S.appNotifCenter.v(lang)
        case "@widgets":     return S.appWidgets.v(lang)
        case "@bgtransfer":  return S.appBgTransfer.v(lang)
        default:             return canonical
        }
    }

    static func formatEnergy(_ milliwatts: Double) -> String {
        if milliwatts >= 1000 {
            return String(format: "%.1f W", milliwatts / 1000.0)
        }
        return String(format: "%.0f mW", milliwatts)
    }

    static func cleanProcessName(_ raw: String) -> String {
        let base = (raw as NSString).lastPathComponent
        if base.hasPrefix("com.apple.") {
            return String(base.dropFirst("com.apple.".count))
        }
        return base
    }
}
