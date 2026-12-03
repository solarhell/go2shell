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
    // 设置窗口开着时（.regular）不改，避免 Dock 图标消失
    if app.activationPolicy() != .regular { app.setActivationPolicy(.accessory) }
    app.activate(ignoringOtherApps: true)

    let alert = NSAlert()
    alert.alertStyle = .warning
    alert.messageText = L10n.openFailedTitle
    alert.informativeText = String(format: L10n.openFailedDetail, path, error.localizedDescription)
    alert.runModal()
}

// ── 入口 ──

// 修饰键要在启动第一时间读取：用户点击工具栏图标时此刻通常还按着
let launchModifiers = NSEvent.modifierFlags.intersection(.deviceIndependentFlagsMask)

detectDefaultTerminal()

let showUIFlag = CommandLine.arguments.contains("--show-ui")

@MainActor
func showSettings() {
    if ToolbarClick.activateExistingSettingsWindow() { return }
    Go2ShellApp.main()
}

if showUIFlag || !ToolbarClick.launchedFromToolbar {
    showSettings()
} else if ToolbarClick.handle(modifiers: launchModifiers) == .showSettings {
    showSettings()
}
