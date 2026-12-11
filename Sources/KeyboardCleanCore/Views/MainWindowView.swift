import AppKit
import SwiftUI

enum TooltipPlacement {
    case above
    case below
}

/// Instant, flicker-free hover tooltip icon (`?`) that floats a crisp explanation card on mouse hover.
struct HoverHelpIcon: View {
    let text: String
    var placement: TooltipPlacement = .above
    @Binding var isHovered: Bool

    var body: some View {
        Image(systemName: isHovered ? "questionmark.circle.fill" : "questionmark.circle")
            .font(.system(size: 13.5, weight: .regular))
            .foregroundStyle(isHovered ? Color.accentColor : Color.secondary.opacity(0.85))
            .frame(width: 20, height: 20)
            .contentShape(Rectangle())
            .onHover { hovering in
                withAnimation(.easeOut(duration: 0.12)) {
                    isHovered = hovering
                }
            }
            .onTapGesture {
                withAnimation(.easeOut(duration: 0.12)) {
                    isHovered.toggle()
                }
            }
            .overlay(alignment: placement == .above ? .bottom : .top) {
                if isHovered {
                    Text(text)
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(width: 236, alignment: .leading)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(
                            .regularMaterial,
                            in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.15), lineWidth: 1)
                        )
                        .shadow(color: .black.opacity(0.26), radius: 12, x: 0, y: 4)
                        .offset(y: placement == .above ? -24 : 24)
                        .allowsHitTesting(false)
                        .transition(
                            .opacity.combined(
                                with: .scale(
                                    scale: 0.96,
                                    anchor: placement == .above ? .bottom : .top
                                )
                            )
                        )
                }
            }
            .accessibilityLabel(text)
    }
}

/// Custom capsule button style with hover lift, ambient glow, tactile press squish, and sweeping light sheen.
struct AnimatedCleanLockButtonStyle: ButtonStyle {
    let isHovered: Bool
    let shimmerPhase: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        let isPressed = configuration.isPressed

        configuration.label
            .background {
                GeometryReader { proxy in
                    ZStack {
                        LinearGradient(
                            colors: isHovered
                                ? [
                                    Color(red: 0.08, green: 0.58, blue: 1.0),
                                    Color(red: 0.02, green: 0.45, blue: 0.96),
                                    Color(red: 0.0, green: 0.68, blue: 0.92)
                                ]
                                : [
                                    Color(red: 0.04, green: 0.52, blue: 1.0),
                                    Color(red: 0.0, green: 0.40, blue: 0.90)
                                ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )

                        // Sweeping diagonal light sheen on hover
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.0),
                                Color.white.opacity(isHovered ? 0.28 : 0.0),
                                Color.white.opacity(0.0)
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: proxy.size.width * 0.48, height: proxy.size.height * 2.2)
                        .rotationEffect(.degrees(22))
                        .offset(x: (shimmerPhase - 0.5) * proxy.size.width)
                    }
                }
            }
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(isHovered ? 0.55 : 0.25),
                                Color.cyan.opacity(isHovered ? 0.45 : 0.10)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: isHovered ? 1.2 : 0.8
                    )
            )
            .shadow(
                color: Color(red: 0.0, green: 0.58, blue: 1.0).opacity(isPressed ? 0.20 : (isHovered ? 0.46 : 0.18)),
                radius: isPressed ? 6 : (isHovered ? 16 : 6),
                x: 0,
                y: isPressed ? 2 : (isHovered ? 5 : 2)
            )
            .scaleEffect(isPressed ? 0.978 : (isHovered ? 1.018 : 1.0))
            .offset(y: isPressed ? 0.5 : (isHovered ? -1.5 : 0))
            .animation(.spring(response: 0.24, dampingFraction: 0.70), value: isPressed)
    }
}

public struct MainWindowView: View {
    @ObservedObject var coordinator: CleanSessionCoordinator
    @ObservedObject var preferences: CleaningPreferences
    @ObservedObject var accessibility: AccessibilityManager

    public init(coordinator: CleanSessionCoordinator) {
        self.coordinator = coordinator
        self.preferences = coordinator.preferences
        self.accessibility = coordinator.accessibility
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            headerSection
                .zIndex(1)

            if !accessibility.isTrusted || coordinator.lastErrorMessage != nil {
                permissionBanner
                    .zIndex(coordinator.activeHelpID == "permission" ? 100 : 2)
            }

            primaryLockButton
                .zIndex(3)

            settingsGroup
                .zIndex(50)
        }
        .padding(20)
        .frame(width: 440)
        .onAppear {
            coordinator.refreshSystemStatus()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            coordinator.refreshSystemStatus()
        }
    }

    private func helpBinding(for id: String) -> Binding<Bool> {
        Binding(
            get: { coordinator.activeHelpID == id },
            set: { isActive in
                if isActive {
                    coordinator.activeHelpID = id
                } else if coordinator.activeHelpID == id {
                    coordinator.activeHelpID = nil
                }
            }
        )
    }

    private var headerSection: some View {
        HStack(spacing: 13) {
            ZStack {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.05, green: 0.11, blue: 0.22), Color.black],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 46, height: 46)
                    .overlay(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .strokeBorder(Color.cyan.opacity(0.45), lineWidth: 1)
                    )

                Image(systemName: "keyboard.badge.eye.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.cyan)
            }

            HStack(spacing: 8) {
                Text("键盘与触控屏清洁锁")
                    .font(.system(size: 18, weight: .bold))
                Text("PROLED 专版")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.cyan)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Color.cyan.opacity(0.14), in: Capsule())
            }

            Spacer()
        }
    }

    @ViewBuilder
    private var permissionBanner: some View {
        if !accessibility.isTrusted {
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .font(.system(size: 14))

                HStack(spacing: 4) {
                    Text("需授予“辅助功能”权限")
                        .font(.system(size: 13, weight: .semibold))
                    HoverHelpIcon(
                        text: "macOS 要求授予辅助功能权限后，KeyboardClean 才能在清洁期间临时拦截键盘按键、功能键与触控输入。若重装后开关已开仍提示未授权，请先关闭再重新打开一次开关。",
                        placement: .below,
                        isHovered: helpBinding(for: "permission")
                    )
                }

                Spacer()

                Button("前往授权") {
                    accessibility.requestPermission(openSystemSettings: true)
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
                .controlSize(.small)

                Button {
                    accessibility.refresh()
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.orange.opacity(0.30), lineWidth: 1)
            )
        }

        if let error = coordinator.lastErrorMessage {
            HStack(spacing: 6) {
                Image(systemName: "info.circle.fill")
                    .foregroundStyle(.red)
                Text(error)
                    .font(.system(size: 12))
                    .foregroundStyle(.red)
                Spacer()
            }
        }
    }

    private var primaryLockButton: some View {
        Button {
            coordinator.startCleaningSession()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: coordinator.isLockButtonHovered ? "lock.fill" : "lock.open.fill")
                    .font(.system(size: 15.5, weight: .bold))
                    .frame(width: 18)
                    .contentTransition(.symbolEffect(.replace))
                    .scaleEffect(coordinator.isLockButtonHovered ? 1.12 : 1.0)

                Text("开始清洁锁定")
                    .font(.system(size: 15, weight: .bold))

                Spacer()

                HStack(spacing: 4) {
                    Text("长按 \(preferences.holdDuration.rawValue) 秒解锁")
                        .font(.system(size: 12, weight: .medium))
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .bold))
                        .opacity(coordinator.isLockButtonHovered ? 0.95 : 0.55)
                        .offset(x: coordinator.isLockButtonHovered ? 2.5 : 0)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(
                    Color.white.opacity(coordinator.isLockButtonHovered ? 0.25 : 0.16),
                    in: Capsule()
                )
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .padding(.vertical, 13)
            .frame(maxWidth: .infinity)
            .contentShape(Capsule())
        }
        .buttonStyle(
            AnimatedCleanLockButtonStyle(
                isHovered: coordinator.isLockButtonHovered,
                shimmerPhase: coordinator.lockButtonShimmerPhase
            )
        )
        .onHover { hovering in
            withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
                coordinator.isLockButtonHovered = hovering
            }
            if hovering {
                coordinator.lockButtonShimmerPhase = -0.75
                withAnimation(.easeInOut(duration: 0.72)) {
                    coordinator.lockButtonShimmerPhase = 1.35
                }
            } else {
                coordinator.lockButtonShimmerPhase = -0.75
            }
        }
    }

    private var settingsGroup: some View {
        VStack(alignment: .leading, spacing: 0) {
            settingToggleRow(
                id: "touchDisplay",
                icon: "hand.tap.fill",
                title: "锁定 PROLED 触控显示屏",
                helpText: "全屏切换为 #000000 纯黑显尘背景，屏蔽屏幕点击、滑动及屏幕四角边缘手势；抹布擦拭屏幕不会误触发解锁。",
                isOn: $preferences.lockTouchDisplay
            )
            .zIndex(coordinator.activeHelpID == "touchDisplay" ? 60 : 1)

            Divider().padding(.leading, 38)

            settingToggleRow(
                id: "trackpad",
                icon: "rectangle.and.hand.point.up.left.filled",
                title: "同时锁定触控板与外接鼠标",
                helpText: "冻结光标移动、点击、滚轮与多指手势，擦拭触控板或鼠标时不会误点窗口。",
                isOn: $preferences.lockTrackpadAndMouse
            )
            .zIndex(coordinator.activeHelpID == "trackpad" ? 60 : 1)

            Divider().padding(.leading, 38)

            settingPickerRow(
                id: "holdDuration",
                icon: "hand.point.up.braille.fill",
                title: "长按结束清洁时长",
                helpText: "锁定期间无任何键盘解锁快捷键防误触；仅需按住物理触控板或鼠标左键达到设定秒数即可解锁。"
            ) {
                Picker("", selection: $preferences.holdDuration) {
                    ForEach(HoldDurationOption.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }
                .labelsHidden()
                .frame(width: 130)
            }
            .zIndex(coordinator.activeHelpID == "holdDuration" ? 60 : 1)

            Divider().padding(.leading, 38)

            settingPickerRow(
                id: "autoUnlock",
                icon: "timer",
                title: "自动结束倒计时",
                helpText: "到达设定时间后自动解除锁定，清洁期间也可随时提前长按触控板或鼠标结束。"
            ) {
                Picker("", selection: $preferences.autoUnlock) {
                    ForEach(AutoUnlockOption.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }
                .labelsHidden()
                .frame(width: 165)
            }
            .zIndex(coordinator.activeHelpID == "autoUnlock" ? 60 : 1)

            Divider().padding(.leading, 38)

            settingToggleRow(
                id: "lockOnLaunch",
                icon: "bolt.fill",
                title: "打开应用时立即进入锁定",
                helpText: "已授予辅助功能权限时，启动 KeyboardClean 即自动进入纯黑显尘清洁态；平时也可通过顶部菜单栏图标一键锁定。",
                isOn: $preferences.lockOnLaunch
            )
            .zIndex(coordinator.activeHelpID == "lockOnLaunch" ? 60 : 1)
        }
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    private func settingToggleRow(
        id: String,
        icon: String,
        title: String,
        helpText: String,
        isOn: Binding<Bool>
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.tint)
                .frame(width: 20)

            HStack(spacing: 4) {
                Text(title)
                    .font(.system(size: 13.5, weight: .medium))
                HoverHelpIcon(text: helpText, isHovered: helpBinding(for: id))
            }

            Spacer()

            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }

    private func settingPickerRow<Control: View>(
        id: String,
        icon: String,
        title: String,
        helpText: String,
        @ViewBuilder control: () -> Control
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.tint)
                .frame(width: 20)

            HStack(spacing: 4) {
                Text(title)
                    .font(.system(size: 13.5, weight: .medium))
                HoverHelpIcon(text: helpText, isHovered: helpBinding(for: id))
            }

            Spacer()

            control()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}
