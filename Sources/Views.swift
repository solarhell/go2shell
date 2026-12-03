import Cocoa
import SwiftUI

// MARK: - SwiftUI App（不带 @main，由 main.swift 手动调用）

struct Go2ShellApp: App {
    @NSApplicationDelegateAdaptor(SettingsAppDelegate.self) var appDelegate

    var body: some Scene {
        Window("go2shell", id: "main") {
            MainView()
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }
    }
}

class SettingsAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        // 从终端菜单「设置…」进入时进程原本是 .accessory，旧的 activate(ignoringOtherApps:)
        // 会被系统忽略，设置窗口留在 Finder 后面；切到 .regular 后在下一轮再激活
        DispatchQueue.main.async {
            NSApp.activate()
            NSApp.windows.first { $0.canBecomeMain }?.makeKeyAndOrderFront(nil)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return true
    }

    /// 设置窗口在前台时点击 Finder 工具栏图标，macOS 不会启动新进程，
    /// 只给本进程发 reopen。鼠标在 Finder 工具栏上时按工具栏点击处理，
    /// 设置改动因此立即生效；其余情况（如点 Dock 图标）保持默认行为。
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard ToolbarClick.mouseIsOverFinderToolbar() else { return true }
        let modifiers = NSEvent.modifierFlags.intersection(.deviceIndependentFlagsMask)
        Log.finder.notice("Reopen from Finder toolbar while settings is open")
        return MainActor.assumeIsolated { ToolbarClick.handle(modifiers: modifiers) } == .showSettings
    }
}

// MARK: - Views

struct MainView: View {
    @AppStorage("PreferredTerminal") private var preferredTerminal = "Terminal"
    @AppStorage("ShowTerminalMenu") private var showTerminalMenu = false

    var body: some View {
        ScrollView {
        VStack(spacing: 20) {
            // Header
            VStack(spacing: 8) {
                Image(systemName: "terminal.fill")
                    .font(.system(size: 60))
                    .foregroundStyle(.blue.gradient)

                Text("go2shell")
                    .font(.largeTitle)
                    .fontWeight(.bold)

                Text(L10n.appSubtitle)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            .padding(.top, 30)

            Divider()
                .padding(.horizontal)

            // Settings Section
            VStack(alignment: .leading, spacing: 15) {
                HStack {
                    Image(systemName: "gear")
                        .foregroundColor(.blue)
                    Text(L10n.preferredTerminal)
                        .font(.headline)
                    Spacer()
                }

                let installed = TerminalManager.Terminal.allCases.filter { $0.isInstalled }
                let notInstalled = TerminalManager.Terminal.allCases.filter { !$0.isInstalled }

                Picker("", selection: $preferredTerminal) {
                    ForEach(installed, id: \.rawValue) { terminal in
                        HStack {
                            if let icon = getAppIcon(for: terminal) {
                                Image(nsImage: icon)
                                    .resizable()
                                    .frame(width: 20, height: 20)
                            }
                            Text(terminal.displayName)
                        }
                        .tag(terminal.rawValue)
                    }
                }
                .pickerStyle(.radioGroup)
                .labelsHidden()

                if !notInstalled.isEmpty {
                    Divider()

                    ForEach(notInstalled, id: \.rawValue) { terminal in
                        HStack {
                            Image(systemName: "questionmark.app.dashed")
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: 20, height: 20)
                                .foregroundColor(Color(NSColor.tertiaryLabelColor))
                            Text(terminal.displayName)
                                .foregroundColor(Color(NSColor.tertiaryLabelColor))
                            Text(L10n.notInstalled)
                                .font(.caption)
                                .foregroundColor(Color(NSColor.tertiaryLabelColor))
                        }
                    }
                }
                Text(L10n.fallbackNote)
                    .font(.caption)
                    .foregroundColor(.secondary)

                Divider()

                Toggle(L10n.showMenuToggle, isOn: $showTerminalMenu)
                    .toggleStyle(.switch)
                Text(L10n.showMenuNote)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding()
            .background(Color(NSColor.controlBackgroundColor))
            .cornerRadius(10)
            .padding(.horizontal)

            Divider()
                .padding(.horizontal)

            // Usage Instructions
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Image(systemName: "info.circle")
                        .foregroundColor(.blue)
                    Text(L10n.instructionsTitle)
                        .font(.headline)
                    Spacer()
                }

                VStack(alignment: .leading, spacing: 10) {
                    instructionRow(
                        icon: "1.circle.fill", color: .blue,
                        title: L10n.step1Title,
                        detail: L10n.step1Detail
                    )

                    Divider()

                    instructionRow(
                        icon: "2.circle.fill", color: .green,
                        title: L10n.step2Title,
                        detail: L10n.step2Detail
                    )

                    Divider()

                    instructionRow(
                        icon: "gearshape.fill", color: .orange,
                        title: L10n.settingsTitle,
                        detail: L10n.settingsDetail
                    )
                }
            }
            .padding()
            .background(Color(NSColor.controlBackgroundColor))
            .cornerRadius(10)
            .padding(.horizontal)

            Spacer()

            Text(L10n.tipOpenSettings)
                .font(.caption)
                .foregroundColor(.secondary)
                .padding(.bottom, 20)
        }
        }
        .frame(width: 500, height: 700)
    }

    private func instructionRow(icon: String, color: Color, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .foregroundColor(color)
                .font(.title3)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.body)
                    .fontWeight(.semibold)
                Text(detail)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
        }
        .padding(.vertical, 8)
    }

    private func getAppIcon(for terminal: TerminalManager.Terminal) -> NSImage? {
        guard let appURL = terminal.appURL else { return nil }
        let icon = NSWorkspace.shared.icon(forFile: appURL.path)
        icon.size = NSSize(width: 20, height: 20)
        return icon
    }
}
