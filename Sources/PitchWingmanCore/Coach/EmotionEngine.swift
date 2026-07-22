import Foundation
import Observation

/// The register a coaching card speaks in. Always framed as *vocal energy /
/// conviction*, never as a claim about emotion or truthfulness.
public enum CoachTone: String, Sendable {
    case engagement
    case tension
    case skepticism

    /// Short chip label shown on the card.
    var chip: String {
        switch self {
        case .engagement: return "ENGAGEMENT"
        case .tension: return "TENSION"
        case .skepticism: return "SKEPTICISM"
        }
    }
}

/// A single, private coaching prompt shown to the founder.
public struct CoachCard: Sendable, Equatable, Identifiable {
    public let id = UUID()
    public let label: String
    public let line: String
    public let tone: CoachTone

    public init(label: String, line: String, tone: CoachTone) {
        self.label = label
        self.line = line
        self.tone = tone
    }
}

/// Internal trigger event: a sustained arousal shift resolved to a tone.
private struct CoachCue {
    let tone: CoachTone
    let topEmotion: String
}

/// Consumes `bus.themAudio`, buffers ~1s windows, feeds them to `HumeClient`,
/// and turns reduced readings into at-most-one live `CoachCard` via a
/// rolling-baseline trigger policy (sustained delta, 20s cooldown, latest-wins,
/// auto-clear after ~6s).
@MainActor
@Observable
public final class EmotionEngine {
    /// The card currently shown in the HUD, or `nil`.
    public private(set) var currentCard: CoachCard?

    private let bus: SessionBus
    private let client: HumeClient

    // Audio buffering (~1s of mono Int16 LE per send).
    private var pcmBuffer = Data()
    private var lastSampleRate: Double = 16_000

    // Trigger policy state.
    private var baseline: Double = 0
    private var haveBaseline = false
    private var sustainedHits = 0
    private var lastFire: Date = .distantPast

    // Tunables.
    private let deltaThreshold = 0.35   // arousal above baseline to count a hit
    private let sustainNeeded = 2       // consecutive windows before firing
    private let cooldown: TimeInterval = 20
    private let cardTTL: TimeInterval = 6

    private var pumpTask: Task<Void, Never>?
    private var readTask: Task<Void, Never>?
    private var clearTask: Task<Void, Never>?

    public init(bus: SessionBus) {
        self.bus = bus
        self.client = HumeClient()
    }

    // MARK: - Lifecycle

    public func start() {
        guard pumpTask == nil else { return }
        let client = self.client
        Task { await client.start() }
        pumpTask = Task { [weak self] in await self?.pumpAudio() }
        readTask = Task { [weak self] in await self?.consumeReadings() }
    }

    public func stop() {
        pumpTask?.cancel(); pumpTask = nil
        readTask?.cancel(); readTask = nil
        clearTask?.cancel(); clearTask = nil
        currentCard = nil
        let client = self.client
        Task { await client.stop() }
    }

    // MARK: - Audio → Hume

    private func pumpAudio() async {
        let bytesPerSecond = { (rate: Double) in Int(rate) * 2 } // mono Int16
        for await chunk in bus.themAudio {
            if Task.isCancelled { break }
            lastSampleRate = chunk.sampleRate
            pcmBuffer.append(chunk.pcm16)
            if pcmBuffer.count >= bytesPerSecond(chunk.sampleRate) {
                let blob = pcmBuffer
                pcmBuffer.removeAll(keepingCapacity: true)
                let client = self.client
                let rate = lastSampleRate
                await client.send(pcm16: blob, sampleRate: rate)
            }
        }
    }

    // MARK: - Readings → trigger policy

    private func consumeReadings() async {
        for await reading in client.readings {
            if Task.isCancelled { break }
            apply(reading)
        }
    }

    private func apply(_ reading: EmotionReading) {
        // Seed the rolling baseline on the first reading; don't fire on it.
        guard haveBaseline else {
            baseline = reading.arousal
            haveBaseline = true
            return
        }

        let delta = reading.arousal - baseline
        // Slow EMA so the baseline tracks the room without swallowing spikes.
        baseline = baseline * 0.9 + reading.arousal * 0.1

        if delta >= deltaThreshold {
            sustainedHits += 1
        } else {
            sustainedHits = 0
        }
        guard sustainedHits >= sustainNeeded else { return }

        let now = Date()
        guard now.timeIntervalSince(lastFire) >= cooldown else { return }

        sustainedHits = 0
        lastFire = now
        fire(CoachCue(tone: Self.tone(for: reading.topEmotion), topEmotion: reading.topEmotion))
    }

    private func fire(_ cue: CoachCue) {
        let card = Self.card(for: cue.tone)
        currentCard = card

        // Latest-wins auto-clear.
        clearTask?.cancel()
        let ttl = cardTTL
        clearTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(ttl * 1_000_000_000))
            guard let self, !Task.isCancelled else { return }
            if self.currentCard?.id == card.id { self.currentCard = nil }
        }
    }

    // MARK: - Emotion label → tone → card

    private static let tensionEmotions: Set<String> = [
        "Anxiety", "Distress", "Anger", "Fear", "Awkwardness", "Horror", "Disgust", "Surprise (negative)",
    ]
    private static let skepticismEmotions: Set<String> = [
        "Doubt", "Confusion", "Contempt", "Disappointment", "Boredom", "Disapproval", "Realization",
    ]

    static func tone(for emotion: String) -> CoachTone {
        if tensionEmotions.contains(emotion) { return .tension }
        if skepticismEmotions.contains(emotion) { return .skepticism }
        // A sustained positive arousal spike that isn't tense or doubtful reads
        // as leaning-in energy.
        return .engagement
    }

    static func card(for tone: CoachTone) -> CoachCard {
        switch tone {
        case .engagement:
            return CoachCard(
                label: tone.chip,
                line: "Vocal energy rose — they're leaning in. Go one level deeper here.",
                tone: tone
            )
        case .tension:
            return CoachCard(
                label: tone.chip,
                line: "Vocal tension is climbing. Slow down and name the concern out loud.",
                tone: tone
            )
        case .skepticism:
            return CoachCard(
                label: tone.chip,
                line: "Their tone tightened. Pause and invite the objection directly.",
                tone: tone
            )
        }
    }
}
