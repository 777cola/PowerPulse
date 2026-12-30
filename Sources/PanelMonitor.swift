import AppKit

// MARK: - 面板 1：系统监控（负载与内存压力 / 电池健康与温度 / 5 分钟曲线 / 应用级耗电排行）

final class MonitorPanel: Panel {
    private let cpuRow = KVRow("CPU", symbol: "cpu", value: "—", rowHeight: 18)
    private let gpuRow = KVRow("GPU", symbol: "rectangle.on.rectangle", value: "—", rowHeight: 18)
    private let memRow = KVRow(S.mem.v(Settings.shared.lang), symbol: "memorychip", value: "—", rowHeight: 18)
    private let pressureBadge = StatusBadge(text: S.pressureNormal.v(Settings.shared.lang), color: D.green, fontSize: 9)
    private let cpuBar = LevelBar(), gpuBar = LevelBar(), memBar = LevelBar()

    // 电池健康 · 循环次数 · 温度条（仅笔记本显示，台式机自动隐藏）
    private let healthIcon = IconView("heart.fill", size: 9.5, color: D.green)
    private let healthLabel = label("—", font: D.num(10, .medium), color: D.label)
    private let cyclesIcon = IconView("arrow.2.circlepath", size: 9.5, color: D.secondary)
    private let cyclesLabel = label("—", font: D.num(10, .regular), color: D.secondary)
    private let tempBadge = StatusBadge(symbol: "thermometer.medium", text: "—", color: D.green, fontSize: 9.5)
    private var vitalsCard: Card!

    private let curveTitle = SectionTitle("", symbol: "waveform.path.ecg")
    private let chart = LineChartView()

    private let energyStack = NSStackView()
    private var energyRows: [EnergyRow] = []
    private let energyEmpty = label("", font: D.text(10.5), color: D.tertiary)

    private var lastTickMinute = -1
    private var demoSeeded: [CurveSample]? = nil

    private static let timeFmt: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    private var layoutHeight: CGFloat = 452
    override var preferredHeight: CGFloat { layoutHeight }

    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        cpuBar.color = D.blue; gpuBar.color = D.purple; memBar.color = D.green
        [cpuBar, gpuBar, memBar].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; $0.height = 4 }

        let gaugesInner = vstack([
            cpuRow, cpuBar,
            gpuRow, gpuBar,
            memRow, memBar,
        ], spacing: 4)
        gaugesInner.setCustomSpacing(7, after: cpuBar)
        gaugesInner.setCustomSpacing(7, after: gpuBar)
        let loadCard = Card(insets: .init(top: 8, left: 10, bottom: 8, right: 10), content: gaugesInner)

        let vitalsRow = hstack([
            hstack([healthIcon, healthLabel], spacing: 4),
            hstack([cyclesIcon, cyclesLabel], spacing: 4),
            spacer(),
            tempBadge,
        ], spacing: 8)
        let vc = Card(insets: .init(top: 5, left: 9, bottom: 5, right: 8), content: vitalsRow)
        vc.heightAnchor.constraint(equalToConstant: 32).isActive = true
        vitalsCard = vc

        chart.translatesAutoresizingMaskIntoConstraints = false
        chart.heightAnchor.constraint(equalToConstant: 68).isActive = true
        chart.color = D.blue
        let chartCard = Card(insets: .init(top: 8, left: 10, bottom: 6, right: 10), content: chart)

        energyStack.orientation = .vertical
        energyStack.alignment = .leading
        energyStack.spacing = 6
        energyStack.translatesAutoresizingMaskIntoConstraints = false
        energyEmpty.translatesAutoresizingMaskIntoConstraints = false
        energyEmpty.stringValue = S.energyHint.v(lang)
        energyStack.addArrangedSubview(energyEmpty)
        let energyCard = Card(insets: .init(top: 8, left: 10, bottom: 8, right: 10), content: energyStack)

        let loadHead = SectionTitle(S.cpuLoad.v(lang), symbol: "gauge.medium", accessory: pressureBadge)
        let energyHead = SectionTitle(S.energyTitle.v(lang), symbol: "bolt.batteryblock")
        energyHead.setTrailing(S.energyScope.v(lang), color: D.tertiary)

        let root = vstack([
            loadHead,
            loadCard,
            vc,
            curveTitle,
            chartCard,
            energyHead,
            energyCard,
        ], spacing: 5)
        addSubview(root)
        root.pin(to: self, insets: .init(top: 8, left: D.pad, bottom: 12, right: D.pad))
        root.setCustomSpacing(7, after: loadCard)
        root.setCustomSpacing(9, after: vc)
        root.setCustomSpacing(9, after: chartCard)

        for v in [loadHead, loadCard, vc, curveTitle, chartCard, energyHead, energyCard] {
            v.widthAnchor.constraint(equalTo: root.widthAnchor).isActive = true
        }
        for v in [cpuRow, cpuBar, gpuRow, gpuBar, memRow, memBar] {
            v.widthAnchor.constraint(equalTo: gaugesInner.widthAnchor).isActive = true
        }
        chart.widthAnchor.constraint(equalTo: chartCard.widthAnchor, constant: -20).isActive = true
        energyStack.widthAnchor.constraint(equalTo: energyCard.widthAnchor, constant: -20).isActive = true
    }
    required init?(coder: NSCoder) { fatalError() }

    private func updateHeight(_ next: CGFloat) {
        guard abs(layoutHeight - next) > 0.5 else { return }
        layoutHeight = next
        onHeightChange?()
    }

    private func resolveCurve(_ input: [CurveSample]) -> [CurveSample] {
        if input.count >= 5 || !CommandLine.arguments.contains("--plugged") { return input }
        if let cached = demoSeeded { return cached }
        let n = max(60, Int(300 / max(Settings.shared.interval, 0.5)))
        let now = Date()
        let span = 300.0
        let gen = (0..<n).map { i -> CurveSample in
            let t = Double(i) / Double(max(n - 1, 1))
            let v = max(4, min(94, 24 + 30 * (0.5 + 0.5 * sin(t * 9.4)) + 6 * sin(t * 33)))
            return CurveSample(ts: now.addingTimeInterval(-span * (1 - t)), systemW: v, cpu: v)
        }
        demoSeeded = gen
        return gen
    }

    private func updateTimeTicks(anchor: Date) {
        let minute = Int(anchor.timeIntervalSince1970 / 60)
        guard minute != lastTickMinute else { return }
        lastTickMinute = minute
        let span: TimeInterval = 300
        chart.ticks = [
            (0, Self.timeFmt.string(from: anchor.addingTimeInterval(-span))),
            (0.5, Self.timeFmt.string(from: anchor.addingTimeInterval(-span / 2))),
            (1, Self.timeFmt.string(from: anchor)),
        ]
    }

    override func refresh(telemetry t: TelemetrySnapshot) {
        let s = t.stats
        let p = t.power
        cpuRow.setValue(String(format: "%.0f%%", s.cpu))
        gpuRow.setValue(String(format: "%.0f%%", s.gpu))
        memRow.setValue(String(format: "%.1f / %.0f GB", s.memUsedGB, s.memTotalGB))
        cpuBar.ratio = CGFloat(s.cpu / 100)
        gpuBar.ratio = CGFloat(s.gpu / 100)
        memBar.ratio = CGFloat(s.memPercent / 100)

        // 内存压力徽章（首次呈现原本只采样不展示的 pressure）
        switch s.pressure {
        case 4...:
            pressureBadge.update(text: S.pressureCrit.v(lang), color: D.red, fillAlpha: 0.14)
            memBar.color = D.red
        case 2...3:
            pressureBadge.update(text: S.pressureWarn.v(lang), color: D.orange, fillAlpha: 0.14)
            memBar.color = D.orange
        default:
            pressureBadge.update(text: S.pressureNormal.v(lang), color: D.green, fillAlpha: 0.10)
            memBar.color = D.green
        }

        // 电池健康、循环次数与温度条（台式机自动隐藏）
        if p.hasBattery {
            vitalsCard.isHidden = false
            let hp = p.healthPercent
            let healthColor: NSColor = hp >= 85 ? D.green : (hp >= 75 ? D.orange : D.red)
            healthIcon.setSymbol("heart.fill", color: hp > 0 ? healthColor : D.tertiary)
            healthLabel.setText(hp > 0 ? String(format: "%@ %.1f%%", S.health.v(lang), hp) : "\(S.health.v(lang)) —")
            cyclesLabel.setText(p.cycleCount > 0 ? "\(p.cycleCount) \(S.cyclesUnit.v(lang))" : "—")
            if p.designCapacity > 0 && p.fullCapacity > 0 {
                vitalsCard.toolTip = "\(p.fullCapacity) / \(p.designCapacity) mAh"
            }
            if let temp = p.temperature {
                let tc: NSColor
                let stateWord: String
                let sym: String
                switch p.thermalLevel {
                case 2:
                    tc = D.red; stateWord = S.hot.v(lang); sym = "thermometer.high"
                case 1:
                    tc = D.orange; stateWord = S.warm.v(lang); sym = "thermometer.medium"
                case -1:
                    tc = D.blue; stateWord = S.cold.v(lang); sym = "thermometer.snowflake"
                default:
                    tc = D.green; stateWord = S.normal.v(lang); sym = "thermometer.medium"
                }
                tempBadge.update(text: String(format: "%.1f℃ · %@", temp, stateWord),
                                 symbol: sym, color: tc, fillAlpha: 0.11)
            } else {
                tempBadge.update(text: "—", symbol: "thermometer.medium", color: D.tertiary, fillAlpha: 0.08)
            }
            updateHeight(452)
        } else {
            vitalsCard.isHidden = true
            updateHeight(414)
        }

        let curve = resolveCurve(t.curve)
        let showCPU = !p.hasBattery && p.desktopW <= 0.2
        curveTitle.set((showCPU ? S.cpuCurve : S.powerCurve).v(lang))
        curveTitle.setTrailing(
            showCPU ? String(format: "%.0f%%", s.cpu) : String(format: "%.1f W", p.systemUsageW),
            color: D.blue
        )
        chart.unit = showCPU ? "%" : "W"
        let endDate = curve.last?.ts ?? Date()
        let endTs = endDate.timeIntervalSince1970
        let startTs = endTs - 300
        chart.set(curve.map { showCPU ? $0.cpu : $0.systemW },
                  labels: [],
                  times: curve.map { $0.ts.timeIntervalSince1970 },
                  timeDomain: (startTs, endTs))
        updateTimeTicks(anchor: endDate)

        // 应用耗电排行（按 .app 与后台服务语义聚合 + 独立细进度条 + 自动 W/mW 单位）
        let top = Array(t.energy.prefix(4))
        energyEmpty.isHidden = !top.isEmpty
        if top.count != energyRows.count {
            energyRows.forEach { $0.removeFromSuperview() }
            energyRows = top.map { _ in
                let r = EnergyRow()
                energyStack.addArrangedSubview(r)
                r.widthAnchor.constraint(equalTo: energyStack.widthAnchor).isActive = true
                return r
            }
        }
        let maxMW = top.first?.milliwatts ?? 1
        for (i, e) in top.enumerated() where i < energyRows.count {
            let display = PowerMath.displayAppName(e.name, lang: lang)
            energyRows[i].update(rank: i + 1, name: display, count: e.processCount,
                                 milliwatts: e.milliwatts, maxMilliwatts: maxMW)
        }
    }
}
