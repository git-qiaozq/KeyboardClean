import SwiftUI

public struct LockStatusCardView: View {
    let elapsedSeconds: Int
    let remainingAutoUnlockSeconds: Int?
    let lockTrackpadAndMouse: Bool
    let lockTouchDisplay: Bool
    let requiredHoldSeconds: Int
    @ObservedObject var holdDetector: HoldToUnlockDetector

    public init(
        elapsedSeconds: Int,
        remainingAutoUnlockSeconds: Int?,
        lockTrackpadAndMouse: Bool,
        lockTouchDisplay: Bool,
        requiredHoldSeconds: Int,
        holdDetector: HoldToUnlockDetector
    ) {
        self.elapsedSeconds = elapsedSeconds
        self.remainingAutoUnlockSeconds = remainingAutoUnlockSeconds
        self.lockTrackpadAndMouse = lockTrackpadAndMouse
        self.lockTouchDisplay = lockTouchDisplay
        self.requiredHoldSeconds = requiredHoldSeconds
        self.holdDetector = holdDetector
    }

    public var body: some View {
        ZStack {
            // PROLED XDR #000000 zero-emission pure black background for maximum dust/smudge visibility
            Color.black
                .ignoresSafeArea()

            VStack(spacing: 18) {
                // Status header pill
                HStack(spacing: 8) {
                    Circle()
                        .fill(holdDetector.isHolding ? Color.cyan : Color.green.opacity(0.85))
                        .frame(width: 8, height: 8)
                    Text(holdDetector.isHolding ? "正在识别解锁按压…" : "清洁锁定进行中 · PROLED 显尘模式")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color(white: 0.78))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.05), in: Capsule())

                // Elapsed cleaning clock
                VStack(spacing: 4) {
                    Text(CleanSessionTimerState.formatMMSS(elapsedSeconds))
                        .font(.system(size: 46, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color(white: 0.88))
                        .contentTransition(.numericText())

                    if let remaining = remainingAutoUnlockSeconds {
                        Text("自动结束剩余 \(CleanSessionTimerState.formatMMSS(remaining))")
                            .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(Color.cyan.opacity(0.8))
                    } else {
                        Text("已清洁时长")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color(white: 0.45))
                    }
                }

                // Active lock badges (strictly single-line, no wrapping)
                HStack(spacing: 8) {
                    statusChip(icon: "keyboard.fill", title: "全键盘与功能键")
                    if lockTouchDisplay {
                        statusChip(icon: "hand.tap.fill", title: "PROLED 触控屏")
                    }
                    if lockTrackpadAndMouse {
                        statusChip(icon: "rectangle.and.hand.point.up.left.filled", title: "触控板与鼠标")
                    }
                    statusChip(icon: "sun.max.fill", title: "防息屏")
                }
                .fixedSize(horizontal: true, vertical: false)

                Divider()
                    .overlay(Color.white.opacity(0.08))

                // Hold-to-unlock interactive indicator
                VStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .stroke(Color.white.opacity(0.10), lineWidth: 5)
                            .frame(width: 54, height: 54)

                        Circle()
                            .trim(from: 0, to: holdDetector.progress)
                            .stroke(
                                Color.cyan,
                                style: StrokeStyle(lineWidth: 5, lineCap: .round)
                            )
                            .rotationEffect(.degrees(-90))
                            .frame(width: 54, height: 54)

                        Image(systemName: holdDetector.isHolding ? "lock.open.fill" : "lock.fill")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(holdDetector.isHolding ? Color.cyan : Color(white: 0.72))
                    }

                    if holdDetector.isHolding {
                        Text(String(format: "继续按住… %.1f 秒后结束清洁", holdDetector.remainingSeconds))
                            .font(.system(size: 13.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Color.cyan)
                    } else {
                        Text("按住物理触控板或鼠标左键 \(requiredHoldSeconds) 秒结束清洁")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Color(white: 0.70))
                    }

                    Text("无键盘解锁快捷键 · 抹布擦拭 PROLED 触控屏不会误解锁")
                        .font(.system(size: 11))
                        .foregroundStyle(Color(white: 0.40))
                }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 24)
            .frame(minWidth: 500)
            .fixedSize(horizontal: true, vertical: false)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color(white: 0.06).opacity(0.92))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
            )
            .padding(32)
        }
    }

    private func statusChip(icon: String, title: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .lineLimit(1)
        }
        .fixedSize(horizontal: true, vertical: false)
        .foregroundStyle(Color(white: 0.65))
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color.white.opacity(0.06), in: Capsule())
    }
}

struct SecondaryScreenBlackView: View {
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            HStack(spacing: 6) {
                Image(systemName: "lock.fill")
                Text("清洁锁定中 · 请在主屏幕查看状态")
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(Color(white: 0.30))
        }
    }
}
