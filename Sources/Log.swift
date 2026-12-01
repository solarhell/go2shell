import os

/// 统一日志。排查问题时在终端运行：
///   log stream --predicate 'subsystem == "com.solarhell.go2shell"' --level info
/// 或查看最近记录：
///   log show --last 10m --predicate 'subsystem == "com.solarhell.go2shell"' --info
enum Log {
    static let subsystem = "com.solarhell.go2shell"
    static let finder = Logger(subsystem: subsystem, category: "finder")
    static let terminal = Logger(subsystem: subsystem, category: "terminal")
}
