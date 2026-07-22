import Foundation

public enum Speaker: String, Sendable, Codable {
    case me    // the founder (mic)
    case them  // the investor / room (system audio)
}

/// One finalized transcript segment.
public struct TranscriptSegment: Sendable, Identifiable {
    public let id = UUID()
    public let speaker: Speaker
    public let text: String
    public let tStart: TimeInterval
    public let tEnd: TimeInterval
    public init(speaker: Speaker, text: String, tStart: TimeInterval, tEnd: TimeInterval) {
        self.speaker = speaker; self.text = text; self.tStart = tStart; self.tEnd = tEnd
    }
}

/// A chunk of the investor ("them") audio, mono 16-bit little-endian PCM. Feeds the Hume prosody stream.
public struct AudioChunk: Sendable {
    public let pcm16: Data       // interleaved Int16 LE, mono
    public let sampleRate: Double
    public init(pcm16: Data, sampleRate: Double) {
        self.pcm16 = pcm16; self.sampleRate = sampleRate
    }
}

/// The single spine every live loop talks through. Continuations are thread-safe to yield from anywhere.
/// Each stream is single-consumer: `transcript` → Brain, `themAudio` → CoachHUD.
public final class SessionBus: Sendable {
    public let transcript: AsyncStream<TranscriptSegment>
    public let themAudio: AsyncStream<AudioChunk>
    private let transcriptCont: AsyncStream<TranscriptSegment>.Continuation
    private let themAudioCont: AsyncStream<AudioChunk>.Continuation

    public init() {
        (transcript, transcriptCont) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(64))
        (themAudio, themAudioCont) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(32))
    }

    public func emit(_ segment: TranscriptSegment) { transcriptCont.yield(segment) }
    public func emit(themAudio chunk: AudioChunk) { themAudioCont.yield(chunk) }
    public func finish() { transcriptCont.finish(); themAudioCont.finish() }
}
