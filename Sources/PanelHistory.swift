import AppKit

// MARK: - 面板 2：充电历史（实时充电标记 + 双连续圆角图表卡片 + 异步统计与导出）

final class HistoryPanel: Panel {
    private let activeBadge = StatusBadge(symbol: "bolt.fill", text: S.activeSession.v(Settings.shared.lang), color: D.green, fontSize: 9)
    private let inCard = MetricCard(title: S.totalIn.v(Settings.shared.lang), symbol: "bolt.fill", color: D.green)
    private let avgCard = MetricCard(title: S.avgPower.v(Settings.shared.lang), symbol: "chart.line.uptrend.xyaxis", color: D.blue)
    private let peakCard = MetricCard(title: S.peakPower.v(Settings.shared.lang), symbol: "arrow.up.right", color: D.orange)
    private let durCard = MetricCard(title: S.duration.v(Settings.shared.lang), symbol: "clock", color: D.label)
    private let chart = LineChartView()
    private let weekChart = BarChartView()
    private let weekTitle = SectionTitle("", symbol: "calendar")
    private let exportButton = PillButton(S.exportCSV.v(Settings.shared.lang), target: nil, action: #selector(HistoryPanel.exportTapped))
    private let empty = label("", font: D.text(10.5), color: D.tertiary)

    private var lastFetchAt = Date.distantPast
    private var isFetching = false
    private var pendingRefetch = false
    private var historyObserver: NSObjectProtocol?

    private static let timeFmt: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    private static let dayFmt: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "M/d"
        return f
    }()

    var isLoadingHistory: Bool { isFetching }
    override var preferredHeight: CGFloat { 368 }

    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        exportButton.target = self
        activeBadge.isHidden = true

        chart.color = D.green
        chart.translatesAutoresizingMaskIntoConstraints = false
        chart.heightAnchor.constraint(equalToConstant: 76).isActive = true
        let chartCard = Card(insets: .init(top: 8, left: 10, bottom: 6, right: 10), content: chart)

        weekChart.translatesAutoresizingMaskIntoConstraints = false
        weekChart.heightAnchor.constraint(equalToConstant: 86).isActive = true
        let weekCard = Card(insets: .init(top: 6, left: 10, bottom: 6, right: 10), content: weekChart)

        weekTitle.set("\(S.last7.v(lang)) · \(S.dailyWh.v(lang))")
        let cards = CardRow([inCard, avgCard, peakCard, durCard], spacing: 7, height: 52)

        let sessionHead = SectionTitle(S.thisSession.v(lang), symbol: "bolt.circle", accessory: activeBadge)
        let curveHead = SectionTitle(S.chargeCurve.v(lang), symbol: "chart.xyaxis.line")
        let footer = hstack([empty, spacer(), exportButton], spacing: 6)

        let root = vstack([
            sessionHead,
            cards,
            curveHead,
            chartCard,
            weekTitle,
            weekCard,
            footer,
        ], spacing: 5)
        addSubview(root)
        root.pin(to: self, insets: .init(top: 8, left: D.pad, bottom: 12, right: D.pad))
        root.setCustomSpacing(9, after: cards)
        root.setCustomSpacing(9, after: chartCard)
        root.setCustomSpacing(8, after: weekCard)

        for v in [sessionHead, cards, curveHead, chartCard, weekTitle, weekCard, footer] {
            v.widthAnchor.constraint(equalTo: root.widthAnchor).isActive = true
        }
        chart.widthAnchor.constraint(equalTo: chartCard.widthAnchor, constant: -20).isActive = true
        weekChart.widthAnchor.constraint(equalTo: weekCard.widthAnchor, constant: -20).isActive = true
        empty.stringValue = ""

        historyObserver = NotificationCenter.default.addObserver(forName: .ppHistoryCleared, object: nil, queue: .main) { [weak self] _ in
            self?.invalidateHistory()
        }
    }
    required init?(coder: NSCoder) { fatalError() }

    deinit {
        if let o = historyObserver {
            NotificationCenter.default.removeObserver(o)
        }
    }

    override var isHidden: Bool {
        didSet {
            if !isHidden && window != nil && lastFetchAt == .distantPast {
                fetchHistory(force: true)
            }
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil && !isHidden && lastFetchAt == .distantPast {
            fetchHistory(force: true)
        }
    }

    func invalidateHistory() {
        lastFetchAt = .distantPast
        if isFetching {
            pendingRefetch = true
            return
        }
        fetchHistory(force: true)
    }

    private func fetchHistory(force: Bool) {
        guard !isFetching else { return }
        let now = Date()
        guard force || lastFetchAt == .distantPast || now.timeIntervalSince(lastFetchAt) >= 5.0 else { return }
        isFetching = true
        HistoryStore.shared.loadHistorySummary(days: 7) { [weak self] session, rows, days in
            guard let self else { return }
            self.isFetching = false
            self.lastFetchAt = Date()
            self.applyHistory(session: session, rows: rows, days: days)
            if self.pendingRefetch {
                self.pendingRefetch = false
                self.lastFetchAt = .distantPast
                self.fetchHistory(force: true)
            }
        }
    }

    private func applyHistory(session: SessionStats, rows: [(ts: Date, w: Double)], days: [DayStat]) {
        let hasSession = session.seconds > 0
        activeBadge.isHidden = !(hasSession && session.isActive)
        inCard.update(value: hasSession ? String(format: "%.1f Wh", session.wh) : "—")
        avgCard.update(value: hasSession ? String(format: "%.0f W", session.avgW) : "—")
        peakCard.update(value: hasSession ? String(format: "%.0f W", session.peakW) : "—")
        durCard.update(value: hasSession ? fmtDuration(session.seconds) : "—")

        let t0 = rows.first?.ts ?? Date()
        chart.set(Self.downsample(rows.map(\.w)),
                  labels: Self.downsample(rows.map { Self.timeFmt.string(from: $0.ts) }),
                  times: Self.downsample(rows.map { $0.ts.timeIntervalSince(t0) }))
        chart.color = rows.isEmpty ? D.tertiary : D.green

        weekChart.set(days.map(\.wh), labels: days.map { Self.dayFmt.string(from: $0.date) })
        weekTitle.set("\(S.last7.v(lang)) · \(S.dailyWh.v(lang))")
        if exportButton.title != S.exportCSV.v(lang) { exportButton.title = S.exportCSV.v(lang) }
        let anyData = days.contains { $0.wh > 0 } || hasSession
        exportButton.isEnabled = anyData
        exportButton.alphaValue = anyData ? 1 : 0.45
    }

    @objc private func exportTapped() {
        exportButton.isEnabled = false
        exportButton.alphaValue = 0.6
        let currentLang = lang
        HistoryStore.shared.exportCSVAsync { [weak self] res in
            guard let self else { return }
            switch res {
            case .ok(let url):
                self.exportButton.isEnabled = true
                self.exportButton.alphaValue = 1
                NSWorkspace.shared.activateFileViewerSelecting([url])
                self.empty.textColor = D.secondary
                self.empty.setText("→ \(url.lastPathComponent)")
            case .empty:
                self.exportButton.isEnabled = false
                self.exportButton.alphaValue = 0.45
                self.empty.textColor = D.secondary
                self.empty.setText(S.noRecord.v(currentLang))
            case .failed(let why):
                self.exportButton.isEnabled = true
                self.exportButton.alphaValue = 1
                self.empty.textColor = D.red
                self.empty.setText("\(S.exportFailed.v(currentLang))：\(why)")
            }
        }
    }

    override func refresh(telemetry: TelemetrySnapshot) {
        fetchHistory(force: false)
    }

    static func downsample<T>(_ a: [T], maxPoints: Int = 60) -> [T] {
        guard a.count > maxPoints, maxPoints >= 2 else { return a }
        let last = a.count - 1
        return (0..<maxPoints).map { i in a[i * last / (maxPoints - 1)] }
    }
}
