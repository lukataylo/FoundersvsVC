import SwiftUI

public struct DeckView: View {
    @State private var store: DeckStore
    @FocusState private var focused: Bool

    public init(store: DeckStore) { _store = State(initialValue: store) }

    public var body: some View {
        SlideView(slide: store.current)
            .id(store.current.id)                 // identity = the slide, so patches to it don't animate
            .overlay(alignment: .bottomTrailing) {
                Text("\(store.currentIndex + 1) / \(store.slides.count)")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.white.opacity(0.4))
                    .padding(24)
            }
            .focusable()
            .focusEffectDisabled()
            .focused($focused)
            .onAppear { focused = true }
            .onKeyPress(.rightArrow) { store.next(); return .handled }
            .onKeyPress(.leftArrow)  { store.prev(); return .handled }
            .onKeyPress(.space)      { store.next(); return .handled }
            // Debug/demo safety net: 'p' patches the next slide with a canned stat.
            .onKeyPress(KeyEquivalent("p")) {
                let target = store.currentIndex + 1
                store.apply(SlidePatch(targetIndex: target,
                                       op: .addStat(label: "Churn (net)", value: "2.1%"),
                                       receipt: "debug keypress"))
                return .handled
            }
    }
}
