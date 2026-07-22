import Foundation

/// The "brain": consumes live transcript segments off `SessionBus`, silently patches
/// upcoming slides via `DeckStore`, and keeps the console UI's live transcript / objection
/// count / suggested-patch feed (`LiveSessionState`) in sync.
///
/// Every segment on `bus.transcript` is a *finalized* segment (see `SessionBus`'s doc
/// comment) and is appended to `live.transcript` immediately, regardless of whether the
/// Anthropic key is configured — this keeps the console's live feed working with no key.
/// Gap detection + patch generation only run for `.them` segments that pass the guardrails
/// below, and only when `EnvConfig.anthropicKey` is non-empty.
@MainActor
public final class Brain {
    private let bus: SessionBus
    private let store: DeckStore
    private let live: LiveSessionState

    private let gapDetector: GapDetector
    private let patchGenerator: PatchGenerator
    private let rails: RailsEngine

    private var task: Task<Void, Never>?
    private var didLogNoKey = false

    /// Latest-wins debounce: while an analysis (classify → draft → apply) is in flight,
    /// new qualifying segments are skipped rather than queued.
    private var isAnalyzing = false

    /// Per-slide cooldown, keyed by `store.currentIndex` at trigger time — avoids re-firing
    /// the LLM pipeline repeatedly while the presenter lingers on the same slide.
    private var lastTriggerAtByIndex: [Int: Date] = [:]

    private let minWordsToTrigger = 8
    private let cooldownInterval: TimeInterval = 20

    public init(bus: SessionBus, store: DeckStore, live: LiveSessionState) {
        self.bus = bus
        self.store = store
        self.live = live
        let client = AnthropicClient()
        self.gapDetector = GapDetector(client: client)
        self.patchGenerator = PatchGenerator(client: client)
        self.rails = RailsEngine(store: store, live: live)
    }

    /// Starts consuming `bus.transcript`. Safe to call once; a second call is a no-op.
    public func start() {
        guard task == nil else { return }
        task = Task { [weak self] in
            guard let self else { return }
            for await segment in bus.transcript {
                self.ingest(segment)
            }
        }
    }

    // MARK: - Ingestion

    private func ingest(_ segment: TranscriptSegment) {
        live.transcript.append(
            LiveSessionState.Utterance(
                time: Self.formatTime(segment.tStart),
                speaker: segment.speaker == .them ? "Investor" : "You",
                text: segment.text,
                tags: []
            )
        )

        // Always-on deterministic triggers — reliable regardless of the LLM path. Fires once/phrase.
        rails.consider(segment.text)

        guard !EnvConfig.anthropicKey.isEmpty else {
            logNoKeyOnce()
            return
        }

        guard passesGuardrails(segment) else { return }

        // Mark the trigger before the async work starts so a second qualifying segment on
        // the same slide (which would otherwise race the cooldown check) is blocked too.
        lastTriggerAtByIndex[store.currentIndex] = Date()
        isAnalyzing = true

        let currentIndexSnapshot = store.currentIndex
        let slidesSnapshot = store.slides

        Task { [weak self] in
            guard let self else { return }
            await self.analyze(segment, currentIndex: currentIndexSnapshot, slides: slidesSnapshot)
            self.isAnalyzing = false
        }
    }

    private func passesGuardrails(_ segment: TranscriptSegment) -> Bool {
        guard segment.speaker == .them else { return false }
        guard Self.wordCount(segment.text) >= minWordsToTrigger else { return false }
        guard store.currentIndex < store.slides.count - 1 else { return false } // must have an upcoming slide
        guard !isAnalyzing else { return false } // latest-wins debounce
        if let last = lastTriggerAtByIndex[store.currentIndex],
           Date().timeIntervalSince(last) < cooldownInterval {
            return false // per-slide cooldown
        }
        return true
    }

    // MARK: - Analysis pipeline (classify → draft → validate → apply)

    private func analyze(_ segment: TranscriptSegment, currentIndex: Int, slides: [Slide]) async {
        do {
            let hit = try await gapDetector.classify(utterance: segment.text)
            guard hit.hit else { return }

            live.objectionCount += 1

            let upcoming = slides.indices
                .filter { $0 > currentIndex }
                .map { idx -> (index: Int, title: String, bullets: [String], stats: [(String, String)]) in
                    let slide = slides[idx]
                    return (idx, slide.title, slide.bullets, slide.stats.map { ($0.label, $0.value) })
                }

            let draft = try await patchGenerator.draft(
                utterance: segment.text,
                gap: hit,
                currentIndex: currentIndex,
                upcomingSlides: upcoming
            )

            guard draft.action == "patch" else { return }
            guard let patch = Self.slidePatch(from: draft) else { return }
            guard patch.targetIndex > currentIndex, !patch.receipt.isEmpty else { return }
            // Re-check against the *live* index — the presenter may have advanced while the
            // two LLM calls were in flight. `store.apply` enforces this too, but checking
            // here avoids surfacing `live.suggested` for a patch that DeckStore rejects.
            guard patch.targetIndex > store.currentIndex else { return }

            let result = store.apply(patch)
            guard result == .applied else { return }

            live.suggested = LiveSessionState.SuggestedPatch(
                targetIndex: patch.targetIndex,
                heading: "SUGGESTED PATCH",
                detail: Self.detail(for: patch),
                changeCount: 1,
                patch: patch
            )
        } catch {
            // Network/model/decode failures are non-fatal — skip this turn silently.
            // The next qualifying segment (if any) will try again.
        }
    }

    private func logNoKeyOnce() {
        guard !didLogNoKey else { return }
        didLogNoKey = true
        print("brain: no Anthropic key, auto-patch disabled")
    }

    // MARK: - Helpers

    private static func slidePatch(from draft: PatchDraft) -> SlidePatch? {
        switch draft.op {
        case "addBullet":
            guard let text = draft.text, !text.isEmpty else { return nil }
            return SlidePatch(targetIndex: draft.targetIndex, op: .addBullet(text), receipt: draft.receipt)
        case "addStat":
            guard let label = draft.label, let value = draft.value, !label.isEmpty, !value.isEmpty else { return nil }
            return SlidePatch(
                targetIndex: draft.targetIndex,
                op: .addStat(label: label, value: value),
                receipt: draft.receipt
            )
        default:
            // insertBackupSlide (or anything unrecognized) isn't expressible from a
            // PatchDraft — it needs a full Slide, which the LLM draft schema doesn't carry.
            return nil
        }
    }

    private static func detail(for patch: SlidePatch) -> String {
        switch patch.op {
        case .addBullet(let text): return text
        case .addStat(let label, let value): return "\(label): \(value)"
        case .insertBackupSlide: return "Backup slide inserted."
        }
    }

    private static func wordCount(_ text: String) -> Int {
        text.split { $0.isWhitespace }.count
    }

    private static func formatTime(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded()))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}
