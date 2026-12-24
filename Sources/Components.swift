import AppKit

// MARK: - 文本差异赋值（避免玻璃弹窗每秒空转合成）

extension NSTextField {
    func setText(_ s: String) {
        if stringValue != s { stringValue = s }
    }
    func setAttributed(_ a: NSAttributedString) {
        if attributedStringValue != a { attributedStringValue = a }
    }
}

// MARK: - 布局小工具

func vstack(_ views: [NSView], spacing: CGFloat = 8,
            alignment: NSLayoutConstraint.Attribute = .leading) -> NSStackView {
    let s = NSStackView(views: views)
    s.orientation = .vertical
    s.alignment = alignment
    s.spacing = spacing
    s.translatesAutoresizingMaskIntoConstraints = false
    return s
}

func hstack(_ views: [NSView], spacing: CGFloat = 8,
            alignment: NSLayoutConstraint.Attribute = .centerY) -> NSStackView {
    let s = NSStackView(views: views)
    s.orientation = .horizontal
    s.alignment = alignment
    s.spacing = spacing
    s.translatesAutoresizingMaskIntoConstraints = false
    return s
}

func spacer() -> NSView {
    let v = NSView()
    v.translatesAutoresizingMaskIntoConstraints = false
    v.setContentHuggingPriority(.init(1), for: .horizontal)
    return v
}

final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

func wrapScroll(_ content: NSView, height: CGFloat) -> NSScrollView {
    let doc = FlippedView()
    doc.translatesAutoresizingMaskIntoConstraints = false
    doc.addSubview(content)
    content.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
        content.leadingAnchor.constraint(equalTo: doc.leadingAnchor),
        content.trailingAnchor.constraint(equalTo: doc.trailingAnchor),
        content.topAnchor.constraint(equalTo: doc.topAnchor),
        content.bottomAnchor.constraint(equalTo: doc.bottomAnchor),
    ])
    let sv = NSScrollView()
    sv.translatesAutoresizingMaskIntoConstraints = false
    sv.drawsBackground = false
    sv.hasVerticalScroller = true
    sv.autohidesScrollers = true
    sv.documentView = doc
    if height > 0 { sv.heightAnchor.constraint(equalToConstant: height).isActive = true }
    doc.widthAnchor.constraint(equalTo: sv.widthAnchor).isActive = true
    return sv
}

/// 细分割线（用于卡片内部行分隔，响应深浅色变化）
final class HairlineView: NSView {
    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        heightAnchor.constraint(equalToConstant: 0.5).isActive = true
        applyAppearance()
    }
    required init?(coder: NSCoder) { fatalError() }

    private func applyAppearance() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            self.layer?.backgroundColor = D.divider.cgColor
        }
    }

    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); applyAppearance() }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); applyAppearance() }
}

// MARK: - SF Symbols 着色（.sourceIn 严格保留半透明通道）

enum Icon {
    private static var cache = [String: NSImage]()

    static func tinted(_ symbol: String, color: NSColor, size: CGFloat, weight: NSFont.Weight = .regular) -> NSImage? {
        let ap = NSAppearance.currentDrawing()
        let resolved = color.usingColorSpace(.sRGB) ?? NSColor(cgColor: color.cgColor)?.usingColorSpace(.sRGB)
        let rgbaKey = resolved.map {
            String(format: "%.3f,%.3f,%.3f,%.3f", $0.redComponent, $0.greenComponent, $0.blueComponent, $0.alphaComponent)
        } ?? "\(color.hashValue)"
        let key = "\(symbol)-\(size)-\(weight.rawValue)-\(rgbaKey)-\(ap.name.rawValue)"
        if let hit = cache[key] { return hit }
        if cache.count > 240 { cache.removeAll() }
        let cfg = NSImage.SymbolConfiguration(pointSize: size, weight: weight)
        guard let base = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(cfg) else { return nil }
        let drawColor = resolved ?? color
        let out = NSImage(size: base.size, flipped: false) { rect in
            drawColor.set()
            base.draw(in: rect)
            rect.fill(using: .sourceIn)
            return true
        }
        out.isTemplate = false
        cache[key] = out
        return out
    }
}

final class IconView: NSImageView {
    private var symbol: String
    private let size: CGFloat
    private var color: NSColor
    private let weight: NSFont.Weight

    init(_ symbol: String, size: CGFloat = 12, color: NSColor = D.secondary, weight: NSFont.Weight = .regular) {
        self.symbol = symbol
        self.size = size
        self.color = color
        self.weight = weight
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        imageScaling = .scaleNone
        setContentHuggingPriority(.required, for: .horizontal)
        applyImage()
    }
    required init?(coder: NSCoder) { fatalError() }

    func setSymbol(_ symbol: String, color: NSColor? = nil) {
        let nextColor = color ?? self.color
        guard self.symbol != symbol || self.color != nextColor else { return }
        self.symbol = symbol
        self.color = nextColor
        applyImage()
    }

    private func applyImage() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            self.image = Icon.tinted(self.symbol, color: self.color, size: self.size, weight: self.weight)
        }
    }

    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); applyImage() }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); applyImage() }
}

// MARK: - 连续曲率卡片（支持可选点击与悬浮态）

final class Card: NSView {
    var onClick: (() -> Void)? {
        didSet { updateTrackingIfNeeded() }
    }
    private var hovered = false
    private var tracking: NSTrackingArea?

    init(insets: NSEdgeInsets = .init(top: 10, left: 10, bottom: 10, right: 10),
         content: NSView, radius: CGFloat = D.radius) {
        super.init(frame: .zero)
        wantsLayer = true
        translatesAutoresizingMaskIntoConstraints = false
        layer?.applyContinuousCorners(radius)
        layer?.borderWidth = 0.5
        applyAppearance()
        addSubview(content)
        content.pin(to: self, insets: insets)
    }
    required init?(coder: NSCoder) { fatalError() }

    private func updateTrackingIfNeeded() {
        if let t = tracking { removeTrackingArea(t); tracking = nil }
        guard onClick != nil else { return }
        let t = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(t)
        tracking = t
    }

    override func mouseEntered(with event: NSEvent) {
        guard onClick != nil else { return }
        hovered = true
        applyAppearance()
    }

    override func mouseExited(with event: NSEvent) {
        guard hovered else { return }
        hovered = false
        applyAppearance()
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { onClick != nil }

    override func mouseDown(with event: NSEvent) {
        if onClick != nil {
            window?.makeKey()
            return
        }
        super.mouseDown(with: event)
    }

    override func mouseUp(with event: NSEvent) {
        guard let onClick else { super.mouseUp(with: event); return }
        let p = convert(event.locationInWindow, from: nil)
        if bounds.contains(p) { onClick() }
    }

    private func applyAppearance() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            self.layer?.backgroundColor = (self.hovered ? D.cardHover : D.cardFill).cgColor
            self.layer?.borderColor = D.cardLine.cgColor
        }
    }

    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); applyAppearance() }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); applyAppearance() }
}

/// macOS 设置风格分组卡片：行间自动插入细分割线，外层统一 12pt 连续圆角
final class GroupedCard: NSView {
    init(rows: [NSView], insets: NSEdgeInsets = .init(top: 4, left: 11, bottom: 4, right: 11),
         rowSpacing: CGFloat = 2, radius: CGFloat = D.radius) {
        super.init(frame: .zero)
        wantsLayer = true
        translatesAutoresizingMaskIntoConstraints = false
        layer?.applyContinuousCorners(radius)
        layer?.borderWidth = 0.5
        applyAppearance()

        var arranged: [NSView] = []
        var dividers: [NSView] = []
        for (i, r) in rows.enumerated() {
            arranged.append(r)
            if i < rows.count - 1 {
                let d = HairlineView()
                arranged.append(d)
                dividers.append(d)
            }
        }
        let stack = vstack(arranged, spacing: rowSpacing)
        addSubview(stack)
        stack.pin(to: self, insets: insets)
        rows.forEach { $0.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true }
        dividers.forEach { $0.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true }
    }
    required init?(coder: NSCoder) { fatalError() }

    private func applyAppearance() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            self.layer?.backgroundColor = D.cardFill.cgColor
            self.layer?.borderColor = D.cardLine.cgColor
        }
    }

    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); applyAppearance() }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); applyAppearance() }
}

// MARK: - 同心内嵌状态胶囊（用于内存压力、进行中、体检结论等）

final class StatusBadge: NSView {
    private let iconView: IconView?
    private let textLabel = label("", font: D.text(9.5, .medium), color: D.secondary)
    private var tint: NSColor = D.secondary
    private var fillAlpha: CGFloat = 0.12

    init(symbol: String? = nil, text: String = "", color: NSColor = D.secondary,
         fontSize: CGFloat = 9.5, radius: CGFloat = D.innerPillRadius,
         insets: NSEdgeInsets = .init(top: 2, left: 6, bottom: 2, right: 6)) {
        self.tint = color
        self.iconView = symbol.map { IconView($0, size: fontSize, color: color, weight: .medium) }
        super.init(frame: .zero)
        wantsLayer = true
        translatesAutoresizingMaskIntoConstraints = false
        layer?.applyContinuousCorners(radius)
        layer?.borderWidth = 0.5

        textLabel.font = D.num(fontSize, .medium)
        textLabel.stringValue = text
        textLabel.maximumNumberOfLines = 1
        textLabel.lineBreakMode = .byClipping
        textLabel.setContentHuggingPriority(.required, for: .horizontal)
        textLabel.setContentHuggingPriority(.required, for: .vertical)
        textLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        textLabel.setContentCompressionResistancePriority(.required, for: .vertical)
        var parts: [NSView] = []
        if let iconView { parts.append(iconView) }
        parts.append(textLabel)
        let row = hstack(parts, spacing: 4)
        row.setHuggingPriority(.required, for: .horizontal)
        row.setContentHuggingPriority(.required, for: .horizontal)
        row.setContentHuggingPriority(.required, for: .vertical)
        row.setContentCompressionResistancePriority(.required, for: .horizontal)
        addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: insets.left),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -insets.right),
            row.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        heightAnchor.constraint(equalToConstant: ceil(fontSize + insets.top + insets.bottom + 5)).isActive = true
        setContentHuggingPriority(.required, for: .horizontal)
        setContentHuggingPriority(.required, for: .vertical)
        setContentCompressionResistancePriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .vertical)
        applyAppearance()
    }
    required init?(coder: NSCoder) { fatalError() }

    func update(text: String, symbol: String? = nil, color: NSColor, fillAlpha: CGFloat = 0.12) {
        let colorChanged = tint != color || abs(self.fillAlpha - fillAlpha) > 0.001
        tint = color
        self.fillAlpha = fillAlpha
        textLabel.setText(text)
        if let symbol { iconView?.setSymbol(symbol, color: color) }
        if colorChanged { applyAppearance() }
    }

    private func applyAppearance() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            self.textLabel.textColor = self.tint
            self.layer?.backgroundColor = self.tint.withAlphaComponent(self.fillAlpha).cgColor
            self.layer?.borderColor = self.tint.withAlphaComponent(self.fillAlpha + 0.08).cgColor
        }
    }

    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); applyAppearance() }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); applyAppearance() }
}

// MARK: - 指标卡与等宽卡片行

final class MetricCard: NSView {
    private let titleLabel = label("", font: D.text(8.5), color: D.secondary)
    private let valueLabel = label("", font: D.rounded(13.5), color: D.label)
    private var iconView: IconView?
    private var valueColor: NSColor = D.label

    init(title: String, symbol: String, color: NSColor) {
        super.init(frame: .zero)
        wantsLayer = true
        translatesAutoresizingMaskIntoConstraints = false
        layer?.applyContinuousCorners(D.radius)
        layer?.borderWidth = 0.5
        applyAppearance()

        let icon = IconView(symbol, size: 9, color: color)
        iconView = icon
        titleLabel.stringValue = title
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        titleLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
        titleLabel.lineBreakMode = .byTruncatingTail
        valueLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        valueLabel.lineBreakMode = .byTruncatingTail
        let head = hstack([icon, titleLabel], spacing: 2.5)
        head.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let stack = vstack([head, valueLabel], spacing: 3)
        stack.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 5.5),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -5.5),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }
    required init?(coder: NSCoder) { fatalError() }

    private func applyAppearance() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            self.layer?.backgroundColor = D.cardFill.cgColor
            self.layer?.borderColor = D.cardLine.cgColor
            self.titleLabel.textColor = D.secondary
            self.valueLabel.textColor = self.valueColor
        }
    }

    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); applyAppearance() }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); applyAppearance() }

    override func layout() {
        super.layout()
        fitFont()
    }

    private func fitFont() {
        let available = bounds.width - 12
        guard available > 20 else { return }
        var size: CGFloat = 13.5
        while size > 9.5, valueLabel.stringValue.size(D.rounded(size)).width > available {
            size -= 0.5
        }
        if abs((valueLabel.font?.pointSize ?? 0) - size) > 0.01 {
            valueLabel.font = D.rounded(size)
        }
    }

    func setDimmed(_ dim: Bool) {
        iconView?.alphaValue = dim ? 0.4 : 1
        titleLabel.alphaValue = dim ? 0.55 : 1
    }

    func update(title: String? = nil, value: String, valueColor: NSColor = D.label,
                symbol: String? = nil, iconColor: NSColor? = nil) {
        if let t = title { titleLabel.setText(t) }
        if let symbol { iconView?.setSymbol(symbol, color: iconColor) }
        let textChanged = valueLabel.stringValue != value
        valueLabel.setText(value)
        self.valueColor = valueColor
        if valueLabel.textColor != valueColor {
            valueLabel.textColor = valueColor
        }
        if textChanged { fitFont() }
    }
}

final class CardRow: NSView {
    private let items: [NSView]
    private let spacing: CGFloat

    init(_ items: [NSView], spacing: CGFloat = 7, height: CGFloat) {
        self.items = items
        self.spacing = spacing
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        items.forEach {
            $0.translatesAutoresizingMaskIntoConstraints = true
            addSubview($0)
        }
        heightAnchor.constraint(equalToConstant: height).isActive = true
    }
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    override func layout() {
        super.layout()
        let visible = items.filter { !$0.isHidden }
        guard !visible.isEmpty else { return }
        let n = CGFloat(visible.count)
        let w = (bounds.width - spacing * (n - 1)) / n
        for (i, v) in visible.enumerated() {
            v.frame = NSRect(x: (w + spacing) * CGFloat(i), y: 0, width: w, height: bounds.height)
        }
    }
}

// MARK: - 标题行、键值行、能耗排行行

final class SectionTitle: NSView {
    private let l = label("", font: D.text(10.5, .semibold), color: D.secondary)
    private let trailing = label("", font: D.num(10.5, .medium), color: D.tertiary, align: .right)

    init(_ text: String, symbol: String? = nil, accessory: NSView? = nil) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        var left: [NSView] = []
        if let s = symbol { left.append(IconView(s, size: 10, color: D.tertiary, weight: .medium)) }
        l.stringValue = text
        left.append(l)
        var parts: [NSView] = [hstack(left, spacing: 5), spacer()]
        if let accessory {
            parts.append(accessory)
        } else {
            parts.append(trailing)
        }
        let st = hstack(parts, spacing: 6)
        addSubview(st)
        st.pin(to: self)
    }
    required init?(coder: NSCoder) { fatalError() }

    func set(_ text: String) { l.setText(text) }
    func setTrailing(_ text: String, color: NSColor = D.tertiary) {
        trailing.setText(text)
        if trailing.textColor != color { trailing.textColor = color }
    }
}

final class KVRow: NSView {
    private let k = label("", font: D.text(11.5), color: D.secondary)
    private let v = label("", font: D.num(11.5, .medium), color: D.label, align: .right)
    private let iconView: IconView?
    private let baseSymbol: String?
    private var highlightTint: NSColor?

    init(_ key: String, symbol: String? = nil, value: String = "", rowHeight: CGFloat = 20) {
        self.baseSymbol = symbol
        iconView = symbol.map { IconView($0, size: 11, color: D.tertiary) }
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.applyContinuousCorners(D.innerPillRadius)
        k.stringValue = key
        k.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        v.stringValue = value
        v.setContentCompressionResistancePriority(.required, for: .horizontal)
        var left: [NSView] = []
        if let iconView { left.append(iconView) }
        left.append(k)
        let st = hstack([hstack(left, spacing: 6), spacer(), v], spacing: 6)
        addSubview(st)
        st.pin(to: self, insets: .init(top: 0, left: 4, bottom: 0, right: 4))
        heightAnchor.constraint(equalToConstant: rowHeight).isActive = true
    }
    required init?(coder: NSCoder) { fatalError() }

    func setValue(_ s: String, color: NSColor = D.label) {
        v.setText(s)
        if v.textColor != color { v.textColor = color }
    }
    func setKey(_ s: String) { k.setText(s) }
    func setKeyColor(_ c: NSColor) { if k.textColor != c { k.textColor = c } }

    func setHighlight(_ tint: NSColor?) {
        highlightTint = tint
        applyAppearance()
    }

    private func applyAppearance() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            if let t = self.highlightTint {
                self.layer?.backgroundColor = t.withAlphaComponent(0.11).cgColor
                self.iconView?.setSymbol("bolt.horizontal.fill", color: t)
            } else {
                self.layer?.backgroundColor = NSColor.clear.cgColor
                if let sym = self.baseSymbol {
                    self.iconView?.setSymbol(sym, color: D.tertiary)
                }
            }
        }
    }

    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); applyAppearance() }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); applyAppearance() }
}

/// 应用耗电排行行：序号 + 应用名 + 同应用进程数 + 功率值，下方独立细进度条（绝不横切文字）
final class EnergyRow: NSView {
    private let rankLabel = label("", font: D.num(10, .semibold), color: D.tertiary)
    private let nameLabel = label("", font: D.text(11.5, .medium), color: D.label)
    private let countLabel = label("", font: D.num(9.5, .medium), color: D.tertiary)
    private let valueLabel = label("", font: D.num(11, .semibold), color: D.label, align: .right)
    private let bar = LevelBar()

    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        rankLabel.widthAnchor.constraint(equalToConstant: 12).isActive = true
        nameLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        countLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        valueLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        bar.translatesAutoresizingMaskIntoConstraints = false
        bar.height = 3

        let top = hstack([rankLabel, nameLabel, countLabel, spacer(), valueLabel], spacing: 5)
        let col = vstack([top, bar], spacing: 3)
        addSubview(col)
        col.pin(to: self, insets: .init(top: 1, left: 2, bottom: 2, right: 2))
        top.widthAnchor.constraint(equalTo: col.widthAnchor).isActive = true
        bar.widthAnchor.constraint(equalTo: col.widthAnchor).isActive = true
        heightAnchor.constraint(equalToConstant: 24).isActive = true
    }
    required init?(coder: NSCoder) { fatalError() }

    func update(rank: Int, name: String, count: Int, milliwatts: Double, maxMilliwatts: Double) {
        rankLabel.setText("\(rank)")
        nameLabel.setText(name)
        countLabel.setText(count > 1 ? "×\(count)" : "")
        countLabel.isHidden = count <= 1
        let isHot = milliwatts >= 300
        valueLabel.setText(PowerMath.formatEnergy(milliwatts))
        let vc = isHot ? D.orange : D.label
        if valueLabel.textColor != vc { valueLabel.textColor = vc }

        let ratio = maxMilliwatts > 0 ? CGFloat(min(max(milliwatts / maxMilliwatts, 0.05), 1.0)) : 0
        bar.ratio = ratio
        bar.color = isHot ? D.orange : D.blue
    }
}

// MARK: - 顶部凹陷分段导航栏（macOS 原生凹槽 + 丝滑滑动高亮块，与下方内容卡片清晰分层）

private final class TabThumbView: NSView {
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.applyContinuousCorners(D.tabRadius)
        layer?.borderWidth = 0.5
        layer?.masksToBounds = false
        applyAppearance()
    }
    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func applyAppearance() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let isDark = self.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            self.layer?.backgroundColor = (isDark ? NSColor(white: 1, alpha: 0.15) : NSColor(white: 1, alpha: 0.96)).cgColor
            self.layer?.borderColor = (isDark ? NSColor(white: 1, alpha: 0.14) : NSColor(white: 0, alpha: 0.06)).cgColor
            self.layer?.shadowColor = NSColor.black.cgColor
            self.layer?.shadowOpacity = isDark ? 0.35 : 0.14
            self.layer?.shadowRadius = isDark ? 3.0 : 2.5
            self.layer?.shadowOffset = CGSize(width: 0, height: -1)
        }
    }

    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); applyAppearance() }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); applyAppearance() }
}

private final class TabLabelsOverlay: NSView {
    var onDraw: ((NSRect) -> Void)?
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func draw(_ dirtyRect: NSRect) { onDraw?(bounds) }
}

final class TabBar: NSView {
    struct Item { let symbol: String; let title: Tri }
    private var items: [Item] = []
    private var iconCache: [String: NSImage] = [:]
    var onSelect: ((Int) -> Void)?
    private(set) var selected = 0
    private var hovered: Int? = nil
    private var tracking: NSTrackingArea?
    private let thumbView = TabThumbView()
    private let labelsOverlay = TabLabelsOverlay()

    init(items: [Item]) {
        self.items = items
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        heightAnchor.constraint(equalToConstant: 40).isActive = true

        addSubview(thumbView)
        labelsOverlay.translatesAutoresizingMaskIntoConstraints = false
        labelsOverlay.onDraw = { [weak self] _ in self?.drawLabels() }
        addSubview(labelsOverlay)
        labelsOverlay.pin(to: self)
    }
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    override func layout() {
        super.layout()
        positionThumb(animated: false)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let t = tracking { removeTrackingArea(t) }
        let t = NSTrackingArea(rect: bounds, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways], owner: self)
        addTrackingArea(t)
        tracking = t
    }

    override func mouseMoved(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        let idx = index(at: p)
        if idx != hovered { hovered = idx; needsDisplay = true }
    }

    override func mouseExited(with event: NSEvent) {
        if hovered != nil { hovered = nil; needsDisplay = true }
    }

    private func index(at p: NSPoint) -> Int? {
        guard bounds.contains(p), !items.isEmpty else { return nil }
        let inner = bounds.insetBy(dx: D.tabInset, dy: D.tabInset)
        let clampedX = min(max(p.x - inner.minX, 0), max(inner.width - 0.1, 0))
        let idx = Int(clampedX / (inner.width / CGFloat(items.count)))
        return (idx >= 0 && idx < items.count) ? idx : nil
    }

    private func thumbRect(for idx: Int) -> NSRect {
        let inner = bounds.insetBy(dx: D.tabInset, dy: D.tabInset)
        guard inner.width > 0, !items.isEmpty else { return .zero }
        let w = inner.width / CGFloat(items.count)
        let clamped = min(max(idx, 0), items.count - 1)
        return NSRect(x: inner.minX + w * CGFloat(clamped), y: inner.minY, width: w, height: inner.height)
    }

    private func positionThumb(animated: Bool) {
        let target = thumbRect(for: selected)
        guard target.width > 0 else { return }
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if animated && !reduce && window != nil && thumbView.frame.width > 0 {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.22
                ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                ctx.allowsImplicitAnimation = true
                thumbView.animator().frame = target
            }
        } else {
            thumbView.frame = target
        }
    }

    private func icon(_ symbol: String, _ color: NSColor) -> NSImage? {
        let isDark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let key = "\(symbol)-\(color == D.blue ? "on" : "off")-\(isDark)"
        if let i = iconCache[key] { return i }
        var i: NSImage?
        effectiveAppearance.performAsCurrentDrawingAppearance {
            i = Icon.tinted(symbol, color: color, size: 12.5, weight: color == D.blue ? .semibold : .regular)
        }
        iconCache[key] = i
        return i
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        iconCache.removeAll()
        thumbView.applyAppearance()
        needsDisplay = true
        labelsOverlay.needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let isDark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua

        // 凹陷轨道槽（深色模式更深、浅色模式冷灰内陷，与下方浮起卡片形成明确层次反差）
        let well = NSBezierPath.continuousRoundedRect(bounds.insetBy(dx: 0.25, dy: 0.25), radius: D.navWellRadius)
        (isDark ? NSColor(white: 0, alpha: 0.28) : NSColor(white: 0, alpha: 0.068)).setFill()
        well.fill()
        (isDark ? NSColor(white: 1, alpha: 0.07) : NSColor(white: 0, alpha: 0.08)).setStroke()
        well.lineWidth = 0.5
        well.stroke()

        let inner = bounds.insetBy(dx: D.tabInset, dy: D.tabInset)
        let n = CGFloat(max(items.count, 1))
        let w = inner.width / n

        // 悬停柔光
        if let h = hovered, h != selected, h < items.count {
            let hr = NSRect(x: inner.minX + w * CGFloat(h), y: inner.minY, width: w, height: inner.height)
            (isDark ? NSColor(white: 1, alpha: 0.06) : NSColor(white: 1, alpha: 0.45)).setFill()
            NSBezierPath.continuousRoundedRect(hr, radius: D.tabRadius).fill()
        }
    }

    private func drawLabels() {
        let inner = bounds.insetBy(dx: D.tabInset, dy: D.tabInset)
        let n = CGFloat(max(items.count, 1))
        let w = inner.width / n

        for (i, it) in items.enumerated() {
            let on = i == selected
            let iconColor = on ? D.blue : D.secondary
            let textColor = on ? D.label : D.secondary
            let segX = inner.minX + w * CGFloat(i)
            if let img = icon(it.symbol, iconColor) {
                let sz = img.size
                img.draw(in: NSRect(x: segX + (w - sz.width) / 2, y: 5.5,
                                    width: sz.width, height: sz.height))
            }
            let text = it.title.v(Settings.shared.lang)
            let font = D.text(8.5, on ? .semibold : .regular)
            let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: textColor]
            let size = text.size(font)
            text.draw(at: NSPoint(x: segX + (w - size.width) / 2, y: 22.5), withAttributes: attrs)
        }
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        window?.makeKey()
        let p = convert(event.locationInWindow, from: nil)
        guard let idx = index(at: p) else { return }
        select(idx)
    }

    func highlight(_ idx: Int, animated: Bool = true) {
        guard idx >= 0 && idx < items.count else { return }
        let changed = idx != selected
        selected = idx
        positionThumb(animated: animated && changed)
        needsDisplay = true
        labelsOverlay.needsDisplay = true
    }

    func select(_ idx: Int) {
        highlight(idx, animated: true)
        onSelect?(idx)
    }

    func relabel() {
        needsDisplay = true
        labelsOverlay.needsDisplay = true
    }

    func setItems(_ items: [Item]) {
        self.items = items
        iconCache = [:]
        selected = min(selected, max(items.count - 1, 0))
        hovered = nil
        positionThumb(animated: false)
        needsDisplay = true
        labelsOverlay.needsDisplay = true
    }
}

// MARK: - 控件行（按钮 / 开关 / 下拉）

final class PillButton: NSButton {
    init(_ title: String, target: AnyObject?, action: Selector) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        self.title = title
        self.target = target
        self.action = action
        bezelStyle = .rounded
        font = D.text(11)
        controlSize = .small
    }
    required init?(coder: NSCoder) { fatalError() }
}

final class SwitchRow: NSView {
    private let l: NSTextField
    let toggle = NSSwitch()
    var onChange: ((Bool) -> Void)?

    init(_ title: String, on: Bool) {
        l = label(title, font: D.text(12), color: D.label)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        toggle.state = on ? .on : .off
        toggle.controlSize = .mini
        toggle.target = self
        toggle.action = #selector(fired)
        let st = hstack([l, spacer(), toggle], spacing: 8)
        addSubview(st)
        st.pin(to: self)
        heightAnchor.constraint(equalToConstant: 23).isActive = true
    }
    required init?(coder: NSCoder) { fatalError() }

    @objc private func fired() { onChange?(toggle.state == .on) }
    func setTitle(_ s: String) { l.setText(s) }
    func setOn(_ b: Bool) { toggle.state = b ? .on : .off }
}

final class PopupRow: NSView {
    let popup = NSPopUpButton()
    private let l: NSTextField
    var onChange: ((Int) -> Void)?

    init(_ title: String, options: [String], selected: Int) {
        l = label(title, font: D.text(12), color: D.label)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        popup.translatesAutoresizingMaskIntoConstraints = false
        popup.addItems(withTitles: options)
        popup.selectItem(at: min(max(selected, 0), options.count - 1))
        popup.controlSize = .small
        popup.font = D.text(11)
        popup.target = self
        popup.action = #selector(fired)
        let st = hstack([l, spacer(), popup], spacing: 8)
        addSubview(st)
        st.pin(to: self)
        heightAnchor.constraint(equalToConstant: 25).isActive = true
        popup.widthAnchor.constraint(greaterThanOrEqualToConstant: 108).isActive = true
    }
    required init?(coder: NSCoder) { fatalError() }

    @objc private func fired() { onChange?(popup.indexOfSelectedItem) }
    func setTitle(_ s: String) { l.setText(s) }
}
