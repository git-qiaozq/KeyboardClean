import Foundation

/// Testable timer state tracking elapsed cleaning duration and optional auto-unlock countdown.
public struct CleanSessionTimerState: Equatable, Sendable {
    public private(set) var elapsedSeconds: Int = 0
    public let autoUnlockAfterSeconds: Int?

    public var remainingAutoUnlockSeconds: Int? {
        guard let limit = autoUnlockAfterSeconds, limit > 0 else { return nil }
        return max(0, limit - elapsedSeconds)
    }

    public init(autoUnlockAfterSeconds: Int? = nil) {
        if let limit = autoUnlockAfterSeconds, limit > 0 {
            self.autoUnlockAfterSeconds = limit
        } else {
            self.autoUnlockAfterSeconds = nil
        }
    }

    /// Advances session clock by 1 second. Returns `true` if the auto-unlock timer expired on this tick.
    @discardableResult
    public mutating func tickOneSecond() -> Bool {
        elapsedSeconds += 1
        if let limit = autoUnlockAfterSeconds, elapsedSeconds >= limit {
            return true
        }
        return false
    }

    public static func formatMMSS(_ totalSeconds: Int) -> String {
        let clamped = max(0, totalSeconds)
        let minutes = clamped / 60
        let seconds = clamped % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }
}
