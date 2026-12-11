import AppKit
import Foundation

public enum HoldDurationOption: Int, CaseIterable, Identifiable, Sendable {
    case twoSeconds = 2
    case threeSeconds = 3
    case fiveSeconds = 5

    public var id: Int { rawValue }

    public var seconds: TimeInterval {
        TimeInterval(rawValue)
    }

    public var title: String {
        switch self {
        case .twoSeconds:
            return "2 秒"
        case .threeSeconds:
            return "3 秒（推荐）"
        case .fiveSeconds:
            return "5 秒"
        }
    }
}

public enum AutoUnlockOption: Int, CaseIterable, Identifiable, Sendable {
    case off = 0
    case thirtySeconds = 30
    case oneMinute = 60
    case twoMinutes = 120
    case fiveMinutes = 300

    public var id: Int { rawValue }

    public var seconds: Int? {
        rawValue > 0 ? rawValue : nil
    }

    public var title: String {
        switch self {
        case .off:
            return "关闭（手动长按结束）"
        case .thirtySeconds:
            return "30 秒后自动结束"
        case .oneMinute:
            return "1 分钟后自动结束"
        case .twoMinutes:
            return "2 分钟后自动结束"
        case .fiveMinutes:
            return "5 分钟后自动结束"
        }
    }
}

public struct DisplayHardwareStatus: Equatable, Sendable {
    public let primaryDisplayName: String
    public let connectedScreenCount: Int
    public let hasBuiltInMultiTouchDisplay: Bool

    public init(
        primaryDisplayName: String,
        connectedScreenCount: Int,
        hasBuiltInMultiTouchDisplay: Bool
    ) {
        self.primaryDisplayName = primaryDisplayName
        self.connectedScreenCount = connectedScreenCount
        self.hasBuiltInMultiTouchDisplay = hasBuiltInMultiTouchDisplay
    }

    @MainActor
    public static func detectCurrent() -> DisplayHardwareStatus {
        let screens = NSScreen.screens
        let primaryName = NSScreen.main?.localizedName ?? screens.first?.localizedName ?? "Built-in PROLED XDR Display"
        let hasTouch = screens.contains { screen in
            screen.touchCapabilities.contains(.multiTouch)
        }
        return DisplayHardwareStatus(
            primaryDisplayName: primaryName,
            connectedScreenCount: max(1, screens.count),
            hasBuiltInMultiTouchDisplay: hasTouch
        )
    }
}

@MainActor
public final class CleaningPreferences: ObservableObject {
    private enum Keys {
        static let lockTrackpadAndMouse = "kct.lockTrackpadAndMouse"
        static let lockTouchDisplay = "kct.lockTouchDisplay"
        static let holdDuration = "kct.holdDuration"
        static let autoUnlock = "kct.autoUnlock"
        static let lockOnLaunch = "kct.lockOnLaunch"
    }

    private let defaults: UserDefaults

    @Published public var lockTrackpadAndMouse: Bool {
        didSet { defaults.set(lockTrackpadAndMouse, forKey: Keys.lockTrackpadAndMouse) }
    }

    @Published public var lockTouchDisplay: Bool {
        didSet { defaults.set(lockTouchDisplay, forKey: Keys.lockTouchDisplay) }
    }

    @Published public var holdDuration: HoldDurationOption {
        didSet { defaults.set(holdDuration.rawValue, forKey: Keys.holdDuration) }
    }

    @Published public var autoUnlock: AutoUnlockOption {
        didSet { defaults.set(autoUnlock.rawValue, forKey: Keys.autoUnlock) }
    }

    @Published public var lockOnLaunch: Bool {
        didSet { defaults.set(lockOnLaunch, forKey: Keys.lockOnLaunch) }
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        if defaults.object(forKey: Keys.lockTrackpadAndMouse) == nil {
            self.lockTrackpadAndMouse = true
        } else {
            self.lockTrackpadAndMouse = defaults.bool(forKey: Keys.lockTrackpadAndMouse)
        }

        if defaults.object(forKey: Keys.lockTouchDisplay) == nil {
            self.lockTouchDisplay = true
        } else {
            self.lockTouchDisplay = defaults.bool(forKey: Keys.lockTouchDisplay)
        }

        let storedHold = defaults.integer(forKey: Keys.holdDuration)
        self.holdDuration = HoldDurationOption(rawValue: storedHold) ?? .threeSeconds

        let storedAuto = defaults.integer(forKey: Keys.autoUnlock)
        self.autoUnlock = AutoUnlockOption(rawValue: storedAuto) ?? .off

        self.lockOnLaunch = defaults.bool(forKey: Keys.lockOnLaunch)
    }
}
