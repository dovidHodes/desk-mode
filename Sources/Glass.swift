import AppKit

// Draw the on-track explicitly so a user's system accent cannot turn it blue.
final class GreenSwitch: NSButton {
    private let track = CALayer()
    private let thumb = CALayer()
    private var previous: Bool?

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 48, height: 28))
        title = ""
        isBordered = false
        setButtonType(.toggle)
        setAccessibilityRole(.checkBox)
        setAccessibilitySubrole(.switch)
        wantsLayer = true
        track.frame = bounds
        track.cornerRadius = 14
        track.borderWidth = 0.6
        track.borderColor = NSColor.white.withAlphaComponent(0.25).cgColor
        thumb.backgroundColor = NSColor.white.cgColor
        thumb.cornerRadius = 12
        thumb.shadowColor = NSColor.black.cgColor
        thumb.shadowOpacity = 0.24
        thumb.shadowRadius = 1.5
        thumb.shadowOffset = CGSize(width: 0, height: -1)
        layer?.addSublayer(track)
        layer?.addSublayer(thumb)
        apply(false)
    }

    required init?(coder: NSCoder) { fatalError() }
    override func sizeToFit() { setFrameSize(NSSize(width: 48, height: 28)) }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func draw(_ dirtyRect: NSRect) {}
    override var mouseDownCanMoveWindow: Bool { false }

    func apply(_ on: Bool) {
        state = on ? .on : .off
        if previous == on { return }
        CATransaction.begin()
        CATransaction.setDisableActions(
            previous == nil || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        CATransaction.setAnimationDuration(0.18)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeInEaseOut))
        track.backgroundColor =
            (on
            ? NSColor(srgbRed: 0.20, green: 0.78, blue: 0.35, alpha: 1)
            : NSColor(white: 0.52, alpha: 0.68)).cgColor
        thumb.frame = CGRect(x: on ? 22 : 2, y: 2, width: 24, height: 24)
        CATransaction.commit()
        previous = on
        setAccessibilityValue(NSNumber(value: on))
    }
}

extension NSScreen {
    var displayNumber: CGDirectDisplayID {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }
    var identifier: String { String(displayNumber) }
    var builtIn: Bool { CGDisplayIsBuiltin(displayNumber) != 0 }
}

func clearGlass(_ control: Control, radius: CGFloat) -> NSGlassEffectView {
    let glass = NSGlassEffectView(frame: control.bounds)
    glass.appearance = NSAppearance(named: .darkAqua)
    glass.style = .clear
    glass.tintColor = nil
    glass.cornerRadius = radius
    glass.contentView = control
    return glass
}

final class GlassMenu: NSPanel {
    private var outside: Any?
    private var inside: Any?
    var isShown: Bool { isVisible }

    init() {
        super.init(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
            defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        level = .popUpMenu
        collectionBehavior = [.transient, .ignoresCycle, .fullScreenAuxiliary, .canJoinAllApplications]
    }
    func embed(_ view: Control) {
        setContentSize(view.frame.size)
        contentView = clearGlass(view, radius: 24)
        setAccessibilityLabel("Desk Mode charging menu")
    }
    func show(under button: NSStatusBarButton) {
        guard let screen = button.window?.screen ?? NSScreen.main else { return }
        let anchor =
            button.window?.convertToScreen(button.convert(button.bounds, to: nil))
            ?? NSRect(x: screen.visibleFrame.maxX - 160, y: screen.visibleFrame.maxY, width: 20, height: 20)
        let x = max(
            screen.frame.minX + 8, min(anchor.midX - frame.width / 2, screen.frame.maxX - frame.width - 8))
        setFrameOrigin(NSPoint(x: round(x), y: anchor.minY - frame.height - 6))
        orderFrontRegardless()
        if outside == nil {
            outside = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) {
                [weak self] _ in
                self?.performClose(nil)
            }
            inside = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown])
            { [weak self, weak button] e in
                if e.type == .keyDown && e.keyCode == 53 {
                    self?.performClose(nil)
                    return nil
                }
                if e.window !== self && e.window !== button?.window { self?.performClose(nil) }
                return e
            }
        }
    }
    override func performClose(_ sender: Any?) {
        if let outside {
            NSEvent.removeMonitor(outside)
            self.outside = nil
        }
        if let inside {
            NSEvent.removeMonitor(inside)
            self.inside = nil
        }
        orderOut(nil)
    }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class WidgetWindow: NSPanel {
    let control: Control
    let positionKey: String
    let screenID: String
    init(style: Style, screen: NSScreen, prefs: UserDefaults) {
        control = Control(style)
        screenID = screen.identifier
        positionKey = "widget-\(screenID)-\(style.rawValue)"
        let area = screen.visibleFrame
        let size = control.frame.size
        var origin = NSPoint(x: area.maxX - size.width - 28, y: area.maxY - size.height - 28)
        if let saved = prefs.string(forKey: positionKey) {
            let point = NSPointFromString(saved)
            if area.contains(NSRect(origin: point, size: size)) { origin = point }
        }
        super.init(
            contentRect: NSRect(origin: origin, size: size),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isMovableByWindowBackground = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        collectionBehavior = [
            .canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary, .canJoinAllApplications,
        ]
        contentView = clearGlass(control, radius: style == .mini ? size.height / 2 : 36)
        setFrame(NSRect(origin: origin, size: size), display: true)
        title = "Desk Mode · " + screen.localizedName
        setAccessibilityLabel("Desk Mode on " + screen.localizedName)
    }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
