# KeyboardClean（PROLED 专版）

专为 **MacBook Pro (`Mac17,13` · Apple M5 Pro · Built-in PROLED XDR 触控显示屏 · macOS 27+)** 量身定制的原生输入锁定与显尘清洁工具。

## 核心特性

1. **全键盘、功能键与 `中/英` 指示灯彻底锁定**：结合 `IOHIDEventSystem` 底层按键重映射与 `CGEventTap` 事件拦截，彻底屏蔽内置、外接及虚拟键盘的全部字符键、修饰键（`⌘/⌥/⌃/⇧/fn`）、顶部实体功能键（亮度、音量、媒体等）以及 **`中/英`（Caps Lock 及其绿色物理指示灯）** 和 **`🌐/fn` 地球键**，解锁或退出时无损恢复。
2. **PROLED XDR 触控屏专项锁定（macOS 27 原生适配）**：
   - 基于 `NSScreen.touchCapabilities` 自动识别多点触控屏；
   - 启用 macOS 27 `NSApplication.PresentationOptions.disableScreenCornerInteractions`（配合隐藏程序坞与菜单栏），擦拭屏幕四角与边缘不触发系统手势；
   - **抹布擦屏防误解锁**：双重识别 `NSEventTypeDirectTouch` 与 `NSTouch.TouchType.direct`，用抹布擦拭触控屏持续按压不会误触发长按解锁。
3. **触控板与鼠标可选锁定**：冻结光标移动、点击、滚轮及多指手势，擦拭 Force Touch 触控板不漂移。
4. **PROLED `#000000` 纯黑零发光显尘背景**：覆盖所有连接显示器，让指纹、油污与灰尘清晰显现，状态卡片采用低亮度微光设计不刺眼。
5. **清洁正计时与可选自动结束倒计时**：实时显示已清洁时长（`MM:SS`），支持关闭 / 30 秒 / 1 分钟 / 2 分钟 / 5 分钟自动结束。
6. **全程防止屏幕休眠**：通过 `IOKit` 电源断言在清洁期间保持屏幕常亮，解锁或退出时自动释放。
7. **长按物理触控板/鼠标结束**：无任何键盘解锁快捷键，按住触控板或鼠标左键 2 秒 / 3 秒（默认）/ 5 秒带环形进度动画安全退出。
8. **主窗口 + 顶部菜单栏快捷入口 + 启动即锁定开关**。

## 构建与运行

```zsh
# 运行自动化单元测试
swift test

# 编译 Release 版本并打包签名生成 dist/KeyboardClean.app，同时自动拷贝至 ~/Applications/KeyboardClean.app
./Scripts/build_app.sh

# 启动应用
open ~/Applications/KeyboardClean.app
```

> **首次使用权限说明**：首次点击“开始清洁锁定”时，请按照界面提示在 **系统设置 → 隐私与安全性 → 辅助功能** 中开启 `KeyboardClean` 开关；应用会自动检测授权生效状态。
