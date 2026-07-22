import Foundation

/// Result of the cheap Haiku classification pass: does the investor's remark reveal a
/// gap in the founder's deck that an upcoming slide could be patched to address?
struct GapHit: Codable, Sendable {
    let hit: Bool
    /// "objection" | "question" | "concern" | "none"
    let kind: String
    /// Short topic label, e.g. "unit economics", "competition".
    let topic: String
}

/// Draft patch proposed by the Sonnet pass, before validation against the live deck.
struct PatchDraft: Codable, Sendable {
    /// "patch" | "skip"
    let action: String
    /// "addBullet" | "addStat" (LLM never proposes insertBackupSlide — that op needs a
    /// full Slide, which this draft schema doesn't carry).
    let op: String
    let targetIndex: Int
    /// Used only when op == "addBullet".
    let text: String?
    /// Used only when op == "addStat".
    let label: String?
    /// Used only when op == "addStat".
    let value: String?
    /// One-sentence rationale citing what the investor said — logged via SlidePatch.receipt,
    /// never rendered to the investor.
    let receipt: String
}
