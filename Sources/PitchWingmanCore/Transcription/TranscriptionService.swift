import Foundation

/// A live capture + transcription session. `start()` brings up audio capture and the
/// on-device speech pipelines; `stop()` tears everything down. Implementations push
/// finalized `TranscriptSegment`s (and investor `AudioChunk`s) onto a `SessionBus`.
public protocol TranscriptionService: AnyObject, Sendable {
    func start() async throws
    func stop() async
}
