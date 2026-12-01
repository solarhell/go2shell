import Cocoa

/// Finder 工具栏点击的处理逻辑。
///
/// 两个入口共用：进程刚启动时（main.swift），以及设置窗口开着、进程仍在运行时
/// 再次点击工具栏图标——这时 macOS 不会启动新进程，只给运行中的实例发 reopen 事件。
@MainActor
enum ToolbarClick {
    enum Outcome {
        /// 已处理（打开了终端、取消了菜单或弹出了错误）
        case handled
        /// 应显示设置界面
        case showSettings
    }

    static func handle(modifiers: NSEvent.ModifierFlags) -> Outcome {
        // ⌥ + 点击：打开设置
        if modifiers.contains(.option) { return .showSettings }

        var path = FinderManager.shared.getPathToFrontFinderWindowOrSelectedFile() ?? ""
        if path.isEmpty {
            path = FinderManager.shared.getDesktopPath() ?? ""
            Log.finder.notice("Falling back to Desktop: \(path, privacy: .public)")
        }
        // 在 Applications 文件夹里双击应用：显示设置
        if path.isEmpty || path.hasPrefix("/Applications") { return .showSettings }

        // 每次点击都重新读取，设置界面里的改动立即生效
        let wantsMenu = modifiers.contains(.shift) || UserDefaults.standard.bool(forKey: "ShowTerminalMenu")

        // 先取到 Finder 路径再弹菜单：菜单弹出后 Finder 不再是前台
        var chosen: TerminalManager.Terminal?
        if wantsMenu {
            switch TerminalMenu.pick() {
            case .terminal(let terminal): chosen = terminal
            case .settings: return .showSettings
            case nil: return .handled
            }
        }

        do {
            try TerminalManager.openTerminal(atPath: path, using: chosen)
        } catch {
            showOpenFailedAlert(path: path, error: error)
        }
        return .handled
    }

    static var finderIsFrontmost: Bool {
        NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder"
    }
}
