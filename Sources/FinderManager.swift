// 移植自 OpenInTerminal - OpenInTerminalCore/FinderManager.swift

import Cocoa
import ScriptingBridge

final class FinderManager: Sendable {

    static let shared = FinderManager()

    /// Get path to front Finder window or selected file.
    /// If the selected one is file, return its parent path.
    func getPathToFrontFinderWindowOrSelectedFile() -> String? {
        guard let fullUrl = getFullUrlToFrontFinderWindowOrSelectedFile() else {
            return nil
        }

        var isDirectory: ObjCBool = false

        guard FileManager.default.fileExists(atPath: fullUrl.path, isDirectory: &isDirectory) else {
            Log.finder.error("Finder target does not exist on disk: \(fullUrl.path, privacy: .public)")
            return nil
        }

        // if the selected is a file, then delete last path component
        guard isDirectory.boolValue else {
            return fullUrl.deletingLastPathComponent().path
        }

        return fullUrl.path
    }

    /// Get full url to front Finder window or selected file
    ///
    /// 所有 ScriptingBridge 返回值都做可选转换：Finder 窗口显示「最近使用」「AirDrop」、
    /// 搜索结果等非文件夹视图时 target 可能为空，强制转换会直接让进程崩溃。
    func getFullUrlToFrontFinderWindowOrSelectedFile() -> URL? {
        guard let finder = SBApplication(bundleIdentifier: "com.apple.finder") as FinderApplication? else {
            Log.finder.error("Cannot create ScriptingBridge application for Finder")
            return nil
        }

        // 未授予「自动化 → Finder」权限时，这里会拿不到任何东西
        guard let selection = finder.selection,
              let selectionItems = selection.get() as? [AnyObject] else {
            Log.finder.error("Cannot read Finder selection (is Automation permission for Finder granted?)")
            return nil
        }

        let target: FinderItem

        if let firstItem = selectionItems.first {
            // Files or folders selected
            guard let item = firstItem as? FinderItem else {
                Log.finder.error("Selected item is not a Finder item")
                return nil
            }
            target = item
        } else {
            // Check if there are finder windows opened
            guard let windows = finder.FinderWindows?(),
                  let firstWindow = windows.firstObject as? FinderFinderWindow else {
                Log.finder.notice("No Finder window is open")
                return nil
            }
            guard let item = firstWindow.target?.get() as? FinderItem else {
                Log.finder.error("Front Finder window has no folder target (Recents, AirDrop, search results, ...)")
                return nil
            }
            target = item
        }

        guard let targetUrl = target.URL,
              let url = URL(string: targetUrl) else {
            Log.finder.error("Finder target has no file URL")
            return nil
        }

        Log.finder.notice("Finder target: \(url.path, privacy: .public)")
        return url
    }

    func getDesktopPath() -> String? {
        FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first?.path
    }
}
