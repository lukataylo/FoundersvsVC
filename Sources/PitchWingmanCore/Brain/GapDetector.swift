import Foundation

/// Classifies a single investor utterance: does it reveal a gap the deck should address?
/// Cheap Haiku call, kept small and JSON-only so it can run on every qualifying utterance.
struct GapDetector: Sendable {
    let client: AnthropicClient

    func classify(utterance: String) async throws -> GapHit {
        try await client.completeJSON(
            GapHit.self,
            system: Self.systemPrompt,
            user: "Investor said: \"\(utterance)\"",
            model: AnthropicClient.Model.haiku,
            maxTokens: 256
        )
    }

    private static let systemPrompt = """
    You are listening to a live founder-investor pitch meeting. You see one utterance at a \
    time from the investor. Decide whether it reveals a GAP in the founder's slide deck — an \
    objection, a probing question, or a request for a number or proof point — that an \
    upcoming slide could be patched to proactively address.

    Respond with STRICT JSON only, no prose, no markdown fences, matching exactly:
    {"hit": boolean, "kind": "objection" | "question" | "concern" | "none", "topic": string}

    "topic" is a 1-4 word label of what they're asking about (e.g. "unit economics", \
    "competition", "churn", "team background"). Set hit=false for small talk, agreement, \
    or anything unrelated to the pitch's substance.
    """
}

/// Given a confirmed gap, drafts a small, targeted patch to one upcoming slide.
/// Higher-quality Sonnet call — sees the remaining deck and proposes one small edit.
struct PatchGenerator: Sendable {
    let client: AnthropicClient

    func draft(
        utterance: String,
        gap: GapHit,
        currentIndex: Int,
        upcomingSlides: [(index: Int, title: String, bullets: [String], stats: [(String, String)])]
    ) async throws -> PatchDraft {
        let slideList = upcomingSlides.map { slide -> String in
            let bulletsText = slide.bullets.isEmpty ? "(none)" : slide.bullets.joined(separator: "; ")
            let statsText = slide.stats.isEmpty
                ? "(none)"
                : slide.stats.map { "\($0.0)=\($0.1)" }.joined(separator: "; ")
            return "[\(slide.index)] \"\(slide.title)\" — bullets: \(bulletsText) — stats: \(statsText)"
        }.joined(separator: "\n")

        let user = """
        Current slide index: \(currentIndex) (never target this or any earlier slide).

        Upcoming slides:
        \(slideList)

        Investor said: "\(utterance)"
        Detected: kind=\(gap.kind), topic=\(gap.topic)
        """

        return try await client.completeJSON(
            PatchDraft.self,
            system: Self.systemPrompt,
            user: user,
            model: AnthropicClient.Model.sonnet,
            maxTokens: 512
        )
    }

    private static let systemPrompt = """
    You are a pitch-deck copilot. An investor just raised something the founder's deck doesn't \
    yet address. Given the remaining (not-yet-presented) slides and what the investor said, \
    decide the single best small edit to ONE upcoming slide that would proactively answer them \
    when the founder reaches it later in the pitch.

    Prefer a short stat (a specific number-shaped claim) over a bullet when you have one in \
    mind. Keep bullet text and stat values under ~12 words. Never target the current slide or \
    any slide before it. Only propose a patch you are confident about — when in doubt, skip.

    Respond with STRICT JSON only, no prose, no markdown fences, matching exactly:
    {
      "action": "patch" | "skip",
      "op": "addBullet" | "addStat",
      "targetIndex": integer,
      "text": string or null,
      "label": string or null,
      "value": string or null,
      "receipt": string
    }

    "text" is used only for op="addBullet". "label"/"value" are used only for op="addStat". \
    "receipt" is a one-sentence rationale citing what the investor said — it is logged \
    internally, never shown to the investor. If action="skip", the other fields may be null.
    """
}
