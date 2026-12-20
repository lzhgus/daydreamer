import Foundation

struct BreakSkipController {
    let difficulty: SkipDifficulty
    let skipDelay: TimeInterval
    /// Skipping is off because today's skips are used up, not because the user chose Strict.
    let isOutOfSkips: Bool

    init(difficulty: SkipDifficulty, skipDelay: TimeInterval = 3, isOutOfSkips: Bool = false) {
        self.difficulty = isOutOfSkips ? .hardcore : difficulty
        self.skipDelay = skipDelay
        self.isOutOfSkips = isOutOfSkips
    }

    func canSkip(elapsedInBreak: TimeInterval) -> Bool {
        switch difficulty {
        case .casual: return true
        case .balanced: return elapsedInBreak >= skipDelay
        case .hardcore: return false
        }
    }

    /// The line at the bottom of the break screen.
    func hint(elapsedInBreak: TimeInterval) -> String {
        if canSkip(elapsedInBreak: elapsedInBreak) { return "Press Esc twice to skip the break" }
        if isOutOfSkips { return "No skips left today — enjoy a full rest" }
        if difficulty == .hardcore { return "Strict mode — enjoy a full rest" }
        return "Skip unlocks in \(Int((skipDelay - elapsedInBreak).rounded(.up)))s..."
    }
}
