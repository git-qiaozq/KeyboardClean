import AppKit
import Foundation
import SwiftUI

@MainActor
public final class CleanSessionCoordinator: ObservableObject {
    public let preferences: CleaningPreferences
    public let accessibility: AccessibilityManager
    public let holdDetector: HoldToUnlockDetector

    private let interceptor = InputInterceptor()
    private let hidSuppressor = HIDSpecialKeySuppressor()
    private let overlayManager = ProLEDOverlayManager()
    private let sleepPreventer = DisplaySleepPreventer()

    private var timerState = CleanSessionTimerState()
    private var sessionTimer: Timer?
    private var didHandleInitialLaunch = false

    @Published public private(set) var isLocked: Bool = false
    @Published public private(set) var elapsedSeconds: Int = 0
    @Published public private(set) var remainingAutoUnlockSeconds: Int?
    @Published public private(set) var hardwareStatus: DisplayHardwareStatus
    @Published public var lastErrorMessage: String?
    @Published public var activeHelpID: String?
    @Published public var isLockButtonHovered: Bool = false
    @Published public var lockButtonShimmerPhase: CGFloat = -0.75

    public init(
        preferences: CleaningPreferences? = nil,
        accessibility: AccessibilityManager? = nil
    ) {
        let resolvedPrefs = preferences ?? CleaningPreferences()
        let resolvedAX = accessibility ?? AccessibilityManager()
        self.preferences = resolvedPrefs
        self.accessibility = resolvedAX
        self.holdDetector = HoldToUnlockDetector(requiredDuration: resolvedPrefs.holdDuration.seconds)
        self.hardwareStatus = DisplayHardwareStatus.detectCurrent()

        bindCallbacks()
    }

    private func bindCallbacks() {
        interceptor.onPhysicalPointerDown = { [weak self] in
            self?.holdDetector.handlePhysicalPointerDown()
        }
        interceptor.onPhysicalPointerUp = { [weak self] in
            self?.holdDetector.handlePhysicalPointerUp()
        }
        interceptor.onDirectScreenTouch = { [weak self] in
            self?.holdDetector.handleDirectScreenTouch()
        }
        overlayManager.onDirectTouchCountChanged = { [weak self] activeCount in
            self?.interceptor.notifyDirectTouchFromOverlay(activeTouchCount: activeCount)
            if activeCount > 0 {
                self?.holdDetector.handleDirectScreenTouch()
            }
        }
        holdDetector.onUnlockCompleted = { [weak self] in
            self?.unlockSession()
        }
    }

    public func refreshSystemStatus() {
        hardwareStatus = DisplayHardwareStatus.detectCurrent()
        if !accessibility.refresh() {
            accessibility.startPolling()
        }
    }

    public func handleAppLaunchIfNeeded() {
        guard !didHandleInitialLaunch else { return }
        didHandleInitialLaunch = true
        hidSuppressor.recoverFromUncleanShutdownIfNeeded()
        refreshSystemStatus()

        guard preferences.lockOnLaunch else { return }
        if accessibility.isTrusted {
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(300))
                self?.startCleaningSession()
            }
        } else {
            lastErrorMessage = "已开启“启动即锁定”，但尚未授予辅助功能权限。请先完成下方权限授权。"
        }
    }

    public func startCleaningSession() {
        guard !isLocked else { return }
        lastErrorMessage = nil
        hardwareStatus = DisplayHardwareStatus.detectCurrent()

        guard accessibility.refresh() else {
            lastErrorMessage = "请先在“系统设置 → 隐私与安全性 → 辅助功能”中允许本应用，授权后即可一键锁定。"
            accessibility.requestPermission(openSystemSettings: true)
            return
        }

        let lockConfig = InputLockConfiguration(
            lockTrackpadAndMouse: preferences.lockTrackpadAndMouse,
            lockTouchDisplay: preferences.lockTouchDisplay
        )

        holdDetector.configure(requiredDuration: preferences.holdDuration.seconds)
        timerState = CleanSessionTimerState(autoUnlockAfterSeconds: preferences.autoUnlock.seconds)
        elapsedSeconds = timerState.elapsedSeconds
        remainingAutoUnlockSeconds = timerState.remainingAutoUnlockSeconds

        switch interceptor.start(configuration: lockConfig) {
        case .failure(let error):
            lastErrorMessage = error.localizedDescription
            accessibility.refresh()
            return
        case .success:
            break
        }

        hidSuppressor.engage()
        sleepPreventer.acquire()
        isLocked = true

        overlayManager.present { [weak self] in
            Group {
                if let self {
                    LiveLockStatusCardContainer(coordinator: self)
                } else {
                    Color.black.ignoresSafeArea()
                }
            }
        }

        startSecondTicker()
    }

    public func unlockSession() {
        stopSecondTicker()
        holdDetector.reset()
        hidSuppressor.restore()
        interceptor.stop()
        overlayManager.dismiss()
        sleepPreventer.release()
        isLocked = false
    }

    private func startSecondTicker() {
        stopSecondTicker()
        let timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleSecondTick()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        sessionTimer = timer
    }

    private func stopSecondTicker() {
        sessionTimer?.invalidate()
        sessionTimer = nil
    }

    private func handleSecondTick() {
        guard isLocked else { return }
        let expired = timerState.tickOneSecond()
        elapsedSeconds = timerState.elapsedSeconds
        remainingAutoUnlockSeconds = timerState.remainingAutoUnlockSeconds

        if expired {
            unlockSession()
        }
    }
}

struct LiveLockStatusCardContainer: View {
    @ObservedObject var coordinator: CleanSessionCoordinator

    var body: some View {
        LockStatusCardView(
            elapsedSeconds: coordinator.elapsedSeconds,
            remainingAutoUnlockSeconds: coordinator.remainingAutoUnlockSeconds,
            lockTrackpadAndMouse: coordinator.preferences.lockTrackpadAndMouse,
            lockTouchDisplay: coordinator.preferences.lockTouchDisplay,
            requiredHoldSeconds: coordinator.preferences.holdDuration.rawValue,
            holdDetector: coordinator.holdDetector
        )
    }
}
