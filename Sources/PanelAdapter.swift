import AppKit

// MARK: - 面板 3：充电器体检（实时负载 + 实时电参数三卡 + 去冗余 PD 档位表）

final class AdapterPanel: Panel {
    private let liveWattsLabel = label("—", font: D.rounded(30, .semibold), color: D.label)
    private let capWattsLabel = label("", font: D.rounded(13, .medium), color: D.tertiary)
    private let loadBadge = StatusBadge(text: "—", color: D.blue, fontSize: 10)
    private let nameLabel = label("", font: D.text(10.5), color: D.secondary)
    private let bar = LevelBar()
    private let verdictIcon = IconView("checkmark.seal.fill", size: 12, color: D.green)
    private let verdictLabel = label("", font: D.text(11), color: D.secondary)

    private let voltCard = MetricCard(title: S.liveVolts.v(Settings.shared.lang), symbol: "bolt.fill", color: D.purple)
    private let ampCard = MetricCard(title: S.liveAmps.v(Settings.shared.lang), symbol: "waveform.path", color: D.blue)
    private let tierCard = MetricCard(title: S.negotiatedTier.v(Settings.shared.lang), symbol: "powerplug.fill", color: D.green)

    private let pdoTitle = SectionTitle(S.pdoTable.v(Settings.shared.lang), symbol: "square.stack.3d.up")
    private let pdoStack = NSStackView()
    private var pdoCard: Card!
    private var pdoRows: [KVRow] = []

    private let emptyLabel = label("", font: D.text(11), color: D.tertiary, align: .center)
    private let contentBox = NSView()
    private let emptyHolder = NSView()

    private var layoutHeight: CGFloat = 336
    override var preferredHeight: CGFloat { layoutHeight }

    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        liveWattsLabel.translatesAutoresizingMaskIntoConstraints = false
        capWattsLabel.translatesAutoresizingMaskIntoConstraints = false
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        nameLabel.isHidden = true
        bar.translatesAutoresizingMaskIntoConstraints = false
        bar.height = 5

        verdictLabel.translatesAutoresizingMaskIntoConstraints = false
        verdictLabel.maximumNumberOfLines = 2
        verdictLabel.lineBreakMode = .byWordWrapping
        verdictLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let wattsGroup = hstack([liveWattsLabel, capWattsLabel], spacing: 4, alignment: .lastBaseline)
        let heroHead = hstack([wattsGroup, spacer(), loadBadge], spacing: 8)
        let verdictRow = hstack([verdictIcon, verdictLabel], spacing: 6, alignment: .top)
        let divider = HairlineView()
        let heroInner = vstack([heroHead, nameLabel, bar, divider, verdictRow], spacing: 6)
        heroInner.setCustomSpacing(2, after: heroHead)
        heroInner.setCustomSpacing(8, after: bar)
        heroInner.setCustomSpacing(7, after: divider)
        let heroCard = Card(insets: .init(top: 10, left: 11, bottom: 10, right: 11), content: heroInner)

        let metricsRow = CardRow([voltCard, ampCard, tierCard], spacing: 7, height: 50)

        pdoStack.orientation = .vertical
        pdoStack.alignment = .leading
        pdoStack.spacing = 2
        pdoStack.translatesAutoresizingMaskIntoConstraints = false
        let pc = Card(insets: .init(top: 5, left: 6, bottom: 5, right: 6), content: pdoStack)
        pdoCard = pc

        let inner = vstack([
            heroCard,
            metricsRow,
            pdoTitle,
            pc,
        ], spacing: 6)
        inner.setCustomSpacing(8, after: heroCard)
        inner.setCustomSpacing(10, after: metricsRow)

        let shell = NSView()
        shell.translatesAutoresizingMaskIntoConstraints = false
        shell.addSubview(inner)
        inner.pin(to: shell, insets: .init(top: 9, left: D.pad, bottom: 12, right: D.pad))
        let sv = wrapScroll(shell, height: 0)

        contentBox.translatesAutoresizingMaskIntoConstraints = false
        contentBox.addSubview(sv)
        sv.pin(to: contentBox)

        // 未插电空态卡片
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        emptyLabel.maximumNumberOfLines = 3
        emptyLabel.lineBreakMode = .byWordWrapping
        let emptyIcon = IconView("powerplug", size: 30, color: D.tertiary)
        let emptyTitle = label(S.noAdapter.v(lang), font: D.text(12.5, .medium), color: D.secondary, align: .center)
        let emptyStack = vstack([emptyIcon, emptyTitle, emptyLabel], spacing: 7, alignment: .centerX)
        let emptyCard = Card(insets: .init(top: 22, left: 18, bottom: 22, right: 18), content: emptyStack)
        emptyHolder.translatesAutoresizingMaskIntoConstraints = false
        emptyHolder.addSubview(emptyCard)
        NSLayoutConstraint.activate([
            emptyCard.leadingAnchor.constraint(equalTo: emptyHolder.leadingAnchor, constant: D.pad),
            emptyCard.trailingAnchor.constraint(equalTo: emptyHolder.trailingAnchor, constant: -D.pad),
            emptyCard.centerYAnchor.constraint(equalTo: emptyHolder.centerYAnchor),
        ])
        emptyLabel.widthAnchor.constraint(lessThanOrEqualTo: emptyCard.widthAnchor, constant: -36).isActive = true

        addSubview(contentBox)
        addSubview(emptyHolder)
        contentBox.pin(to: self, insets: .init(top: 0, left: 0, bottom: 6, right: 0))
        emptyHolder.pin(to: self, insets: .init(top: 4, left: 0, bottom: 12, right: 0))

        for v in [heroCard, metricsRow, pdoTitle, pc] {
            v.widthAnchor.constraint(equalTo: inner.widthAnchor).isActive = true
        }
        for v in [heroHead, nameLabel, bar, divider, verdictRow] {
            v.widthAnchor.constraint(equalTo: heroInner.widthAnchor).isActive = true
        }
        pdoStack.widthAnchor.constraint(equalTo: pc.widthAnchor, constant: -12).isActive = true
    }
    required init?(coder: NSCoder) { fatalError() }

    private func updateHeight(_ next: CGFloat) {
        guard abs(layoutHeight - next) > 0.5 else { return }
        layoutHeight = next
        onHeightChange?()
    }

    override func refresh(telemetry t: TelemetrySnapshot) {
        let s = t.power
        guard let a = t.adapter, s.isPluggedIn else {
            contentBox.isHidden = true
            emptyHolder.isHidden = false
            emptyLabel.setText(S.plugHint.v(lang))
            updateHeight(214)
            return
        }
        contentBox.isHidden = false
        emptyHolder.isHidden = true

        let capW = max(a.maxW, a.negotiatedW)
        let ratio = a.loadRatio(wallW: s.wallW)
        let loadPct = Int((ratio * 100).rounded())
        let loadColor: NSColor
        if s.flowMode == .supplementing {
            loadColor = D.orange
        } else if ratio >= 0.85 {
            loadColor = D.green
        } else {
            loadColor = D.blue
        }

        liveWattsLabel.setText(String(format: "%.1f W", s.wallW))
        capWattsLabel.setText(capW > 0 ? "/ \(fmtW(capW)) W" : "")
        loadBadge.update(text: "\(S.liveLoad.v(lang)) \(loadPct)%", color: loadColor, fillAlpha: 0.12)

        if let disp = a.displayName {
            nameLabel.isHidden = false
            nameLabel.setText(disp)
        } else {
            nameLabel.isHidden = true
        }

        bar.ratio = CGFloat(ratio)
        bar.color = loadColor

        let v = a.verdict(snap: s)
        verdictLabel.setText(v.text)
        let vc = v.level == 0 ? D.secondary : (v.level == 1 ? D.orange : D.red)
        let vsym = v.level == 0 ? "checkmark.seal.fill" : (v.level == 1 ? "exclamationmark.triangle.fill" : "exclamationmark.octagon.fill")
        verdictIcon.setSymbol(vsym, color: v.level == 0 ? D.green : vc)
        if verdictLabel.textColor != vc { verdictLabel.textColor = vc }

        // 实时电参数三卡（优先 SMC 实测 VD0R/ID0R，读不到再回退协商值）
        let volts = s.dcInVolts > 3 ? s.dcInVolts : a.volts
        let amps = s.dcInAmps > 0.01 ? s.dcInAmps : (volts > 3 ? s.wallW / volts : 0)
        voltCard.update(value: volts > 3 ? String(format: "%.1f V", volts) : "—")
        ampCard.update(value: amps > 0.01 ? String(format: "%.2f A", amps) : "—")

        let throttled = a.maxW > 0 && a.negotiatedW + 0.5 < a.maxW
        if throttled {
            tierCard.update(value: "\(fmtW(a.negotiatedW))/\(fmtW(a.maxW))W",
                            valueColor: D.orange, symbol: "powerplug.fill", iconColor: D.orange)
        } else {
            tierCard.update(value: "\(fmtW(a.negotiatedW)) W",
                            valueColor: D.green, symbol: "powerplug.fill", iconColor: D.green)
        }

        // PD 档位表（协议精简并入右侧角标；非 PD / 无线充电器无档位表时整块隐藏，避免空框）
        let hasPDOs = !a.pdos.isEmpty
        pdoTitle.isHidden = !hasPDOs
        pdoCard.isHidden = !hasPDOs
        pdoTitle.setTrailing(a.isWireless ? "Wireless" : "USB-C PD", color: D.tertiary)
        if pdoRows.count != a.pdos.count {
            pdoRows.forEach { $0.removeFromSuperview() }
            pdoRows = a.pdos.map { _ in
                let r = KVRow("", symbol: "bolt.horizontal", value: "", rowHeight: 21)
                pdoStack.addArrangedSubview(r)
                r.widthAnchor.constraint(equalTo: pdoStack.widthAnchor).isActive = true
                return r
            }
        }
        for (i, p) in a.pdos.enumerated() where i < pdoRows.count {
            let active = abs(p.volts - a.volts) < 0.6
            let va = String(format: "%.0fV · %.1fA", p.volts, p.amps)
            pdoRows[i].setKey(active ? "\(S.current.v(lang)) · \(va)" : va)
            pdoRows[i].setKeyColor(active ? D.green : D.secondary)
            pdoRows[i].setValue(String(format: "%.0f W", p.watts),
                                color: active ? D.green : D.secondary)
            pdoRows[i].setHighlight(active ? D.green : nil)
        }

        // 按 PDO 数量、是否有真实名称与结论是否折行动态贴合高度，超过 6 档自然滚动
        let extraName: CGFloat = a.displayName != nil ? 18 : 0
        let verdictW = D.width - D.pad * 2 - 22 - 12 - 6 - 6
        let verdictRect = (v.text as NSString).boundingRect(
            with: NSSize(width: verdictW, height: 60),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: D.text(11)]
        )
        let extraVerdict: CGFloat = verdictRect.height > 16 ? 15 : 0
        let desired: CGFloat
        if hasPDOs {
            desired = min(223 + extraName + extraVerdict + CGFloat(a.pdos.count) * 23, 396)
        } else {
            desired = 198 + extraName + extraVerdict
        }
        updateHeight(desired)
    }
}
