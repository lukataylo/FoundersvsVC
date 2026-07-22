import SwiftUI

/// The private coach card the founder sees top-right. Small, calm, and always
/// carrying its disclaimer. Reads state from `EmotionEngine` (@Observable).
struct CoachHUDView: View {
    var engine: EmotionEngine

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            activePill

            if let card = engine.currentCard {
                VStack(alignment: .leading, spacing: 6) {
                    chip(card.label, tone: card.tone)
                    Text(card.line)
                        .font(.hn(13))
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            } else {
                Text("listening for vocal-energy shifts…")
                    .font(.hn(11))
                    .foregroundStyle(Theme.inkSoft)
            }

            Spacer(minLength: 2)
            footer
        }
        .padding(14)
        .frame(width: 256, height: 116, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.cardBG))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Theme.border, lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.14), radius: 12, x: 0, y: 4)
        .padding(12) // room for the shadow inside the panel
        .animation(.easeInOut(duration: 0.25), value: engine.currentCard)
    }

    // MARK: - Pieces

    private var activePill: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(Theme.accent)
                .frame(width: 6, height: 6)
            Text("analysis active")
                .font(.hn(10, .medium))
                .tracking(0.4)
                .foregroundStyle(Theme.inkSoft)
        }
    }

    private func chip(_ text: String, tone: CoachTone) -> some View {
        Text(text)
            .font(.hn(9, .bold))
            .tracking(0.6)
            .foregroundStyle(toneColor(tone))
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Capsule().fill(Theme.tagBG))
    }

    private var footer: some View {
        Text("voice-arousal estimate — not emotion or truthfulness")
            .font(.hn(9))
            .foregroundStyle(Theme.inkSoft)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }

    private func toneColor(_ tone: CoachTone) -> Color {
        switch tone {
        case .tension, .skepticism: return Theme.accent
        case .engagement: return Theme.ink
        }
    }
}
