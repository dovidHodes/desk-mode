import AppKit
import ServiceManagement
import SwiftUI

enum Style: Int, CaseIterable {
    case hidden, square, mini
    var label: String {
        switch self {
        case .hidden: return "Menu Bar Only"
        case .square: return "Square Desktop Widget"
        case .mini: return "Mini Desktop Switch"
        }
    }
}

final class Control: NSView {
    let title = NSTextField(labelWithString: "Desk Mode")
    let detail = NSTextField(labelWithString: "50% limit")
    let toggle = GreenSwitch()
    let setup = NSButton(title: "Set Up", target: nil, action: nil)
    let icon = NSImageView()
    let style: Style

    init(_ style: Style) {
        self.style = style
        let size: NSSize
        switch style {
        case .hidden: size = NSSize(width: 268, height: 76)
        case .square: size = NSSize(width: 168, height: 168)
        case .mini: size = NSSize(width: 211, height: 52)
        }
        super.init(frame: NSRect(origin: .zero, size: size))
        let square = style == .square
        title.font = .systemFont(ofSize: square ? 42 : 16, weight: .semibold)
        detail.font = .systemFont(
            ofSize: style == .mini ? 14 : 13, weight: style == .mini ? .semibold : .regular)
        detail.textColor = style == .hidden ? .secondaryLabelColor : .labelColor
        icon.imageScaling = .scaleProportionallyUpOrDown
        toggle.setAccessibilityLabel("Use charge limit")
        setup.bezelStyle = .rounded
        for item in [title, detail, icon, toggle, setup] { addSubview(item) }
        switch style {
        case .hidden:
            icon.frame = NSRect(x: 16, y: 24, width: 30, height: 28)
            title.frame = NSRect(x: 57, y: 38, width: 138, height: 22)
            detail.frame = NSRect(x: 57, y: 17, width: 141, height: 19)
        case .square:
            icon.frame = NSRect(x: 51, y: 92, width: 66, height: 46)
            title.isHidden = true
            detail.alignment = .center
            title.frame = NSRect(x: 0, y: 89, width: 168, height: 54)
            detail.frame = NSRect(x: 0, y: 67, width: 168, height: 22)
        case .mini:
            title.isHidden = true
            icon.frame = NSRect(x: 16, y: 15, width: 27, height: 22)
            detail.frame = NSRect(x: 52, y: 15, width: 98, height: 22)
        }
        do {
            for label in [title, detail] {
                label.textColor = .white
                label.shadow = NSShadow()
                label.shadow?.shadowBlurRadius = 3
                label.shadow?.shadowColor = NSColor.black.withAlphaComponent(0.28)
                label.shadow?.shadowOffset = NSSize(width: 0, height: -1)
            }
            icon.contentTintColor = .white
            if style == .hidden {
                detail.textColor = .white.withAlphaComponent(0.83)
                detail.font = .systemFont(ofSize: 14, weight: .regular)
            } else {
                detail.font = .systemFont(ofSize: square ? 15 : 14, weight: square ? .medium : .semibold)
            }
        }
        refresh(nil, busy: false)
    }

    required init?(coder: NSCoder) { fatalError() }
    override var mouseDownCanMoveWindow: Bool { true }

    override func mouseDown(with event: NSEvent) {
        if style != .hidden { window?.performDrag(with: event) }
    }

    override func draw(_ dirtyRect: NSRect) {
        let radius: CGFloat = style == .mini ? bounds.height / 2 : (style == .square ? 36 : 24)
        let outline = NSBezierPath(
            roundedRect: bounds.insetBy(dx: 0.6, dy: 0.6),
            xRadius: radius, yRadius: radius)
        NSGraphicsContext.saveGraphicsState()
        outline.addClip()
        NSGradient(colors: [
            .white.withAlphaComponent(0.055), .clear,
            NSColor.black.withAlphaComponent(0.028),
        ])?.draw(in: bounds, angle: -82)
        // Bright lip and a feathered inside edge around the native glass.
        for (inset, alpha) in [(1.4, 0.21), (2.3, 0.09), (3.5, 0.045)] {
            let edge = NSBezierPath(
                roundedRect: bounds.insetBy(dx: inset, dy: inset),
                xRadius: radius - inset, yRadius: radius - inset)
            edge.lineWidth = 1
            NSColor.white.withAlphaComponent(alpha).setStroke()
            edge.stroke()
        }
        outline.lineWidth = 1.5
        NSColor.white.withAlphaComponent(0.60).setStroke()
        outline.stroke()
        NSGraphicsContext.restoreGraphicsState()
    }

    func refresh(_ report: Report?, busy: Bool) {
        let active = report?.capped == true
        let target = report?.limit ?? 50
        title.stringValue = "Desk Mode"
        let mode = active ? "Limit to \(target)%" : "Full charge"
        detail.stringValue = report == nil ? "Desk Mode" : mode
        if style == .hidden {
            if report != nil {
                detail.stringValue = active ? "\(target)% limit" : "Full charge"
            } else {
                detail.stringValue =
                    busy ? "Checking…" : (Helper.installed ? "Service offline" : "Needs setup")
            }
        }
        toggle.setAccessibilityLabel("Desk Mode, \(report?.target ?? 50) percent limit")
        icon.image = deskSymbol(width: style == .square ? 66 : (style == .hidden ? 30 : 27))
        if !busy { toggle.apply(active) }
        toggle.isEnabled = !busy && report != nil
        toggle.isHidden = report == nil
        setup.isHidden = report != nil
        setup.isEnabled = !busy
        setup.title = Helper.installed ? "Retry" : "Set Up"
        for button in [toggle as NSControl, setup as NSControl] {
            button.sizeToFit()
            let center =
                style == .square
                ? NSPoint(x: 84, y: 38)
                : NSPoint(x: bounds.width - (style == .mini ? 38 : 78), y: bounds.midY)
            button.setFrameOrigin(
                NSPoint(
                    x: round(center.x - button.frame.width / 2),
                    y: round(center.y - button.frame.height / 2)))
        }
        toolTip = report.map {
            let state =
                $0.draining == true ? "Using battery" : ($0.paused ? "Charging paused" : "Charging allowed")
            return "Battery \($0.battery)% · Target \($0.limit)% · \(state)"
        }
    }
}

@MainActor final class DeskMode: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    let pair = DisplayPair(.standard)
    let popover = GlassMenu()
    let bar = Control(.hidden)
    private var chargeWindow: NSWindow?
    private var chargeLimit: ChargeLimit?
    private var waitingToShowLimit = false
    var panels: [WidgetWindow] = []
    var revealTimer: Timer?
    var pinned: Bool { prefs.bool(forKey: "pinned") }
    let prefs = UserDefaults.standard
    var report: Report?
    var working = false
    var errorText: String?
    var style: Style { Style(rawValue: prefs.integer(forKey: "style")) ?? .mini }

    func applicationDidFinishLaunching(_ notification: Notification) {
        prefs.register(defaults: ["style": Style.mini.rawValue])
        if !prefs.bool(forKey: "miniGlassV2") {
            prefs.set(Style.mini.rawValue, forKey: "style")
            prefs.set(true, forKey: "miniGlassV2")
        }
        pair.start()
        item.button?.target = self
        item.button?.action = #selector(click)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        prepareBar()
        popover.embed(bar)
        connect(bar)
        drawWidget()
        update()
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(refresh),
            name: NSWorkspace.didWakeNotification, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(drawWidget),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        .tolerance = 1
        if prefs.bool(forKey: "startDeskModeOnce") == false && Helper.installed {
            if SMAppService.mainApp.status == .notRegistered { loginItem() }
            prefs.set(true, forKey: "startDeskModeOnce")
        }
        if !Helper.installed {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                if !self.prefs.bool(forKey: "localSetupShown") {
                    self.prefs.set(true, forKey: "localSetupShown")
                    self.setup()
                } else {
                    self.show()
                }
            }
        } else {
            refresh()
        }
    }

    func prepareBar() {
        let settings = NSButton(
            image: NSImage(systemSymbolName: "gearshape", accessibilityDescription: "Charge limit")!,
            target: self, action: #selector(openCharging))
        settings.isBordered = false
        settings.contentTintColor = .white
        settings.toolTip = "Charge limit"
        bar.setFrameSize(NSSize(width: 300, height: 76))
        settings.frame = NSRect(x: 258, y: 24, width: 28, height: 28)
        bar.addSubview(settings)
    }

    func connect(_ control: Control) {
        control.toggle.target = self
        control.toggle.action = #selector(toggle)
        control.setup.target = self
        control.setup.action = #selector(setup)
        control.menu = options()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        reveal()
        show()
        return true
    }

    @objc func drawWidget() {
        for panel in panels {
            panel.delegate = nil
            panel.orderOut(nil)
        }
        panels.removeAll()
        guard style != .hidden else { return }
        let screens = NSScreen.screens
        let saved = prefs.string(forKey: "widgetDisplay")
        if let screen = screens.first(where: { $0.identifier == saved }) ?? screens.first(where: {
            !$0.builtIn
        }) ?? screens.first {
            let panel = WidgetWindow(style: style, screen: screen, prefs: prefs)
            connect(panel.control)
            panels.append(panel)
            panel.delegate = self
        }
        update()
        reveal()
    }

    @objc func reveal() {
        if style == .hidden {
            prefs.set(Style.mini.rawValue, forKey: "style")
            drawWidget()
            return
        }
        for panel in panels {
            panel.level = .floating
            panel.orderFrontRegardless()
        }
        revealTimer?.invalidate()
        if !pinned {
            revealTimer = Timer.scheduledTimer(withTimeInterval: 45, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated {
                    for panel in self?.panels ?? [] {
                        panel.level = NSWindow.Level(rawValue: NSWindow.Level.normal.rawValue - 1)
                        panel.orderFrontRegardless()
                    }
                }
            }
        }
    }

    @objc func pin() {
        prefs.set(!pinned, forKey: "pinned")
        reveal()
        update()
    }

    func windowDidMove(_ notification: Notification) {
        guard let panel = notification.object as? WidgetWindow, panel.isVisible else { return }
        guard let screen = panel.screen else { return }
        prefs.set(screen.identifier, forKey: "widgetDisplay")
        prefs.set(
            NSStringFromPoint(panel.frame.origin), forKey: "widget-\(screen.identifier)-\(style.rawValue)")
    }

    func update() {
        for control in [bar] + panels.map({ $0.control }) { control.refresh(report, busy: working) }
        let image =
            errorText != nil && report == nil
            ? NSImage(systemSymbolName: "exclamationmark.circle", accessibilityDescription: "Desk Mode")
            : deskSymbol(width: 26)
        item.length = 34
        image?.isTemplate = true
        item.button?.image = image
        item.button?.toolTip = errorText ?? bar.toolTip ?? "Set up Desk Mode"
        item.button?.setAccessibilityLabel("Desk Mode")
        item.button?.setAccessibilityValue(item.button?.toolTip ?? "")
        bar.menu = options()
        for panel in panels { panel.control.menu = options() }
    }

    func show() {
        guard let button = item.button else { return }
        popover.show(under: button)
        refresh()
    }

    @objc func click() {
        if NSApp.currentEvent?.type == .rightMouseUp
            || NSApp.currentEvent?.modifierFlags.contains(.control) == true
        {
            popover.performClose(nil)
            item.menu = options()
            item.button?.performClick(nil)
            item.menu = nil
        } else if popover.isShown {
            popover.performClose(nil)
        } else {
            show()
        }
    }

    func options() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        let config = menu.addItem(
            withTitle: "Charge Limit…", action: #selector(openCharging), keyEquivalent: ",")
        config.isEnabled = !working
        if let report, report.behavior != nil, FileManager.default.fileExists(atPath: ModeFile.url.path),
            let modes = try? ModeFile.load()
        {
            for mode in modes {
                let option = menu.addItem(
                    withTitle: "\(mode.name) · \(mode.limit)%", action: #selector(selectMode),
                    keyEquivalent: "")
                option.representedObject = mode
                option.state =
                    mode.limit == report.limit
                        && (mode.behavior == .full || mode.behavior == report.behavior) ? .on : .off
                option.isEnabled = !working && option.state == .off
            }
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Show Desktop Widget", action: #selector(reveal), keyEquivalent: "")
        let pinItem = menu.addItem(
            withTitle: "Keep Widget in Front", action: #selector(pin), keyEquivalent: "")
        pinItem.state = pinned ? .on : .off
        pinItem.isEnabled = style != .hidden
        menu.addItem(.separator())
        for choice in Style.allCases {
            let option = menu.addItem(withTitle: choice.label, action: #selector(choose), keyEquivalent: "")
            option.target = self
            option.tag = choice.rawValue
            option.state = style == choice ? .on : .off
        }
        menu.addItem(.separator())
        let link = menu.addItem(
            withTitle: "Link Studio Display Brightness", action: #selector(linkPanels), keyEquivalent: "")
        link.state = pair.enabled ? .on : .off
        let pairInfo = menu.addItem(withTitle: pair.status, action: nil, keyEquivalent: "")
        pairInfo.isEnabled = false
        menu.addItem(.separator())
        let login = menu.addItem(
            withTitle: "Open at Login", action: #selector(loginItem), keyEquivalent: "")
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        let battery = menu.addItem(
            withTitle: "Battery Settings…", action: #selector(settings), keyEquivalent: "")
        battery.target = self
        if Helper.installed {
            if let reading = report {
                let state =
                    reading.draining == true
                    ? "Using battery" : (reading.paused ? "Charging paused" : "Charging allowed")
                let status = menu.addItem(
                    withTitle: "Battery \(reading.battery)% · \(state)", action: nil, keyEquivalent: "")
                status.isEnabled = false
                if reading.behavior == nil {
                    menu.addItem(
                        withTitle: "Update Charging Service…", action: #selector(upgrade), keyEquivalent: ""
                    )
                }
            }
            let remove = menu.addItem(
                withTitle: "Remove Charging Helper…", action: #selector(remove), keyEquivalent: "")
            remove.isEnabled = !working
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Desk Mode", action: #selector(quit), keyEquivalent: "q")
        for i in menu.items where !i.isSeparatorItem { i.target = self }
        return menu
    }

    @objc func linkPanels() {
        pair.toggle()
        update()
    }

    @objc func choose(_ sender: NSMenuItem) {
        prefs.set(sender.tag, forKey: "style")
        drawWidget()
        update()
    }

    @objc func settings() {
        NSWorkspace.shared.open(
            URL(string: "x-apple.systempreferences:com.apple.Battery-Settings.extension")!)
    }

    @objc func loginItem() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
            if SMAppService.mainApp.status == .requiresApproval {
                SMAppService.openSystemSettingsLoginItems()
            }
        } catch { alert("Check Login Items", error.localizedDescription) }
    }

    @discardableResult
    func alert(_ title: String, _ body: String, _ action: String = "OK") -> Bool {
        popover.performClose(nil)
        let dialog = NSAlert()
        dialog.messageText = title
        dialog.informativeText = body
        dialog.addButton(withTitle: action)
        if action != "OK" { dialog.addButton(withTitle: "Cancel") }
        NSApp.activate(ignoringOtherApps: true)
        return dialog.runModal() == .alertFirstButtonReturn
    }

    func perform(_ task: @escaping () throws -> Report, showError: Bool, installedNow: Bool = false) {
        guard !working else { return }
        working = true
        update()
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result { try task() }
            DispatchQueue.main.async {
                self.working = false
                defer {
                    if self.waitingToShowLimit {
                        self.waitingToShowLimit = false
                        self.openCharging()
                    }
                }
                self.errorText = nil
                switch result {
                case .success(let response):
                    self.report = response
                    self.chargeLimit?.confirm(response.limit)
                    if installedNow {
                        if SMAppService.mainApp.status == .notRegistered { self.loginItem() }
                        if self.chargeWindow?.isVisible != true { self.show() }
                    }
                case .failure(let error):
                    self.chargeLimit?.cancelChange()
                    if error.localizedDescription.contains("(-128)") {
                        self.update()
                        return
                    }
                    if !showError { self.report = nil }
                    self.errorText = error.localizedDescription
                    if showError { self.alert("Couldn’t verify charging", error.localizedDescription) }
                }
                self.update()
            }
        }
    }

    @objc func refresh() {
        if Helper.installed && !(chargeWindow?.isVisible ?? false) {
            perform(Helper.read, showError: false)
        }
    }

    @objc func selectMode(_ sender: NSMenuItem) {
        if let mode = sender.representedObject as? ChargeMode { applyMode(mode) }
    }

    @objc func openCharging() {
        popover.performClose(nil)
        if working {
            waitingToShowLimit = true
            return
        }
        if let window = chargeWindow, window.isVisible {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            return
        }
        let limit = ChargeLimit(report?.limit ?? 100)
        limit.apply = { [weak self] percent in
            self?.applyMode(ChargeMode.forSlider(percent), fromSlider: true)
        }
        chargeLimit = limit
        let window = NSWindow(
            contentViewController: NSHostingController(rootView: ChargeSettings(limit: limit)))
        window.styleMask = [.titled, .closable]
        window.title = "Desk Mode"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        chargeWindow = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        if let window = notification.object as? NSWindow, window === chargeWindow {
            chargeLimit?.commit()
        }
    }

    private func applyMode(_ mode: ChargeMode, fromSlider: Bool = false) {
        guard !working, mode.isValid else {
            chargeLimit?.cancelChange()
            return
        }
        let install = !Helper.installed
        let upgrade = !install && report?.behavior == nil && mode.behavior != .full
        if install && !confirmSetup(mode) {
            chargeLimit?.cancelChange()
            return
        }
        if upgrade
            && !alert(
                "Update the charging service?",
                "To set a \(mode.limit)% limit, approve the one-time service update in macOS.", "Update")
        {
            chargeLimit?.cancelChange()
            return
        }
        if !fromSlider { chargeLimit?.cancelChange() }
        perform(
            {
                if install { return try Helper.install(mode) }
                if upgrade { _ = try Helper.updateController() }
                return try Helper.change(mode)
            }, showError: true, installedNow: install)
    }

    private func confirmSetup(_ mode: ChargeMode) -> Bool {
        alert(
            "Install the charging service?",
            "Desk Mode will install a background service with administrator approval. It stays active after you quit. With the lid open, the Mac can use battery power to reach your chosen limit of \(mode.limit)%.",
            "Install & Apply")
    }

    @objc func upgrade() {
        guard !working, report?.behavior == nil else { return }
        guard
            alert(
                "Update the charging service?",
                "Approve this one-time update to use custom limits. Your current toggle setting will be kept.",
                "Update")
        else { return }
        perform(Helper.updateController, showError: true)
    }

    @objc func setup() {
        guard !working else { return }
        if Helper.installed {
            perform(Helper.read, showError: true)
            return
        }
        applyMode(ChargeMode.presets[0])
    }

    @objc func toggle(_ sender: GreenSwitch) {
        guard let current = report else {
            update()
            return
        }
        guard !working else {
            update()
            return
        }
        let enable = !current.capped
        for view in [bar] + panels.map({ $0.control }) { view.toggle.apply(enable) }
        perform({ try Helper.switchLimit(enable) }, showError: true)
    }

    @objc func remove() {
        guard
            alert(
                "Remove the charging helper?",
                "This stops the local service, removes Desk Mode’s charge limit and quits Desk Mode.",
                "Remove")
        else { return }
        do {
            try Helper.remove()
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            NSApp.terminate(nil)
        } catch {
            alert("Check helper removal", error.localizedDescription)
            refresh()
        }
    }

    @objc func quit() {
        if working { return }
        if let r = report, r.capped {
            guard
                alert(
                    "Keep the \(r.limit)% limit?",
                    "The helper will keep managing charging after you quit. Reopen Desk Mode to change it.",
                    "Keep Limit & Quit")
            else { return }
        }
        NSApp.terminate(nil)
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = DeskMode()
    app.delegate = delegate
    withExtendedLifetime(delegate) { app.run() }
}
