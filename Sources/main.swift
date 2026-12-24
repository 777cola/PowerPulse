import AppKit
import Foundation
import ServiceManagement

// MARK: - 应用生命周期编排（薄入口：连接 Sampler、StatusBarController 与 PopoverController）

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusBar: StatusBarController!
    // 懒加载 PopoverController：过早在 applicationDidFinishLaunching 前建 NSPopover 会让状态栏窗口高度变 0
    private var _popover: PopoverController?
    private var popover: PopoverController {
        if _popover == nil {
            let pc = PopoverController()
            pc.setHasBattery(hasBattery)
            _popover = pc
        }
        return _popover!
    }

    private var hasBattery = true
    private var hasSampled = false
    private var lastTelemetry = TelemetrySnapshot()
    private let watcher = PowerSourceWatcher()
    private var eventMonitor: Any?
    private var napActivity: NSObjectProtocol?
    private var ncObservers: [NSObjectProtocol] = []
    private var wsObservers: [NSObjectProtocol] = []
    private var appAppearanceObs: NSKeyValueObservation?
    private var lastAppAppearanceName: NSAppearance.Name?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let skip = Set((CommandLine.arguments.first(where: { $0.hasPrefix("--skip=") })?
            .replacingOccurrences(of: "--skip=", with: "") ?? "").split(separator: ",").map(String.init))

        if !skip.contains("history") {
            HistoryStore.shared.open()
            HistoryStore.shared.prune(days: Settings.shared.retentionDays)
            HistoryStore.shared.checkpoint()
        }
        if !skip.contains("notifier") { Notifier.shared.setUp() }

        setupStatusBar()
        setupGlobalClickMonitor()

        if !skip.contains("watcher") {
            watcher.onChange = { Sampler.shared.refreshNow() }
            watcher.start()
        }

        Sampler.shared.onTelemetry = { [weak self] telemetry in
            self?.handleTelemetry(telemetry)
        }
        LoginItem.repairIfNeeded()
        if !skip.contains("sampler") {
            Sampler.shared.start(interval: Settings.shared.interval)
        }

        // 防止菜单栏 App 长时间无窗口被 App Nap 压低采样频率（GitHub Issue #1）
        napActivity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep,
            reason: "每秒采样电源功率"
        )
        observeSystemLifecycle()

        if !Settings.shared.onboarded, !skip.contains("loginitem") {
            Settings.shared.onboarded = true
            _ = LoginItem.set(true)
        }

        runDebugHooksIfRequested()
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let m = eventMonitor {
            NSEvent.removeMonitor(m)
            eventMonitor = nil
        }
        ncObservers.forEach { NotificationCenter.default.removeObserver($0) }
        ncObservers.removeAll()
        let wsNC = NSWorkspace.shared.notificationCenter
        wsObservers.forEach { wsNC.removeObserver($0) }
        wsObservers.removeAll()
        appAppearanceObs?.invalidate()
        appAppearanceObs = nil
        watcher.stop()
        Sampler.shared.stop()
        if let act = napActivity {
            ProcessInfo.processInfo.endActivity(act)
            napActivity = nil
        }
        HistoryStore.shared.checkpointSync()
    }

    // MARK: 装配与事件路由

    private func setupStatusBar() {
        statusBar = StatusBarController()
        statusBar.onTogglePopover = { [weak self] in self?.togglePopover() }
        statusBar.onOpenTab = { [weak self] idx in self?.open(at: idx) }
        statusBar.onClosePopover = { [weak self] in
            if self?._popover?.popover.isShown == true {
                self?._popover?.popover.performClose(nil)
            }
        }
        statusBar.onQuit = { NSApp.terminate(nil) }
    }

    private func setupGlobalClickMonitor() {
        eventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self, self._popover?.popover.isShown == true else { return }
            self._popover?.popover.performClose(nil)
        }
    }

    private func observeSystemLifecycle() {
        let wsNC = NSWorkspace.shared.notificationCenter
        wsObservers.append(wsNC.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
            Sampler.shared.wake()
        })
        wsObservers.append(wsNC.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
            Sampler.shared.setScreenAsleep(true)
            if let act = self?.napActivity {
                ProcessInfo.processInfo.endActivity(act)
                self?.napActivity = nil
            }
        })
        wsObservers.append(wsNC.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            if self?.napActivity == nil {
                self?.napActivity = ProcessInfo.processInfo.beginActivity(
                    options: .userInitiatedAllowingIdleSystemSleep,
                    reason: "每秒采样电源功率"
                )
            }
            Sampler.shared.setScreenAsleep(false)
        })

        ncObservers.append(NotificationCenter.default.addObserver(forName: .ppSettingsChanged, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            self._popover?.rebuild()
            if self.hasSampled {
                self._popover?.refresh(telemetry: self.lastTelemetry)
                self.statusBar.invalidateTitleCache()
                self.statusBar.update(telemetry: self.lastTelemetry)
            }
            self.statusBar.rebuildMenu(hasBattery: self.hasBattery)
        })
        ncObservers.append(NotificationCenter.default.addObserver(forName: .ppMenuBarChanged, object: nil, queue: .main) { [weak self] _ in
            guard let self, self.hasSampled else { return }
            self.statusBar.invalidateTitleCache()
            self.statusBar.update(telemetry: self.lastTelemetry)
        })

        // 仅监听 NSApp.effectiveAppearance（切系统深浅色时触发一次），绝不监听 button.effectiveAppearance
        lastAppAppearanceName = NSApp.effectiveAppearance.name
        appAppearanceObs = NSApp.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                let next = NSApp.effectiveAppearance.name
                guard next != self.lastAppAppearanceName else { return }
                self.lastAppAppearanceName = next
                self._popover?.syncAppearance()
                if self.hasSampled {
                    self.statusBar.invalidateTitleCache()
                    self.statusBar.update(telemetry: self.lastTelemetry)
                }
            }
        }
    }

    private func handleTelemetry(_ telemetry: TelemetrySnapshot) {
        let batteryChanged = (telemetry.power.hasBattery != hasBattery)
        hasSampled = true
        lastTelemetry = telemetry
        hasBattery = telemetry.power.hasBattery
        _popover?.setHasBattery(hasBattery)
        if batteryChanged { statusBar.rebuildMenu(hasBattery: hasBattery) }

        if telemetry.power.hasBattery {
            HistoryStore.shared.record(telemetry.power, adapter: telemetry.adapter)
        }
        WidgetBridge.push(telemetry.power, telemetry.adapter)
        Notifier.shared.evaluate(telemetry.power, adapter: telemetry.adapter, lang: Settings.shared.lang)

        statusBar.update(telemetry: telemetry)
        if _popover?.popover.isShown == true {
            _popover?.refresh(telemetry: telemetry)
        }
    }

    // MARK: 弹窗开关

    private func presentPopover(from button: NSStatusBarButton) {
        NSApp.activate()
        popover.popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.focusWindow()
    }

    private func togglePopover() {
        guard let button = statusBar.button else { return }
        if popover.popover.isShown {
            popover.popover.performClose(nil)
        } else {
            Sampler.shared.refreshNow()
            popover.syncAppearance()
            if hasSampled { popover.refresh(telemetry: lastTelemetry) }
            presentPopover(from: button)
        }
    }

    private func open(at idx: Int) {
        let target = popover.visibleTabs.contains(idx) ? idx : 0
        Sampler.shared.refreshNow()
        popover.syncAppearance()
        popover.select(target)
        if hasSampled { popover.refresh(telemetry: lastTelemetry) }
        guard let button = statusBar.button else { return }
        if !popover.popover.isShown {
            presentPopover(from: button)
        } else {
            popover.focusWindow()
        }
    }

    // MARK: 调试与压测钩子

    private func runDebugHooksIfRequested() {
        if let cyc = CommandLine.arguments.first(where: { $0.hasPrefix("--cycle=") }),
           let n = Int(cyc.replacingOccurrences(of: "--cycle=", with: "")) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                for i in 0..<n {
                    DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.30) {
                        self.togglePopover()
                        if i == n - 1 {
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                                let line = "done n=\(n) windows=\(NSApp.windows.count) subviews=\(self.popover.container.subviews.count) shown=\(self.popover.popover.isShown)\n"
                                try? line.write(toFile: "/tmp/pp_cycle.txt", atomically: true, encoding: .utf8)
                            }
                        }
                    }
                }
            }
        }

        if CommandLine.arguments.contains("--open-popover") {
            func snap(_ tag: String) {
                let w = statusBar.button?.window
                let line = "[\(tag)] shown=\(popover.popover.isShown) containerSubviews=\(popover.container.subviews.count) windows=\(NSApp.windows.count) win=\(w?.frame ?? .zero)\n"
                if let h = FileHandle(forWritingAtPath: "/tmp/pp_window.log") {
                    h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); h.closeFile()
                } else {
                    try? line.write(toFile: "/tmp/pp_window.log", atomically: true, encoding: .utf8)
                }
            }
            try? "".write(toFile: "/tmp/pp_window.log", atomically: true, encoding: .utf8)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { snap("before") }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                self.togglePopover()
                if let t = CommandLine.arguments.first(where: { $0.hasPrefix("--tab=") }),
                   let n = Int(t.replacingOccurrences(of: "--tab=", with: "")) {
                    self.popover.select(n)
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { snap("after-toggle") }
                for (i, lang) in [Lang.tw, .en, .zh].enumerated() {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0 + Double(i) * 0.6) {
                        Settings.shared.lang = lang
                    }
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 3.4) { snap("after-3-lang-switch") }
            }
        }
    }
}

// MARK: - CLI 与主入口

let app = NSApplication.shared

if CommandLine.arguments.contains("--derive-test") {
    SelfTest.runDeriveTests()
}
if CommandLine.arguments.contains("--widget-text") {
    SelfTest.runWidgetText()
}
if let arg = CommandLine.arguments.first(where: { $0.hasPrefix("--login=") }) {
    let mode = String(arg.dropFirst("--login=".count))
    switch mode {
    case "on":  print(LoginItem.set(true) ? "login=on" : "login=failed")
    case "off": print(LoginItem.set(false) ? "login=off" : "login=failed")
    default:    print("login=\(LoginItem.isOn ? "on" : "off") status=\(SMAppService.mainApp.status.rawValue)")
    }
    if mode != "status" { print("status=\(SMAppService.mainApp.status.rawValue)") }
    exit(0)
}
if let si = CommandLine.arguments.firstIndex(of: "--statusbar"), si + 1 < CommandLine.arguments.count {
    SelfTest.renderStatusBar(to: CommandLine.arguments[si + 1])
}
if CommandLine.arguments.contains("--smc-probe") {
    for line in SMCPower.probe() { print(line) }
    exit(0)
}
if CommandLine.arguments.contains("--export") {
    HistoryStore.shared.open()
    switch HistoryStore.shared.exportCSV() {
    case .ok(let u):     print("[export] ok \(u.path)")
    case .empty:         print("[export] empty")
    case .failed(let e): print("[export] failed \(e)")
    }
    exit(0)
}
if let idx = CommandLine.arguments.firstIndex(of: "--selftest"), idx + 1 < CommandLine.arguments.count {
    SelfTest.renderPanels(to: CommandLine.arguments[idx + 1])
}

let delegate = AppDelegate()
app.delegate = delegate
app.run()
