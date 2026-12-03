import Cocoa

/// 工具栏点击时在鼠标位置弹出的终端选择菜单（#5）。
///
/// 默认终端排第一并打勾、初始高亮，回车即可打开；数字键 1–9 对应各项；
/// 底部「设置…」打开设置界面。Esc 或点菜单外取消。
@MainActor
enum TerminalMenu {
    enum Choice {
        case terminal(TerminalManager.Terminal)
        case settings
    }

    /// 弹出菜单并阻塞到用户选择或取消。取消时返回 nil。
    static func pick() -> Choice? {
        let app = NSApplication.shared
        // 设置窗口开着时（.regular）不改，避免 Dock 图标消失
        if app.activationPolicy() != .regular { app.setActivationPolicy(.accessory) }
        app.activate(ignoringOtherApps: true)

        let target = Target()
        let menu = NSMenu()
        menu.autoenablesItems = false

        let preferred = TerminalManager.resolvedTerminal()
        let installed = TerminalManager.Terminal.allCases.filter { $0.isInstalled }
        let ordered = [preferred] + installed.filter { $0 != preferred }

        for (index, terminal) in ordered.enumerated() {
            let key = index < 9 ? "\(index + 1)" : ""
            let item = NSMenuItem(title: terminal.displayName, action: #selector(Target.pick(_:)), keyEquivalent: key)
            item.keyEquivalentModifierMask = []
            item.target = target
            item.representedObject = terminal.rawValue
            item.state = terminal == preferred ? .on : .off
            item.image = icon(for: terminal)
            forceImageVisible(item)
            menu.addItem(item)
        }

        menu.addItem(.separator())
        let settings = NSMenuItem(title: L10n.menuSettings, action: #selector(Target.pick(_:)), keyEquivalent: ",")
        settings.keyEquivalentModifierMask = []
        settings.target = target
        menu.addItem(settings)

        // positioning 传第一项：菜单以默认终端对齐鼠标并初始高亮，回车直接打开
        menu.popUp(positioning: menu.items.first, at: NSEvent.mouseLocation, in: nil)

        if let item = target.selected {
            if let raw = item.representedObject as? String, let terminal = TerminalManager.Terminal(rawValue: raw) {
                Log.terminal.notice("Menu picked \(terminal.displayName, privacy: .public)")
                return .terminal(terminal)
            }
            Log.terminal.notice("Menu picked Settings")
            return .settings
        }

        Log.terminal.notice("Menu cancelled")
        // 把焦点还给 Finder，避免取消后前台变成没有窗口的 go2shell
        NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first?.activate()
        return nil
    }

    private static func icon(for terminal: TerminalManager.Terminal) -> NSImage? {
        guard let url = terminal.appURL else { return nil }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        icon.size = NSSize(width: 16, height: 16)
        return icon
    }

    /// macOS 27 起 AppKit 默认隐藏菜单项图片，需要 preferredImageVisibility = .visible。
    /// 发布构建所用的 macOS 26 SDK 里没有这个属性，所以运行时检测后用 KVC 设置。
    private static func forceImageVisible(_ item: NSMenuItem) {
        guard item.responds(to: NSSelectorFromString("setPreferredImageVisibility:")) else { return }
        item.setValue(1, forKey: "preferredImageVisibility") // NSMenuItemImageVisibilityVisible
    }

    private final class Target: NSObject {
        var selected: NSMenuItem?
        @objc func pick(_ item: NSMenuItem) { selected = item }
    }
}
