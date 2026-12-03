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
    /// 不能只看前台应用：点击后台 Finder 窗口的工具栏时，前台仍是原来的应用
    /// （例如 iTerm2 或 go2shell 自己的设置窗口）。改为看启动瞬间鼠标是否落在
    /// 某个 Finder 窗口的工具栏区域——用户刚点完，鼠标还在图标上。
    /// 读取窗口位置和所属进程不需要屏幕录制权限。
    static var launchedFromToolbar: Bool {
        if NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder" { return true }
        return mouseIsOverFinderToolbar()
    }

    /// Finder 工具栏（含标题栏）高度的上限；macOS 26/27 约 52pt，留出余量
    private static let toolbarHeight: CGFloat = 90

    static func mouseIsOverFinderToolbar() -> Bool {
        guard let finderPID = NSRunningApplication
                .runningApplications(withBundleIdentifier: "com.apple.finder").first?.processIdentifier,
              let primary = NSScreen.screens.first else { return false }

        // CGWindowList 坐标原点在主屏左上角，NSEvent.mouseLocation 在左下角
        let mouse = NSEvent.mouseLocation
        let point = CGPoint(x: mouse.x, y: primary.frame.maxY - mouse.y)

        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] ?? []
        // 列表按从前到后排列：取鼠标下最上层的普通窗口
        for info in windows {
            guard (info[kCGWindowLayer as String] as? Int) == 0,
                  let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsDict),
                  bounds.contains(point) else { continue }
            let ownerPID = info[kCGWindowOwnerPID as String] as? pid_t
            let inToolbar = point.y - bounds.minY <= toolbarHeight
            Log.finder.notice("Window under mouse: owner=\(ownerPID ?? 0) finder=\(ownerPID == finderPID) yInWindow=\(Int(point.y - bounds.minY))")
            return ownerPID == finderPID && inToolbar
        }
        return false
    }

    /// 已有 go2shell 实例在显示设置窗口时，把它带到前台并返回 true。
    /// 保证同一时间只有一个设置窗口，避免多个窗口各自缓存的开关状态互相不一致。
    static func activateExistingSettingsWindow() -> Bool {
        guard let own = Bundle.main.bundleIdentifier else { return false }
        let me = ProcessInfo.processInfo.processIdentifier
        guard let other = NSRunningApplication.runningApplications(withBundleIdentifier: own)
                .first(where: { $0.processIdentifier != me && $0.activationPolicy == .regular }) else { return false }
        Log.finder.notice("Settings already open in pid \(other.processIdentifier), activating it")
        // 激活失败（例如对方刚好退出）时返回 false，由调用方自己打开设置窗口
        return other.activate()
    }
}
