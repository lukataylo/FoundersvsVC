import SwiftUI

/// The menubar control surface: integration status, settings, and reset.
public struct ControlPanelView: View {
    @Bindable var settings: AppSettings
    let slideCount: Int
    var onOpenDeck: () -> Void

    @State private var didReset = false
    @State private var confirmingReset = false

    public init(settings: AppSettings, slideCount: Int, onOpenDeck: @escaping () -> Void) {
        self._settings = Bindable(settings)
        self.slideCount = slideCount
        self.onOpenDeck = onOpenDeck
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: "sparkles").foregroundStyle(.orange)
                Text("PitchWingman").font(.headline)
                Spacer()
                Text("\(slideCount) slides").font(.caption).foregroundStyle(.secondary)
            }

            Divider()

            Text("INTEGRATIONS").font(.caption).foregroundStyle(.secondary)
            keyRow("Anthropic", text: $settings.anthropicKey, connected: settings.anthropicConnected)
            keyRow("Exa (research)", text: $settings.exaKey, connected: settings.exaConnected)

            Picker("Transcription", selection: $settings.backend) {
                ForEach(TranscriptionBackend.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)

            if settings.backend == .recall {
                keyRow("Recall.ai", text: $settings.recallKey, connected: settings.recallConnected)
            }

            Divider()

            Text("BEHAVIOUR").font(.caption).foregroundStyle(.secondary)
            Toggle("Auto-patch upcoming slides", isOn: $settings.autoPatchEnabled)
            Toggle("Coach HUD (arousal cues)", isOn: $settings.coachHUDEnabled)

            Divider()

            HStack {
                Button("Open Deck", action: onOpenDeck)
                Spacer()
                if confirmingReset {
                    Button("Confirm reset", role: .destructive) {
                        settings.resetIntegrations()
                        confirmingReset = false
                        didReset = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { didReset = false }
                    }
                    Button("Cancel") { confirmingReset = false }
                } else if didReset {
                    Label("Reset", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                } else {
                    Button("Reset integrations") { confirmingReset = true }
                }
            }

            Divider()
            Button("Quit PitchWingman") { NSApplication.shared.terminate(nil) }
                .buttonStyle(.plain).foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(width: 320)
    }

    private func keyRow(_ label: String, text: Binding<String>, connected: Bool) -> some View {
        HStack(spacing: 8) {
            Circle().fill(connected ? .green : .secondary.opacity(0.4)).frame(width: 8, height: 8)
            SecureField(label, text: text)
                .textFieldStyle(.roundedBorder)
        }
    }
}
