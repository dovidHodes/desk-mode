import AppKit
import CoreGraphics

struct StudioPanel {
    let id: CGDirectDisplayID
    let key: String
    let name: String

    static func connected() -> [StudioPanel] {
        NSScreen.screens.compactMap { screen -> StudioPanel? in
            let id = screen.displayNumber
            guard CGDisplayIsBuiltin(id) == 0, CGDisplayVendorNumber(id) == 1552,
                screen.localizedName.contains("Studio Display"),
                CGDisplayIsInMirrorSet(id) == 0,
                let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue()
            else { return nil }
            let key = CFUUIDCreateString(nil, uuid) as String
            return StudioPanel(id: id, key: key, name: screen.localizedName)
        }.sorted { CGDisplayBounds($0.id).minX < CGDisplayBounds($1.id).minX }
    }
}

// Use the hardware slider on each Apple display, never a software overlay.
final class PanelBrightness {
    static let shared = PanelBrightness()
    private let module = dlopen(
        "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW)
    typealias Read = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    typealias Write = @convention(c) (UInt32, Float) -> Int32
    typealias GetAuto = @convention(c) (UInt32, UnsafeMutablePointer<Bool>) -> Int32
    typealias SetAuto = @convention(c) (UInt32, Bool) -> Int32

    private func symbol<T>(_ name: String, _ type: T.Type) -> T? {
        guard let module, let fn = dlsym(module, "DisplayServices" + name) else { return nil }
        return unsafeBitCast(fn, to: type)
    }
    private lazy var read = symbol("GetBrightness", Read.self)
    private lazy var write = symbol("SetBrightness", Write.self)
    private lazy var getAuto = symbol("AmbientLightCompensationEnabled", GetAuto.self)
    private lazy var setAuto = symbol("EnableAmbientLightCompensation", SetAuto.self)

    func brightness(_ id: UInt32) -> Float? {
        var value: Float = -1
        guard read?(id, &value) == 0, value.isFinite, (0...1).contains(value) else { return nil }
        return value
    }
    func set(_ id: UInt32, to value: Float) -> Bool {
        (0...1).contains(value) && write?(id, value) == 0
    }
    func automatic(_ id: UInt32) -> Bool? {
        var enabled = false
        guard getAuto?(id, &enabled) == 0 else { return nil }
        return enabled
    }
    func setAutomatic(_ id: UInt32, _ enabled: Bool) -> Bool {
        setAuto?(id, enabled) == 0
    }
}

final class DisplayPair {
    let prefs: UserDefaults
    let hardware = PanelBrightness.shared
    private var panels: [StudioPanel] = []
    private var last: [Float] = []
    private var timer: Timer?
    private var paused = false
    private var pending: (destination: Int, target: Float, time: Double)?
    private var tolerance: Float = 0.001
    private var failures = 0
    private(set) var status = "Waiting for two Studio Displays"
    var enabled: Bool { prefs.bool(forKey: "linkStudioPair") }
    var matches: Bool {
        let keys = prefs.stringArray(forKey: "pairedScreens") ?? []
        return panels.count == 2 && Set(panels.map(\.key)) == Set(keys)
    }

    init(_ prefs: UserDefaults) { self.prefs = prefs }

    func start() {
        prefs.register(defaults: ["linkStudioPair": prefs.object(forKey: "pairedScreens") != nil])
        reconnect()
        let events = NSWorkspace.shared.notificationCenter
        for name in [
            NSWorkspace.screensDidSleepNotification, NSWorkspace.willSleepNotification,
            NSWorkspace.sessionDidResignActiveNotification,
        ] {
            events.addObserver(self, selector: #selector(sleep), name: name, object: nil)
        }
        for name in [
            NSWorkspace.screensDidWakeNotification, NSWorkspace.didWakeNotification,
            NSWorkspace.sessionDidBecomeActiveNotification,
        ] {
            events.addObserver(self, selector: #selector(wake), name: name, object: nil)
        }
        NotificationCenter.default.addObserver(
            self, selector: #selector(reconnect),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    @objc private func sleep() {
        paused = true
        timer?.invalidate()
        pending = nil
    }
    @objc private func wake() {
        paused = false
        reconnect()
    }
    @objc func reconnect() {
        timer?.invalidate()
        panels = StudioPanel.connected()
        pending = nil
        last = []
        if !enabled {
            status = "Brightness link off"
            return
        }
        guard panels.count == 2 else {
            status = "Waiting for two Studio Displays"
            return
        }
        if prefs.stringArray(forKey: "pairedScreens") == nil {
            prefs.set(panels.map(\.key), forKey: "pairedScreens")
        }
        guard matches else {
            status = "Different displays connected"
            return
        }
        guard !paused else { return }
        let watch = Timer(timeInterval: 0.45, repeats: true) { [weak self] _ in self?.check() }
        watch.tolerance = 0.07
        RunLoop.main.add(watch, forMode: .common)
        timer = watch
        check()
    }

    func toggle() {
        if enabled {
            timer?.invalidate()
            let saved = prefs.dictionary(forKey: "previousAuto") as? [String: Bool] ?? [:]
            for panel in panels where saved[panel.key] == true {
                _ = hardware.setAutomatic(panel.id, true)
            }
            prefs.removeObject(forKey: "previousAuto")
            prefs.removeObject(forKey: "pairedScreens")
        }
        prefs.set(!enabled, forKey: "linkStudioPair")
        reconnect()
    }

    func check() {
        guard enabled, !paused, matches else { return }
        guard let left = hardware.brightness(panels[0].id), let right = hardware.brightness(panels[1].id)
        else {
            status = "Waiting for brightness controls"
            last = []
            return
        }
        let reading = [left, right]
        if last.isEmpty {
            let auto = panels.map { hardware.automatic($0.id) }
            guard auto.allSatisfy({ $0 != nil }) else {
                status = "Check automatic brightness"
                return
            }
            if prefs.object(forKey: "previousAuto") == nil {
                prefs.set(
                    Dictionary(uniqueKeysWithValues: zip(panels.map(\.key), auto.map { $0! })),
                    forKey: "previousAuto")
            }
            for index in 0...1 where auto[index] == true {
                if !hardware.setAutomatic(panels[index].id, false) {
                    for i in 0..<index where auto[i] == true {
                        _ = hardware.setAutomatic(panels[i].id, true)
                    }
                    status = "Check automatic brightness"
                    return
                }
            }
            last = reading
        }
        let now = ProcessInfo.processInfo.systemUptime
        if let request = pending {
            let source = 1 - request.destination
            if abs(reading[source] - last[source]) <= tolerance
                && abs(reading[request.destination] - request.target) > tolerance
                && now - request.time < 0.8
            {
                return
            }
            pending = nil
        }
        let delta = [abs(left - last[0]), abs(right - last[1])]
        if abs(left - right) > tolerance {
            let source = delta[1] > delta[0] ? 1 : 0
            let dest = 1 - source
            if hardware.set(panels[dest].id, to: reading[source]) {
                pending = (dest, reading[source], now)
                status = "Linking brightness…"
            } else {
                status = "Check display brightness"
                failures += 1
                if failures > 3 { timer?.invalidate() }
                return
            }
        } else {
            failures = 0
            status = "Studio Displays · \(Int((left*100).rounded()))% brightness"
        }
        last = reading
    }
}
