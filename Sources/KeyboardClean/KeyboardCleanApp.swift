import AppKit
import Darwin
import KeyboardCleanCore
import SwiftUI

@MainActor
enum AppRuntimeState {
    static let coordinator = CleanSessionCoordinator()
    static var reopenMainWindow: (() -> Void)?
}

@MainActor
final class AppLifecycleDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        installSignalFailsafes()
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        AppRuntimeState.coordinator.handleAppLaunchIfNeeded()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            if let reopen = AppRuntimeState.reopenMainWindow {
                reopen()
            } else {
                for window in sender.windows {
                    window.makeKeyAndOrderFront(nil)
                }
            }
            NSApp.activate(ignoringOtherApps: true)
        }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        AppRuntimeState.coordinator.unlockSession()
        HIDSpecialKeySuppressor.emergencyStripAllTemporaryRules()
        CGAssociateMouseAndMouseCursorPosition(1)
    }

    private func installSignalFailsafes() {
        signal(SIGTERM) { _ in
            HIDSpecialKeySuppressor.emergencyStripAllTemporaryRules()
            CGAssociateMouseAndMouseCursorPosition(1)
            _exit(0)
        }
        signal(SIGINT) { _ in
            HIDSpecialKeySuppressor.emergencyStripAllTemporaryRules()
            CGAssociateMouseAndMouseCursorPosition(1)
            _exit(0)
        }
    }
}

struct MainWindowRootView: View {
    @ObservedObject var coordinator: CleanSessionCoordinator
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        MainWindowView(coordinator: coordinator)
            .onAppear {
                AppRuntimeState.reopenMainWindow = { [openWindow] in
                    openWindow(id: "main-control")
                }
            }
    }
}

@main
struct KeyboardCleanApp: App {
    @NSApplicationDelegateAdaptor(AppLifecycleDelegate.self) private var appDelegate
    @ObservedObject private var coordinator = AppRuntimeState.coordinator

    var body: some Scene {
        Window("KeyboardClean", id: "main-control") {
            MainWindowRootView(coordinator: coordinator)
        }
        .windowResizability(.contentSize)
        .defaultPosition(.center)

        MenuBarExtra(
            "KeyboardClean",
            systemImage: coordinator.isLocked ? "lock.fill" : "keyboard.badge.eye"
        ) {
            MenuBarContentView(coordinator: coordinator)
        }
        .menuBarExtraStyle(.menu)
    }
}
