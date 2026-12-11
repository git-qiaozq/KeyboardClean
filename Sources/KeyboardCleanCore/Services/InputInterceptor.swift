import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

public enum InputInterceptorError: LocalizedError, Equatable, Sendable {
    case accessibilityPermissionDenied
    case eventTapCreationFailed

    public var errorDescription: String? {
        switch self {
        case .accessibilityPermissionDenied:
            return "尚未授予“辅助功能”权限，无法锁定键盘与触控输入。"
        case .eventTapCreationFailed:
            return "无法创建系统输入拦截通道（CGEventTap），请检查系统辅助功能权限设置。"
        }
    }
}

public struct InputLockConfiguration: Equatable, Sendable {
    public var lockTrackpadAndMouse: Bool
    public var lockTouchDisplay: Bool

    public init(lockTrackpadAndMouse: Bool = true, lockTouchDisplay: Bool = true) {
        self.lockTrackpadAndMouse = lockTrackpadAndMouse
        self.lockTouchDisplay = lockTouchDisplay
    }
}

/// Low-level event classifier shared between CGEventTap and unit tests.
public enum InterceptedEventClassifier {
    public static let systemDefinedRawType: UInt32 = 14      // NX_SYSDEFINED (media/volume/brightness keys)
    public static let gestureRawType: UInt32 = 29            // NSEventTypeGesture
    public static let magnifyRawType: UInt32 = 30            // NSEventTypeMagnify
    public static let swipeRawType: UInt32 = 31              // NSEventTypeSwipe
    public static let rotateRawType: UInt32 = 32             // NSEventTypeRotate
    public static let quickLookRawType: UInt32 = 33          // NSEventTypeQuickLook
    public static let pressureRawType: UInt32 = 34           // NSEventTypePressure
    public static let directTouchRawType: UInt32 = 37        // NSEventTypeDirectTouch (PROLED Touch Display)
    public static let changeModeRawType: UInt32 = 38         // NSEventTypeChangeMode
    public static let mouseCancelledRawType: UInt32 = 40     // NSEventTypeMouseCancelled (macOS 26/27+)

    public static func isKeyboardOrFunctionKeyEvent(rawType: UInt32) -> Bool {
        switch rawType {
        case CGEventType.keyDown.rawValue,
             CGEventType.keyUp.rawValue,
             CGEventType.flagsChanged.rawValue,
             systemDefinedRawType:
            return true
        default:
            return false
        }
    }

    public static func isDirectTouchEvent(rawType: UInt32) -> Bool {
        rawType == directTouchRawType
    }

    public static func isMultiTouchGestureEvent(rawType: UInt32) -> Bool {
        switch rawType {
        case gestureRawType,
             magnifyRawType,
             swipeRawType,
             rotateRawType,
             quickLookRawType,
             pressureRawType,
             changeModeRawType:
            return true
        default:
            return false
        }
    }

    public static func isPointerEvent(rawType: UInt32) -> Bool {
        switch rawType {
        case CGEventType.leftMouseDown.rawValue,
             CGEventType.leftMouseUp.rawValue,
             CGEventType.rightMouseDown.rawValue,
             CGEventType.rightMouseUp.rawValue,
             CGEventType.mouseMoved.rawValue,
             CGEventType.leftMouseDragged.rawValue,
             CGEventType.rightMouseDragged.rawValue,
             CGEventType.scrollWheel.rawValue,
             CGEventType.tabletPointer.rawValue,
             CGEventType.tabletProximity.rawValue,
             CGEventType.otherMouseDown.rawValue,
             CGEventType.otherMouseUp.rawValue,
             CGEventType.otherMouseDragged.rawValue,
             mouseCancelledRawType:
            return true
        default:
            return false
        }
    }
}

/// Main-runloop callback context bridged cleanly into the C `CGEventTapCallBack`.
final class EventTapCallbackBox: @unchecked Sendable {
    var machPort: CFMachPort?
    var isActive: Bool = false
    var configuration = InputLockConfiguration()

    /// Tracks active PROLED XDR direct-screen touches so screen wiping never triggers Hold-to-Unlock.
    var activeDirectTouchCount: Int = 0
    var lastDirectTouchUptime: TimeInterval = -100.0
    private let directTouchGraceWindow: TimeInterval = 0.22

    var onPhysicalPointerDown: (@Sendable () -> Void)?
    var onPhysicalPointerUp: (@Sendable () -> Void)?
    var onDirectScreenTouch: (@Sendable () -> Void)?

    func recordExternalDirectTouch(activeTouches: Int) {
        activeDirectTouchCount = max(0, activeTouches)
        lastDirectTouchUptime = ProcessInfo.processInfo.systemUptime
        onDirectScreenTouch?()
    }

    func handleTapEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if isActive, let machPort {
                CGEvent.tapEnable(tap: machPort, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        guard isActive else {
            return Unmanaged.passUnretained(event)
        }

        let rawType = type.rawValue
        let now = ProcessInfo.processInfo.systemUptime

        // 1. Always block every keyboard key, modifier, and top-row function/media key.
        if InterceptedEventClassifier.isKeyboardOrFunctionKeyEvent(rawType: rawType) {
            return nil
        }

        // 2. Track & block PROLED XDR Touch Display direct touches.
        if InterceptedEventClassifier.isDirectTouchEvent(rawType: rawType) {
            lastDirectTouchUptime = now
            if let nsEvent = NSEvent(cgEvent: event), nsEvent.type == .directTouch {
                let touching = nsEvent.touches(matching: .touching, in: nil).filter { $0.type == .direct }
                activeDirectTouchCount = touching.count
            }
            onDirectScreenTouch?()
            return configuration.lockTouchDisplay ? nil : Unmanaged.passUnretained(event)
        }

        let isAssociatedWithScreenTouch =
            activeDirectTouchCount > 0 || (now - lastDirectTouchUptime) <= directTouchGraceWindow

        // 3. Handle primary click down/up for Hold-to-Finish (strictly excluding screen touches!).
        if type == .leftMouseDown {
            if isAssociatedWithScreenTouch {
                onDirectScreenTouch?()
                if configuration.lockTouchDisplay || configuration.lockTrackpadAndMouse {
                    return nil
                }
                return Unmanaged.passUnretained(event)
            } else {
                onPhysicalPointerDown?()
                return configuration.lockTrackpadAndMouse ? nil : Unmanaged.passUnretained(event)
            }
        }

        if type == .leftMouseUp || rawType == InterceptedEventClassifier.mouseCancelledRawType {
            onPhysicalPointerUp?()
            if isAssociatedWithScreenTouch && configuration.lockTouchDisplay {
                return nil
            }
            return configuration.lockTrackpadAndMouse ? nil : Unmanaged.passUnretained(event)
        }

        // 4. Multi-touch gestures & remaining pointer events (moves, drags, scrolls, right-clicks).
        if InterceptedEventClassifier.isMultiTouchGestureEvent(rawType: rawType) ||
           InterceptedEventClassifier.isPointerEvent(rawType: rawType) {
            if isAssociatedWithScreenTouch && configuration.lockTouchDisplay {
                return nil
            }
            if configuration.lockTrackpadAndMouse {
                return nil
            }
        }

        return Unmanaged.passUnretained(event)
    }
}

private let globalEventTapCallback: CGEventTapCallBack = { _, type, event, userInfo in
    guard let userInfo else {
        return Unmanaged.passUnretained(event)
    }
    let box = Unmanaged<EventTapCallbackBox>.fromOpaque(userInfo).takeUnretainedValue()
    return box.handleTapEvent(type: type, event: event)
}

@MainActor
public final class InputInterceptor {
    private let box = EventTapCallbackBox()
    private var runLoopSource: CFRunLoopSource?
    private var isCursorHiddenAndFrozen: Bool = false

    public private(set) var isRunning: Bool = false

    public var onPhysicalPointerDown: (() -> Void)?
    public var onPhysicalPointerUp: (() -> Void)?
    public var onDirectScreenTouch: (() -> Void)?

    public init() {
        box.onPhysicalPointerDown = { [weak self] in
            Task { @MainActor [weak self] in
                self?.onPhysicalPointerDown?()
            }
        }
        box.onPhysicalPointerUp = { [weak self] in
            Task { @MainActor [weak self] in
                self?.onPhysicalPointerUp?()
            }
        }
        box.onDirectScreenTouch = { [weak self] in
            Task { @MainActor [weak self] in
                self?.onDirectScreenTouch?()
            }
        }
    }

    public func notifyDirectTouchFromOverlay(activeTouchCount: Int) {
        box.recordExternalDirectTouch(activeTouches: activeTouchCount)
    }

    public func start(configuration: InputLockConfiguration) -> Result<Void, InputInterceptorError> {
        guard AXIsProcessTrusted() else {
            return .failure(.accessibilityPermissionDenied)
        }

        stop()

        box.configuration = configuration
        box.activeDirectTouchCount = 0
        box.lastDirectTouchUptime = -100.0

        let mask = Self.buildEventMask()
        let retainedSelf = Unmanaged.passUnretained(box).toOpaque()

        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: globalEventTapCallback,
            userInfo: retainedSelf
        ) else {
            return .failure(.eventTapCreationFailed)
        }

        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0) else {
            CFMachPortInvalidate(port)
            return .failure(.eventTapCreationFailed)
        }

        box.machPort = port
        box.isActive = true
        runLoopSource = source

        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)

        if configuration.lockTrackpadAndMouse {
            freezeAndHideCursor()
        }

        isRunning = true
        return .success(())
    }

    public func stop() {
        box.isActive = false
        box.activeDirectTouchCount = 0

        if let port = box.machPort {
            CGEvent.tapEnable(tap: port, enable: false)
            CFMachPortInvalidate(port)
            box.machPort = nil
        }

        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            runLoopSource = nil
        }

        unfreezeAndShowCursor()
        isRunning = false
    }

    private func freezeAndHideCursor() {
        guard !isCursorHiddenAndFrozen else { return }
        CGAssociateMouseAndMouseCursorPosition(0)
        NSCursor.hide()
        isCursorHiddenAndFrozen = true
    }

    private func unfreezeAndShowCursor() {
        guard isCursorHiddenAndFrozen else { return }
        CGAssociateMouseAndMouseCursorPosition(1)
        NSCursor.unhide()
        isCursorHiddenAndFrozen = false
    }

    private static func buildEventMask() -> CGEventMask {
        let rawTypes: [UInt32] = [
            CGEventType.leftMouseDown.rawValue,
            CGEventType.leftMouseUp.rawValue,
            CGEventType.rightMouseDown.rawValue,
            CGEventType.rightMouseUp.rawValue,
            CGEventType.mouseMoved.rawValue,
            CGEventType.leftMouseDragged.rawValue,
            CGEventType.rightMouseDragged.rawValue,
            CGEventType.keyDown.rawValue,
            CGEventType.keyUp.rawValue,
            CGEventType.flagsChanged.rawValue,
            InterceptedEventClassifier.systemDefinedRawType,
            CGEventType.scrollWheel.rawValue,
            CGEventType.tabletPointer.rawValue,
            CGEventType.tabletProximity.rawValue,
            CGEventType.otherMouseDown.rawValue,
            CGEventType.otherMouseUp.rawValue,
            CGEventType.otherMouseDragged.rawValue,
            InterceptedEventClassifier.gestureRawType,
            InterceptedEventClassifier.magnifyRawType,
            InterceptedEventClassifier.swipeRawType,
            InterceptedEventClassifier.rotateRawType,
            InterceptedEventClassifier.quickLookRawType,
            InterceptedEventClassifier.pressureRawType,
            InterceptedEventClassifier.directTouchRawType,
            InterceptedEventClassifier.changeModeRawType,
            InterceptedEventClassifier.mouseCancelledRawType
        ]

        var mask: CGEventMask = 0
        for raw in rawTypes where raw < 63 {
            mask |= (CGEventMask(1) << CGEventMask(raw))
        }
        return mask
    }

    deinit {
        box.isActive = false
        if let port = box.machPort {
            CGEvent.tapEnable(tap: port, enable: false)
            CFMachPortInvalidate(port)
        }
        if isCursorHiddenAndFrozen {
            CGAssociateMouseAndMouseCursorPosition(1)
        }
    }
}
