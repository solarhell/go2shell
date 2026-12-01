import Cocoa

/// Finder 工具栏点击的处理逻辑。
///
/// Finder 工具栏每次点击都会启动一个新进程（即使已有设置窗口开着），由 main.swift 调用。
@MainActor
enum ToolbarClick {
    enum Outcome {
        /// 已处理（打开了终端、取消了菜单或弹出了错误）
        case handled
        /// 应显示设置界面
        case showSettings
    }

    static func handle(modifiers: NSEvent.ModifierFlags) -> Outcome {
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

    /// 是否由 Finder 工具栏点击启动。
    ///
    /// 通常此刻 Finder 在前台；但若 go2shell 的设置窗口在前台时点击工具栏，
    /// 前台仍是 go2shell 自己。从 Dock、Spotlight 等打开时会复用已运行的实例，
    /// 不会启动新进程走到这里，所以「前台是自己」也可视为工具栏点击。
    static var launchedFromToolbar: Bool {
        let front = NSWorkspace.shared.frontmostApplication
        if front?.bundleIdentifier == "com.apple.finder" { return true }
        if let own = Bundle.main.bundleIdentifier, front?.bundleIdentifier == own,
           front?.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            return true
        }
        return false
    }
}
