import Foundation
import AVFoundation
import CoreGraphics
import os
#if canImport(Speech)
import Speech
#endif

/// End-to-end LOCAL capture + on-device transcription. No Recall, no cloud.
///
/// Wiring:
///   MicCapture (.me)          → SpeechPipeline(.me)   → bus.emit(segment)
///   SystemAudioCapture (.them)→ SpeechPipeline(.them) → bus.emit(segment)
///                             └→ downmix mono Int16   → bus.emit(themAudio:)  (Hume/Coach HUD)
///
/// Both pipelines share one `sessionStart` clock so `tStart`/`tEnd` are comparable.
@available(macOS 26.0, *)
public final class LocalTranscriptionService: TranscriptionService, @unchecked Sendable {

    private let bus: SessionBus
    private let sessionStart = Date()

    /// Sample rate of the investor audio we hand to the Hume stream. Matches the
    /// `SystemAudioCapture` config, so downmix is a cheap format-only conversion.
    private let themChunkSampleRate: Double = 16_000

    // Lifecycle state — set at the end of start(), read/cleared in stop().
    private struct State {
        var started = false
        var micCapture: MicCapture?
        var systemCapture: SystemAudioCapture?
        var mePipeline: SpeechPipeline?
        var themPipeline: SpeechPipeline?
    }
    // `withLock` is callable from async contexts (unlike NSLock).
    private let state = OSAllocatedUnfairLock(uncheckedState: State())

    // Downmix state — only ever touched on the SystemAudioCapture serial queue.
    private var downmixConverter: AVAudioConverter?
    private var downmixInputFormat: AVAudioFormat?

    public init(bus: SessionBus) {
        self.bus = bus
    }

    // MARK: - TranscriptionService

    public func start() async throws {
        let alreadyStarted = state.withLock { s -> Bool in
            if s.started { return true }
            s.started = true
            return false
        }
        if alreadyStarted { return }

        try await requestPermissions()

        // --- Founder / mic → .me pipeline ---
        let mePipeline = SpeechPipeline(speaker: .me, sessionStart: sessionStart) { [bus] segment in
            bus.emit(segment)
        }
        try await mePipeline.start()

        let micCapture = MicCapture { [weak mePipeline] buffer in
            mePipeline?.feed(buffer)
        }
        try micCapture.start()

        // --- Investor / system audio → .them pipeline (+ Hume chunk) ---
        let themPipeline = SpeechPipeline(speaker: .them, sessionStart: sessionStart) { [bus] segment in
            bus.emit(segment)
        }
        try await themPipeline.start()

        let systemCapture = SystemAudioCapture { [weak self, weak themPipeline, bus] buffer in
            themPipeline?.feed(buffer)
            guard let self else { return }
            if let pcm16 = self.downmixToMonoInt16(buffer) {
                bus.emit(themAudio: AudioChunk(pcm16: pcm16, sampleRate: self.themChunkSampleRate))
            }
        }
        try await systemCapture.start()

        state.withLock {
            $0.mePipeline = mePipeline
            $0.micCapture = micCapture
            $0.themPipeline = themPipeline
            $0.systemCapture = systemCapture
        }
    }

    public func stop() async {
        let (mic, sys, me, them): (MicCapture?, SystemAudioCapture?, SpeechPipeline?, SpeechPipeline?) = state.withLock { s in
            let snapshot = (s.micCapture, s.systemCapture, s.mePipeline, s.themPipeline)
            s.micCapture = nil; s.systemCapture = nil; s.mePipeline = nil; s.themPipeline = nil
            s.started = false
            return snapshot
        }

        mic?.stop()
        await sys?.stop()
        await me?.finish()
        await them?.finish()
    }

    // MARK: - Permissions

    private func requestPermissions() async throws {
        // Microphone (founder).
        let micGranted = await AVCaptureDevice.requestAccess(for: .audio)
        guard micGranted else { throw LocalTranscriptionError.microphoneDenied }

        // Screen Recording — required for ScreenCaptureKit system-audio capture.
        // Returns current status and prompts on first call; the prompt result only
        // takes effect after an app relaunch, so a false here means "not yet granted".
        if !CGPreflightScreenCaptureAccess() {
            let requested = CGRequestScreenCaptureAccess()
            if !requested { throw LocalTranscriptionError.screenRecordingDenied }
        }

        // NOTE: SpeechTranscriber (on-device) does not require SFSpeechRecognizer
        // authorization the way legacy SFSpeechRecognizer did; mic access is sufficient.
    }

    // MARK: - Investor downmix → mono Int16 LE

    /// Convert an investor buffer to interleaved mono Int16 LE `Data` at `themChunkSampleRate`.
    /// Called on the SystemAudioCapture serial queue, so converter state needs no lock.
    private func downmixToMonoInt16(_ buffer: AVAudioPCMBuffer) -> Data? {
        guard let outFormat = AVAudioFormat(commonFormat: .pcmFormatInt16,
                                            sampleRate: themChunkSampleRate,
                                            channels: 1,
                                            interleaved: true) else { return nil }

        if downmixConverter == nil || downmixInputFormat != buffer.format {
            downmixConverter = AVAudioConverter(from: buffer.format, to: outFormat)
            downmixInputFormat = buffer.format
        }
        guard let converter = downmixConverter else { return nil }

        let ratio = themChunkSampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio + 1024)
        guard capacity > 0,
              let out = AVAudioPCMBuffer(pcmFormat: outFormat, frameCapacity: capacity) else {
            return nil
        }

        var supplied = false
        var convError: NSError?
        let status = converter.convert(to: out, error: &convError) { _, inStatus in
            if supplied {
                inStatus.pointee = .noDataNow
                return nil
            }
            supplied = true
            inStatus.pointee = .haveData
            return buffer
        }
        if status == .error || out.frameLength == 0 { return nil }

        guard let channel = out.int16ChannelData else { return nil }
        let byteCount = Int(out.frameLength) * MemoryLayout<Int16>.size  // mono, 1 sample/frame
        return Data(bytes: channel[0], count: byteCount)
    }
}

public enum LocalTranscriptionError: Error {
    case microphoneDenied
    case screenRecordingDenied
}
