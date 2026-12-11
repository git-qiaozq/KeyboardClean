import AppKit
import CoreGraphics
import SwiftUI

/// High-level borderless #000000 shield window tailored for PROLED XDR Touch Display.
final class ProLEDShieldWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    init(screen: NSScreen) {
        super.init(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        self.setFrame(screen.frame, display: true)
        self.backgroundColor = NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)
        self.isOpaque = true
        self.hasShadow = false
        self.ignoresMouseEvents = false
        self.acceptsMouseMovedEvents = true
        self.isReleasedWhenClosed = false
        self.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()) + 1)
        self.collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
            .stationary,
            .ignoresCycle
        ]
    }
}

/// Custom hosting view that captures direct touches on the PROLED Touch Display
/// and sets macOS 27 `exclusiveGestureBehavior` so touches never leak or trigger Hold-to-Unlock.
final class DirectTouchShieldHostingView<Content: View>: NSHostingView<Content> {
    var onDirectTouchCountChanged: ((Int) -> Void)?

    required init(rootView: Content) {
        super.init(rootView: rootView)
        configureTouchCapture()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func configureTouchCapture() {
        allowedTouchTypes = [.direct]
        exclusiveGestureBehavior = .exclusive
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func touchesBegan(with event: NSEvent) {
        reportDirectTouches(from: event)
    }

    override func touchesMoved(with event: NSEvent) {
        reportDirectTouches(from: event)
    }

    override func touchesEnded(with event: NSEvent) {
        reportDirectTouches(from: event)
    }

    override func touchesCancelled(with event: NSEvent) {
        onDirectTouchCountChanged?(0)
    }

    private func reportDirectTouches(from event: NSEvent) {
        let activeDirect = event.touches(matching: .touching, in: self).filter { $0.type == .direct }
        onDirectTouchCountChanged?(activeDirect.count)
    }
}

@MainActor
public final class ProLEDOverlayManager {
    private var windows: [ProLEDShieldWindow] = []
    private var savedPresentationOptions: NSApplication.PresentationOptions?
    private var screenObserver: NSObjectProtocol?
    private var contentBuilder: (() -> AnyView)?

    public var onDirectTouchCountChanged: ((Int) -> Void)?
    public private(set) var isPresenting: Bool = false

    public init() {}

    public func present<Content: View>(@ViewBuilder primaryContent: @escaping () -> Content) {
        contentBuilder = { AnyView(primaryContent()) }

        if !isPresenting {
            savedPresentationOptions = NSApp.presentationOptions
            applyLockedPresentationOptions()
            NSApp.activate(ignoringOtherApps: true)
            installScreenChangeObserver()
            isPresenting = true
        }

        rebuildShieldWindows()
    }

    public func updatePrimaryContent<Content: View>(@ViewBuilder primaryContent: @escaping () -> Content) {
        guard isPresenting else { return }
        contentBuilder = { AnyView(primaryContent()) }
        if let firstWindow = windows.first,
           let host = firstWindow.contentView as? DirectTouchShieldHostingView<AnyView>,
           let builder = contentBuilder {
            host.rootView = builder()
        }
    }

    public func dismiss() {
        removeScreenChangeObserver()

        for window in windows {
            window.orderOut(nil)
            window.close()
        }
        windows.removeAll()
        contentBuilder = nil

        if isPresenting {
            NSApp.presentationOptions = savedPresentationOptions ?? []
            savedPresentationOptions = nil
            isPresenting = false
        }
    }

    private func applyLockedPresentationOptions() {
        // Uses macOS 27 `.disableScreenCornerInteractions` paired with `.hideDock` & `.hideMenuBar`
        // so wiping the four corners or top/bottom edges of the PROLED Touch Display triggers zero system UI.
        let lockOptions: NSApplication.PresentationOptions = [
            .hideDock,
            .hideMenuBar,
            .disableProcessSwitching,
            .disableForceQuit,
            .disableSessionTermination,
            .disableHideApplication,
            .disableCursorLocationAssistance,
            .disableScreenCornerInteractions
        ]
        NSApp.presentationOptions = lockOptions
    }

    private func rebuildShieldWindows() {
        for window in windows {
            window.orderOut(nil)
            window.close()
        }
        windows.removeAll()

        let screens = NSScreen.screens
        guard !screens.isEmpty else { return }
        let primaryScreen = NSScreen.main ?? screens[0]

        // Put primary screen window first so index 0 is always the main card screen
        let orderedScreens = [primaryScreen] + screens.filter { $0 !== primaryScreen }

        for (index, screen) in orderedScreens.enumerated() {
            let window = ProLEDShieldWindow(screen: screen)
            let rootView: AnyView
            if index == 0, let builder = contentBuilder {
                rootView = builder()
            } else {
                rootView = AnyView(SecondaryScreenBlackView())
            }

            let hostingView = DirectTouchShieldHostingView(rootView: rootView)
            hostingView.frame = CGRect(origin: .zero, size: screen.frame.size)
            hostingView.autoresizingMask = [.width, .height]
            hostingView.onDirectTouchCountChanged = { [weak self] count in
                self?.onDirectTouchCountChanged?(count)
            }

            window.contentView = hostingView
            window.setFrame(screen.frame, display: true)
            if index == 0 {
                window.makeKeyAndOrderFront(nil)
            } else {
                window.orderFrontRegardless()
            }
            windows.append(window)
        }
    }

    private func installScreenChangeObserver() {
        guard screenObserver == nil else { return }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isPresenting else { return }
                self.rebuildShieldWindows()
            }
        }
    }

    private func removeScreenChangeObserver() {
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
            self.screenObserver = nil
        }
    }
}
