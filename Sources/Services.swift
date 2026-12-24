import AppKit
import Foundation
import ServiceManagement
import UserNotifications

// MARK: - 通知

final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Notifier()
    private var authorized = false
    private var low20 = false
    private var low10 = false
    private var fullFired = false
    private var heatFired = false
    private var anomalyFired = false
    private var wasPlugged: Bool?

    var onPostForTest: ((String, String, String) -> Void)?
    var authorizedOverrideForTest: Bool?

    override private init() {
        super.init()
    }

    func resetForTesting() {
        low20 = false
        low10 = false
        fullFired = false
        heatFired = false
        anomalyFired = false
        wasPlugged = nil
        onPostForTest = nil
        authorizedOverrideForTest = nil
    }

    func setUp() {
        guard Bundle.main.bundleIdentifier != nil else { return }
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound]) { [weak self] ok, _ in
            DispatchQueue.main.async {
                self?.authorized = ok
            }
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    private func post(_ title: String, _ body: String, id: String) {
        guard authorizedOverrideForTest ?? (onPostForTest != nil ? true : authorized) else { return }
        if let hook = onPostForTest {
            hook(title, body, id)
            return
        }
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = body
        c.sound = .default
        let r = UNNotificationRequest(identifier: id, content: c, trigger: nil)
        UNUserNotificationCenter.current().add(r, withCompletionHandler: nil)
    }

    func evaluate(_ s: PowerSnapshot, adapter: AdapterInfo?, lang: Lang) {
        guard s.hasBattery else { return }
        let set = Settings.shared
        if !s.isPluggedIn {
            fullFired = false
            anomalyFired = false
        }
        if s.percent > 25 { low20 = false }
        if s.percent > 15 { low10 = false }
        if s.temperature > 0, s.temperature < set.heatThreshold - 3 {
            heatFired = false
        }
        if set.notifyLow, !s.isCharging {
            if s.percent <= 10, !low10 {
                low10 = true
                low20 = true
                post(S.nCritTitle.v(lang), String(format: S.nCritBody.v(lang), s.percent), id: "crit")
            } else if s.percent <= 20, !low20 {
                low20 = true
                post(S.nLowTitle.v(lang), String(format: S.nLowBody.v(lang), s.percent), id: "low")
            }
        }
        if set.notifyFull, s.percent >= 100, s.isPluggedIn, !fullFired {
            fullFired = true
            post(S.nFullTitle.v(lang), S.nFullBody.v(lang), id: "full")
        }
        if set.notifyUnplug, let prev = wasPlugged, prev == true, !s.isPluggedIn {
            post(S.nUnplugTitle.v(lang),
                 String(format: S.nUnplugBody.v(lang), fmtClock(s.timeToEmpty, lang)), id: "unplug")
        }
        // 不看是否在充电：电池放热跟充电方向无关，插着电却在补的时候更该提醒
        if set.notifyHeat, s.temperature > 0, s.temperature >= set.heatThreshold, !heatFired {
            heatFired = true
            post(S.nHeatTitle.v(lang), String(format: S.nHeatBody.v(lang), s.temperature), id: "heat")
        }
        if set.notifyAnomaly, s.isCharging, let a = adapter, a.maxW > 0,
           a.negotiatedW < a.maxW * 0.6, s.percent < 80, !anomalyFired, s.slowChargingReason != 0 {
            anomalyFired = true
            post(S.nSlowTitle.v(lang), String(format: S.nSlowBody.v(lang), a.negotiatedW, a.maxW), id: "slow")
        }
        wasPlugged = s.isPluggedIn
    }
}

// MARK: - 开机自启

enum LoginItem {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }
    static var status: SMAppService.Status { SMAppService.mainApp.status }

    /// 换过 App 包之后，系统里的登录项会变成 notFound（本次更新就踩到了，status=3）。
    /// 用户明明开过自启，静默补登记一次；requiresApproval 是等用户在系统设置里点同意，别去碰。
    static func repairIfNeeded() {
        guard Settings.shared.autostart else { return }
        guard status == .notFound || status == .notRegistered else { return }
        _ = set(true)
    }

    @discardableResult
    static func set(_ on: Bool) -> Bool {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            Settings.shared.autostart = on
            return true
        } catch {
            Settings.shared.autostart = false
            NSLog("PowerPulse login item: \(error.localizedDescription)")
            return false
        }
    }
}

// MARK: - 更新检查

enum UpdateResult {
    case available(String)
    case upToDate
    case failed
}

enum UpdateChecker {
    static let repo = "777cola/PowerPulse"

    static func normalizeTag(_ tag: String) -> String {
        (tag.hasPrefix("v") || tag.hasPrefix("V")) ? String(tag.dropFirst()) : tag
    }

    static func check(_ done: @escaping (UpdateResult) -> Void) {
        guard let url = URL(string: "https://api.github.com/repos/\(repo)/releases/latest") else {
            DispatchQueue.main.async { done(.failed) }
            return
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        req.setValue("PowerPulse", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: req) { data, response, error in
            guard error == nil,
                  let http = response as? HTTPURLResponse,
                  (200...299).contains(http.statusCode),
                  let data,
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tag = obj["tag_name"] as? String else {
                DispatchQueue.main.async { done(.failed) }
                return
            }
            let current = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
            let latest = normalizeTag(tag)
            let result: UpdateResult = latest.compare(current, options: .numeric) == .orderedDescending
                ? .available(latest)
                : .upToDate
            DispatchQueue.main.async { done(result) }
        }.resume()
    }
}

// MARK: - 电源事件（插拔即时响应，不用等下一个采样周期）

final class PowerSourceWatcher {
    private var source: CFRunLoopSource?
    var onChange: (() -> Void)?

    func start() {
        stop()
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        guard let s = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let watcher = Unmanaged<PowerSourceWatcher>.fromOpaque(context).takeUnretainedValue()
            DispatchQueue.main.async { watcher.onChange?() }
        }, ctx)?.takeRetainedValue() else { return }
        source = s
        CFRunLoopAddSource(CFRunLoopGetMain(), s, .defaultMode)
    }

    func stop() {
        if let s = source {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), s, .defaultMode)
            source = nil
        }
    }

    deinit {
        stop()
    }
}
