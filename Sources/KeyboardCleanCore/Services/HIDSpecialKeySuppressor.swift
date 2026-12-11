import Foundation
import IOKit.hid

/// Pure rule builder for merging & stripping temporary HID `UserKeyMapping` suppression rules
/// without losing any pre-existing user modifier remappings.
public enum HIDMappingRuleBuilder {
    public static let srcKey = "HIDKeyboardModifierMappingSrc"
    public static let dstKey = "HIDKeyboardModifierMappingDst"

    /// Inert F19 key usage (`UsagePage 0x07, Usage 0x6E`): has no LED, triggers no input-source switch,
    /// and is subsequently swallowed by `CGEventTap`.
    public static let inertSinkUsage: UInt64 = 0x7_0000_006E

    /// Special hardware/HID-handled keys suppressed during cleaning:
    /// - `0x700000039`: Caps Lock / 中/英 key (prevents green LED toggle & CJK input switching)
    /// - `0x700000090`: Keyboard LANG1
    /// - `0x700000091`: Keyboard LANG2
    /// - `0xFF0100000003`: Apple Vendor Fn / Globe (🌐) key (prevents input source / Emoji HUD)
    public static let suppressedSourceUsages: [UInt64] = [
        0x7_0000_0039,
        0x7_0000_0090,
        0x7_0000_0091,
        0xFF01_0000_0003
    ]

    public static func buildSuppressedMapping(existing: [[String: UInt64]]) -> [[String: UInt64]] {
        let suppressedSet = Set(suppressedSourceUsages)
        var result = existing.filter { rule in
            guard let src = rule[srcKey] else { return true }
            return !suppressedSet.contains(src)
        }
        for src in suppressedSourceUsages {
            result.append([
                srcKey: src,
                dstKey: inertSinkUsage
            ])
        }
        return result
    }

    public static func stripTemporarySuppressionRules(from current: [[String: UInt64]]) -> [[String: UInt64]] {
        let suppressedSet = Set(suppressedSourceUsages)
        return current.filter { rule in
            guard let src = rule[srcKey], let dst = rule[dstKey] else { return true }
            let isOurRule = suppressedSet.contains(src) && dst == inertSinkUsage
            return !isOurRule
        }
    }
}

/// Suppresses `中/英` (Caps Lock + physical LED) and `🌐/fn` at the macOS `IOHIDEventSystem` layer
/// across both built-in Apple keyboards, external keyboards, and Karabiner virtual HID keyboards.
@MainActor
public final class HIDSpecialKeySuppressor {
    private static let dirtyFlagKey = "kct.hidSpecialKeyMappingDirty"
    private static let userKeyMappingProperty = "UserKeyMapping" as CFString
    private static let genericDesktopPage: UInt32 = 0x01
    private static let keyboardUsage: UInt32 = 0x06

    private var savedMappingsByRegistryID: [UInt64: [[String: UInt64]]] = [:]
    public private(set) var isEngaged: Bool = false

    public init() {}

    public func engage() {
        guard !isEngaged else { return }
        savedMappingsByRegistryID.removeAll()

        let client = IOHIDEventSystemClientCreateSimpleClient(kCFAllocatorDefault)
        guard let services = IOHIDEventSystemClientCopyServices(client) as? [IOHIDServiceClient] else {
            return
        }

        UserDefaults.standard.set(true, forKey: Self.dirtyFlagKey)

        for service in services where IOHIDServiceClientConformsTo(service, Self.genericDesktopPage, Self.keyboardUsage) != 0 {
            let existing = Self.readMapping(from: service)
            if let regID = Self.registryID(of: service) {
                savedMappingsByRegistryID[regID] = existing
            }
            let suppressed = HIDMappingRuleBuilder.buildSuppressedMapping(existing: existing)
            _ = IOHIDServiceClientSetProperty(service, Self.userKeyMappingProperty, suppressed as CFArray)
        }

        isEngaged = true
    }

    public func restore() {
        guard isEngaged || !savedMappingsByRegistryID.isEmpty else { return }

        let client = IOHIDEventSystemClientCreateSimpleClient(kCFAllocatorDefault)
        if let services = IOHIDEventSystemClientCopyServices(client) as? [IOHIDServiceClient] {
            for service in services where IOHIDServiceClientConformsTo(service, Self.genericDesktopPage, Self.keyboardUsage) != 0 {
                if let regID = Self.registryID(of: service),
                   let original = savedMappingsByRegistryID[regID] {
                    _ = IOHIDServiceClientSetProperty(service, Self.userKeyMappingProperty, original as CFArray)
                } else {
                    let current = Self.readMapping(from: service)
                    let cleaned = HIDMappingRuleBuilder.stripTemporarySuppressionRules(from: current)
                    _ = IOHIDServiceClientSetProperty(service, Self.userKeyMappingProperty, cleaned as CFArray)
                }
            }
        }

        savedMappingsByRegistryID.removeAll()
        isEngaged = false
        UserDefaults.standard.set(false, forKey: Self.dirtyFlagKey)
    }

    /// Self-heals `UserKeyMapping` on next launch if the app was previously force-killed (`SIGKILL`) mid-lock.
    public func recoverFromUncleanShutdownIfNeeded() {
        guard UserDefaults.standard.bool(forKey: Self.dirtyFlagKey) else { return }
        Self.emergencyStripAllTemporaryRules()
        UserDefaults.standard.set(false, forKey: Self.dirtyFlagKey)
    }

    /// Non-isolated emergency cleanup callable from termination / POSIX signal handlers.
    public nonisolated static func emergencyStripAllTemporaryRules() {
        let client = IOHIDEventSystemClientCreateSimpleClient(kCFAllocatorDefault)
        guard let services = IOHIDEventSystemClientCopyServices(client) as? [IOHIDServiceClient] else {
            return
        }
        let propKey = "UserKeyMapping" as CFString
        for service in services where IOHIDServiceClientConformsTo(service, 0x01, 0x06) != 0 {
            let current = readMapping(from: service)
            let cleaned = HIDMappingRuleBuilder.stripTemporarySuppressionRules(from: current)
            _ = IOHIDServiceClientSetProperty(service, propKey, cleaned as CFArray)
        }
    }

    private nonisolated static func registryID(of service: IOHIDServiceClient) -> UInt64? {
        let raw = IOHIDServiceClientGetRegistryID(service)
        if let num = raw as? NSNumber {
            return num.uint64Value
        }
        return nil
    }

    private nonisolated static func readMapping(from service: IOHIDServiceClient) -> [[String: UInt64]] {
        guard let prop = IOHIDServiceClientCopyProperty(service, "UserKeyMapping" as CFString) else {
            return []
        }
        if let dictArray = prop as? [[String: NSNumber]] {
            return dictArray.map { dict in
                var converted: [String: UInt64] = [:]
                for (k, v) in dict {
                    converted[k] = v.uint64Value
                }
                return converted
            }
        }
        return []
    }
}
