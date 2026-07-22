import Foundation

public struct Stat: Codable, Identifiable, Hashable, Sendable {
    public var id = UUID()
    public var label: String
    public var value: String

    public init(id: UUID = UUID(), label: String, value: String) {
        self.id = id; self.label = label; self.value = value
    }

    // deck.json omits ids — decode with a generated default.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        label = try c.decode(String.self, forKey: .label)
        value = try c.decode(String.self, forKey: .value)
    }
}

public struct Slide: Codable, Identifiable, Hashable, Sendable {
    public var id = UUID()
    public var title: String
    public var subtitle: String?
    public var bullets: [String] = []
    public var stats: [Stat] = []
    public var isBackup: Bool = false
    public var wasPatched: Bool = false   // demo badge; off by default in render

    public init(id: UUID = UUID(), title: String, subtitle: String? = nil,
                bullets: [String] = [], stats: [Stat] = [],
                isBackup: Bool = false, wasPatched: Bool = false) {
        self.id = id; self.title = title; self.subtitle = subtitle
        self.bullets = bullets; self.stats = stats
        self.isBackup = isBackup; self.wasPatched = wasPatched
    }

    // deck.json omits ids and most optional fields — decode with defaults.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decode(String.self, forKey: .title)
        subtitle = try c.decodeIfPresent(String.self, forKey: .subtitle)
        bullets = try c.decodeIfPresent([String].self, forKey: .bullets) ?? []
        stats = try c.decodeIfPresent([Stat].self, forKey: .stats) ?? []
        isBackup = try c.decodeIfPresent(Bool.self, forKey: .isBackup) ?? false
        wasPatched = try c.decodeIfPresent(Bool.self, forKey: .wasPatched) ?? false
    }
}

public struct Deck: Codable, Sendable {
    public var title: String
    public var slides: [Slide]

    public init(title: String, slides: [Slide]) {
        self.title = title; self.slides = slides
    }

    /// Loads the bundled deck.json. Traps loudly if missing — it's a build asset, not user input.
    public static func bundled() -> Deck {
        guard let url = Bundle.module.url(forResource: "deck", withExtension: "json"),
              let data = try? Data(contentsOf: url) else {
            fatalError("deck.json missing from bundle resources")
        }
        return try! JSONDecoder().decode(Deck.self, from: data)
    }
}
