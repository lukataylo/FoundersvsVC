import SwiftUI

/// Cheap animated bar waveform — placeholder for real audio levels (audio slice will feed it).
public struct Waveform: View {
    var bars: Int = 64
    var color: Color = Theme.ink
    var playhead: Bool = false

    public init(bars: Int = 64, color: Color = Theme.ink, playhead: Bool = false) {
        self.bars = bars; self.color = color; self.playhead = playhead
    }

    public var body: some View {
        TimelineView(.animation(minimumInterval: 0.06)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            GeometryReader { geo in
                let w = geo.size.width / CGFloat(bars)
                HStack(alignment: .center, spacing: max(1, w * 0.35)) {
                    ForEach(0..<bars, id: \.self) { i in
                        let phase = Double(i) * 0.5 + t * 6
                        let env = 0.35 + 0.65 * abs(sin(Double(i) * 0.9))       // static envelope
                        let h = env * (0.45 + 0.55 * abs(sin(phase)))           // animated
                        RoundedRectangle(cornerRadius: 1)
                            .fill(playhead && i == bars - 8 ? Theme.accent : color.opacity(0.85))
                            .frame(width: max(1, w * 0.65), height: geo.size.height * h)
                    }
                }
                .frame(maxHeight: .infinity, alignment: .center)
            }
        }
    }
}
