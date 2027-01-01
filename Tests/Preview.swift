import AppKit
import ScreenCaptureKit
import SwiftUI

// Only render the app's own views. No desktop capture, helper queries or user defaults.
final class DesktopBackground: NSView {
    override func draw(_ dirtyRect: NSRect) {
        NSGradient(colors: [
            NSColor(srgbRed: 0.045, green: 0.095, blue: 0.27, alpha: 1),
            NSColor(srgbRed: 0.12, green: 0.28, blue: 0.59, alpha: 1),
            NSColor(srgbRed: 0.38, green: 0.37, blue: 0.73, alpha: 1),
            NSColor(srgbRed: 0.85, green: 0.59, blue: 0.72, alpha: 1),
        ])!.draw(in: bounds, angle: 24)
        if identifier?.rawValue == "menu" {
            NSColor.white.withAlphaComponent(0.13).setFill()
            NSRect(x: 0, y: bounds.maxY - 34, width: bounds.width, height: 34).fill()
        }
    }

    func place(_ control: Control, at x: CGFloat, _ y: CGFloat, radius: CGFloat) {
        let glass = clearGlass(control, radius: radius)
        glass.setFrameOrigin(NSPoint(x: x, y: y))
        addSubview(glass)
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.22)
        shadow.shadowOffset = .init(width: 0, height: -4)
        shadow.shadowBlurRadius = 12
        glass.shadow = shadow
    }
}

@main struct Preview {
    @MainActor static func capture(_ view: NSView, _ name: String) async throws {
        let frame = NSRect(origin: .zero, size: view.frame.size)
        let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.backgroundColor = .windowBackgroundColor
        view.wantsLayer = true
        window.contentView = view
        window.center()
        window.orderFrontRegardless()
        try await Task.sleep(for: .milliseconds(450))
        window.layoutIfNeeded()
        view.layoutSubtreeIfNeeded()
        let scope = try await SCShareableContent.currentProcess
        guard let fixture = scope.windows.first(where: { $0.windowID == window.windowNumber }) else {
            throw Problem("Preview window not ready")
        }
        let options = SCStreamConfiguration()
        options.width = Int(frame.width * 2)
        options.height = Int(frame.height * 2)
        options.showsCursor = false
        options.ignoreShadowsSingleWindow = true
        let shot = try await SCScreenshotManager.captureImage(
            contentFilter: SCContentFilter(desktopIndependentWindow: fixture), configuration: options)
        let image = NSBitmapImageRep(cgImage: shot)
        try image.representation(using: .png, properties: [:])!.write(
            to: URL(fileURLWithPath: "docs/\(name).png"))
        print("Captured", name, view.frame.size)
        window.orderOut(nil)
    }

    @MainActor static func main() async throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.appearance = NSAppearance(named: .aqua)
        let report = try JSONDecoder().decode(
            Report.self,
            from: Data(
                #"{"limit":80,"battery":80,"paused":true,"draining":false,"target":80,"behavior":"drain"}"#
                    .utf8))

        let desktop = DesktopBackground(frame: NSRect(x: 0, y: 0, width: 502, height: 224))
        let mini = Control(.mini)
        let square = Control(.square)
        mini.refresh(report, busy: false)
        square.refresh(report, busy: false)
        desktop.place(mini, at: 32, 86, radius: 26)
        desktop.place(square, at: 302, 28, radius: 36)
        try await capture(desktop, "widgets")

        let delegate = DeskMode()
        delegate.prepareBar()
        delegate.report = report
        delegate.update()
        let menu = DesktopBackground(frame: NSRect(x: 0, y: 0, width: 364, height: 148))
        menu.identifier = .init("menu")
        menu.appearance = NSAppearance(named: .darkAqua)
        if let button = delegate.item.button {
            // Isolate the app's own status item to keep other menu extras out of the screenshot.
            let image = button.bitmapImageRepForCachingDisplay(in: button.bounds)!
            button.cacheDisplay(in: button.bounds, to: image)
            let icon = NSImage(size: button.bounds.size)
            icon.addRepresentation(image)
            let view = NSImageView(frame: NSRect(x: 165, y: 114, width: 34, height: 34))
            view.image = icon
            menu.addSubview(view)
        }
        menu.place(delegate.bar, at: 32, 26, radius: 24)
        try await capture(menu, "menu-bar")
        NSStatusBar.system.removeStatusItem(delegate.item)

        let view = ChargeSettings(limit: ChargeLimit(80))
            .background(Color(nsColor: .windowBackgroundColor))
        let hosted = NSHostingView(rootView: view)
        hosted.setFrameSize(hosted.fittingSize)
        try await capture(hosted, "charging")
    }
}
