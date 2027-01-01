import AppKit
import SwiftUI

// Use the actual settings view, with fixture data and no hardware callbacks.
@main struct Preview {
    @MainActor static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.appearance = NSAppearance(named: .aqua)
        let report = try JSONDecoder().decode(
            Report.self,
            from: Data(
                #"{"limit":80,"battery":80,"paused":true,"draining":false,"target":80,"behavior":"hold"}"#
                    .utf8))
        let control = ChargeSettings(
            report: report, modes: ChargeMode.presets,
            warning: nil, apply: { _ in fatalError("Preview cannot make changes") }, edit: {}
        ).background(Color(nsColor: .windowBackgroundColor))
        let hosted = NSHostingView(rootView: control)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: hosted.fittingSize),
            styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = hosted
        window.backgroundColor = .windowBackgroundColor
        window.orderFrontRegardless()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.35))
        window.layoutIfNeeded()
        hosted.layoutSubtreeIfNeeded()
        let size = hosted.bounds
        precondition(size.width > 400 && size.height > 280)
        let image = hosted.bitmapImageRepForCachingDisplay(in: size)!
        hosted.cacheDisplay(in: size, to: image)
        try image.representation(using: .png, properties: [:])!.write(
            to: URL(fileURLWithPath: "docs/charging.png"))
        window.orderOut(nil)
        print("Rendered charging controls at", size.size)
    }
}
