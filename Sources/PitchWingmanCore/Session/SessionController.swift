import Foundation
import Observation

/// Owns the live-session spine: the bus and the three loops (transcription, brain, coach HUD).
@MainActor
@Observable
public final class SessionController {
    public let bus = SessionBus()
    public let store: DeckStore
    public let live: LiveSessionState
    public private(set) var running = false

    private var transcription: (any TranscriptionService)?
    private var brain: Brain?
    private var coach: CoachHUD?

    public init(store: DeckStore, live: LiveSessionState) {
        self.store = store
        self.live = live
    }

    public func goLive() {
        guard !running else { return }
        running = true

        brain = Brain(bus: bus, store: store, live: live)
        brain?.start()

        coach = CoachHUD(bus: bus)
        coach?.start()

        if #available(macOS 26.0, *) {
            let svc = LocalTranscriptionService(bus: bus)
            transcription = svc
            Task { [weak self] in
                do { try await svc.start() }
                catch { print("transcription failed to start: \(error)") ; self?.running = false }
            }
        } else {
            print("SpeechTranscriber needs macOS 26; transcription disabled")
        }
    }

    public func stop() {
        guard running else { return }
        running = false
        let t = transcription
        Task { await t?.stop() }
        coach?.stop()
        transcription = nil; brain = nil; coach = nil
    }
}
