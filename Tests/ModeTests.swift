import Foundation

@main
struct ModeTests {
    static func main() throws {
        let example = try Data(contentsOf: URL(fileURLWithPath: "modes.example.json"))
        let profiles = try ModeFile.parse(example)
        precondition(profiles == ChargeMode.presets)
        precondition(profiles.map(\.arguments) == [["drain", "50"], ["hold", "80"], ["off"]])
        for n in -1...101 {
            for b in [ChargeMode.Behavior.drain, .hold, .full] {
                let mode = ChargeMode(name: "Desk", limit: n, behavior: b)
                precondition(mode.isValid == (b == .full ? n == 100 : (20...99).contains(n)))
            }
        }
        for bad in ["[]", "not-json", "[{}]", "[{\"name\":\"X\",\"limit\":100,\"behavior\":\"hold\"}]"] {
            precondition((try? ModeFile.parse(Data(bad.utf8))) == nil)
        }
        let duplicate = try JSONEncoder().encode([profiles[0], profiles[0]])
        precondition((try? ModeFile.parse(duplicate)) == nil)

        let old = try JSONDecoder().decode(
            Report.self,
            from: Data(
                #"{"limit":50,"battery":58,"paused":true,"draining":true}"#.utf8))
        precondition(old.capped && old.behavior == nil)
        let full = try JSONDecoder().decode(
            Report.self,
            from: Data(
                #"{"limit":100,"battery":58,"paused":false,"draining":false,"target":65,"behavior":"hold"}"#
                    .utf8))
        precondition(!full.capped && full.target == 65 && full.behavior == .hold)
        print("Modes: presets, validation, CLI mapping and previous service compatibility passed.")
    }
}
