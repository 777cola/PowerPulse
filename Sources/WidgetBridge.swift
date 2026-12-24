import Foundation
import WidgetKit

/// 把当前状态写给桌面小组件。只在"看得见的变化"时重载 timeline，避免被 WidgetKit 限流。
enum WidgetBridge {
    private static var lastWriteKey = ""
    private static var lastReloadKey = ""
    private static var lastWrite = Date.distantPast
    private static var lastDesktopReload = Date.distantPast

    static func push(_ s: PowerSnapshot, _ a: AdapterInfo?) {
        var w = WidgetSnapshot()
        w.hasBattery = s.hasBattery
        w.percent = s.percent
        w.charging = s.isCharging
        w.plugged = s.isPluggedIn
        w.draining = s.isPluggedIn && s.batteryDraining
        w.lang = Settings.shared.lang.rawValue
        w.wallW = s.wallW
        w.systemW = s.systemUsageW
        w.batteryW = s.batteryW
        w.temp = s.temperature
        w.adapterW = a?.negotiatedW ?? 0
        w.adapterMax = a?.maxW ?? 0
        w.timeToEmpty = s.timeToEmpty > 2000 ? 0 : s.timeToEmpty
        w.timeToFull = s.timeToFull > 2000 ? 0 : s.timeToFull
        w.health = s.healthPercent
        w.updated = s.timestamp

        let now = Date()
        let wallBucket = Int((s.wallW / 2.0).rounded())
        let sysBucket = Int((s.systemUsageW / 2.0).rounded())
        let stateKey = "\(s.hasBattery)|\(s.percent / 5)|\(s.isCharging)|\(s.isPluggedIn)|\(w.draining)|\(w.lang)"
        let writeKey = "\(stateKey)|\(wallBucket)|\(sysBucket)"
        let majorChanged = !lastWriteKey.hasPrefix(stateKey + "|")
        let elapsed = now.timeIntervalSince(lastWrite)
        if majorChanged || (writeKey != lastWriteKey && elapsed >= 2) || elapsed >= 5 {
            w.save()
            lastWriteKey = writeKey
            lastWrite = now
        }

        if !s.hasBattery {
            // 台式机没有电量与充电器档位变化：按 5W 粗粒度档位触发刷新，同时限制最快 30 秒一次以防 WidgetKit 限流
            let wattBucket = s.desktopW > 0.2 ? Int((s.desktopW / 5.0).rounded()) : -1
            let reloadKey = "desk|\(wattBucket)|\(w.lang)"
            guard reloadKey != lastReloadKey else { return }
            let langOrFirst = lastReloadKey.isEmpty || !lastReloadKey.hasSuffix("|\(w.lang)")
            guard langOrFirst || now.timeIntervalSince(lastDesktopReload) >= 30 else { return }
            lastReloadKey = reloadKey
            lastDesktopReload = now
            WidgetCenter.shared.reloadAllTimelines()
            return
        }

        let isTrickleFull = s.isCharging && s.percent >= 100 && s.batteryW < 1
        let reloadKey = "\(s.hasBattery)|\(s.percent / 5)|\(s.isCharging)|\(isTrickleFull)|\(s.isPluggedIn)|\(w.draining)|\(Int((a?.negotiatedW ?? 0).rounded()))|\(w.lang)"
        guard reloadKey != lastReloadKey else { return }
        lastReloadKey = reloadKey
        WidgetCenter.shared.reloadAllTimelines()
    }
}
