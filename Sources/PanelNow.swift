import AppKit

// MARK: - 面板基类

class Panel: NSView {
    var preferredHeight: CGFloat { 300 }
    /// 只有实时数据的面板才需要每秒刷新
    var needsLiveRefresh: Bool { true }
    var onHeightChange: (() -> Void)?
    override var isFlipped: Bool { true }
    var lang: Lang { Settings.shared.lang }

    func willAppear() {}
    func refresh(telemetry: TelemetrySnapshot) {}
}

// MARK: - 面板 0：功率流（核心视图 + 四指标卡 + 可点按充电器条）

final class NowPanel: Panel {
    private let flow = FlowView()
    private let wallCard = MetricCard(title: S.wall.v(Settings.shared.lang), symbol: "powerplug.fill", color: D.purple)
    private let sysCard = MetricCard(title: S.systemUse.v(Settings.shared.lang), symbol: "desktopcomputer", color: D.blue)
    private let batCard = MetricCard(title: S.batteryOut.v(Settings.shared.lang), symbol: "battery.25", color: D.orange)
    private let stateCard = MetricCard(title: S.battery.v(Settings.shared.lang), symbol: "battery.100", color: D.green)

    // 充电器条（点击可直达「充电器」页）
    private let adapterLine = label("", font: D.text(10), color: D.secondary)
    private let adapterValue = label("", font: D.num(10, .medium), color: D.label, align: .right)
    private let adapterChevron = IconView("chevron.right", size: 8.5, color: D.tertiary, weight: .semibold)
    private let bar = LevelBar()
    private var adapterCard: Card!

    var onTapAdapter: (() -> Void)?

    private var layoutHeight: CGFloat = 260
    override var preferredHeight: CGFloat { layoutHeight }

    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        flow.translatesAutoresizingMaskIntoConstraints = false
        flow.heightAnchor.constraint(equalToConstant: 130).isActive = true

        let cards = CardRow([wallCard, sysCard, batCard, stateCard], spacing: 7, height: 52)

        bar.translatesAutoresizingMaskIntoConstraints = false
        bar.height = 4
        let adapterHead = hstack([adapterLine, spacer(), adapterValue, adapterChevron], spacing: 5)
        let adapterStack = vstack([adapterHead, bar], spacing: 5)
        adapterCard = Card(insets: .init(top: 8, left: 10, bottom: 8, right: 10), content: adapterStack)
        adapterCard.onClick = { [weak self] in self?.onTapAdapter?() }

        let root = vstack([flow, cards, adapterCard], spacing: 8)
        addSubview(root)
        root.pin(to: self, insets: .init(top: 6, left: D.pad, bottom: 12, right: D.pad))
        root.setCustomSpacing(6, after: flow)
        flow.widthAnchor.constraint(equalTo: root.widthAnchor).isActive = true
        cards.widthAnchor.constraint(equalTo: root.widthAnchor).isActive = true
        adapterCard.widthAnchor.constraint(equalTo: root.widthAnchor).isActive = true
        bar.widthAnchor.constraint(equalTo: adapterStack.widthAnchor).isActive = true
    }
    required init?(coder: NSCoder) { fatalError() }

    override var isHidden: Bool { didSet { syncAnimation() } }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); syncAnimation() }

    private func syncAnimation() {
        if isHidden || window == nil { flow.stopAnimating() } else { flow.startAnimating() }
    }

    private func updateHeight(_ next: CGFloat) {
        guard abs(layoutHeight - next) > 0.5 else { return }
        layoutHeight = next
        onHeightChange?()
    }

    override func refresh(telemetry t: TelemetrySnapshot) {
        let s = t.power
        let a = t.adapter
        flow.update(s, a)

        let prevBatHidden = batCard.isHidden
        if !s.hasBattery {
            let hasDesktopW = s.desktopW > 0.2
            let val = hasDesktopW ? String(format: "%.1f W", s.desktopW) : "—"
            wallCard.update(value: val)
            wallCard.setDimmed(!hasDesktopW)
            sysCard.update(value: val)
            sysCard.setDimmed(!hasDesktopW)
            batCard.isHidden = true
            stateCard.isHidden = true
            if batCard.isHidden != prevBatHidden { batCard.superview?.needsLayout = true }
            adapterCard.isHidden = true
            updateHeight(210)
            return
        }

        batCard.isHidden = false
        stateCard.isHidden = false
        if batCard.isHidden != prevBatHidden { batCard.superview?.needsLayout = true }

        wallCard.update(value: s.isPluggedIn ? String(format: "%.1f W", s.wallW) : "—")
        wallCard.setDimmed(!s.isPluggedIn)
        sysCard.update(value: String(format: "%.1f W", s.systemUsageW))
        sysCard.setDimmed(false)

        if s.isCharging && !s.isTrickleFull {
            batCard.update(title: S.chargePower.v(lang), value: String(format: "%.1f W", s.batteryChargeW),
                           valueColor: D.green, symbol: "battery.100.bolt", iconColor: D.green)
            batCard.setDimmed(false)
        } else if s.isPluggedIn && !s.batteryDraining {
            batCard.update(title: S.battery.v(lang), value: String(format: "%.1f W", s.batteryW),
                           valueColor: D.secondary, symbol: "battery.100", iconColor: D.secondary)
            batCard.setDimmed(true)
        } else {
            batCard.update(title: S.batteryOut.v(lang), value: String(format: "%.1f W", s.batteryDischargeW),
                           valueColor: D.orange, symbol: "battery.25", iconColor: D.orange)
            batCard.setDimmed(false)
        }

        let stateColor: NSColor
        let stateIconColor: NSColor
        let stateSymbol: String
        if s.flowMode == .supplementing {
            stateColor = D.orange; stateIconColor = D.orange; stateSymbol = "battery.50"
        } else if s.isCharging && !s.isTrickleFull {
            stateColor = D.green; stateIconColor = D.green; stateSymbol = "battery.100.bolt"
        } else if !s.isPluggedIn && s.percent < 10 {
            stateColor = D.red; stateIconColor = D.red; stateSymbol = "battery.25"
        } else if s.isPluggedIn {
            stateColor = D.label; stateIconColor = D.green; stateSymbol = "battery.100"
        } else {
            stateColor = D.label; stateIconColor = D.secondary
            stateSymbol = s.percent <= 25 ? "battery.25" : (s.percent <= 60 ? "battery.50" : "battery.75")
        }
        stateCard.update(title: s.statusTextKey.v(lang), value: "\(s.percent)%",
                         valueColor: stateColor, symbol: stateSymbol, iconColor: stateIconColor)

        if let a, s.isPluggedIn {
            adapterCard.isHidden = false
            adapterLine.setText("\(S.adapter.v(lang)) · \(S.gear.v(lang)) \(fmtW(a.negotiatedW))/\(fmtW(a.maxW))W")
            adapterValue.setText("\(S.draw.v(lang)) \(fmtW(s.wallW))W")
            let load = a.maxW > 0 ? s.wallW / a.maxW : 0
            bar.ratio = CGFloat(min(max(load, 0), 1))
            bar.color = load > 0.9 ? D.green : D.blue
            updateHeight(260)
        } else {
            adapterCard.isHidden = true
            updateHeight(212)
        }
    }
}
