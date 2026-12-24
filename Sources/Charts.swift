import AppKit

/// 平滑功率曲线：平滑样条 + 渐变面积 + 网格 + 自动防重防叠时间刻度
final class LineChartView: NSView {
    var values: [Double] = []
    var labels: [String] = []
    /// 固定刻度：(横向位置 0…1, 文本)
    var ticks: [(CGFloat, String)] = []
    var color: NSColor = D.green
    var unit = "W"
    private var times: [Double] = []
    private var timeDomain: (Double, Double)? = nil

    override var isFlipped: Bool { false }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    func set(_ v: [Double], labels: [String] = []) {
        values = v
        self.labels = labels
        times = []
        timeDomain = nil
        needsDisplay = true
    }

    func set(_ v: [Double], labels: [String], times: [Double], timeDomain: (Double, Double)? = nil) {
        values = v
        self.labels = labels
        self.times = times.count == v.count ? times : []
        self.timeDomain = (timeDomain != nil && times.count == v.count) ? timeDomain : nil
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let labelH: CGFloat = 13
        let topPad: CGFloat = 4
        let plot = NSRect(x: bounds.minX, y: bounds.minY + labelH,
                          width: bounds.width, height: max(bounds.height - labelH - topPad, 8))
        guard plot.width > 10, plot.height > 10 else { return }

        // 水平参考网格
        D.divider.setFill()
        for i in 0...3 {
            let y = plot.minY + plot.height * CGFloat(i) / 3
            NSRect(x: plot.minX, y: y, width: plot.width, height: 0.5).fill()
        }

        guard values.count > 1 else {
            let t = S.noRecord.v(Settings.shared.lang)
            let f = D.text(10)
            let s = t.size(f)
            t.draw(at: NSPoint(x: plot.midX - s.width / 2, y: plot.midY - s.height / 2),
                   withAttributes: [.font: f, .foregroundColor: D.tertiary])
            return
        }

        let mx = max(values.max() ?? 1, 1) * 1.15
        let t0: Double
        let tSpan: Double
        if let dom = timeDomain, dom.1 > dom.0 {
            t0 = dom.0
            tSpan = dom.1 - dom.0
        } else {
            t0 = times.first ?? 0
            tSpan = max((times.last ?? 1) - t0, 0.001)
        }

        func fx(_ i: Int) -> CGFloat {
            if times.isEmpty {
                return plot.minX + plot.width * CGFloat(i) / CGFloat(values.count - 1)
            }
            let frac = min(max((times[i] - t0) / tSpan, 0), 1)
            return plot.minX + plot.width * CGFloat(frac)
        }

        let pts: [NSPoint] = values.indices.map { i in
            let y = plot.minY + plot.height * CGFloat(min(max(values[i] / mx, 0), 1))
            return NSPoint(x: fx(i), y: y)
        }

        // 平滑折线（单调柔和二次中点插值，避免锯齿且绝不过冲出现负值）
        let line = NSBezierPath()
        line.move(to: pts[0])
        if pts.count == 2 {
            line.line(to: pts[1])
        } else {
            for i in 1..<(pts.count - 1) {
                let mid = NSPoint(x: (pts[i].x + pts[i + 1].x) * 0.5,
                                  y: (pts[i].y + pts[i + 1].y) * 0.5)
                line.curve(to: mid,
                           controlPoint1: NSPoint(x: (pts[i].x + pts[i - 1].x) * 0.5 + (pts[i].x - pts[i - 1].x) * 0.35,
                                                  y: pts[i].y),
                           controlPoint2: pts[i])
            }
            line.line(to: pts[pts.count - 1])
        }

        // 渐变面积（与曲线路径完全重合）
        if let area = line.copy() as? NSBezierPath {
            area.line(to: NSPoint(x: pts[pts.count - 1].x, y: plot.minY))
            area.line(to: NSPoint(x: pts[0].x, y: plot.minY))
            area.close()
            NSGradient(colors: [color.withAlphaComponent(0.24), color.withAlphaComponent(0.02)])?
                .draw(in: area, angle: -90)
        }

        color.setStroke()
        line.lineWidth = 1.6
        line.lineJoinStyle = .round
        line.lineCapStyle = .round
        line.stroke()

        // 峰值标注
        if let peak = values.max() {
            let s = "\(String(format: "%.0f", peak))\(unit)"
            let f = D.num(8.5, .medium)
            let sz = s.size(f)
            s.draw(at: NSPoint(x: plot.maxX - sz.width, y: plot.maxY - sz.height - 1),
                   withAttributes: [.font: f, .foregroundColor: D.tertiary])
        }

        // 底部时间轴：固定刻度优先，否则按防重防碰撞规则绘制
        let tf = D.num(8, .regular)
        if !ticks.isEmpty {
            for (frac, l) in ticks {
                let sz = l.size(tf)
                var x = plot.minX + plot.width * frac - sz.width / 2
                x = min(max(x, plot.minX), plot.maxX - sz.width)
                l.draw(at: NSPoint(x: x, y: bounds.minY + 1),
                       withAttributes: [.font: tf, .foregroundColor: D.tertiary])
            }
        } else if labels.count > 1 {
            let step = max(labels.count / 3, 1)
            var candidateIdx = stride(from: 0, to: labels.count, by: step).map { $0 }
            let last = labels.count - 1
            if candidateIdx.last != last { candidateIdx.append(last) }

            var lastRight: CGFloat = -999
            var lastText = ""
            for (pos, idx) in candidateIdx.enumerated() {
                let text = labels[idx]
                if text == lastText { continue }
                let sz = text.size(tf)
                let rawX = (pos == candidateIdx.count - 1) ? (fx(idx) - sz.width) : (fx(idx) - sz.width / 2)
                let x = min(max(rawX, plot.minX), plot.maxX - sz.width)
                if x < lastRight + 8 { continue }
                text.draw(at: NSPoint(x: x, y: bounds.minY + 1),
                          withAttributes: [.font: tf, .foregroundColor: D.tertiary])
                lastRight = x + sz.width
                lastText = text
            }
        }
    }
}

/// 近 7 天柱状图（预留柱顶数值空间 + 连续曲率超椭圆柱体 + 今日高亮）
final class BarChartView: NSView {
    var values: [Double] = []
    var labels: [String] = []
    var color: NSColor = D.blue

    override var isFlipped: Bool { false }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    func set(_ v: [Double], labels: [String]) {
        values = v
        self.labels = labels
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let b = bounds
        guard b.width > 10, b.height > 20 else { return }
        let labelH: CGFloat = 14
        let topPad: CGFloat = 13
        let chart = NSRect(x: b.minX, y: b.minY + labelH, width: b.width, height: max(b.height - labelH - topPad, 8))
        if values.allSatisfy({ $0 <= 0.001 }) {
            let t = S.noRecord.v(Settings.shared.lang)
            let f = D.text(10)
            let sz = t.size(f)
            t.draw(at: NSPoint(x: b.midX - sz.width / 2, y: chart.midY - sz.height / 2),
                   withAttributes: [.font: f, .foregroundColor: D.secondary])
            let n0 = max(values.count, 1)
            let slot0 = b.width / CGFloat(n0)
            for (i, l) in labels.enumerated() {
                let f2 = D.num(8, .regular)
                let s2 = l.size(f2)
                l.draw(at: NSPoint(x: b.minX + slot0 * CGFloat(i) + (slot0 - s2.width) / 2, y: b.minY + 1),
                       withAttributes: [.font: f2, .foregroundColor: D.tertiary])
            }
            return
        }
        let mx = max(values.max() ?? 0, 1)
        let n = max(values.count, 1)
        let slot = chart.width / CGFloat(n)
        let barW = min(slot * 0.52, 22)

        D.divider.setFill()
        NSRect(x: b.minX, y: chart.minY, width: b.width, height: 0.5).fill()

        for (i, v) in values.enumerated() {
            let isToday = (i == values.count - 1)
            let h = chart.height * CGFloat(min(v / mx, 1))
            let x = chart.minX + slot * CGFloat(i) + (slot - barW) / 2
            let r = NSRect(x: x, y: chart.minY, width: barW, height: max(h, v > 0 ? 3 : 0))
            let alpha: CGFloat = v > 0 ? (isToday ? 0.90 : 0.60) : 0
            color.withAlphaComponent(alpha).setFill()
            NSBezierPath.continuousRoundedRect(r, radius: 5).fill()

            if v > 0 {
                let s = String(format: "%.0f", v)
                let f = D.num(8, isToday ? .semibold : .medium)
                let sz = s.size(f)
                s.draw(at: NSPoint(x: r.midX - sz.width / 2, y: r.maxY + 1.5),
                       withAttributes: [.font: f, .foregroundColor: isToday ? D.label : D.secondary])
            }
            if i < labels.count {
                let f = D.num(8, isToday ? .medium : .regular)
                let sz = labels[i].size(f)
                labels[i].draw(at: NSPoint(x: r.midX - sz.width / 2, y: b.minY + 1),
                               withAttributes: [.font: f, .foregroundColor: isToday ? D.secondary : D.tertiary])
            }
        }
    }
}

/// 水平进度条（仅变化时重绘）
final class LevelBar: NSView {
    var ratio: CGFloat = 0 {
        didSet {
            if abs(oldValue - ratio) > 0.0005 { needsDisplay = true }
        }
    }
    var color: NSColor = D.blue {
        didSet {
            if oldValue != color { needsDisplay = true }
        }
    }
    var height: CGFloat = 5
    override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: height) }
    override var isFlipped: Bool { true }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let h = height
        let y = (bounds.height - h) / 2
        D.trackFill.setFill()
        NSBezierPath(roundedRect: NSRect(x: 0, y: y, width: bounds.width, height: h),
                     xRadius: h / 2, yRadius: h / 2).fill()
        let w = bounds.width * min(max(ratio, 0), 1)
        guard w > 1 else { return }
        color.setFill()
        NSBezierPath(roundedRect: NSRect(x: 0, y: y, width: w, height: h),
                     xRadius: h / 2, yRadius: h / 2).fill()
    }
}
