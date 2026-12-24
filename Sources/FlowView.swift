import AppKit

/// 功率流动画视图：静态层位图缓存 + 30fps 轻量动态粒子层 + 系统「减弱动态效果」适配。
final class FlowView: NSView {
    var snapshot = PowerSnapshot()
    var adapter: AdapterInfo?

    private var phase: CGFloat = 0
    private var timer: Timer?
    private var lastTick: CFTimeInterval = 0

    private var bodyImage: NSImage?
    private var bodyKey: String = ""
    private var renderingCache = false

    private let nodeW: CGFloat = 46
    private let nodeH: CGFloat = 46
    private let gap: CGFloat = 9
    private let bandGap: CGFloat = 10

    private struct Band {
        let centerY: CGFloat
        let height: CGFloat
        let color: NSColor
        let moving: Bool
        let sweep: Bool
        let capsuleHalfW: CGFloat
    }
    private var bands: [Band] = []

    override var isFlipped: Bool { true }
    override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: 130) }

    // MARK: - 动画

    func startAnimating() {
        guard timer == nil else { return }
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        lastTick = CACurrentMediaTime()
        let t = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stopAnimating() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        guard window != nil, !isHiddenOrHasHiddenAncestor else { return }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            stopAnimating()
            needsDisplay = true
            return
        }
        let now = CACurrentMediaTime()
        let dt = min(now - lastTick, 0.25)
        lastTick = now
        let w = max(snapshot.hasBattery ? (snapshot.isPluggedIn ? snapshot.wallW : snapshot.batteryW)
                                        : snapshot.desktopW, 1)
        let speed = min(max(0.35 + w / 120.0, 0.35), 1.6)
        phase = (phase + CGFloat(speed * dt * 0.30)).truncatingRemainder(dividingBy: 1)
        needsDisplay = true
    }

    func update(_ s: PowerSnapshot, _ a: AdapterInfo?) {
        let changed = s.isPluggedIn != snapshot.isPluggedIn
            || s.isCharging != snapshot.isCharging
            || abs(s.wallW - snapshot.wallW) >= 0.05
            || abs(s.systemUsageW - snapshot.systemUsageW) >= 0.05
            || abs(s.batteryChargeW - snapshot.batteryChargeW) >= 0.05
            || abs(s.batteryW - snapshot.batteryW) >= 0.05
            || s.batteryDraining != snapshot.batteryDraining
            || s.percent != snapshot.percent
            || s.timeToFull != snapshot.timeToFull
            || s.timeToEmpty != snapshot.timeToEmpty
            || abs(s.desktopW - snapshot.desktopW) >= 0.05
            || s.hasBattery != snapshot.hasBattery
            || a?.negotiatedW != adapter?.negotiatedW
        snapshot = s
        adapter = a
        if changed { invalidateBody() }
    }

    private func invalidateBody() {
        bodyImage = nil
        needsDisplay = true
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        invalidateBody()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        invalidateBody()
    }

    // MARK: - 绘制

    override func draw(_ dirtyRect: NSRect) {
        guard bounds.width > 120, bounds.height > 40 else { return }
        if renderingCache {
            if !snapshot.hasBattery {
                drawMainsBody()
            } else {
                switch snapshot.flowMode {
                case .charging: drawPluggedBody()
                case .supplementing: drawSupplementBody()
                case .discharging: drawBatteryOnlyBody()
                }
            }
            return
        }

        let key = bodySignature()
        if bodyImage == nil || key != bodyKey || bands.isEmpty {
            computeGeometry()
            bodyImage = renderBody()
            bodyKey = key
        }
        NSGraphicsContext.current?.imageInterpolation = .none
        bodyImage?.draw(in: bounds.integral, from: .zero, operation: .sourceOver, fraction: 1,
                        respectFlipped: true, hints: nil)

        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            drawMotion()
        }
    }

    private func bodySignature() -> String {
        let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let w1 = String(format: "%.1f", snapshot.wallW)
        let s1 = String(format: "%.1f", snapshot.systemUsageW)
        let c1 = String(format: "%.1f", snapshot.batteryChargeW)
        let b1 = String(format: "%.1f", snapshot.batteryW)
        let d1 = String(format: "%.1f", snapshot.desktopW)
        return "\(dark)|\(Int(bounds.width))x\(Int(bounds.height))|\(snapshot.isPluggedIn)|\(snapshot.isCharging)"
            + "|\(w1)|\(s1)|\(c1)|\(b1)|\(snapshot.percent)|\(snapshot.timeToFull)|\(snapshot.timeToEmpty)"
            + "|\(Settings.shared.lang.rawValue)|\(snapshot.hasBattery)|\(d1)|\(snapshot.batteryDraining)"
    }

    private func renderBody() -> NSImage {
        let img = NSImage(size: bounds.size)
        guard let rep = bitmapImageRepForCachingDisplay(in: bounds) else { return img }
        renderingCache = true
        effectiveAppearance.performAsCurrentDrawingAppearance {
            self.cacheDisplay(in: self.bounds, to: rep)
        }
        renderingCache = false
        img.addRepresentation(rep)
        return img
    }

    private func bandRadius(_ b: Band) -> CGFloat {
        b.height >= 20 ? D.radius : b.height / 2
    }

    private var startX: CGFloat { nodeW + gap }
    private var endX: CGFloat { bounds.width - nodeW - gap }
    private var bandW: CGFloat { max(endX - startX, 1) }

    private func capsuleHalfWidth(_ text: String) -> CGFloat {
        (text.size(D.text(13, .semibold)).width + 20) / 2
    }

    private func computeGeometry() {
        let h = bounds.height
        let singleCenterY = max((h - 20) / 2, nodeH / 2 + 2)
        if !snapshot.hasBattery {
            let known = snapshot.desktopW > 0.2
            let hw = known ? capsuleHalfWidth(String(format: "%.1f W", snapshot.desktopW)) : 0
            bands = [Band(centerY: singleCenterY, height: nodeH, color: D.purple, moving: true, sweep: true, capsuleHalfW: hw)]
            return
        }
        if snapshot.flowMode == .supplementing {
            let spanH = nodeH * 2 + bandGap
            let availH = max(h - 18, spanH)
            let spanTop = max((availH - spanH) / 2, 2)
            let wallY = spanTop + nodeH / 2
            let batY = wallY + nodeH + bandGap
            let wallHW = capsuleHalfWidth("\(String(format: "%.1f", max(snapshot.wallW, 0.1))) W")
            let batHW = capsuleHalfWidth("\(String(format: "%.1f", max(snapshot.batteryW, 0.1))) W")
            bands = [
                Band(centerY: wallY, height: nodeH, color: D.purple, moving: true, sweep: true, capsuleHalfW: wallHW),
                Band(centerY: batY, height: nodeH, color: D.orange, moving: true, sweep: true, capsuleHalfW: batHW),
            ]
            return
        }
        if snapshot.isPluggedIn {
            let sysW = max(snapshot.systemUsageW, 0.1)
            let chgW = max(snapshot.batteryChargeW, 0.1)
            let charging = snapshot.isCharging && !snapshot.isTrickleFull && chgW > 0.3
            let batH: CGFloat = charging ? nodeH : 6
            let spanH = nodeH * 2 + bandGap
            let availH = max(h - 18, spanH)
            let spanTop = max((availH - spanH) / 2, 2)
            let sysY = spanTop + nodeH / 2
            let batY = sysY + nodeH + bandGap
            let sysHW = capsuleHalfWidth("\(String(format: "%.1f", sysW)) W")
            let chgHW = charging ? capsuleHalfWidth("\(String(format: "%.1f", chgW)) W") : 0
            bands = [
                Band(centerY: sysY, height: nodeH, color: D.blue, moving: true, sweep: true, capsuleHalfW: sysHW),
                Band(centerY: batY, height: batH, color: charging ? D.green : D.tertiary,
                     moving: charging, sweep: charging, capsuleHalfW: chgHW),
            ]
        } else {
            let batHW = capsuleHalfWidth("\(String(format: "%.1f", max(snapshot.batteryW, 0.1))) W")
            bands = [Band(centerY: singleCenterY, height: nodeH, color: D.orange, moving: true, sweep: true, capsuleHalfW: batHW)]
        }
    }

    // MARK: 静态层

    private func drawPluggedBody() {
        let sysW = max(snapshot.systemUsageW, 0.1)
        let chgW = max(snapshot.batteryChargeW, 0.1)
        let charging = snapshot.isCharging && !snapshot.isTrickleFull && chgW > 0.3
        let sysY = bands[0].centerY
        let batY = bands[1].centerY
        let sysNodeH = max(bands[0].height, 46)
        let batNodeH = max(bands[1].height, 46)
        let spanTop = sysY - sysNodeH / 2
        let spanBottom = batY + batNodeH / 2

        for b in bands { drawBandBody(b) }

        drawNode(x: 0, centerY: (spanTop + spanBottom) / 2, height: max(spanBottom - spanTop, 46),
                 symbol: "powerplug.fill", value: String(format: "%.1f W", snapshot.wallW), color: D.purple)
        drawNode(x: bounds.width - nodeW, centerY: sysY, height: sysNodeH,
                 symbol: "desktopcomputer", value: S.system.v(Settings.shared.lang), color: D.blue)
        if charging {
            drawNode(x: bounds.width - nodeW, centerY: batY, height: batNodeH,
                     symbol: "battery.100.bolt", value: S.charge.v(Settings.shared.lang), color: D.green)
            drawCapsule("\(String(format: "%.1f", chgW)) W", centerY: batY, bandHeight: bands[1].height, color: D.green)
        } else {
            drawNode(x: bounds.width - nodeW, centerY: batY, height: 46,
                     symbol: "battery.100", value: S.idle.v(Settings.shared.lang), color: D.tertiary)
        }
        drawCapsule("\(String(format: "%.1f", sysW)) W", centerY: sysY, bandHeight: bands[0].height, color: D.blue)

        let tail: String
        let lang = Settings.shared.lang
        if snapshot.percent >= 100 || (!charging && snapshot.percent >= 99) {
            tail = S.full.v(lang)
        } else if !charging {
            tail = S.plugged.v(lang)
        } else if snapshot.timeToFull > 0, snapshot.timeToFull < 1440 {
            tail = "\(S.toFull.v(lang)) \(fmtClock(snapshot.timeToFull, lang))"
        } else {
            tail = S.charging.v(lang)
        }
        drawCaption(below: spanBottom + 6, text: tail)
    }

    private func drawSupplementBody() {
        let lang = Settings.shared.lang
        let wallBand = bands[0]
        let batBand = bands[1]
        let wallNodeH = max(wallBand.height, 46)
        let batNodeH = max(batBand.height, 46)
        let spanTop = wallBand.centerY - wallNodeH / 2
        let spanBottom = batBand.centerY + batNodeH / 2
        let midY = (spanTop + spanBottom) / 2

        for b in bands { drawBandBody(b) }

        let nodeLeft = bounds.width - nodeW
        D.blue.withAlphaComponent(0.5).setStroke()
        for band in bands {
            let merge = NSBezierPath()
            merge.lineWidth = 3
            merge.lineCapStyle = .round
            merge.move(to: NSPoint(x: endX - 3, y: band.centerY))
            merge.curve(to: NSPoint(x: nodeLeft + 3, y: midY),
                        controlPoint1: NSPoint(x: endX + 10, y: band.centerY),
                        controlPoint2: NSPoint(x: nodeLeft - 8, y: midY))
            merge.stroke()
        }

        drawNode(x: 0, centerY: wallBand.centerY, height: wallNodeH,
                 symbol: "powerplug.fill", value: String(format: "%.1f W", snapshot.wallW), color: D.purple)
        drawNode(x: 0, centerY: batBand.centerY, height: batNodeH,
                 symbol: "battery.50", value: String(format: "%.1f W", snapshot.batteryW), color: D.orange)
        drawNode(x: bounds.width - nodeW, centerY: midY, height: max(spanBottom - spanTop, 46),
                 symbol: "desktopcomputer", value: String(format: "%.1f W", snapshot.systemUsageW), color: D.blue)

        drawCapsule("\(String(format: "%.1f", max(snapshot.wallW, 0.1))) W",
                    centerY: wallBand.centerY, bandHeight: wallBand.height, color: D.purple)
        drawCapsule("\(String(format: "%.1f", max(snapshot.batteryW, 0.1))) W",
                    centerY: batBand.centerY, bandHeight: batBand.height, color: D.orange)

        drawCaption(below: spanBottom + 6, text: S.supplement.v(lang))
    }

    private func drawBatteryOnlyBody() {
        let b = bands[0]
        let nodeH = max(b.height, 46)
        drawBandBody(b)
        drawNode(x: 0, centerY: b.centerY, height: nodeH,
                 symbol: "battery.75", value: String(format: "%.1f W", max(snapshot.batteryW, 0.1)), color: D.orange)
        drawNode(x: bounds.width - nodeW, centerY: b.centerY, height: nodeH,
                 symbol: "desktopcomputer", value: S.system.v(Settings.shared.lang), color: D.orange)
        drawCapsule("\(String(format: "%.1f", max(snapshot.batteryW, 0.1))) W",
                    centerY: b.centerY, bandHeight: b.height, color: D.orange)
        drawCaption(below: b.centerY + nodeH / 2 + 8,
                    text: "\(S.remaining.v(Settings.shared.lang)) \(fmtClock(snapshot.timeToEmpty))")
    }

    private func drawMainsBody() {
        let b = bands[0]
        let nodeH = max(b.height, 46)
        let known = snapshot.desktopW > 0.2
        let w = max(snapshot.desktopW, 0.1)
        let text = known ? String(format: "%.1f W", w) : "—"
        drawBandBody(b)
        drawNode(x: 0, centerY: b.centerY, height: nodeH,
                 symbol: "powerplug.fill", value: text, color: D.purple)
        drawNode(x: bounds.width - nodeW, centerY: b.centerY, height: nodeH,
                 symbol: "desktopcomputer", value: S.system.v(Settings.shared.lang), color: D.purple)
        if known { drawCapsule(text, centerY: b.centerY, bandHeight: b.height, color: D.purple) }
        drawCaption(below: b.centerY + nodeH / 2 + 8, text: S.mainsShort.v(Settings.shared.lang))
    }

    private func bandRect(_ b: Band) -> NSRect {
        NSRect(x: startX, y: b.centerY - b.height / 2, width: bandW, height: b.height)
    }

    private func drawBandBody(_ b: Band) {
        let rect = bandRect(b)
        let path = NSBezierPath.continuousRoundedRect(rect, radius: bandRadius(b))
        let isDark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let a1: CGFloat = isDark ? 0.20 : 0.16
        let a2: CGFloat = isDark ? 0.46 : 0.38
        NSGradient(colors: [b.color.withAlphaComponent(a1),
                            b.color.withAlphaComponent(a2),
                            b.color.withAlphaComponent(a1)])?.draw(in: path, angle: 0)
        b.color.withAlphaComponent(isDark ? 0.30 : 0.42).setStroke()
        path.lineWidth = 0.5
        path.stroke()
    }

    private func drawMotion() {
        for b in bands {
            guard b.height > 12 else { continue }
            let rect = bandRect(b)

            if b.moving {
                let n = 6
                let d: CGFloat = 3.2
                let midX = (startX + endX) / 2
                for i in 0..<n {
                    let t = (CGFloat(i) / CGFloat(n) + phase).truncatingRemainder(dividingBy: 1)
                    let x = startX + 14 + (bandW - 28) * t
                    if b.capsuleHalfW > 0 && abs(x - midX) <= b.capsuleHalfW + d { continue }
                    let alpha = sin(t * .pi) * 0.65 + 0.25
                    b.color.withAlphaComponent(alpha).setFill()
                    NSBezierPath(ovalIn: NSRect(x: x - d / 2, y: b.centerY - d / 2, width: d, height: d)).fill()
                }
            }

            guard b.sweep else { continue }
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath.continuousRoundedRect(rect, radius: bandRadius(b)).addClip()
            let hx = startX + bandW * phase
            NSGradient(colors: [b.color.withAlphaComponent(0),
                                b.color.withAlphaComponent(0.14),
                                b.color.withAlphaComponent(0)])?
                .draw(in: NSRect(x: hx - bandW * 0.14, y: rect.minY,
                                 width: bandW * 0.28, height: b.height), angle: 0)
            NSGraphicsContext.restoreGraphicsState()
        }
    }

    private func drawCaption(below y: CGFloat, text: String) {
        let font = D.text(10)
        let size = text.size(font)
        let yy = min(y, bounds.height - size.height - 1)
        guard yy >= 0 else { return }
        text.draw(at: NSPoint(x: (bounds.midX - size.width / 2).rounded(), y: yy.rounded()),
                  withAttributes: [.font: font, .foregroundColor: D.secondary])
    }

    private func drawNode(x: CGFloat, centerY: CGFloat, height: CGFloat,
                          symbol: String, value: String, color: NSColor) {
        let rect = NSRect(x: x, y: centerY - height / 2, width: nodeW, height: height)
        D.cardFill.setFill()
        let path = NSBezierPath.continuousRoundedRect(rect, radius: D.radius)
        path.fill()
        D.cardLine.setStroke()
        path.lineWidth = 0.5
        path.stroke()

        let isWord = !value.contains("W")
        let font = isWord ? D.text(9) : D.rounded(11, .medium)
        let textSize = value.size(font)
        let iconSize = Icon.tinted(symbol, color: color, size: 14)?.size ?? .zero
        let stackH = iconSize.height + 3 + textSize.height
        let top = rect.midY - stackH / 2

        if let img = Icon.tinted(symbol, color: color, size: 14) {
            img.draw(in: NSRect(x: rect.midX - iconSize.width / 2, y: top,
                                width: iconSize.width, height: iconSize.height))
        }
        let np = NSPoint(x: (rect.midX - textSize.width / 2).rounded(), y: (top + iconSize.height + 3).rounded())
        value.draw(at: np, withAttributes: [.font: font, .foregroundColor: D.secondary])
    }

    private func drawCapsule(_ text: String, centerY: CGFloat, bandHeight: CGFloat, color: NSColor) {
        let font = D.text(13, .semibold)
        let size = text.size(font)
        let capH: CGFloat = min(size.height + 8, max(bandHeight - 16, 22))
        let capW = size.width + 20
        let rect = NSRect(x: (startX + endX) / 2 - capW / 2, y: centerY - capH / 2, width: capW, height: capH)
        let innerR = D.innerRadius(outer: D.radius, padding: (bandHeight - capH) / 2, min: 6)
        color.withAlphaComponent(0.95).setFill()
        let capPath = NSBezierPath.continuousRoundedRect(rect, radius: innerR)
        capPath.fill()
        NSColor.white.withAlphaComponent(0.20).setStroke()
        capPath.lineWidth = 0.5
        capPath.stroke()
        let tp = NSPoint(x: (rect.midX - size.width / 2).rounded(),
                         y: (rect.midY - size.height / 2).rounded())
        text.draw(at: tp, withAttributes: [.font: font, .foregroundColor: NSColor.white])
    }
}
