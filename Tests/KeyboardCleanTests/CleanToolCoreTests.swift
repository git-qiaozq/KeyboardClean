import CoreGraphics
import Foundation
import Testing
@testable import KeyboardCleanCore

@Suite("KeyboardCleanTool 核心状态机与拦截测试")
struct CleanToolCoreTests {

    @Test("物理触控板/鼠标长按满设定时长后精确触发解锁")
    func holdToUnlockCompletesAfterRequiredDuration() {
        var machine = HoldToUnlockStateMachine(requiredDuration: 3.0)
        #expect(!machine.isHolding)
        #expect(machine.progress == 0.0)

        machine.handlePointerDown(at: 100.0, isDirectScreenTouch: false)
        #expect(machine.isHolding)

        let midTick = machine.tick(at: 101.5)
        #expect(!midTick)
        #expect(abs(machine.progress - 0.5) < 0.001)
        #expect(abs(machine.remainingSeconds - 1.5) < 0.001)

        // Reaching full 3.0 seconds triggers unlock strictly once
        let completedTick = machine.tick(at: 103.0)
        #expect(completedTick)
        #expect(machine.isCompleted)
        #expect(!machine.isHolding)
        #expect(machine.progress == 1.0)

        let postCompleteTick = machine.tick(at: 103.5)
        #expect(!postCompleteTick)
    }

    @Test("中途松开按键立即归零，防误触不解锁")
    func holdReleasedEarlyResetsImmediately() {
        var machine = HoldToUnlockStateMachine(requiredDuration: 3.0)
        machine.handlePointerDown(at: 10.0, isDirectScreenTouch: false)
        let nearComplete = machine.tick(at: 12.8)
        #expect(!nearComplete)
        #expect(machine.progress > 0.9)

        machine.handlePointerUp()
        #expect(!machine.isHolding)
        #expect(machine.progress == 0.0)
        #expect(!machine.isCompleted)
    }

    @Test("抹布擦拭 PROLED 触控屏长按不会启动或完成解锁")
    func directScreenTouchNeverUnlocks() {
        var machine = HoldToUnlockStateMachine(requiredDuration: 2.0)

        // Direct touch on PROLED screen must never begin a hold
        machine.handlePointerDown(at: 50.0, isDirectScreenTouch: true)
        #expect(!machine.isHolding)
        let screenTick = machine.tick(at: 55.0)
        #expect(!screenTick)
        #expect(!machine.isCompleted)

        // Even if a hold was active, detecting a direct screen touch cancels it
        machine.handlePointerDown(at: 60.0, isDirectScreenTouch: false)
        let halfTick = machine.tick(at: 61.0)
        #expect(!halfTick)
        machine.handleDirectScreenTouchDetected()
        #expect(!machine.isHolding)
        #expect(machine.progress == 0.0)
    }

    @Test("清洁正计时与自动解锁倒计时状态机")
    func sessionTimerFormattingAndAutoUnlock() {
        #expect(CleanSessionTimerState.formatMMSS(0) == "00:00")
        #expect(CleanSessionTimerState.formatMMSS(65) == "01:05")
        #expect(CleanSessionTimerState.formatMMSS(600) == "10:00")

        var manualTimer = CleanSessionTimerState(autoUnlockAfterSeconds: nil)
        #expect(manualTimer.remainingAutoUnlockSeconds == nil)
        for _ in 0..<120 {
            let expired = manualTimer.tickOneSecond()
            #expect(!expired)
        }
        #expect(manualTimer.elapsedSeconds == 120)

        var countdownTimer = CleanSessionTimerState(autoUnlockAfterSeconds: 3)
        #expect(countdownTimer.remainingAutoUnlockSeconds == 3)
        let t1 = countdownTimer.tickOneSecond()
        #expect(!t1)
        #expect(countdownTimer.remainingAutoUnlockSeconds == 2)
        let t2 = countdownTimer.tickOneSecond()
        #expect(!t2)
        #expect(countdownTimer.remainingAutoUnlockSeconds == 1)
        let t3 = countdownTimer.tickOneSecond()
        #expect(t3)
        #expect(countdownTimer.remainingAutoUnlockSeconds == 0)
    }

    @Test("事件分类器覆盖全键盘、多媒体功能键、PROLED 直接触控与鼠标手势")
    func eventClassifierCoverage() {
        #expect(InterceptedEventClassifier.isKeyboardOrFunctionKeyEvent(rawType: CGEventType.keyDown.rawValue))
        #expect(InterceptedEventClassifier.isKeyboardOrFunctionKeyEvent(rawType: CGEventType.keyUp.rawValue))
        #expect(InterceptedEventClassifier.isKeyboardOrFunctionKeyEvent(rawType: CGEventType.flagsChanged.rawValue))
        #expect(InterceptedEventClassifier.isKeyboardOrFunctionKeyEvent(rawType: 14)) // NX_SYSDEFINED media/function keys

        #expect(InterceptedEventClassifier.isDirectTouchEvent(rawType: 37))
        #expect(InterceptedEventClassifier.isMultiTouchGestureEvent(rawType: 29))
        #expect(InterceptedEventClassifier.isPointerEvent(rawType: CGEventType.leftMouseDown.rawValue))
        #expect(InterceptedEventClassifier.isPointerEvent(rawType: 40)) // macOS 26/27 MouseCancelled
    }

    @Test("CGEventTap 回调盒正确吞掉按键并区分屏幕触摸与物理触控板按压")
    func callbackBoxSwallowsInputsAndFiltersScreenTouches() {
        final class Counters: @unchecked Sendable {
            var physicalDown = 0
            var physicalUp = 0
            var screenTouch = 0
        }

        let box = EventTapCallbackBox()
        box.isActive = true
        box.configuration = InputLockConfiguration(lockTrackpadAndMouse: true, lockTouchDisplay: true)

        let counters = Counters()
        box.onPhysicalPointerDown = { counters.physicalDown += 1 }
        box.onPhysicalPointerUp = { counters.physicalUp += 1 }
        box.onDirectScreenTouch = { counters.screenTouch += 1 }

        // 1. Key events are swallowed (nil)
        if let keyEvent = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true) {
            let res = box.handleTapEvent(type: .keyDown, event: keyEvent)
            #expect(res == nil)
        }

        // 2. Physical mouse/trackpad down triggers Hold-to-Unlock callback while still swallowing the click
        if let downEvent = CGEvent(
            mouseEventSource: nil,
            mouseType: .leftMouseDown,
            mouseCursorPosition: .zero,
            mouseButton: .left
        ),
        let upEvent = CGEvent(
            mouseEventSource: nil,
            mouseType: .leftMouseUp,
            mouseCursorPosition: .zero,
            mouseButton: .left
        ) {
            #expect(box.handleTapEvent(type: .leftMouseDown, event: downEvent) == nil)
            #expect(counters.physicalDown == 1)

            #expect(box.handleTapEvent(type: .leftMouseUp, event: upEvent) == nil)
            #expect(counters.physicalUp == 1)

            // 3. When PROLED Touch Display reports active touch, synthesized leftMouseDown must NOT trigger physicalDown!
            box.recordExternalDirectTouch(activeTouches: 1)
            #expect(counters.screenTouch == 1)
            #expect(box.handleTapEvent(type: .leftMouseDown, event: downEvent) == nil)
            #expect(counters.physicalDown == 1) // unchanged!
            #expect(counters.screenTouch == 2)
        }
    }

    @Test("用户偏好默认适配 PROLED 触控版并支持持久化")
    @MainActor
    func preferencesDefaultsAndPersistence() {
        let suiteName = "com.keyboardclean.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let prefs = CleaningPreferences(defaults: defaults)
        #expect(prefs.lockTouchDisplay == true)
        #expect(prefs.lockTrackpadAndMouse == true)
        #expect(prefs.holdDuration == .threeSeconds)
        #expect(prefs.autoUnlock == .off)
        #expect(prefs.lockOnLaunch == false)

        prefs.holdDuration = .fiveSeconds
        prefs.autoUnlock = .twoMinutes
        prefs.lockOnLaunch = true

        let reloaded = CleaningPreferences(defaults: defaults)
        #expect(reloaded.holdDuration == .fiveSeconds)
        #expect(reloaded.autoUnlock == .twoMinutes)
        #expect(reloaded.lockOnLaunch == true)
    }

    @Test("HID 底层按键抑制规则正确屏蔽中/英键与地球键，并在恢复时保留用户原有修饰键映射")
    func hidMappingRuleBuilderPreservesCustomRulesAndSuppressesCapsLock() {
        let customRule: [String: UInt64] = [
            HIDMappingRuleBuilder.srcKey: 0x7_0000_00E6, // Right Option
            HIDMappingRuleBuilder.dstKey: 0x7_0000_00E4  // Right Control
        ]

        let merged = HIDMappingRuleBuilder.buildSuppressedMapping(existing: [customRule])
        #expect(merged.count == 1 + HIDMappingRuleBuilder.suppressedSourceUsages.count)
        #expect(merged.contains { $0 == customRule })
        #expect(merged.contains {
            $0[HIDMappingRuleBuilder.srcKey] == 0x7_0000_0039 &&
            $0[HIDMappingRuleBuilder.dstKey] == HIDMappingRuleBuilder.inertSinkUsage
        })

        let stripped = HIDMappingRuleBuilder.stripTemporarySuppressionRules(from: merged)
        #expect(stripped == [customRule])
    }
}
