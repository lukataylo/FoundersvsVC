import Foundation

/// One reduced reading of the investor's voice for a ~1s window.
///
/// This is a *prosody* (vocal-energy) estimate only. `arousal` is a proxy
/// derived from Hume's expression scores — it is NEVER a claim about the
/// speaker's true feelings, honesty, or intent.
public struct EmotionReading: Sendable, Equatable {
    /// Highest-scoring Hume expression name for this window (label only).
    public let topEmotion: String
    /// Score of `topEmotion`, 0...1.
    public let score: Double
    /// Weighted high-vs-low activation proxy. Higher ≈ more vocal energy.
    public let arousal: Double

    public init(topEmotion: String, score: Double, arousal: Double) {
        self.topEmotion = topEmotion
        self.score = score
        self.arousal = arousal
    }
}

/// Owns a single `URLSessionWebSocketTask` to Hume's Expression Measurement
/// streaming endpoint. Feed it ~1s WAV-worthy PCM blobs via `send`; it emits
/// reduced `EmotionReading`s on `readings`.
///
/// Fails soft: with no API key (or on any socket error) it logs once and stops
/// yielding. It never throws into the caller and never blocks audio capture.
public actor HumeClient {
    /// Reduced readings, one per decoded prosody response. Single-consumer.
    public nonisolated let readings: AsyncStream<EmotionReading>
    private let cont: AsyncStream<EmotionReading>.Continuation

    private let session: URLSession
    private var task: URLSessionWebSocketTask?
    private var running = false
    private var loggedNoKey = false
    private var loggedError = false

    private let endpoint = URL(string: "wss://api.hume.ai/v0/stream/models")!

    public init() {
        (readings, cont) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(8))
        session = URLSession(configuration: .default)
    }

    // MARK: - Lifecycle

    /// Opens the socket and starts the receive loop. No-op without a key.
    public func start() {
        guard !running else { return }
        let key = EnvConfig.humeApiKey
        guard !key.isEmpty else {
            if !loggedNoKey {
                print("[CoachHUD] HUME_API_KEY missing — voice-arousal analysis disabled.")
                loggedNoKey = true
            }
            return
        }
        var request = URLRequest(url: endpoint)
        request.setValue(key, forHTTPHeaderField: "X-Hume-Api-Key")
        let t = session.webSocketTask(with: request)
        task = t
        running = true
        t.resume()
        receiveNext()
    }

    /// Closes the socket and ends the `readings` stream.
    public func stop() {
        running = false
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
        cont.finish()
    }

    // MARK: - Sending

    /// Encodes a mono Int16 LE PCM blob (~1s) as WAV → base64 and sends it as
    /// the streaming payload. Silently drops if the socket isn't live.
    public func send(pcm16: Data, sampleRate: Double) {
        guard running, let task, !pcm16.isEmpty else { return }
        let wav = WavEncoder.wav(fromPCM16: pcm16, sampleRate: sampleRate)
        // Exact Hume streaming message shape.
        let payload: [String: Any] = [
            "data": wav.base64EncodedString(),
            "models": ["prosody": [String: Any]()],
            "raw_text": false,
        ]
        guard
            let json = try? JSONSerialization.data(withJSONObject: payload),
            let text = String(data: json, encoding: .utf8)
        else { return }
        // Capture only a Sendable String — `Error` is not Sendable across the hop.
        task.send(.string(text)) { [weak self] error in
            guard let self, let error else { return }
            let description = error.localizedDescription
            Task { await self.noteError(description) }
        }
    }

    // MARK: - Receiving

    private func receiveNext() {
        guard running, let task else { return }
        // Reduce the result to Sendable values inside the completion handler,
        // then hop to the actor with only `Data` / `String` in hand.
        task.receive { [weak self] result in
            guard let self else { return }
            switch result {
            case .failure(let error):
                let description = error.localizedDescription
                Task { await self.failed(description) }
            case .success(let message):
                let payload: Data?
                switch message {
                case .string(let s): payload = Data(s.utf8)
                case .data(let d): payload = d
                @unknown default: payload = nil
                }
                Task { await self.received(payload) }
            }
        }
    }

    private func received(_ payload: Data?) {
        if let payload { decode(payload) }
        receiveNext()
    }

    private func failed(_ description: String) {
        noteError(description)
        running = false
    }

    private func noteError(_ description: String) {
        if !loggedError {
            print("[CoachHUD] Hume stream error — analysis paused: \(description)")
            loggedError = true
        }
    }

    // MARK: - Decoding + reduction

    private func decode(_ data: Data) {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        if let err = root["error"] as? String {
            if !loggedError { print("[CoachHUD] Hume error payload: \(err)"); loggedError = true }
            return
        }
        guard
            let prosody = root["prosody"] as? [String: Any],
            let predictions = prosody["predictions"] as? [[String: Any]]
        else { return }

        // Average the per-emotion scores across all predictions in the window.
        var totals: [String: Double] = [:]
        var count = 0
        for prediction in predictions {
            guard let emotions = prediction["emotions"] as? [[String: Any]] else { continue }
            count += 1
            for e in emotions {
                guard let name = e["name"] as? String, let score = (e["score"] as? NSNumber)?.doubleValue else { continue }
                totals[name, default: 0] += score
            }
        }
        guard count > 0, !totals.isEmpty else { return }
        for k in totals.keys { totals[k]! /= Double(count) }

        guard let top = totals.max(by: { $0.value < $1.value }) else { return }
        let reading = EmotionReading(
            topEmotion: top.key,
            score: top.value,
            arousal: Self.arousalProxy(from: totals)
        )
        cont.yield(reading)
    }

    // High-activation expressions add energy; low-activation ones subtract it.
    // Deliberately simple — this is an activation proxy, not affect detection.
    private static let highArousal: [String: Double] = [
        "Anger": 1.0, "Anxiety": 1.0, "Excitement": 1.0, "Distress": 1.0,
        "Fear": 1.0, "Surprise (negative)": 0.8, "Surprise (positive)": 0.7,
        "Determination": 0.6, "Interest": 0.4,
    ]
    private static let lowArousal: [String: Double] = [
        "Calmness": 1.0, "Boredom": 0.8, "Tiredness": 0.7,
        "Contentment": 0.6, "Contemplation": 0.4,
    ]

    static func arousalProxy(from scores: [String: Double]) -> Double {
        var value = 0.0
        for (name, weight) in highArousal { value += (scores[name] ?? 0) * weight }
        for (name, weight) in lowArousal { value -= (scores[name] ?? 0) * weight }
        return value
    }
}
