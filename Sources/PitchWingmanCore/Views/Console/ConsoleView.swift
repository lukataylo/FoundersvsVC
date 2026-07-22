import SwiftUI
import AppKit

public struct ConsoleView: View {
    @State private var controller: SessionController
    @State private var store: DeckStore
    @State private var live: LiveSessionState
    @State private var section: NavSection = .live
    @FocusState private var focused: Bool
    @Environment(\.openWindow) private var openWindow

    public init(controller: SessionController) {
        _controller = State(initialValue: controller)
        _store = State(initialValue: controller.store)
        _live = State(initialValue: controller.live)
    }

    /// Open the deck window and put it straight into full screen for screen-sharing.
    private func presentDeck() {
        openWindow(id: "deck")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            if let w = NSApp.windows.first(where: { $0.title == "Deck" }) {
                w.makeKeyAndOrderFront(nil)
                if !w.styleMask.contains(.fullScreen) { w.toggleFullScreen(nil) }
            }
        }
    }

    public var body: some View {
        HStack(spacing: 0) {
            Sidebar(section: $section)
                .frame(width: 240)
            Divider().overlay(Theme.border)
            Group {
                if section == .live {
                    LivePane(store: store, live: live, controller: controller, presentDeck: presentDeck)
                } else {
                    ComingSoonPane(section: section)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.windowBG)
        .foregroundStyle(Theme.ink)
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onAppear { focused = true }
        .onKeyPress(.rightArrow) { store.next(); return .handled }
        .onKeyPress(.leftArrow)  { store.prev(); return .handled }
        .onKeyPress(.space)      { store.next(); return .handled }
    }
}

// MARK: - Sidebar

enum NavSection: String, CaseIterable {
    case prepare = "Prepare", live = "Live", objectionMap = "Objection Map"
    case coachHUD = "Coach HUD", backups = "Backups"

    var subtitle: String {
        switch self {
        case .prepare: "Build your pitch"
        case .live: "Live pitch"
        case .objectionMap: "Track & respond"
        case .coachHUD: "Live guidance"
        case .backups: "Smart answers"
        }
    }
    var icon: String {
        switch self {
        case .prepare: "square.and.pencil"
        case .live: "dot.radiowaves.left.and.right"
        case .objectionMap: "plus.rectangle.on.rectangle"
        case .coachHUD: "waveform.circle"
        case .backups: "tray.full"
        }
    }
}

struct Sidebar: View {
    @Binding var section: NavSection

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 10).fill(Theme.ink)
                    .frame(width: 44, height: 44)
                    .overlay(Text("FS").font(.hn(16, .bold)).foregroundStyle(.white))
                VStack(alignment: .leading, spacing: 1) {
                    Text("FOR SURE").font(.hn(16, .bold))
                    Text("PitchWingman").font(.hn(12)).foregroundStyle(Theme.inkSoft)
                }
            }
            .padding(.horizontal, 20).padding(.top, 24).padding(.bottom, 28)

            VStack(spacing: 4) {
                ForEach(NavSection.allCases, id: \.self) { item in
                    NavRow(item: item, selected: section == item) { section = item }
                }
            }
            .padding(.horizontal, 12)

            Spacer()

            HStack(spacing: 10) {
                Circle().fill(Theme.tagBG).frame(width: 34, height: 34)
                    .overlay(Text("A").font(.hn(14, .medium)))
                VStack(alignment: .leading, spacing: 1) {
                    Text("Alex Founder").font(.hn(13, .medium))
                    Text("Acme Co.").font(.hn(11)).foregroundStyle(Theme.inkSoft)
                }
                Spacer()
                Image(systemName: "chevron.down").font(.hn(11)).foregroundStyle(Theme.inkSoft)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 12).stroke(Theme.border))
            .padding(16)
        }
    }
}

struct NavRow: View {
    let item: NavSection
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: item.icon).font(.hn(15)).frame(width: 20)
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.rawValue).font(.hn(14, .medium))
                    Text(item.subtitle).font(.hn(11))
                        .foregroundStyle(selected ? Color.white.opacity(0.6) : Theme.inkSoft)
                }
                Spacer()
                if item == .live {
                    Circle().fill(Theme.accent).frame(width: 8, height: 8)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 11)
            .foregroundStyle(selected ? Color.white : Theme.ink)
            .background(RoundedRectangle(cornerRadius: 12).fill(selected ? Theme.ink : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Live pane

struct LivePane: View {
    let store: DeckStore
    let live: LiveSessionState
    let controller: SessionController
    let presentDeck: () -> Void

    var upcoming: [Int] { Array(store.patchableRange.prefix(3)) }

    var body: some View {
        HStack(alignment: .top, spacing: 24) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Button(action: presentDeck) {
                        HStack(spacing: 14) {
                            Image(systemName: "play.rectangle.fill").font(.hn(22))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Present Deck — Full Screen").font(.hn(17, .semibold))
                                Text("Share this window in your call").font(.hn(12)).foregroundStyle(.white.opacity(0.65))
                            }
                            Spacer()
                            Image(systemName: "arrow.up.left.and.arrow.down.right").font(.hn(18))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 22).padding(.vertical, 18)
                        .frame(maxWidth: .infinity)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.ink))
                    }
                    .buttonStyle(.plain)

                    LiveHeader(live: live, controller: controller)
                    CurrentSlideCard(store: store)
                    LiveAudioCard(live: live, running: controller.running)
                    TranscriptCard(live: live, running: controller.running)
                }
                .padding(28)
            }
            UpcomingRail(store: store, live: live, upcoming: upcoming)
                .frame(width: 320)
                .padding(.vertical, 28).padding(.trailing, 28)
        }
    }
}

struct LiveHeader: View {
    let live: LiveSessionState
    @Bindable var controller: SessionController

    init(live: LiveSessionState, controller: SessionController) {
        self.live = live
        self._controller = Bindable(controller)
    }

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 8) {
                Label { Text(controller.running ? "LIVE PITCH" : "READY").font(.hn(12, .semibold)).tracking(1) }
                    icon: { Circle().fill(controller.running ? Theme.accent : Theme.inkSoft).frame(width: 8, height: 8) }
                    .foregroundStyle(controller.running ? Theme.accent : Theme.inkSoft)
                Text(controller.running ? "You're live. We're listening." : "Ready when you are.")
                    .font(.hn(30, .bold))
                Text("Providing real-time support and preparing patches.")
                    .font(.hn(14)).foregroundStyle(Theme.inkSoft)
            }
            Spacer()
            HStack(spacing: 12) {
                if controller.running {
                    Waveform(bars: 14, color: Theme.ink).frame(width: 40, height: 20)
                    Text("Listening…").font(.hn(13)).foregroundStyle(Theme.inkSoft)
                    Circle().fill(Theme.accent).frame(width: 7, height: 7)
                    VStack(alignment: .trailing, spacing: 1) {
                        TimerLabel(start: live.startDate)
                        Text("Live pitch").font(.hn(11)).foregroundStyle(Theme.inkSoft)
                    }
                    Button("Stop") { controller.stop() }
                        .font(.hn(13, .medium)).buttonStyle(.plain)
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(Capsule().stroke(Theme.border))
                } else {
                    Button {
                        controller.goLive()
                    } label: {
                        Label("Go Live", systemImage: "dot.radiowaves.left.and.right")
                            .font(.hn(13, .semibold)).foregroundStyle(.white)
                            .padding(.horizontal, 16).padding(.vertical, 9)
                            .background(Capsule().fill(Theme.accent))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

struct TimerLabel: View {
    let start: Date
    var body: some View {
        TimelineView(.periodic(from: start, by: 0.05)) { ctx in
            let e = max(0, ctx.date.timeIntervalSince(start))
            let m = Int(e) / 60, s = Int(e) % 60, cs = Int((e * 100).truncatingRemainder(dividingBy: 100))
            Text(String(format: "%02d:%02d:%02d", m, s, cs))
                .font(.hn(22, .medium)).monospacedDigit()
        }
    }
}

struct CurrentSlideCard: View {
    let store: DeckStore
    var body: some View {
        Card {
            HStack {
                Label { Text("CURRENT SLIDE (LOCKED)").font(.hn(12, .semibold)).tracking(1) }
                    icon: { Image(systemName: "lock.fill").font(.hn(11)) }
                    .foregroundStyle(Theme.inkSoft)
                Spacer()
                Text("Slide \(store.currentIndex + 1) of \(store.slides.count)")
                    .font(.hn(12, .medium))
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(Capsule().stroke(Theme.border))
            }
            SlideThumbnail(slide: store.current)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.border))
        }
    }
}

struct LiveAudioCard: View {
    let live: LiveSessionState
    let running: Bool
    var body: some View {
        Card {
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Label { Text(running ? "LIVE AUDIO" : "AUDIO").font(.hn(12, .semibold)).tracking(1) }
                        icon: { Circle().fill(running ? Theme.accent : Theme.inkSoft).frame(width: 8, height: 8) }
                        .foregroundStyle(running ? Theme.accent : Theme.inkSoft)
                    Text(running ? live.speakerLabel : "Not recording").font(.hn(13)).foregroundStyle(Theme.inkSoft)
                }
                .frame(width: 120, alignment: .leading)
                if running {
                    Waveform(bars: 72, color: Theme.ink, playhead: true).frame(height: 44)
                } else {
                    Rectangle().fill(Theme.border).frame(height: 1).frame(maxWidth: .infinity)
                }
            }
        }
    }
}

struct TranscriptCard: View {
    let live: LiveSessionState
    let running: Bool
    var body: some View {
        Card {
            HStack {
                Text("LIVE TRANSCRIPT & OBJECTIONS").font(.hn(12, .semibold)).tracking(1)
                    .foregroundStyle(Theme.inkSoft)
                Spacer()
                if live.objectionCount > 0 {
                    HStack(spacing: 6) {
                        Circle().fill(Theme.accent).frame(width: 7, height: 7)
                        Text("\(live.objectionCount) live objections").font(.hn(12)).foregroundStyle(Theme.inkSoft)
                    }
                }
            }
            if live.transcript.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: running ? "waveform" : "waveform.slash")
                        .font(.system(size: 26)).foregroundStyle(Theme.inkSoft.opacity(0.6))
                    Text(running ? "Listening for the conversation…" : "Press Go Live to start listening.")
                        .font(.hn(13)).foregroundStyle(Theme.inkSoft)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 28)
            } else {
                VStack(spacing: 14) {
                    ForEach(live.transcript) { u in
                        HStack(alignment: .top, spacing: 16) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(u.time).font(.hn(13, .medium)).monospacedDigit()
                            }.frame(width: 52, alignment: .leading)
                            Text(u.speaker).font(.hn(13, .bold)).frame(width: 72, alignment: .leading)
                            Text(u.text).font(.hn(14)).frame(maxWidth: .infinity, alignment: .leading)
                            ForEach(u.tags, id: \.self) { Tag($0) }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Upcoming rail

struct UpcomingRail: View {
    let store: DeckStore
    let live: LiveSessionState
    let upcoming: [Int]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("UPCOMING SLIDES").font(.hn(12, .semibold)).tracking(1).foregroundStyle(Theme.inkSoft)
            ForEach(upcoming, id: \.self) { idx in
                if let s = live.suggested, s.targetIndex == idx {
                    PatchCard(store: store, live: live, suggestion: s)
                } else {
                    UpcomingCard(index: idx, slide: store.slides[idx])
                }
            }
            HStack {
                Spacer()
                Label { Text("View all slides").font(.hn(12, .medium)) }
                    icon: { Image(systemName: "arrow.right").font(.hn(11)) }
                    .labelStyle(.titleAndIcon)
                    .foregroundStyle(Theme.inkSoft)
                Spacer()
            }
            Spacer()
        }
    }
}

struct UpcomingCard: View {
    let index: Int
    let slide: Slide
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 10) {
                Text("\(index + 1)").font(.hn(13, .medium)).foregroundStyle(Theme.inkSoft)
                Text(slide.title).font(.hn(18, .medium)).lineLimit(3)
            }
            Spacer()
            SlideThumbnail(slide: slide).frame(width: 120)
                .clipShape(RoundedRectangle(cornerRadius: 6))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.cardBG).stroke(Theme.border))
    }
}

struct PatchCard: View {
    let store: DeckStore
    let live: LiveSessionState
    let suggestion: LiveSessionState.SuggestedPatch

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                Text("\(suggestion.targetIndex + 1)").font(.hn(13, .medium)).foregroundStyle(Theme.inkSoft)
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Text("PATCH QUEUED").font(.hn(11, .bold)).tracking(0.5).foregroundStyle(Theme.accent)
                        Image(systemName: "sparkles").font(.hn(10)).foregroundStyle(Theme.accent)
                    }
                    Text(store.slides[suggestion.targetIndex].title).font(.hn(18, .medium))
                }
                Spacer()
            }
            .padding(16)

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(suggestion.heading).font(.hn(11, .bold)).tracking(0.5).foregroundStyle(Theme.accent)
                    Spacer()
                    Text("• \(suggestion.changeCount) change").font(.hn(11)).foregroundStyle(Theme.inkSoft)
                }
                Text(suggestion.detail).font(.hn(14)).foregroundStyle(Theme.ink)
                HStack {
                    Button("Preview patch") {}
                        .font(.hn(12, .medium))
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(RoundedRectangle(cornerRadius: 8).stroke(Theme.border))
                        .buttonStyle(.plain)
                    Spacer()
                    Button {
                        store.apply(suggestion.patch)
                        live.suggested = nil
                        live.objectionCount = max(0, live.objectionCount - 1)
                    } label: {
                        Image(systemName: "arrow.right").font(.hn(15, .bold)).foregroundStyle(.white)
                            .frame(width: 34, height: 34).background(Circle().fill(Theme.accent))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(16)
            .background(Theme.cardBG)
        }
        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.cardBG))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.accent.opacity(0.6), lineWidth: 1.5))
        .shadow(color: Theme.accent.opacity(0.10), radius: 16, y: 6)
    }
}

// MARK: - Shared bits

struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 16) { content }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16).fill(Theme.cardBG).stroke(Theme.border))
    }
}

struct Tag: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.hn(10, .semibold)).tracking(0.5)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(Capsule().fill(Theme.tagBG))
            .foregroundStyle(Theme.inkSoft)
    }
}

struct ComingSoonPane: View {
    let section: NavSection
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: section.icon).font(.system(size: 40)).foregroundStyle(Theme.inkSoft)
            Text(section.rawValue).font(.hn(22, .bold))
            Text(section.subtitle).font(.hn(14)).foregroundStyle(Theme.inkSoft)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
