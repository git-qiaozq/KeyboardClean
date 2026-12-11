import Foundation
import IOKit.pwr_mgt

@MainActor
public final class DisplaySleepPreventer {
    private var displayAssertionID: IOPMAssertionID = IOPMAssertionID(0)
    private var systemAssertionID: IOPMAssertionID = IOPMAssertionID(0)
    public private(set) var isPreventingSleep: Bool = false

    public init() {}

    public func acquire(reason: String = "KeyboardClean 正在进行键盘与 PROLED 触控屏清洁") {
        guard !isPreventingSleep else { return }

        var dispID = IOPMAssertionID(0)
        let dispResult = IOPMAssertionCreateWithName(
            "PreventUserIdleDisplaySleep" as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            reason as CFString,
            &dispID
        )
        if dispResult == kIOReturnSuccess {
            displayAssertionID = dispID
        }

        var sysID = IOPMAssertionID(0)
        let sysResult = IOPMAssertionCreateWithName(
            "PreventUserIdleSystemSleep" as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            reason as CFString,
            &sysID
        )
        if sysResult == kIOReturnSuccess {
            systemAssertionID = sysID
        }

        isPreventingSleep = (dispResult == kIOReturnSuccess || sysResult == kIOReturnSuccess)
    }

    public func release() {
        if displayAssertionID != 0 {
            IOPMAssertionRelease(displayAssertionID)
            displayAssertionID = 0
        }
        if systemAssertionID != 0 {
            IOPMAssertionRelease(systemAssertionID)
            systemAssertionID = 0
        }
        isPreventingSleep = false
    }

    deinit {
        if displayAssertionID != 0 {
            IOPMAssertionRelease(displayAssertionID)
        }
        if systemAssertionID != 0 {
            IOPMAssertionRelease(systemAssertionID)
        }
    }
}
