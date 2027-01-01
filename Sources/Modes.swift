import Foundation

struct ChargeMode: Codable, Equatable {
    enum Behavior: String, Codable {
        case hold, drain, full
    }

    let name: String
    let limit: Int
    let behavior: Behavior

    static let presets = [
        ChargeMode(name: "Desk", limit: 50, behavior: .drain),
        ChargeMode(name: "Daily", limit: 80, behavior: .hold),
        ChargeMode(name: "Travel", limit: 100, behavior: .full),
    ]

    var isValid: Bool {
        let label = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return !label.isEmpty && label.count <= 28 && !name.contains(where: { $0.isNewline })
            && (behavior == .full ? limit == 100 : (20...99).contains(limit))
    }

    var arguments: [String] {
        behavior == .full ? ["off"] : [behavior.rawValue, String(limit)]
    }

    var description: String {
        switch behavior {
        case .full: return "Full charge"
        case .drain: return "Drain to \(limit)%"
        case .hold: return "Hold at \(limit)%"
        }
    }
}

enum ModeFile {
    static let url = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/Desk Mode/modes.json")

    static func parse(_ data: Data) throws -> [ChargeMode] {
        let modes = try JSONDecoder().decode([ChargeMode].self, from: data)
        guard (1...8).contains(modes.count), modes.allSatisfy(\.isValid),
            Set(modes.map { $0.name.lowercased() }).count == modes.count
        else {
            throw Problem("Use 1–8 distinct mode names, with 20–99 for hold or drain and 100 for full.")
        }
        return modes
    }

    static func load() throws -> [ChargeMode] {
        guard FileManager.default.fileExists(atPath: url.path) else { return ChargeMode.presets }
        return try parse(Data(contentsOf: url))
    }

    static func createExample() throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard !FileManager.default.fileExists(atPath: url.path) else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(ChargeMode.presets).write(to: url, options: .withoutOverwriting)
    }
}
