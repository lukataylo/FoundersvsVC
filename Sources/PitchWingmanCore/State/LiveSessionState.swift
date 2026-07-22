import Foundation
import Observation

/// Live-session UI state. Transcript / objections / suggested patch are demo data for now —
/// the audio-capture and brain slices will feed these from the real event bus.
@MainActor
@Observable
public final class LiveSessionState {
    public struct Utterance: Identifiable, Sendable {
        public let id = UUID()
        public let time: String
        public let speaker: String
        public let text: String
        public let tags: [String]
    }

    public struct SuggestedPatch: Sendable {
        public let targetIndex: Int
        public let heading: String
        public let detail: String
        public let changeCount: Int
        public let patch: SlidePatch
    }

    public let startDate = Date()
    public var speakerLabel = "Waiting…"
    public var objectionCount = 0

    public var transcript: [Utterance] = []
    public var suggested: SuggestedPatch?

    public init() {}
}
