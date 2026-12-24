import Foundation

// MARK: - 用户偏好设置

final class Settings {
    static let shared = Settings()
    private let d = UserDefaults.standard

    private enum K: String {
        case lang, interval, retention, menuBar, notifyLow, notifyFull, notifyUnplug,
             notifyHeat, notifyAnomaly, heatThreshold, autostart, onboarded
    }

    var lang: Lang {
        get { Lang(rawValue: d.string(forKey: K.lang.rawValue) ?? "zh") ?? .zh }
        set {
            d.set(newValue.rawValue, forKey: K.lang.rawValue)
            NotificationCenter.default.post(name: .ppSettingsChanged, object: nil)
        }
    }

    var interval: Double {
        get { let v = d.double(forKey: K.interval.rawValue); return v > 0 ? v : 1.0 }
        set { d.set(newValue, forKey: K.interval.rawValue) }
    }

    var retentionDays: Int {
        get { d.object(forKey: K.retention.rawValue) as? Int ?? 30 }
        set { d.set(newValue, forKey: K.retention.rawValue) }
    }

    enum MenuBarMode: Int { case pctAndW = 0, pctOnly = 1, wOnly = 2, iconOnly = 3 }

    var menuBar: MenuBarMode {
        get { MenuBarMode(rawValue: d.integer(forKey: K.menuBar.rawValue)) ?? .pctAndW }
        set {
            d.set(newValue.rawValue, forKey: K.menuBar.rawValue)
            NotificationCenter.default.post(name: .ppMenuBarChanged, object: nil)
        }
    }

    var notifyLow: Bool { get { d.object(forKey: K.notifyLow.rawValue) as? Bool ?? true } set { d.set(newValue, forKey: K.notifyLow.rawValue) } }
    var notifyFull: Bool { get { d.object(forKey: K.notifyFull.rawValue) as? Bool ?? true } set { d.set(newValue, forKey: K.notifyFull.rawValue) } }
    var notifyUnplug: Bool { get { d.object(forKey: K.notifyUnplug.rawValue) as? Bool ?? false } set { d.set(newValue, forKey: K.notifyUnplug.rawValue) } }
    var notifyHeat: Bool { get { d.object(forKey: K.notifyHeat.rawValue) as? Bool ?? true } set { d.set(newValue, forKey: K.notifyHeat.rawValue) } }
    var notifyAnomaly: Bool { get { d.object(forKey: K.notifyAnomaly.rawValue) as? Bool ?? true } set { d.set(newValue, forKey: K.notifyAnomaly.rawValue) } }
    var heatThreshold: Double { get { let v = d.double(forKey: K.heatThreshold.rawValue); return v > 0 ? v : 35 } set { d.set(newValue, forKey: K.heatThreshold.rawValue) } }
    var autostart: Bool { get { d.bool(forKey: K.autostart.rawValue) } set { d.set(newValue, forKey: K.autostart.rawValue) } }
    var onboarded: Bool { get { d.bool(forKey: K.onboarded.rawValue) } set { d.set(newValue, forKey: K.onboarded.rawValue) } }

    func text(_ t: Tri) -> String { t.v(lang) }
}

extension Notification.Name {
    static let ppSettingsChanged = Notification.Name("pp.settings")
    static let ppMenuBarChanged = Notification.Name("pp.menuBar")
    static let ppHistoryCleared = Notification.Name("pp.historyCleared")
}
