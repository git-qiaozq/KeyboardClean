import AppKit
import SwiftUI

public struct MenuBarContentView: View {
    @ObservedObject var coordinator: CleanSessionCoordinator
    @ObservedObject var preferences: CleaningPreferences
    @ObservedObject var accessibility: AccessibilityManager
    @Environment(\.openWindow) private var openWindow

    public init(coordinator: CleanSessionCoordinator) {
        self.coordinator = coordinator
        self.preferences = coordinator.preferences
        self.accessibility = coordinator.accessibility
    }

    public var body: some View {
        Button {
            coordinator.startCleaningSession()
        } label: {
            Label(
                coordinator.isLocked ? "清洁锁定进行中…" : "立即开始清洁锁定",
                systemImage: "lock.fill"
            )
        }
        .disabled(coordinator.isLocked)

        if !accessibility.isTrusted {
            Button {
                accessibility.requestPermission(openSystemSettings: true)
            } label: {
                Label("授权辅助功能权限…", systemImage: "exclamationmark.shield")
            }
        }

        Divider()

        Toggle("锁定 PROLED 触控显示屏", isOn: $preferences.lockTouchDisplay)
        Toggle("锁定触控板与外接鼠标", isOn: $preferences.lockTrackpadAndMouse)

        Menu("长按解锁时长（当前 \(preferences.holdDuration.rawValue) 秒）") {
            Picker("长按解锁时长", selection: $preferences.holdDuration) {
                ForEach(HoldDurationOption.allCases) { option in
                    Text(option.title).tag(option)
                }
            }
        }

        Menu("自动结束倒计时") {
            Picker("自动结束倒计时", selection: $preferences.autoUnlock) {
                ForEach(AutoUnlockOption.allCases) { option in
                    Text(option.title).tag(option)
                }
            }
        }

        Divider()

        Button {
            openWindow(id: "main-control")
            NSApp.activate(ignoringOtherApps: true)
        } label: {
            Label("打开主设置窗口…", systemImage: "macwindow")
        }

        Divider()

        Button("退出 KeyboardClean") {
            coordinator.unlockSession()
            NSApp.terminate(nil)
        }
    }
}
