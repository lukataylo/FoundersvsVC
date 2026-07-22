import Foundation

/// On-rails demo trigger: matches spoken phrases against a fixed rule set and inserts a
/// canned backup slide right after the current one. Runs with NO Anthropic key, on the real
/// local transcript, so the live-voice demo always shows something. Each rail fires once/session.
struct DemoRail: Sendable {
    let id: String
    let keywords: [String]   // lowercased substrings — fires if the utterance contains any
    let slide: Slide
    let detail: String
}

@MainActor
final class RailsEngine {
    private let store: DeckStore
    private let live: LiveSessionState
    private var fired: Set<String> = []

    init(store: DeckStore, live: LiveSessionState) {
        self.store = store
        self.live = live
    }

    static let rails: [DemoRail] = [
        DemoRail(id: "forecast",
                 keywords: ["forecast", "5 year", "five year", "5-year", "projection", "next five years"],
                 slide: Slide(title: "5-Year Forecast", subtitle: "Bottoms-up plan",
                              stats: [Stat(label: "Y1 ARR", value: "$1.4M"),
                                      Stat(label: "Y3 ARR", value: "$9M"),
                                      Stat(label: "Y5 ARR", value: "$28M")]),
                 detail: "Added a 5-year ARR forecast (Y1 $1.4M → Y5 $28M)."),

        DemoRail(id: "retention",
                 keywords: ["churn", "retention", "cohort", "renew", "stick"],
                 slide: Slide(title: "Retention", subtitle: "Why customers stay",
                              bullets: ["Logo retention 94% over 12 months",
                                        "Net revenue retention 112%"],
                              stats: [Stat(label: "NRR", value: "112%")]),
                 detail: "Added retention detail (NRR 112%)."),

        DemoRail(id: "margin",
                 keywords: ["margin", "unit econom", "cac", "payback", "ltv"],
                 slide: Slide(title: "Unit Economics",
                              bullets: ["Gross margin 78%",
                                        "CAC payback 9 months",
                                        "LTV / CAC 4.6x"]),
                 detail: "Added unit economics (78% gross margin, 4.6x LTV/CAC)."),

        DemoRail(id: "moat",
                 keywords: ["competition", "competitor", "defensib", "moat", "crowded"],
                 slide: Slide(title: "Our Moat",
                              bullets: ["3-year proprietary dispatch-data head start",
                                        "Offline-first workflow rivals can't retrofit",
                                        "42 logos compounding a data network effect"]),
                 detail: "Added a defensibility / moat slide."),

        DemoRail(id: "market",
                 keywords: ["market size", "how big", "tam", "sam", "addressable"],
                 slide: Slide(title: "Market Size",
                              stats: [Stat(label: "TAM", value: "$40B"),
                                      Stat(label: "SAM", value: "$12B"),
                                      Stat(label: "Businesses", value: "8M")]),
                 detail: "Added market sizing (TAM $40B)."),

        DemoRail(id: "team",
                 keywords: ["the team", "who are you", "your background", "founders", "why you"],
                 slide: Slide(title: "The Team",
                              bullets: ["2x founder, prior exit in field-service SaaS",
                                        "Ex-Google engineering lead",
                                        "Advisors from Salesforce & ServiceTitan"]),
                 detail: "Added a team slide."),
    ]

    /// Fire the first not-yet-fired rail whose keyword appears in `text`. Returns true if one fired.
    @discardableResult
    func consider(_ text: String) -> Bool {
        let lower = text.lowercased()
        for rail in Self.rails where !fired.contains(rail.id) {
            if rail.keywords.contains(where: { lower.contains($0) }) {
                fire(rail)
                return true
            }
        }
        return false
    }

    private func fire(_ rail: DemoRail) {
        fired.insert(rail.id)
        let target = store.currentIndex + 1   // always > currentIndex → passes the guardrail, appears as the next slide
        let patch = SlidePatch(targetIndex: target,
                               op: .insertBackupSlide(rail.slide),
                               receipt: "on-rails demo: \(rail.id)")
        guard store.apply(patch) == .applied else { return }
        live.objectionCount += 1
        live.suggested = LiveSessionState.SuggestedPatch(
            targetIndex: target, heading: "PATCH ADDED", detail: rail.detail, changeCount: 1, patch: patch)
        print("rails: fired \(rail.id) → inserted slide at \(target)")
    }
}
