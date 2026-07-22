import SwiftUI

/// Renders the real SlideView at 16:9 scaled to fit — the console mirrors exactly what's on the deck.
public struct SlideThumbnail: View {
    let slide: Slide
    public init(slide: Slide) { self.slide = slide }

    public var body: some View {
        GeometryReader { geo in
            let scale = geo.size.width / 1280.0
            SlideView(slide: slide)
                .frame(width: 1280, height: 720)
                .scaleEffect(scale, anchor: .topLeading)
                .frame(width: geo.size.width, height: 720 * scale, alignment: .topLeading)
                .clipped()
        }
        .aspectRatio(16.0 / 9.0, contentMode: .fit)
    }
}
