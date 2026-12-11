import Foundation

/// Pure, deterministic state machine for "Hold physical trackpad/mouse button to finish"
/// while ignoring direct PROLED touch-screen wipes.
public struct HoldToUnlockStateMachine: Sendable {
    public var requiredDuration: TimeInterval
    public private(set) var holdStartTime: TimeInterval?
    public private(set) var progress: Double = 0.0
    public private(set) var isCompleted: Bool = false

    public var isHolding: Bool {
        holdStartTime != nil && !isCompleted
    }

    public var remainingSeconds: TimeInterval {
        guard holdStartTime != nil else { return requiredDuration }
        return max(0.0, requiredDuration * (1.0 - progress))
    }

    public init(requiredDuration: TimeInterval = 3.0) {
        self.requiredDuration = max(0.5, requiredDuration)
    }

    public mutating func reset(requiredDuration: TimeInterval? = nil) {
        if let requiredDuration {
            self.requiredDuration = max(0.5, requiredDuration)
        }
        self.holdStartTime = nil
        self.progress = 0.0
        self.isCompleted = false
    }

    /// Starts a hold only if it originates from a physical trackpad/mouse press (not a direct screen touch).
    public mutating func handlePointerDown(at timestamp: TimeInterval, isDirectScreenTouch: Bool) {
        if isDirectScreenTouch {
            cancelHold()
            return
        }
        guard holdStartTime == nil, !isCompleted else { return }
        holdStartTime = timestamp
        progress = 0.0
    }

    public mutating func handlePointerUp() {
        guard !isCompleted else { return }
        cancelHold()
    }

    public mutating func handleDirectScreenTouchDetected() {
        guard !isCompleted else { return }
        cancelHold()
    }

    public mutating func cancelHold() {
        holdStartTime = nil
        progress = 0.0
    }

    /// Advances progress to `timestamp`. Returns `true` strictly on the tick that reaches 100%.
    @discardableResult
    public mutating func tick(at timestamp: TimeInterval) -> Bool {
        guard let start = holdStartTime, !isCompleted else { return false }
        let elapsed = max(0.0, timestamp - start)
        let ratio = min(1.0, elapsed / requiredDuration)
        progress = ratio
        if ratio >= 1.0 {
            isCompleted = true
            holdStartTime = nil
            return true
        }
        return false
    }
}

@MainActor
public final class HoldToUnlockDetector: ObservableObject {
    @Published public private(set) var isHolding: Bool = false
    @Published public private(set) var progress: Double = 0.0
    @Published public private(set) var remainingSeconds: Double = 3.0

    private var machine: HoldToUnlockStateMachine
    private var frameTimer: Timer?
    public var onUnlockCompleted: (() -> Void)?

    public init(requiredDuration: TimeInterval = 3.0) {
        self.machine = HoldToUnlockStateMachine(requiredDuration: requiredDuration)
        self.remainingSeconds = requiredDuration
    }

    public func configure(requiredDuration: TimeInterval) {
        stopTimer()
        machine.reset(requiredDuration: requiredDuration)
        syncPublishedState()
    }

    public func reset() {
        stopTimer()
        machine.reset()
        syncPublishedState()
    }

    public func handlePhysicalPointerDown() {
        let now = ProcessInfo.processInfo.systemUptime
        machine.handlePointerDown(at: now, isDirectScreenTouch: false)
        syncPublishedState()
        startTimerIfNeeded()
    }

    public func handlePhysicalPointerUp() {
        machine.handlePointerUp()
        stopTimer()
        syncPublishedState()
    }

    public func handleDirectScreenTouch() {
        if machine.isHolding {
            machine.handleDirectScreenTouchDetected()
            stopTimer()
            syncPublishedState()
        }
    }

    private func startTimerIfNeeded() {
        guard frameTimer == nil, machine.isHolding else { return }
        frameTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.stepFrame()
            }
        }
        if let frameTimer {
            RunLoop.main.add(frameTimer, forMode: .common)
        }
    }

    private func stepFrame() {
        let now = ProcessInfo.processInfo.systemUptime
        let completed = machine.tick(at: now)
        syncPublishedState()
        if completed {
            stopTimer()
            onUnlockCompleted?()
        }
    }

    private func stopTimer() {
        frameTimer?.invalidate()
        frameTimer = nil
    }

    private func syncPublishedState() {
        isHolding = machine.isHolding
        progress = machine.progress
        remainingSeconds = machine.remainingSeconds
    }
}
