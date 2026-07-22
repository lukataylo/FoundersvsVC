import Foundation

/// Reads ~/.pitchwingman.env (KEY=VALUE lines). Keys never live in the repo.
public enum EnvConfig {
    private static let values: [String: String] = load()

    public static var anthropicKey: String { values["ANTHROPIC_API_KEY"] ?? "" }
    public static var exaKey: String { values["EXA_API_KEY"] ?? "" }
    public static var humeApiKey: String { values["HUME_API_KEY"] ?? "" }
    public static var humeSecretKey: String { values["HUME_SECRET_KEY"] ?? "" }

    private static func load() -> [String: String] {
        let path = (NSHomeDirectory() as NSString).appendingPathComponent(".pitchwingman.env")
        guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { return [:] }
        var out: [String: String] = [:]
        for raw in text.split(separator: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            guard let eq = line.firstIndex(of: "=") else { continue }
            let key = String(line[..<eq]).trimmingCharacters(in: .whitespaces)
            let val = String(line[line.index(after: eq)...]).trimmingCharacters(in: .whitespaces)
            if !val.isEmpty { out[key] = val }
        }
        return out
    }
}
