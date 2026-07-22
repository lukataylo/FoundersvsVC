import SwiftUI
import PitchWingmanCore

@main
struct PitchWingmanApp: App {
    @State private var controller: SessionController
    @State private var settings = AppSettings()
    @Environment(\.openWindow) private var openWindow

    init() {
        let store = DeckStore(deck: .bundled())
        let live = LiveSessionState()
        _controller = State(initialValue: SessionController(store: store, live: live))
    }

    var body: some Scene {
        // Primary: the operator console.
        WindowGroup("PitchWingman", id: "console") {
            ConsoleView(controller: controller)
                .frame(minWidth: 1120, minHeight: 760)
        }

        // Secondary: the deck you screen-share. Opened from the menubar.
        WindowGroup("Deck", id: "deck") {
            DeckView(store: controller.store)
                .frame(minWidth: 960, minHeight: 540)
        }
        .windowStyle(.hiddenTitleBar)

        MenuBarExtra("PitchWingman", systemImage: "sparkles") {
            ControlPanelView(settings: settings, slideCount: controller.store.slides.count) {
                openWindow(id: "deck")
                NSApplication.shared.activate(ignoringOtherApps: true)
            }
        }
        .menuBarExtraStyle(.window)
    }
}
