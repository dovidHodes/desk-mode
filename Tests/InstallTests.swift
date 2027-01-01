import Foundation

@main
struct InstallTests {
    static func main() throws {
        // Generate the scripts; never execute the installer or ask for elevation.
        let modes = ChargeMode.presets + [ChargeMode(name: "Cafe's", limit: 61, behavior: .hold)]
        for (mode, expected) in zip(modes, ["d50y", "h80y", "d50n", "h61y"]) {
            let script = try Helper.installationScript(mode)
            precondition(script.contains("printf %s '\(expected)'"))
            precondition(script.contains(controllerSHA256))
            precondition(!script.contains("Cafe's"))
            let file = URL(fileURLWithPath: "build/installer-test.sh")
            try script.write(to: file, atomically: true, encoding: .utf8)
            _ = try Helper.run("/bin/sh", ["-n", file.path])
        }
        let invalid = ChargeMode(name: "Bad", limit: 17, behavior: .hold)
        precondition((try? Helper.installationScript(invalid)) == nil)
        print("Installer: every initial policy validated, shell syntax checked without running it.")
    }
}
