import Foundation

/// The contract between the agent "brain" and the deck. Additive-only, small.
public enum PatchOp: Sendable {
    case addBullet(String)
    case addStat(label: String, value: String)
    case insertBackupSlide(Slide)
}

public struct SlidePatch: Sendable {
    public let targetIndex: Int
    public let op: PatchOp
    public let receipt: String   // source/rationale — logged, not rendered

    public init(targetIndex: Int, op: PatchOp, receipt: String) {
        self.targetIndex = targetIndex; self.op = op; self.receipt = receipt
    }
}

public enum PatchResult: Equatable, Sendable {
    case applied
    case rejectedNotAhead     // guardrail: never touch current or past slides
    case rejectedOutOfBounds
    case rejectedTooFull
}
