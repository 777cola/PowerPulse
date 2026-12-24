import AppKit

// MARK: - 菜单栏状态项控制器（纯 AppKit，杜绝 button.effectiveAppearance KVO 死循环）

final class StatusBarController: NSObject {
    let statusItem: NSStatusItem
    private var menu = NSMenu()
    private var lastTitleKey = ""
    private var hasBattery = true

    var onTogglePopover: (() -> Void)?
    var onOpenTab: ((Int) -> Void)?
    var onClosePopover: (() -> Void)?
    var onQuit: (() -> Void)?

    var button: NSStatusBarButton? { statusItem.button }

    override init() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()
        if let btn = statusItem.button {
            btn.action = #selector(statusClicked)
            btn.target = self
            btn.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        rebuildMenu(hasBattery: true)
    }

    func invalidateTitleCache() {
        lastTitleKey = ""
    }

    func rebuildMenu(hasBattery: Bool) {
        self.hasBattery = hasBattery
        let lang = Settings.shared.lang
        let m = NSMenu()
        m.addItem(withTitle: S.powerFlow.v(lang), action: #selector(openPowerFlow), keyEquivalent: "")
        if hasBattery {
            m.addItem(withTitle: S.adapter.v(lang), action: #selector(openAdapter), keyEquivalent: "")
        }
        m.addItem(withTitle: S.settings.v(lang), action: #selector(openSettings), keyEquivalent: ",")
        m.addItem(.separator())
        m.addItem(withTitle: S.quit.v(lang), action: #selector(quitApp), keyEquivalent: "q")
        m.items.forEach { $0.target = self }
        statusItem.menu = nil
        menu = m
    }

    @objc private func statusClicked() {
        guard let event = NSApp.currentEvent else { return }
        if event.type == .rightMouseUp {
            onClosePopover?()
            statusItem.menu = menu
            statusItem.button?.performClick(nil)
            statusItem.menu = nil
            return
        }
        onTogglePopover?()
    }

    @objc private func openPowerFlow() { onOpenTab?(0) }
    @objc private func openAdapter() { onOpenTab?(3) }
    @objc private func openSettings() { onOpenTab?(4) }
    @objc private func quitApp() { onQuit?() }

    func update(telemetry: TelemetrySnapshot) {
        guard let button = statusItem.button else { return }
        let s = telemetry.power
        let st = telemetry.stats
        let isDark = button.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua

        // 台式机没有电池：插座 + 整机功率（SMC 读得到时），读不到回退 CPU 占用
        if !s.hasBattery {
            let watts = s.desktopW
            let hasW = watts > 0.2
            let cpu = Int(st.cpu.rounded())
            let text = hasW ? "\(Int(watts.rounded())) W" : "\(cpu)%"
            let lang = Settings.shared.lang
            let key = "nobattery|\(text)|\(s.desktopSource)|\(lang.rawValue)|\(isDark)"
            guard key != lastTitleKey else { return }
            lastTitleKey = key
            if button.image == nil || button.image?.accessibilityDescription != "PowerPulse" {
                button.image = NSImage(systemSymbolName: "powerplug.fill", accessibilityDescription: "PowerPulse")
                button.image?.isTemplate = true
            }
            button.attributedTitle = NSAttributedString(
                string: " \(text)",
                attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular),
                             .foregroundColor: NSColor.labelColor])
            button.toolTip = S.noBattery.v(lang) + " · " + (hasW ? "SMC \(s.desktopSource)" : S.cpuLoad.v(lang))
            return
        }

        if button.image != nil { button.image = nil }
        let percent = s.percent
        let watts = s.isPluggedIn ? s.wallW : s.systemUsageW
        let activeCharging = s.isCharging && !s.isTrickleFull
        let key = "\(percent)|\(Int(watts.rounded()))|\(activeCharging)|\(s.isPluggedIn)|\(s.batteryDraining)|\(Settings.shared.menuBar.rawValue)|\(isDark)"
        guard key != lastTitleKey else { return }
        lastTitleKey = key

        let color: NSColor = activeCharging ? .systemGreen
            : (s.isPluggedIn ? (s.batteryDraining ? .systemOrange : .systemPurple)
                             : (percent < 10 ? .systemRed : .labelColor))
        // 注意：NSTextAttachment 不会对 isTemplate 图像自动反色，必须按菜单栏实际明暗（isDark）直接解析绘制颜色
        let image = Self.cachedBatteryImage(percent: percent, color: color, bolt: activeCharging, isDark: isDark)
        button.attributedTitle = Self.statusTitle(percent: percent, watts: watts,
                                                  charging: activeCharging, plugged: s.isPluggedIn,
                                                  mode: Settings.shared.menuBar, image: image)
        let lang = Settings.shared.lang
        button.toolTip = "\(s.statusTextKey.v(lang)) · \(percent)% · \(String(format: "%.1f W", watts))"
    }

    // MARK: 菜单栏标题与同心连续圆角电池图标

    static func statusTitle(percent: Int, watts: Double, charging: Bool, plugged: Bool,
                            mode: Settings.MenuBarMode, image: NSImage) -> NSAttributedString {
        let font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold)
        let text = NSMutableAttributedString()
        func append(_ s: String) {
            text.append(NSAttributedString(string: s, attributes: [
                .font: font,
                .foregroundColor: NSColor.labelColor,
            ]))
        }
        func iconAttachment() -> NSAttributedString {
            let att = NSTextAttachment()
            att.image = image
            let iw = image.size.width, ih = image.size.height
            let dy = (font.capHeight - ih) / 2
            att.bounds = CGRect(x: 0, y: dy, width: iw, height: ih)
            return NSAttributedString(attachment: att)
        }
        switch mode {
        case .pctAndW:
            append("\(percent)% ")
            text.append(iconAttachment())
            append(" \(fmtW(watts))W")
        case .pctOnly:
            append("\(percent)% ")
            text.append(iconAttachment())
        case .wOnly:
            append("\(fmtW(watts))W ")
            text.append(iconAttachment())
        case .iconOnly:
            text.append(iconAttachment())
        }
        return text
    }

    private static var imageCache: [String: NSImage] = [:]

    static func cachedBatteryImage(percent: Int, color: NSColor, bolt: Bool, isDark: Bool) -> NSImage {
        let key = "\(percent)|\(color.description)|\(bolt)|\(isDark)"
        if let hit = imageCache[key] { return hit }
        if imageCache.count > 60 { imageCache.removeAll() }
        let img = batteryImage(percent: percent, color: color, bolt: bolt, isDark: isDark)
        imageCache[key] = img
        return img
    }

    static func batteryImage(percent: Int, color: NSColor, bolt: Bool, isDark: Bool) -> NSImage {
        let w: CGFloat = 26, h: CGFloat = 13
        let bodyW: CGFloat = 22, tipW: CGFloat = 2.5, tipH: CGFloat = 5.5
        let inset: CGFloat = 1.6
        let outerR: CGFloat = 3.2
        let innerR: CGFloat = D.innerRadius(outer: outerR, padding: inset, min: 1.4)
        let ap = NSAppearance(named: isDark ? .darkAqua : .aqua) ?? NSAppearance.currentDrawing()
        var strokeColor = color
        ap.performAsCurrentDrawingAppearance {
            strokeColor = color.usingColorSpace(.sRGB) ?? color
        }
        let img = NSImage(size: NSSize(width: w, height: h), flipped: false) { _ in
            let body = NSRect(x: 0.45, y: 0.45, width: bodyW - 0.9, height: h - 0.9)
            let bodyPath = NSBezierPath.continuousRoundedRect(body, radius: outerR)
            strokeColor.setStroke()
            bodyPath.lineWidth = 0.95
            bodyPath.stroke()

            let tip = NSRect(x: bodyW + 0.6, y: (h - tipH) / 2, width: tipW, height: tipH)
            strokeColor.setFill()
            NSBezierPath.continuousRoundedRect(tip, radius: 1.2).fill()

            let fillW = (bodyW - inset * 2) * CGFloat(max(0, min(percent, 100))) / 100
            if fillW > 0.5 {
                let r = NSRect(x: inset, y: inset, width: fillW, height: h - inset * 2)
                NSBezierPath.continuousRoundedRect(r, radius: innerR).fill()
            }
            if bolt {
                NSGraphicsContext.saveGraphicsState()
                bodyPath.addClip()
                NSColor.white.setStroke()
                let b = NSBezierPath()
                b.lineWidth = 2.0
                b.lineCapStyle = .round
                b.lineJoinStyle = .round
                b.move(to: NSPoint(x: 7.5, y: 1.8))
                b.line(to: NSPoint(x: 13.8, y: 5.4))
                b.line(to: NSPoint(x: 9.2, y: 6.2))
                b.line(to: NSPoint(x: 15.0, y: 10.6))
                b.stroke()
                NSGraphicsContext.restoreGraphicsState()
            }
            return true
        }
        img.isTemplate = false
        return img
    }
}
