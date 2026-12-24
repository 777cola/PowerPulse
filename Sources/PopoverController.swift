import AppKit

private final class AppearanceView: NSView {
    override var isFlipped: Bool { true }
    var onAppearanceChange: (() -> Void)?
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        onAppearanceChange?()
    }
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        onAppearanceChange?()
    }
}

/// 顶栏语言切换胶囊（8pt 同心连续曲率圆角 + 悬停态）
private final class HeaderPillButton: NSButton {
    private var hovered = false
    private var tracking: NSTrackingArea?

    override init(frame: NSRect) {
        super.init(frame: frame)
        isBordered = false
        translatesAutoresizingMaskIntoConstraints = false
        font = D.text(10, .medium)
        contentTintColor = D.secondary
        wantsLayer = true
        layer?.applyContinuousCorners(D.headerPillRadius)
        layer?.borderWidth = 0.5
        applyAppearance()
    }
    required init?(coder: NSCoder) { fatalError() }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let t = tracking { removeTrackingArea(t) }
        let t = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways], owner: self)
        addTrackingArea(t)
        tracking = t
    }

    override func mouseEntered(with event: NSEvent) { hovered = true; applyAppearance() }
    override func mouseExited(with event: NSEvent) { hovered = false; applyAppearance() }

    func applyAppearance() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            self.layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(self.hovered ? 0.11 : 0.06).cgColor
            self.layer?.borderColor = D.cardLine.cgColor
        }
    }

    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); applyAppearance() }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); applyAppearance() }
}

/// 顶部导航区容器：全宽柔和栏底 + 底部通栏分割线，把导航 Chrome 与下方内容区明确分开
private final class TopChromeView: NSView {
    override init(frame: NSRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
    }
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let isDark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        (isDark ? NSColor(white: 1, alpha: 0.032) : NSColor(white: 0, alpha: 0.028)).setFill()
        bounds.fill()
        (isDark ? NSColor(white: 1, alpha: 0.09) : NSColor(white: 0, alpha: 0.09)).setFill()
        NSRect(x: 0, y: bounds.height - 0.5, width: bounds.width, height: 0.5).fill()
    }
}

// MARK: - 弹窗控制器（单骨架复用、动态面板高度、快捷键、系统外观强同步）

final class PopoverController: NSObject {
    let popover = NSPopover()
    let container: NSView = FlippedView()

    // 视图层级只搭一次，语言切换时只换面板，绝不重建 contentViewController
    private let root = AppearanceView()
    private let topChrome = TopChromeView()
    private let headerTitle = label("", font: D.text(13, .semibold), color: D.label)
    private let headerIcon = IconView("bolt.horizontal", size: 12, color: D.secondary)
    private let langButton = HeaderPillButton()
    private let panelHost = FlippedView()
    private var panelHeightConstraints: [NSLayoutConstraint] = []
    private var tabBar: TabBar!
    private var keyMonitor: Any?
    private var transitionToken = 0
    private var suppressingHeightSync = false

    /// 供自检验证顶部导航区在弹窗高度变化途中绝对零跳动
    var topChromeFrameInContainer: NSRect {
        topChrome.convert(topChrome.bounds, to: container)
    }

    /// tab 序号 → 面板序号。台式机没有电池，历史/充电器两页从 tab 栏隐藏。
    private(set) var visibleTabs = [0, 1, 2, 3, 4]
    private var hasBattery = true
    private(set) var panels: [Panel] = []
    private var current = 0
    private var lastTelemetry: TelemetrySnapshot?

    private let titles: [Tri] = [S.powerFlow, S.monitor, S.history, S.adapter, S.settings]
    private let symbols = ["bolt.horizontal", "cpu", "clock.arrow.circlepath", "powerplug", "gearshape"]

    var onSizeChange: ((NSSize) -> Void)?

    override init() {
        super.init()
        assembleOnce()
        rebuildPanels()
        show(0, resizeOnly: true)

        let vc = NSViewController()
        vc.view = container
        container.frame = NSRect(origin: .zero, size: sizeFor(current))
        popover.contentViewController = vc
        popover.behavior = .transient
        popover.animates = true
        syncAppearance()
        installKeyMonitor()
    }

    deinit {
        if let m = keyMonitor {
            NSEvent.removeMonitor(m)
            keyMonitor = nil
        }
    }

    /// 让弹窗始终跟随系统深浅色（NSApp.effectiveAppearance），
    /// 避免从状态栏弹出时继承菜单栏壁纸的 VibrantLight/VibrantDark 导致 macOS 27 液态玻璃错乱。
    func syncAppearance() {
        let target = NSApp.effectiveAppearance
        if popover.appearance?.name != target.name {
            popover.appearance = target
        }
        langButton.applyAppearance()
    }

    /// 弹窗打开时立即激活并把窗口设为 key，确保点击菜单栏展开后鼠标焦点立即可用（无需先点一下激活）
    func focusWindow() {
        let apply = { [weak self] in
            guard let self, self.popover.isShown else { return }
            NSApp.activate()
            self.container.window?.makeKey()
        }
        apply()
        DispatchQueue.main.async(execute: apply)
    }

    private func installKeyMonitor() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.popover.isShown else { return event }
            if event.keyCode == 53 { // Esc
                self.popover.performClose(nil)
                return nil
            }
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            guard flags.isEmpty || flags == .command else { return event }
            if flags == .command, event.charactersIgnoringModifiers == "," {
                self.select(4)
                return nil
            }
            if let ch = event.charactersIgnoringModifiers, let num = Int(ch), num >= 1, num <= self.visibleTabs.count {
                self.select(self.visibleTabs[num - 1])
                return nil
            }
            return event
        }
    }

    // MARK: 搭骨架（只跑一次）

    private func assembleOnce() {
        root.wantsLayer = true

        let header = NSView()
        header.translatesAutoresizingMaskIntoConstraints = false
        header.heightAnchor.constraint(equalToConstant: 34).isActive = true
        headerTitle.translatesAutoresizingMaskIntoConstraints = false
        headerIcon.translatesAutoresizingMaskIntoConstraints = false

        langButton.target = self
        langButton.action = #selector(cycleLang)
        langButton.toolTip = "切换语言 / Switch language"
        langButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 28).isActive = true
        langButton.heightAnchor.constraint(equalToConstant: 20).isActive = true
        refreshLangButton()

        root.onAppearanceChange = { [weak self] in
            self?.langButton.applyAppearance()
        }

        let head = hstack([headerIcon, headerTitle, spacer(), langButton], spacing: 6)
        header.addSubview(head)
        head.pin(to: header, insets: .init(top: 3, left: D.pad, bottom: 0, right: D.pad))

        tabBar = TabBar(items: zip(symbols, titles).map { TabBar.Item(symbol: $0.0, title: $0.1) })
        tabBar.onSelect = { [weak self] i in
            guard let self, self.visibleTabs.indices.contains(i) else { return }
            self.show(self.visibleTabs[i])
        }
        // 顶部通栏导航区（底色 + 通栏细分割线），固定锚定在顶部，高度过渡期间绝不位移
        let tabWrap = FlippedView()
        tabWrap.translatesAutoresizingMaskIntoConstraints = false
        tabWrap.addSubview(tabBar)
        tabBar.pin(to: tabWrap, insets: .init(top: 2, left: D.pad, bottom: 9, right: D.pad))

        let chromeStack = vstack([header, tabWrap], spacing: 0)
        topChrome.addSubview(chromeStack)
        chromeStack.pin(to: topChrome)
        header.widthAnchor.constraint(equalTo: chromeStack.widthAnchor).isActive = true
        tabWrap.widthAnchor.constraint(equalTo: chromeStack.widthAnchor).isActive = true

        // panelHost 紧贴 topChrome 底部并自然跟随 container 底边裁剪，不设强约束高度，避免过渡帧冲突跳动
        panelHost.translatesAutoresizingMaskIntoConstraints = false
        panelHost.wantsLayer = true
        panelHost.layer?.masksToBounds = true

        root.addSubview(topChrome)
        root.addSubview(panelHost)
        NSLayoutConstraint.activate([
            topChrome.topAnchor.constraint(equalTo: root.topAnchor),
            topChrome.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            topChrome.trailingAnchor.constraint(equalTo: root.trailingAnchor),

            panelHost.topAnchor.constraint(equalTo: topChrome.bottomAnchor),
            panelHost.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            panelHost.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            panelHost.bottomAnchor.constraint(equalTo: root.bottomAnchor),
        ])

        container.addSubview(root)
        root.pin(to: container)
    }

    /// 重建面板（语言变了或台式机/笔记本形态切换时调用）
    func rebuildPanels() {
        panels.forEach { $0.removeFromSuperview() }
        panelHeightConstraints.removeAll()

        let nowPanel = NowPanel()
        nowPanel.onTapAdapter = { [weak self] in
            guard let self, self.visibleTabs.contains(3) else { return }
            self.select(3)
        }
        panels = [nowPanel, MonitorPanel(), HistoryPanel(), AdapterPanel(), SettingsPanel(hasBattery: hasBattery)]

        for (i, p) in panels.enumerated() {
            p.translatesAutoresizingMaskIntoConstraints = false
            p.wantsLayer = true
            p.layer?.masksToBounds = true
            p.isHidden = (i != current)
            panelHost.addSubview(p)
            let hc = p.heightAnchor.constraint(equalToConstant: p.preferredHeight)
            panelHeightConstraints.append(hc)
            NSLayoutConstraint.activate([
                p.leadingAnchor.constraint(equalTo: panelHost.leadingAnchor),
                p.trailingAnchor.constraint(equalTo: panelHost.trailingAnchor),
                p.topAnchor.constraint(equalTo: panelHost.topAnchor),
                hc,
            ])
            p.onHeightChange = { [weak self] in
                self?.syncPanelHeight(at: i)
            }
        }
    }

    private func syncPanelHeight(at idx: Int, animated: Bool = true) {
        guard panels.indices.contains(idx), panelHeightConstraints.indices.contains(idx) else { return }
        let h = panels[idx].preferredHeight
        if abs(panelHeightConstraints[idx].constant - h) > 0.5 {
            panelHeightConstraints[idx].constant = h
        }
        guard idx == current, !suppressingHeightSync else { return }
        applyCurrentSize(animated: animated)
    }

    private func applyCurrentSize(animated: Bool) {
        guard panels.indices.contains(current) else { return }
        let size = sizeFor(current)
        let sizeChanged = abs(popover.contentSize.width - size.width) > 0.5
            || abs(popover.contentSize.height - size.height) > 0.5

        if popover.isShown {
            // 弹窗已展示时只更新 popover.contentSize，绝不抢先改 container.frame.size 破坏原位动画
            if sizeChanged {
                let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
                if animated && !reduce {
                    NSAnimationContext.runAnimationGroup { ctx in
                        ctx.duration = 0.22
                        ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                        ctx.allowsImplicitAnimation = true
                        popover.contentSize = size
                    }
                } else {
                    popover.contentSize = size
                }
            }
        } else {
            if abs(container.frame.width - size.width) > 0.5 || abs(container.frame.height - size.height) > 0.5 {
                container.frame.size = size
            }
            if sizeChanged {
                popover.contentSize = size
            }
        }
        onSizeChange?(size)
    }

    private func sizeFor(_ idx: Int) -> NSSize {
        NSSize(width: D.width, height: 34 + 51 + panels[idx].preferredHeight)
    }

    // MARK: 切面板与刷新

    func select(_ idx: Int) { show(idx) }

    func setHasBattery(_ v: Bool) {
        guard v != hasBattery else { return }
        hasBattery = v
        visibleTabs = v ? [0, 1, 2, 3, 4] : [0, 1, 4]
        tabBar.setItems(visibleTabs.map { TabBar.Item(symbol: symbols[$0], title: titles[$0]) })
        let target = visibleTabs.contains(current) ? current : 0
        current = target
        rebuildPanels()
        show(target, forceRefresh: true)
    }

    var panelCount: Int { panels.count }
    func panelsHeight(_ i: Int) -> CGFloat { sizeFor(i).height }

    private func show(_ idx: Int, resizeOnly: Bool = false, forceRefresh: Bool = false) {
        guard panels.indices.contains(idx) else { return }
        let prev = current
        let isSwitching = !resizeOnly && !forceRefresh && prev != idx && panels.indices.contains(prev)
        if !resizeOnly && !forceRefresh && prev == idx && !panels[idx].isHidden {
            tabBar.highlight(visibleTabs.firstIndex(of: idx) ?? 0, animated: false)
            return
        }
        current = idx
        transitionToken += 1
        let token = transitionToken

        headerTitle.setText(titles[idx].v(Settings.shared.lang))
        headerIcon.setSymbol(symbols[idx])
        tabBar.highlight(visibleTabs.firstIndex(of: idx) ?? 0, animated: isSwitching && popover.isShown)
        if resizeOnly { tabBar.needsDisplay = true }

        // 先刷新目标面板内容与高度，再一次性触发过渡，避免双次缩放
        suppressingHeightSync = true
        if !resizeOnly {
            panels[idx].willAppear()
            if panels[idx].needsLiveRefresh, let t = lastTelemetry {
                panels[idx].refresh(telemetry: t)
            }
        }
        suppressingHeightSync = false

        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if isSwitching && popover.isShown && !reduce {
            let oldPanel = panels[prev]
            let newPanel = panels[idx]
            for (i, p) in panels.enumerated() where i != prev && i != idx {
                p.isHidden = true
                p.alphaValue = 1
            }
            newPanel.layer?.removeAllAnimations()
            oldPanel.layer?.removeAllAnimations()
            newPanel.isHidden = false
            newPanel.alphaValue = 0

            let dir: CGFloat = idx > prev ? 1 : -1
            let slide = CABasicAnimation(keyPath: "transform.translation.x")
            slide.fromValue = dir * 8
            slide.toValue = 0
            slide.duration = 0.20
            slide.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
            newPanel.layer?.add(slide, forKey: "tabSlide")

            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.12
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                oldPanel.animator().alphaValue = 0
            }, completionHandler: { [weak self, weak oldPanel] in
                guard let self, let oldPanel else { return }
                if self.current != prev {
                    oldPanel.isHidden = true
                    oldPanel.alphaValue = 1
                }
            })

            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.20
                ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                newPanel.animator().alphaValue = 1
            }, completionHandler: { [weak self, weak newPanel] in
                guard let self, let newPanel, self.transitionToken == token else { return }
                newPanel.alphaValue = 1
            })
        } else {
            for (i, p) in panels.enumerated() {
                p.layer?.removeAllAnimations()
                p.alphaValue = 1
                p.isHidden = i != idx
            }
        }

        syncPanelHeight(at: idx, animated: isSwitching && popover.isShown)
    }

    @objc private func cycleLang() {
        Settings.shared.lang = Settings.shared.lang.next
    }

    func refreshLangButton() {
        langButton.title = Settings.shared.lang.short
    }

    func rebuild() {
        refreshLangButton()
        tabBar.relabel()
        let idx = current
        transitionToken += 1
        rebuildPanels()
        show(idx, forceRefresh: true)
    }

    func refresh(telemetry: TelemetrySnapshot) {
        lastTelemetry = telemetry
        guard panels.indices.contains(current), panels[current].needsLiveRefresh else { return }
        panels[current].refresh(telemetry: telemetry)
        syncPanelHeight(at: current)
    }
}
