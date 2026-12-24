import AppKit
import Foundation

// MARK: - 设计常量与同心连续曲率几何

enum D {
    static let width: CGFloat = 324
    static let pad: CGFloat = 14
    static let cardPad: CGFloat = 10

    /// macOS 液态玻璃弹窗外圆角（~22pt），所有内部嵌套层遵循 R_inner = max(R_outer - padding, minR)
    static let popoverRadius: CGFloat = 22
    static let radius: CGFloat = 12
    static let navWellRadius: CGFloat = 10
    static let tabInset: CGFloat = 2.5
    static var tabRadius: CGFloat { innerRadius(outer: navWellRadius, padding: tabInset) }          // 7.5pt，与凹陷导航槽 10pt 同心
    static var headerPillRadius: CGFloat { innerRadius(outer: popoverRadius, padding: 14, min: 7) } // 8pt，与弹窗顶角同心
    static var innerPillRadius: CGFloat { innerRadius(outer: radius, padding: 6, min: 5) }          // 6pt，卡片内徽章/胶囊同心

    static func innerRadius(outer: CGFloat, padding: CGFloat, min minR: CGFloat = 4) -> CGFloat {
        max(outer - padding, minR)
    }

    /// 系统色在浅色背景上偏亮，浅色模式单独用一档更深的语义色
    static func dyn(_ light: NSColor, _ dark: NSColor) -> NSColor {
        NSColor(name: nil) { ap in
            ap.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
        }
    }

    static let blue = dyn(NSColor(srgbRed: 0.05, green: 0.35, blue: 0.74, alpha: 1), .systemBlue)
    static let green = dyn(NSColor(srgbRed: 0.05, green: 0.50, blue: 0.24, alpha: 1), .systemGreen)
    static let orange = dyn(NSColor(srgbRed: 0.76, green: 0.38, blue: 0.00, alpha: 1), .systemOrange)
    static let red = dyn(NSColor(srgbRed: 0.76, green: 0.17, blue: 0.17, alpha: 1), .systemRed)
    static let purple = dyn(NSColor(srgbRed: 0.42, green: 0.25, blue: 0.75, alpha: 1), .systemPurple)
    static let label = NSColor.labelColor
    static let secondary = NSColor.secondaryLabelColor
    static let tertiary = NSColor.tertiaryLabelColor

    static var cardFill: NSColor { dyn(NSColor(white: 0, alpha: 0.042), NSColor(white: 1, alpha: 0.068)) }
    static var cardHover: NSColor { dyn(NSColor(white: 0, alpha: 0.072), NSColor(white: 1, alpha: 0.105)) }
    static var cardLine: NSColor { dyn(NSColor(white: 0, alpha: 0.085), NSColor(white: 1, alpha: 0.085)) }
    static var divider: NSColor { dyn(NSColor(white: 0, alpha: 0.065), NSColor(white: 1, alpha: 0.065)) }
    static var trackFill: NSColor { dyn(NSColor(white: 0, alpha: 0.095), NSColor(white: 1, alpha: 0.12)) }

    static func num(_ size: CGFloat, _ weight: NSFont.Weight = .semibold) -> NSFont {
        NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
    }

    static func rounded(_ size: CGFloat, _ weight: NSFont.Weight = .bold) -> NSFont {
        let f = NSFont.systemFont(ofSize: size, weight: weight)
        if let d = f.fontDescriptor.withDesign(.rounded) {
            return NSFont(descriptor: d, size: size) ?? f
        }
        return f
    }

    static func text(_ size: CGFloat, _ weight: NSFont.Weight = .regular) -> NSFont {
        NSFont.systemFont(ofSize: size, weight: weight)
    }
}

// MARK: - 连续曲率圆角（CALayer + NSBezierPath）

extension CALayer {
    /// 连续曲率超椭圆圆角（Squircle），消除普通圆角与直边相接处的折痕
    func applyContinuousCorners(_ radius: CGFloat) {
        cornerRadius = radius
        cornerCurve = .continuous
    }
}

extension NSBezierPath {
    /// 连续曲率超椭圆圆角矩形（power ≈ 2.38 对应 CSS superellipse(1.25)）
    static func continuousRoundedRect(_ rect: NSRect, radius: CGFloat, power: CGFloat = 2.38) -> NSBezierPath {
        let r = min(max(radius, 0), min(rect.width, rect.height) / 2)
        guard r > 0.5 else { return NSBezierPath(rect: rect) }
        let invP = 2.0 / power
        let steps = 10
        let p = NSBezierPath()
        let x0 = rect.minX, x1 = rect.maxX, y0 = rect.minY, y1 = rect.maxY

        p.move(to: NSPoint(x: x0, y: y0 + r))
        for i in 1...steps {
            let t = CGFloat(i) / CGFloat(steps) * (.pi / 2)
            p.line(to: NSPoint(x: x0 + r * (1 - pow(cos(t), invP)),
                               y: y0 + r * (1 - pow(sin(t), invP))))
        }
        p.line(to: NSPoint(x: x1 - r, y: y0))
        for i in 1...steps {
            let t = CGFloat(steps - i) / CGFloat(steps) * (.pi / 2)
            p.line(to: NSPoint(x: x1 - r * (1 - pow(cos(t), invP)),
                               y: y0 + r * (1 - pow(sin(t), invP))))
        }
        p.line(to: NSPoint(x: x1, y: y1 - r))
        for i in 1...steps {
            let t = CGFloat(i) / CGFloat(steps) * (.pi / 2)
            p.line(to: NSPoint(x: x1 - r * (1 - pow(cos(t), invP)),
                               y: y1 - r * (1 - pow(sin(t), invP))))
        }
        p.line(to: NSPoint(x: x0 + r, y: y1))
        for i in 1...steps {
            let t = CGFloat(steps - i) / CGFloat(steps) * (.pi / 2)
            p.line(to: NSPoint(x: x0 + r * (1 - pow(cos(t), invP)),
                               y: y1 - r * (1 - pow(sin(t), invP))))
        }
        p.close()
        return p
    }
}

// MARK: - 颜色 / 字符串 / 视图基础工具

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

extension String {
    func size(_ font: NSFont) -> NSSize {
        (self as NSString).size(withAttributes: [.font: font])
    }
}

extension NSView {
    func pin(to other: NSView, insets: NSEdgeInsets = .init()) {
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            leadingAnchor.constraint(equalTo: other.leadingAnchor, constant: insets.left),
            trailingAnchor.constraint(equalTo: other.trailingAnchor, constant: -insets.right),
            topAnchor.constraint(equalTo: other.topAnchor, constant: insets.top),
            bottomAnchor.constraint(equalTo: other.bottomAnchor, constant: -insets.bottom),
        ])
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}

func label(_ text: String, font: NSFont, color: NSColor = D.label, align: NSTextAlignment = .left) -> NSTextField {
    let l = NSTextField(labelWithString: text)
    l.font = font
    l.textColor = color
    l.alignment = align
    l.maximumNumberOfLines = 1
    l.lineBreakMode = .byTruncatingTail
    return l
}
