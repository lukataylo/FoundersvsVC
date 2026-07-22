import Foundation
import AVFoundation
import CoreMedia
import os
#if canImport(Speech)
import Speech
#endif

// MARK: - macOS 26 on-device pipeline (SpeechAnalyzer + SpeechTranscriber)
//
// One `SpeechPipeline` instance drives one audio source (`.me` or `.them`). It owns a
// `SpeechTranscriber` module plugged into a `SpeechAnalyzer`, converts every incoming
// `AVAudioPCMBuffer` to the analyzer's preferred format, feeds it through an
// `AsyncStream<AnalyzerInput>`, and emits a `TranscriptSegment` on each FINAL result.
//
// PRE-26 FALLBACK: on macOS < 26 the equivalent path is `SFSpeechRecognizer` +
// `SFSpeechAudioBufferRecognitionRequest` with `requiresOnDeviceRecognition = true`.
// We target macOS 26, so that path is left as the stub `LegacySpeechPipeline` below.

@available(macOS 26.0, *)
public final class SpeechPipeline: @unchecked Sendable {

    /// Emitted once per finalized utterance. Times are on the shared session clock.
    public typealias SegmentHandler = @Sendable (TranscriptSegment) -> Void

    private let speaker: Speaker
    private let sessionStart: Date
    private let locale: Locale
    private let onSegment: SegmentHandler

    // Cross-thread state (feed() runs on the capture thread; start/finish are async).
    // `timeOffset` is seconds between `sessionStart` and the moment this pipeline began
    // consuming audio — the analyzer reports 0-based time ranges, so we add this offset
    // to land segments on the shared session clock.
    private struct State {
        var analyzer: SpeechAnalyzer?
        var inputContinuation: AsyncStream<AnalyzerInput>.Continuation?
        var analyzerFormat: AVAudioFormat?
        var timeOffset: TimeInterval = 0
    }
    // `withLock` is callable from async contexts (unlike NSLock).
    private let state = OSAllocatedUnfairLock(uncheckedState: State())

    // Written once in start(), read only in finish(); no concurrent access.
    private var transcriber: SpeechTranscriber?
    private var resultsTask: Task<Void, Never>?

    // Reused sample-rate/format converter, rebuilt when the input format changes.
    // Only touched from feed()/convert() on the single capture thread.
    private var converter: AVAudioConverter?
    private var converterInputFormat: AVAudioFormat?

    public init(speaker: Speaker,
                sessionStart: Date,
                locale: Locale = Locale(identifier: "en-US"),
                onSegment: @escaping SegmentHandler) {
        self.speaker = speaker
        self.sessionStart = sessionStart
        self.locale = locale
        self.onSegment = onSegment
    }

    // MARK: Lifecycle

    public func start() async throws {
        // VERIFY: exact case labels — `SpeechTranscriber.ReportingOption.volatileResults`
        // and `SpeechTranscriber.ResultAttributeOption.audioTimeRange` against live macOS 26 docs.
        let transcriber = SpeechTranscriber(
            locale: locale,
            transcriptionOptions: [],
            reportingOptions: [.volatileResults],
            attributeOptions: [.audioTimeRange]
        )

        try await ensureModelInstalled(for: transcriber)

        let analyzer = SpeechAnalyzer(modules: [transcriber])

        // VERIFY: `SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith:)` signature.
        let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber])

        let (stream, continuation) = AsyncStream<AnalyzerInput>.makeStream()

        self.transcriber = transcriber
        state.withLock {
            $0.analyzer = analyzer
            $0.analyzerFormat = format
            $0.inputContinuation = continuation
        }

        // Drain FINAL results into the segment callback.
        resultsTask = Task { [weak self] in
            guard let self else { return }
            do {
                // VERIFY: `transcriber.results` is an AsyncSequence of `SpeechTranscriber.Result`.
                for try await result in transcriber.results {
                    guard result.isFinal else { continue }   // skip volatile partials
                    self.emit(result)
                }
            } catch {
                // Stream ended or was cancelled — nothing actionable here.
            }
        }

        // VERIFY: `analyzer.start(inputSequence:)` is the correct entry point (vs analyzeSequence).
        try await analyzer.start(inputSequence: stream)

        state.withLock { $0.timeOffset = Date().timeIntervalSince(sessionStart) }
    }

    /// Convert `buffer` to the analyzer format and push it into the input sequence.
    /// Called from the capture callback thread; cheap and non-blocking.
    public func feed(_ buffer: AVAudioPCMBuffer) {
        let (cont, target) = state.withLock {
            ($0.inputContinuation, $0.analyzerFormat)
        }
        guard let cont else { return }

        let toFeed: AVAudioPCMBuffer
        if let target, let converted = convert(buffer, to: target) {
            toFeed = converted
        } else {
            toFeed = buffer
        }
        // VERIFY: `AnalyzerInput(buffer:)` initializer name/label.
        cont.yield(AnalyzerInput(buffer: toFeed))
    }

    public func finish() async {
        let (cont, analyzer): (AsyncStream<AnalyzerInput>.Continuation?, SpeechAnalyzer?) = state.withLock {
            let c = $0.inputContinuation
            $0.inputContinuation = nil
            return (c, $0.analyzer)
        }

        cont?.finish()
        // VERIFY: `finalizeAndFinishThroughEndOfInput()` name — flushes pending audio then stops.
        if let analyzer {
            try? await analyzer.finalizeAndFinishThroughEndOfInput()
        }
        resultsTask?.cancel()
        resultsTask = nil
    }

    // MARK: Result handling

    private func emit(_ result: SpeechTranscriber.Result) {
        let text = String(result.text.characters).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }

        let offset = state.withLock { $0.timeOffset }

        // VERIFY: `SpeechTranscriber.Result.range` is a CMTimeRange (present because
        // `.audioTimeRange` was requested). If absent, fall back to per-run attributes.
        let range = result.range
        let start = range.start.seconds.isFinite ? range.start.seconds : 0
        let end = range.end.seconds.isFinite ? range.end.seconds : start
        let tStart = offset + start
        let tEnd = offset + max(end, start)

        onSegment(TranscriptSegment(speaker: speaker, text: text, tStart: tStart, tEnd: tEnd))
    }

    // MARK: Model install

    private func ensureModelInstalled(for transcriber: SpeechTranscriber) async throws {
        // VERIFY: `SpeechTranscriber.installedLocales` / `.supportedLocales` are async static props.
        let wanted = locale.identifier(.bcp47)
        let installed = await SpeechTranscriber.installedLocales
        if installed.contains(where: { $0.identifier(.bcp47) == wanted }) { return }

        // VERIFY: `AssetInventory.assetInstallationRequest(supporting:)` -> optional request
        // with `downloadAndInstall()`. On some seeds this is `AssetInventory.reserve` +
        // `SpeechTranscriber.AssetsRequest`.
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            try await request.downloadAndInstall()
        }
    }

    // MARK: Format conversion

    private func convert(_ buffer: AVAudioPCMBuffer, to format: AVAudioFormat) -> AVAudioPCMBuffer? {
        if buffer.format == format { return buffer }

        if converter == nil || converterInputFormat != buffer.format {
            converter = AVAudioConverter(from: buffer.format, to: format)
            converterInputFormat = buffer.format
        }
        guard let converter else { return nil }

        let ratio = format.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio + 1024)
        guard capacity > 0,
              let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else {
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
        return out
    }
}

// MARK: - Pre-macOS-26 fallback stub
//
// Intentionally inert: we ship on macOS 26. Kept so callers can branch on availability
// without `#if` scattered through the service. Wire up SFSpeechRecognizer here if you
// ever need to support macOS 14/15.
public final class LegacySpeechPipeline: @unchecked Sendable {
    public init(speaker: Speaker,
                sessionStart: Date,
                onSegment: @escaping @Sendable (TranscriptSegment) -> Void) {}
    public func start() async throws {
        throw NSError(domain: "PitchWingman.SpeechPipeline", code: -26,
                      userInfo: [NSLocalizedDescriptionKey:
                        "On-device SpeechTranscriber requires macOS 26."])
    }
    public func feed(_ buffer: AVAudioPCMBuffer) {}
    public func finish() async {}
}
