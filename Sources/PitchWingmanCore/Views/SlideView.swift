import SwiftUI

/// Pure function of a Slide value. Big type — it's a screen-shared video feed, keep it readable.
public struct SlideView: View {
    let slide: Slide

    public init(slide: Slide) { self.slide = slide }

    public var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            if slide.isBackup {
                Text("BACKUP")
                    .font(.system(size: 18, weight: .bold))
                    .tracking(4)
                    .foregroundStyle(.orange)
            }
            Text(slide.title)
                .font(.system(size: 64, weight: .bold))
                .foregroundStyle(.white)
            if let subtitle = slide.subtitle {
                Text(subtitle)
                    .font(.system(size: 32, weight: .regular))
                    .foregroundStyle(.white.opacity(0.7))
            }

            if !slide.bullets.isEmpty {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(slide.bullets, id: \.self) { bullet in
                        HStack(alignment: .top, spacing: 16) {
                            Text("•").font(.system(size: 34, weight: .bold)).foregroundStyle(.orange)
                            Text(bullet).font(.system(size: 34)).foregroundStyle(.white.opacity(0.92))
                        }
                    }
                }
            }

            if !slide.stats.isEmpty {
                HStack(spacing: 24) {
                    ForEach(slide.stats) { stat in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(stat.value).font(.system(size: 48, weight: .bold)).foregroundStyle(.white)
                            Text(stat.label).font(.system(size: 22)).foregroundStyle(.white.opacity(0.6))
                        }
                        .padding(24)
                        .background(RoundedRectangle(cornerRadius: 16).fill(.white.opacity(0.06)))
                    }
                }
            }
            Spacer()
        }
        .padding(80)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.black)
    }
}
