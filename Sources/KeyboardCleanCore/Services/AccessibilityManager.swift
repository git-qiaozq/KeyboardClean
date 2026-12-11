import AppKit
import ApplicationServices
import Foundation

@MainActor
public final class AccessibilityManager: ObservableObject {
    @Published public private(set) var isTrusted: Bool

    private var pollTimer: Timer?

    public init() {
        self.isTrusted = AXIsProcessTrusted()
    }

    @discardableResult
    public func refresh() -> Bool {
        let current = AXIsProcessTrusted()
        if isTrusted != current {
            isTrusted = current
        }
        return current
    }

    public func requestPermission(openSystemSettings: Bool = true) {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        let trusted = AXIsProcessTrustedWithOptions(options)
        isTrusted = trusted

        if !trusted && openSystemSettings {
            openAccessibilitySettings()
        }
        startPolling()
    }

    public func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    public func startPolling(interval: TimeInterval = 1.0) {
        guard pollTimer == nil else { return }
        pollTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.refresh() {
                    // Keep state updated; stop fast polling once permission is granted.
                    self.stopPolling()
                }
            }
        }
    }

    public func stopPolling() {
        pollTimer?.invalidate()
        pollTimer = nil
    }
}
