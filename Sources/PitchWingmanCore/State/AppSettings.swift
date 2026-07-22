import Foundation
import Observation

public enum TranscriptionBackend: String, CaseIterable, Sendable {
    case local  = "Local (on-device)"
    case recall = "Recall.ai bot"
}

/// App-wide settings + integration state, persisted in UserDefaults.
/// ponytail: plaintext UserDefaults, not Keychain — fine for the hackathon; swap to Keychain if it ships.
@MainActor
@Observable
public final class AppSettings {
    private let defaults: UserDefaults

    public var anthropicKey: String { didSet { defaults.set(anthropicKey, forKey: K.anthropic) } }
    public var exaKey: String       { didSet { defaults.set(exaKey, forKey: K.exa) } }
    public var recallKey: String    { didSet { defaults.set(recallKey, forKey: K.recall) } }
    public var backend: TranscriptionBackend {
        didSet { defaults.set(backend.rawValue, forKey: K.backend) }
    }
    public var coachHUDEnabled: Bool { didSet { defaults.set(coachHUDEnabled, forKey: K.coach) } }
    public var autoPatchEnabled: Bool { didSet { defaults.set(autoPatchEnabled, forKey: K.autopatch) } }
    public var didCompleteSetup: Bool { didSet { defaults.set(didCompleteSetup, forKey: K.setup) } }
    public var selectedMicUID: String { didSet { defaults.set(selectedMicUID, forKey: K.mic) } }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        anthropicKey = defaults.string(forKey: K.anthropic) ?? ""
        exaKey       = defaults.string(forKey: K.exa) ?? ""
        recallKey    = defaults.string(forKey: K.recall) ?? ""
        backend      = defaults.string(forKey: K.backend).flatMap(TranscriptionBackend.init) ?? .local
        coachHUDEnabled  = defaults.object(forKey: K.coach) as? Bool ?? true
        autoPatchEnabled = defaults.object(forKey: K.autopatch) as? Bool ?? true
        didCompleteSetup = defaults.bool(forKey: K.setup)
        selectedMicUID   = defaults.string(forKey: K.mic) ?? ""
    }

    /// Which integrations report as connected (a key is present).
    public var anthropicConnected: Bool { !anthropicKey.isEmpty }
    public var exaConnected: Bool { !exaKey.isEmpty }
    public var recallConnected: Bool { !recallKey.isEmpty }

    /// Wipe all integration credentials, return toggles to defaults, and re-trigger first-launch setup.
    public func resetIntegrations() {
        anthropicKey = ""; exaKey = ""; recallKey = ""
        backend = .local
        coachHUDEnabled = true
        autoPatchEnabled = true
        selectedMicUID = ""
        didCompleteSetup = false
    }

    private enum K {
        static let anthropic = "anthropicKey"
        static let exa = "exaKey"
        static let recall = "recallKey"
        static let backend = "backend"
        static let coach = "coachHUDEnabled"
        static let autopatch = "autoPatchEnabled"
        static let setup = "didCompleteSetup"
        static let mic = "selectedMicUID"
    }
}
