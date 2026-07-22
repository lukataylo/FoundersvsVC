import AppKit
import SwiftUI

/// Entry point for the Coach HUD slice.
///
/// `start()` floats a private, borderless, click-through panel in the top-right
/// corner and begins voice-arousal analysis of the investor's audio. The panel
/// is `sharingType = .none`, so it is excluded from screen sharing/recording —
/// only the founder ever sees it. `stop()` tears it down.
@MainActor
public final class CoachHUD {
    private let bus: SessionBus
    private var panel: NSPanel?
    private var engine: EmotionEngine?

    /// Panel canvas size. The card itself (256×116) plus 12pt shadow margins.
    private let panelSize = CGSize(width: 280, height: 140)

    public init(bus: SessionBus) {
        self.bus = bus
    }

    /// Shows the HUD and starts the emotion engine. Idempotent.
    public func start() {
        guard panel == nil else { return }

        let engine = EmotionEngine(bus: bus)
        self.engine = engine

        let hosting = NSHostingView(rootView: CoachHUDView(engine: engine))
        hosting.frame = NSRect(origin: .zero, size: panelSize)

        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: panelSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false            // the SwiftUI card draws its own shadow
        panel.sharingType = .none          // EXCLUDE from screen share / capture
        panel.ignoresMouseEvents = true    // private, non-interactive overlay
        panel.hidesOnDeactivate = false
        panel.contentView = hosting

        positionTopRight(panel)
        panel.orderFrontRegardless()
        self.panel = panel

        engine.start()
    }

    /// Hides the HUD and stops analysis. Idempotent.
    public func stop() {
        engine?.stop()
        engine = nil
        panel?.orderOut(nil)
        panel?.close()
        panel = nil
    }

    private func positionTopRight(_ panel: NSPanel) {
        guard let screen = NSScreen.main else { return }
        let visible = screen.visibleFrame
        let margin: CGFloat = 16
        let x = visible.maxX - panelSize.width - margin
        let y = visible.maxY - panelSize.height - margin
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }
}
