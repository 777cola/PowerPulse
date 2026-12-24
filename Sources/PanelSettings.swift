import AppKit

// MARK: - 面板 4：设置（macOS 系统设置风格分组卡片 + 登录项实时同步 + 更新防连点）

final class SettingsPanel: Panel {
    override var needsLiveRefresh: Bool { false }
    private let hasBattery: Bool
    private var autostartRow: SwitchRow!
    private var langRow: PopupRow!
    private var menuRow: PopupRow?
    private var intervalRow: PopupRow!
    private var retentionRow: PopupRow?
    private var heatRow: PopupRow?
    private var notifRows: [SwitchRow] = []
    private let aboutLabel = label("", font: D.text(10), color: D.tertiary, align: .center)
    private var updateButton: PillButton!
    private var clearButton: PillButton?
    private var isCheckingUpdate = false
    private var confirmClear = false
    private var confirmTimer: Timer?

    override var preferredHeight: CGFloat { hasBattery ? 438 : 184 }

    init(hasBattery: Bool = true) {
        self.hasBattery = hasBattery
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        let set = Settings.shared
        let l = lang

        autostartRow = SwitchRow(S.autostart.v(l), on: LoginItem.isOn)
        autostartRow.onChange = { [weak self] on in
            if !LoginItem.set(on) {
                self?.autostartRow.setOn(LoginItem.isOn)
            }
        }

        langRow = PopupRow(S.language.v(l), options: Lang.allCases.map(\.full),
                           selected: Lang.allCases.firstIndex(of: l) ?? 0)
        langRow.onChange = { i in
            set.lang = Lang.allCases[max(0, min(i, 2))]
        }

        let secSuffix = l == .en ? "s" : " 秒"
        intervalRow = PopupRow(S.interval.v(l), options: ["1\(secSuffix)", "2\(secSuffix)", "5\(secSuffix)"],
                               selected: [1.0, 2.0, 5.0].firstIndex(of: set.interval) ?? 0)
        intervalRow.onChange = { i in
            set.interval = [1.0, 2.0, 5.0][max(0, min(i, 2))]
            Sampler.shared.start(interval: set.interval)
        }

        var generalRows: [NSView] = [autostartRow, langRow]
        var sections: [NSView] = []

        if hasBattery {
            let mRow = PopupRow(S.menuBarShows.v(l),
                                options: [S.pctAndW.v(l), S.pctOnly.v(l), S.wOnly.v(l), S.iconOnly.v(l)],
                                selected: set.menuBar.rawValue)
            mRow.onChange = { i in set.menuBar = Settings.MenuBarMode(rawValue: i) ?? .pctAndW }
            menuRow = mRow
            generalRows.append(mRow)
            generalRows.append(intervalRow)

            let retentions = [7, 30, 90, 0]
            let rRow = PopupRow(S.retention.v(l),
                                options: ["7 \(S.days.v(l))", "30 \(S.days.v(l))", "90 \(S.days.v(l))", S.forever.v(l)],
                                selected: retentions.firstIndex(of: set.retentionDays) ?? 1)
            rRow.onChange = { i in
                let d = retentions[max(0, min(i, 3))]
                set.retentionDays = d
                HistoryStore.shared.prune(days: d)
            }
            retentionRow = rRow
            generalRows.append(rRow)

            let generalTitle = SectionTitle(S.general.v(l), symbol: "slider.horizontal.3")
            let generalCard = GroupedCard(rows: generalRows, insets: .init(top: 3, left: 10, bottom: 3, right: 10), rowSpacing: 1)
            sections.append(generalTitle)
            sections.append(generalCard)

            let hRow = PopupRow(S.heatThreshold.v(l), options: ["30 ℃", "35 ℃", "40 ℃"],
                                selected: [30.0, 35.0, 40.0].firstIndex(of: set.heatThreshold) ?? 1)
            hRow.onChange = { i in set.heatThreshold = [30.0, 35.0, 40.0][max(0, min(i, 2))] }
            heatRow = hRow

            let notifSpecs: [(String, Bool, (Bool) -> Void)] = [
                (S.notifyLow.v(l), set.notifyLow, { set.notifyLow = $0 }),
                (S.notifyFull.v(l), set.notifyFull, { set.notifyFull = $0 }),
                (S.notifyUnplug.v(l), set.notifyUnplug, { set.notifyUnplug = $0 }),
                (S.notifyHeat.v(l), set.notifyHeat, { set.notifyHeat = $0 }),
                (S.notifyAnomaly.v(l), set.notifyAnomaly, { set.notifyAnomaly = $0 }),
            ]
            notifRows = notifSpecs.map { spec in
                let r = SwitchRow(spec.0, on: spec.1)
                r.onChange = spec.2
                return r
            }
            var alertRows: [NSView] = []
            for (i, r) in notifRows.enumerated() {
                alertRows.append(r)
                if i == notifRows.count - 2 { alertRows.append(hRow) }
            }
            let alertsTitle = SectionTitle(S.alerts.v(l), symbol: "bell")
            let alertsCard = GroupedCard(rows: alertRows, insets: .init(top: 3, left: 10, bottom: 3, right: 10), rowSpacing: 1)
            sections.append(alertsTitle)
            sections.append(alertsCard)
        } else {
            generalRows.append(intervalRow)
            let generalTitle = SectionTitle(S.general.v(l), symbol: "slider.horizontal.3")
            let generalCard = GroupedCard(rows: generalRows, insets: .init(top: 3, left: 10, bottom: 3, right: 10), rowSpacing: 1)
            sections.append(generalTitle)
            sections.append(generalCard)
        }

        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
        aboutLabel.stringValue = version.map { "PowerPulse \($0) · AutumnPants · MIT" } ?? "PowerPulse · AutumnPants · MIT"

        updateButton = PillButton(S.checkUpdate.v(l), target: self, action: #selector(checkUpdate))
        let quitButton = PillButton(S.quit.v(l), target: self, action: #selector(quit))
        var bottomButtons: [NSView] = [updateButton, spacer()]
        if hasBattery {
            let cb = PillButton(S.reset.v(l), target: self, action: #selector(clearHistory))
            clearButton = cb
            bottomButtons.append(cb)
        }
        bottomButtons.append(quitButton)

        let buttonRow = hstack(bottomButtons, spacing: 6)
        let footer = vstack([buttonRow, aboutLabel], spacing: 6, alignment: .centerX)
        buttonRow.widthAnchor.constraint(equalTo: footer.widthAnchor).isActive = true

        let root = vstack(sections + [footer], spacing: 6)
        for (i, view) in sections.enumerated() where view is GroupedCard && i < sections.count - 1 {
            root.setCustomSpacing(10, after: view)
        }
        if let lastSection = sections.last {
            root.setCustomSpacing(10, after: lastSection)
        }

        let shell = NSView()
        shell.translatesAutoresizingMaskIntoConstraints = false
        shell.addSubview(root)
        root.pin(to: shell, insets: .init(top: 8, left: D.pad, bottom: 12, right: D.pad))
        let sv = wrapScroll(shell, height: 0)
        addSubview(sv)
        sv.pin(to: self, insets: .init(top: 0, left: 0, bottom: 6, right: 0))

        for v in sections + [footer] {
            v.widthAnchor.constraint(equalTo: root.widthAnchor).isActive = true
        }
    }
    required init?(coder: NSCoder) { fatalError() }

    deinit {
        confirmTimer?.invalidate()
    }

    override func willAppear() {
        autostartRow.setOn(LoginItem.isOn)
    }

    @objc private func checkUpdate() {
        guard !isCheckingUpdate else { return }
        isCheckingUpdate = true
        updateButton.isEnabled = false
        updateButton.title = "…"
        UpdateChecker.check { [weak self] result in
            guard let self else { return }
            self.isCheckingUpdate = false
            self.updateButton.isEnabled = true
            switch result {
            case .available(let v):
                self.updateButton.title = "v\(v) →"
                if let url = URL(string: "https://github.com/\(UpdateChecker.repo)/releases/latest") {
                    NSWorkspace.shared.open(url)
                }
            case .upToDate:
                self.updateButton.title = S.upToDate.v(Settings.shared.lang)
            case .failed:
                self.updateButton.title = S.checkFailed.v(Settings.shared.lang)
            }
        }
    }

    @objc private func clearHistory() {
        guard let clearButton else { return }
        if !confirmClear {
            confirmClear = true
            clearButton.title = S.confirmReset.v(lang)
            confirmTimer?.invalidate()
            confirmTimer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: false) { [weak self] _ in
                guard let self else { return }
                self.confirmClear = false
                self.clearButton?.title = S.reset.v(self.lang)
            }
            return
        }
        confirmTimer?.invalidate()
        confirmTimer = nil
        confirmClear = false
        HistoryStore.shared.clear()
        clearButton.title = S.resetDone.v(lang)
        confirmTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.clearButton?.title = S.reset.v(self.lang)
        }
    }

    @objc private func quit() { NSApp.terminate(nil) }
}
