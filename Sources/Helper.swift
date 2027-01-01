import Foundation

struct Report: Decodable {
    let limit: Int
    let battery: Int
    let paused: Bool
    let draining: Bool?
    let target: Int?
    let behavior: ChargeMode.Behavior?

    var capped: Bool { limit < 100 }

}

struct Problem: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

enum Helper {
    static let folder = "/Library/PrivilegedHelperTools/local.docklimit"
    static let plist = "/Library/LaunchDaemons/local.docklimit.plist"
    static var installed: Bool { FileManager.default.fileExists(atPath: plist) }
    static let bundled = Bundle.main.resourceURL!.appendingPathComponent("dockcharge").path

    static func run(_ path: String, _ args: [String], timeout: Double = 8) throws -> Data {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = args
        process.standardOutput = pipe
        process.standardError = pipe
        let done = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in done.signal() }
        try process.run()
        if done.wait(timeout: .now() + timeout) == .timedOut {
            process.terminate()
            throw Problem("Charging helper timed out. Check the background item in System Settings.")
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        guard process.terminationStatus == 0 else {
            let diagnostics = String(decoding: data, as: UTF8.self)
            throw Problem(
                diagnostics.isEmpty
                    ? "No response from the charging service." : String(diagnostics.prefix(420)))
        }
        return data
    }

    static func read() throws -> Report {
        try JSONDecoder().decode(Report.self, from: run(bundled, ["status"]))
    }

    static func change(_ mode: ChargeMode) throws -> Report {
        guard mode.isValid else { throw Problem("Choose a limit from 20% to 99%, or Full charge.") }
        let result = try JSONDecoder().decode(Report.self, from: run(bundled, mode.arguments))
        guard result.limit == mode.limit, mode.behavior == .full || result.behavior == mode.behavior else {
            throw Problem("The charging service could not confirm this mode.")
        }
        return result
    }

    static func switchLimit(_ enabled: Bool) throws -> Report {
        let result = try JSONDecoder().decode(Report.self, from: run(bundled, [enabled ? "on" : "off"]))
        guard result.capped == enabled else { throw Problem("Switch setting could not be verified.") }
        return result
    }

    static func authorize(_ script: String) throws {
        let escaped = script.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        _ = try run(
            "/usr/bin/osascript", ["-e", "do shell script \"\(escaped)\" with administrator privileges"],
            timeout: 180)
    }

    static func installationScript(_ mode: ChargeMode) throws -> String {
        guard mode.isValid else { throw Problem("Invalid initial charging mode.") }
        // Only validated, machine-generated values cross the admin boundary.
        let initial =
            mode.behavior == .full
            ? "d50n" : (mode.behavior == .drain ? "d" : "h") + String(mode.limit) + "y"
        let source = "'" + bundled.replacingOccurrences(of: "'", with: "'\\''") + "'"
        let script = """
            set -eu
            export PATH=/usr/bin:/bin:/usr/sbin:/sbin
            cd /
            d=\(folder)
            p=\(plist)
            for path in "$p" "$d" /Library/LaunchDaemons/cc.chlc.batt.plist /var/run/batt.sock /etc/batt.json; do
                if [ -e "$path" ] || [ -L "$path" ]; then
                    echo "Existing charging helper at $path. Check the installation before continuing." >&2
                    exit 1
                fi
            done
            umask 077
            mkdir -m 700 "$d"
            trap 'rm -f "$d/dockcharge" "$d/policy" "$d/service.plist"; rmdir "$d"' EXIT
            cat \(source) > "$d/dockcharge"
            echo '\(controllerSHA256)  '"$d/dockcharge" | shasum -a 256 -c -
            chmod 755 "$d/dockcharge"
            account=$(id -nu \(getuid()))
            chmod +a "user:$account allow search" "$d"
            "$d/dockcharge" probe
            printf %s '\(initial)' > "$d/policy"
            cat > "$d/service.plist" <<PLIST
            <?xml version="1.0" encoding="UTF-8"?>
            <plist version="1.0"><dict>
            <key>Label</key><string>local.docklimit</string>
            <key>KeepAlive</key><true/>
            <key>ProcessType</key><string>Interactive</string>
            <key>ProgramArguments</key><array>
            <string>$d/dockcharge</string><string>service</string><string>\(getuid())</string>
            </array></dict></plist>
            PLIST
            plutil -lint "$d/service.plist"
            chmod 644 "$d/service.plist"
            mv "$d/service.plist" "$p"
            if ! launchctl bootstrap system "$p"; then
                rm -f "$p"
                exit 1
            fi
            trap - EXIT
            """
        return script
    }

    static func install(_ mode: ChargeMode) throws -> Report {
        try authorize(installationScript(mode))
        for _ in 0..<15 {
            if let report = try? read() { return report }
            Thread.sleep(forTimeInterval: 0.35)
        }
        return try read()
    }

    static func updateController() throws -> Report {
        let source = "'" + bundled.replacingOccurrences(of: "'", with: "'\\''") + "'"
        try authorize(
            """
            set -eu
            export PATH=/usr/bin:/bin:/usr/sbin:/sbin
            cd /
            d=\(folder)
            p=\(plist)
            cd "$d"
            [ -f dockcharge ] && [ ! -L dockcharge ] || exit 1
            expected=$(shasum -a 256 dockcharge | cut -d ' ' -f 1)
            if [ "$expected" = "\(controllerSHA256)" ]; then exit 0; fi
            [ "$expected" = "8ee20ece4a357f20629435c06412025458cc276f0ec1a262ddaef002119e30df" ] || [ "$expected" = "bdde1cba7833ffa1a13bf6882f3a68dca1e2741e108675f588f16ac4b5bc8874" ] || { echo "Charging service has changed. Update stopped." >&2; exit 1; }
            [ "$(plutil -extract Label raw "$p")" = local.docklimit ] || exit 1
            umask 077
            cat \(source) > dockcharge.new
            trap 'rm -f dockcharge.new' EXIT
            echo '\(controllerSHA256)  dockcharge.new' | shasum -a 256 -c -
            chmod 755 dockcharge.new
            ./dockcharge.new probe
            cp -p dockcharge dockcharge.previous
            launchctl bootout system/local.docklimit
            for n in 1 2 3 4 5 6 7 8 9 10; do
                if [ ! -S control.sock ]; then break; fi
                sleep 0.3
            done
            if mv -f dockcharge.new dockcharge && launchctl bootstrap system "$p"; then
                for n in 1 2 3 4 5 6 7 8 9 10 11 12; do
                    if ./dockcharge status | grep -q '"behavior"'; then
                        rm -f dockcharge.previous
                        exit 0
                    fi
                    sleep 0.4
                done
                launchctl bootout system/local.docklimit || true
            fi
            mv -f dockcharge.previous dockcharge
            launchctl bootstrap system "$p"
            echo "The new controller could not start. Previous service restored." >&2
            exit 1
            """)
        return try read()
    }

    static func remove() throws {
        try authorize(
            """
            set -eu
            export PATH=/usr/bin:/bin:/usr/sbin:/sbin
            d=\(folder)
            p=\(plist)
            if /bin/launchctl print system/local.docklimit >/dev/null 2>&1; then
                "$d/dockcharge" off >/dev/null
                /bin/launchctl bootout system/local.docklimit
            fi
            /bin/rm -f "$p" "$d/dockcharge" "$d/full" "$d/policy" "$d/policy.new" "$d/control.sock"
            /bin/rmdir "$d"
            """)
    }
}
