import Foundation
import Observation

/// The single choke point. Navigation and patching both go through here on the main actor,
/// so the guardrail (`targetIndex > currentIndex`) is checked against the same index the UI shows —
/// no window where the presenter advances mid-patch.
@MainActor
@Observable
public final class DeckStore {
    public private(set) var slides: [Slide]
    public private(set) var currentIndex: Int = 0
    public private(set) var patchLog: [(patch: SlidePatch, result: PatchResult)] = []

    private let maxBullets = 6
    private let maxStats = 4

    public init(deck: Deck) { self.slides = deck.slides }

    public var current: Slide { slides[currentIndex] }
    public var patchableRange: Range<Int> { (currentIndex + 1)..<slides.count }

    public func next() { currentIndex = min(currentIndex + 1, slides.count - 1) }
    public func prev() { currentIndex = max(currentIndex - 1, 0) }

    @discardableResult
    public func apply(_ patch: SlidePatch) -> PatchResult {
        // Guardrail: only slides strictly ahead of the live one.
        guard patch.targetIndex > currentIndex else { return log(patch, .rejectedNotAhead) }

        switch patch.op {
        case .addBullet(let text):
            guard slides.indices.contains(patch.targetIndex) else { return log(patch, .rejectedOutOfBounds) }
            guard slides[patch.targetIndex].bullets.count < maxBullets else { return log(patch, .rejectedTooFull) }
            slides[patch.targetIndex].bullets.append(text)
            slides[patch.targetIndex].wasPatched = true

        case .addStat(let label, let value):
            guard slides.indices.contains(patch.targetIndex) else { return log(patch, .rejectedOutOfBounds) }
            guard slides[patch.targetIndex].stats.count < maxStats else { return log(patch, .rejectedTooFull) }
            slides[patch.targetIndex].stats.append(Stat(label: label, value: value))
            slides[patch.targetIndex].wasPatched = true

        case .insertBackupSlide(var slide):
            // Insertion index is > currentIndex, so currentIndex (and the live slide) is untouched.
            guard patch.targetIndex <= slides.count else { return log(patch, .rejectedOutOfBounds) }
            slide.isBackup = true
            slide.wasPatched = true
            slides.insert(slide, at: patch.targetIndex)
        }
        return log(patch, .applied)
    }

    @discardableResult
    private func log(_ patch: SlidePatch, _ result: PatchResult) -> PatchResult {
        patchLog.append((patch, result))
        return result
    }
}
