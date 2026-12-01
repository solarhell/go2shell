import Cocoa
import SwiftUI

// 自动检测默认终端（首次运行时）
func detectDefaultTerminal() {
    let defaults = UserDefaults.standard
    if defaults.object(forKey: "PreferredTerminal") != nil { return }
    let terminal: TerminalManager.Terminal = TerminalManager.Terminal.iterm.isInstalled ? .iterm : .terminal
    defaults.set(terminal.rawValue, forKey: "PreferredTerminal")
}

/// 工具栏模式下没有窗口，失败时弹窗告知，而不是静默退出
@MainActor
func showOpenFailedAlert(path: String, error: Error) {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    app.activate(ignoringOtherApps: true)

    let alert = NSAlert()
    alert.alertStyle = .warning
    alert.messageText = L10n.openFailedTitle
    alert.informativeText = String(format: L10n.openFailedDetail, path, error.localizedDescription)
    alert.runModal()
}

// ── 入口 ──

detectDefaultTerminal()

let showUIFlag = CommandLine.arguments.contains("--show-ui")

// 工具栏模式条件：Finder 必须是最前台应用
let finderIsFrontmost = NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder"

if showUIFlag || !finderIsFrontmost {
    Go2ShellApp.main()
} else {
    var path = FinderManager.shared.getPathToFrontFinderWindowOrSelectedFile() ?? ""
    if path.isEmpty {
        path = FinderManager.shared.getDesktopPath() ?? ""
        Log.finder.notice("Falling back to Desktop: \(path, privacy: .public)")
    }

    if path.isEmpty || path.hasPrefix("/Applications") {
        Go2ShellApp.main()
    } else {
        do {
            try TerminalManager.openTerminal(atPath: path)
        } catch {
            showOpenFailedAlert(path: path, error: error)
        }
    }
}
