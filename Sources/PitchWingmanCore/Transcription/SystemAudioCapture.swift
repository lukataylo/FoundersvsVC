import Foundation
import AVFoundation
import ScreenCaptureKit
import CoreMedia

/// Captures system ("them" / investor / room) audio via ScreenCaptureKit.
/// Audio-only in intent: we attach a tiny 2x2 video config only because `SCStream`
/// requires *some* display content, and drop the video frames. Each audio
/// `CMSampleBuffer` is converted to an `AVAudioPCMBuffer` and handed to `onBuffer`.
@available(macOS 13.0, *)
public final class SystemAudioCapture: NSObject, SCStreamOutput, @unchecked Sendable {

    public typealias BufferHandler = @Sendable (AVAudioPCMBuffer) -> Void

    private let onBuffer: BufferHandler

    // Touched only from start()/stop(), which the owner serializes. The audio callback
    // never reads these, so `nonisolated(unsafe)` is sufficient (SCStream isn't Sendable
    // and so cannot cross a lock's @Sendable closure boundary).
    private nonisolated(unsafe) var stream: SCStream?
    private nonisolated(unsafe) var isRunning = false

    /// Dedicated serial queue for SCStream output delivery.
    private let sampleQueue = DispatchQueue(label: "com.pitchwingman.systemaudio.output")

    public init(onBuffer: @escaping BufferHandler) {
        self.onBuffer = onBuffer
        super.init()
    }

    /// Discovers shareable content, builds an audio-only stream, and starts capture.
    public func start() async throws {
        if isRunning { return }

        // We need a display to anchor the SCContentFilter; audio is captured globally.
        let content = try await SCShareableContent.excludingDesktopWindows(false,
                                                                           onScreenWindowsOnly: false)
        guard let display = content.displays.first else {
            throw SystemAudioCaptureError.noDisplayAvailable
        }
        let filter = SCContentFilter(display: display, excludingWindows: [])

        let config = SCStreamConfiguration()
        config.capturesAudio = true
        config.excludesCurrentProcessAudio = true   // don't loop back our own output
        // Minimal video — required by SCStream but discarded.
        config.width = 2
        config.height = 2
        config.minimumFrameInterval = CMTime(value: 1, timescale: 1) // ~1 fps, we ignore frames
        // Audio format for the delivered CMSampleBuffers.
        config.sampleRate = 16_000
        config.channelCount = 1

        let stream = SCStream(filter: filter, configuration: config, delegate: nil)
        try stream.addStreamOutput(self, type: .audio, sampleHandlerQueue: sampleQueue)

        try await stream.startCapture()

        self.stream = stream
        self.isRunning = true
    }

    public func stop() async {
        let s = stream
        stream = nil
        isRunning = false
        guard let s else { return }
        try? await s.stopCapture()
    }

    // MARK: - SCStreamOutput

    public func stream(_ stream: SCStream,
                       didOutputSampleBuffer sampleBuffer: CMSampleBuffer,
                       of type: SCStreamOutputType) {
        guard type == .audio else { return }          // drop the 2x2 video frames
        guard sampleBuffer.isValid,
              let pcm = Self.makePCMBuffer(from: sampleBuffer) else { return }
        onBuffer(pcm)
    }

    // MARK: - CMSampleBuffer -> AVAudioPCMBuffer

    /// Converts an audio `CMSampleBuffer` into an `AVAudioPCMBuffer` by copying the
    /// PCM data out via `CMSampleBufferCopyPCMDataIntoAudioBufferList`.
    private static func makePCMBuffer(from sampleBuffer: CMSampleBuffer) -> AVAudioPCMBuffer? {
        guard let formatDescription = sampleBuffer.formatDescription else { return nil }
        guard let asbdPtr = CMAudioFormatDescriptionGetStreamBasicDescription(formatDescription) else {
            return nil
        }
        let format = AVAudioFormat(streamDescription: asbdPtr)
        guard let format else { return nil }

        let frameCount = AVAudioFrameCount(CMSampleBufferGetNumSamples(sampleBuffer))
        guard frameCount > 0,
              let pcmBuffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else {
            return nil
        }
        pcmBuffer.frameLength = frameCount

        // Copy the CMSampleBuffer's audio into the PCM buffer's audioBufferList.
        let status = CMSampleBufferCopyPCMDataIntoAudioBufferList(
            sampleBuffer,
            at: 0,
            frameCount: Int32(frameCount),
            into: pcmBuffer.mutableAudioBufferList
        )
        guard status == noErr else { return nil }
        return pcmBuffer
    }
}

public enum SystemAudioCaptureError: Error {
    case noDisplayAvailable
}
