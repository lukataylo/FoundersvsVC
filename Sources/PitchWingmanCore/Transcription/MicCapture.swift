import Foundation
import AVFoundation

/// Captures the founder's microphone via an `AVAudioEngine` input-node tap.
/// This is the `.me` source. Start is idempotent: a second `start()` while already
/// running is a no-op, and the tap is always removed defensively before installing.
public final class MicCapture: @unchecked Sendable {

    /// Called on the engine's real-time render thread with each captured buffer.
    /// Keep the work here light — hand the buffer off to the pipeline and return.
    public typealias BufferHandler = @Sendable (AVAudioPCMBuffer) -> Void

    private let engine = AVAudioEngine()
    private let onBuffer: BufferHandler
    private let lock = NSLock()
    private var isRunning = false

    /// Bus tap point on the input node.
    private let busIndex: AVAudioNodeBus = 0
    /// 0 == use the node's native format for the tap buffer.
    private let bufferSize: AVAudioFrameCount = 4096

    public init(onBuffer: @escaping BufferHandler) {
        self.onBuffer = onBuffer
    }

    /// Installs the tap and starts the engine. Safe to call repeatedly.
    public func start() throws {
        lock.lock()
        defer { lock.unlock() }
        guard !isRunning else { return }

        let input = engine.inputNode
        // The input node's own output format is the hardware format; taps must use it
        // (passing nil also works, but being explicit avoids format-mismatch crashes).
        let format = input.outputFormat(forBus: busIndex)

        // Defensive: never stack two taps on the same bus.
        input.removeTap(onBus: busIndex)
        input.installTap(onBus: busIndex, bufferSize: bufferSize, format: format) { [onBuffer] buffer, _ in
            onBuffer(buffer)
        }

        engine.prepare()
        do {
            try engine.start()
        } catch {
            // Roll back the tap if the engine refused to start.
            input.removeTap(onBus: busIndex)
            throw error
        }
        isRunning = true
    }

    /// Stops the engine and removes the tap. Safe to call repeatedly.
    public func stop() {
        lock.lock()
        defer { lock.unlock() }
        guard isRunning else { return }
        engine.inputNode.removeTap(onBus: busIndex)
        engine.stop()
        isRunning = false
    }
}
