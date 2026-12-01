import Cocoa

enum TerminalManager {
    enum Terminal: String, CaseIterable {
        case terminal = "Terminal"
        case iterm = "iTerm"
        case warp = "Warp"
        case ghostty = "Ghostty"
        case wezterm = "WezTerm"
        case kitty = "Kitty"
        case alacritty = "Alacritty"

        var displayName: String {
            switch self {
            case .terminal: return "Terminal.app"
            case .iterm: return "iTerm2"
            case .warp: return "Warp"
            case .ghostty: return "Ghostty"
            case .wezterm: return "WezTerm"
            case .kitty: return "Kitty"
            case .alacritty: return "Alacritty"
            }
        }

        var bundleIdentifier: String {
            switch self {
            case .terminal: return "com.apple.Terminal"
            case .iterm: return "com.googlecode.iterm2"
            case .warp: return "dev.warp.Warp-Stable"
            case .ghostty: return "com.mitchellh.ghostty"
            case .wezterm: return "com.github.wez.wezterm"
            case .kitty: return "net.kovidgoyal.kitty"
            case .alacritty: return "org.alacritty"
            }
        }

        /// 按 bundle ID 通过 LaunchServices 查找，安装在 /Applications 以外（如 ~/Applications）也能找到
        var appURL: URL? {
            NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier)
        }

        var isInstalled: Bool {
            appURL != nil
        }
    }

    enum OpenError: LocalizedError {
        case noTerminalApp
        case timedOut
        case launchFailed(Terminal, String)

        var errorDescription: String? {
            switch self {
            case .noTerminalApp:
                return L10n.errorNoTerminalApp
            case .timedOut:
                return L10n.errorTimedOut
            case let .launchFailed(terminal, reason):
                return "\(terminal.displayName): \(reason)"
            }
        }
    }

    /// 首选终端；未设置或未安装时回落到 Terminal.app
    static func resolvedTerminal() -> Terminal {
        let name = UserDefaults.standard.string(forKey: "PreferredTerminal") ?? Terminal.terminal.rawValue
        guard let preferred = Terminal(rawValue: name) else {
            Log.terminal.error("Unknown PreferredTerminal \(name, privacy: .public), falling back to Terminal.app")
            return .terminal
        }
        guard preferred.isInstalled else {
            Log.terminal.notice("\(preferred.displayName, privacy: .public) (\(preferred.bundleIdentifier, privacy: .public)) not installed, falling back to Terminal.app")
            return .terminal
        }
        return preferred
    }

    /// 用指定终端（默认为首选终端）打开目录。
    ///
    /// 直接把目录 URL 交给 NSWorkspace，等价于 `open -a <App> <dir>`，
    /// 但不经过 shell，路径中的空格、括号、引号等无需任何转义。
    /// 同步等待启动结果，以便调用方在进程退出前处理错误。
    static func openTerminal(atPath path: String, using chosen: Terminal? = nil) throws {
        let terminal = chosen.flatMap { $0.isInstalled ? $0 : nil } ?? resolvedTerminal()
        guard let appURL = terminal.appURL else {
            throw OpenError.noTerminalApp
        }
        let directoryURL = URL(fileURLWithPath: path, isDirectory: true)
        Log.terminal.notice("Opening \(path, privacy: .public) with \(terminal.displayName, privacy: .public) at \(appURL.path, privacy: .public)")

        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true

        let result = LaunchResult()
        let done = DispatchSemaphore(value: 0)
        NSWorkspace.shared.open([directoryURL], withApplicationAt: appURL, configuration: configuration) { _, error in
            result.error = error
            done.signal()
        }

        guard done.wait(timeout: .now() + 15) == .success else {
            Log.terminal.error("Timed out launching \(terminal.displayName, privacy: .public)")
            throw OpenError.timedOut
        }
        if let error = result.error {
            Log.terminal.error("Failed to launch \(terminal.displayName, privacy: .public): \(error.localizedDescription, privacy: .public)")
            throw OpenError.launchFailed(terminal, error.localizedDescription)
        }
        Log.terminal.notice("Launched \(terminal.displayName, privacy: .public)")
    }

    /// NSWorkspace 回调在后台队列执行，用信号量保证读写有序
    private final class LaunchResult: @unchecked Sendable {
        var error: Error?
    }
}
