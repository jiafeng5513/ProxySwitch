import Foundation

/// 通过在 `~/Library/LaunchAgents` 下写入 plist 来控制「开机启动」
struct AutoLaunchManager {
    private let fileManager = FileManager.default

    private var launchAgentsDirectory: URL {
        fileManager.homeDirectoryForCurrentUser
            .appendingPathComponent("Library")
            .appendingPathComponent("LaunchAgents")
    }

    private var agentPlistURL: URL {
        let bundleID = Bundle.main.bundleIdentifier ?? "com.example.ProxySwitch"
        return launchAgentsDirectory.appendingPathComponent("\(bundleID).launchagent.plist")
    }

    /// 当前是否已经配置为开机启动（简单判断 plist 是否存在）
    func isEnabled() -> Bool {
        fileManager.fileExists(atPath: agentPlistURL.path)
    }

    /// 设置是否开机启动（仅对当前用户生效）
    func setEnabled(_ enabled: Bool) throws {
        if enabled {
            try ensureDirectory()
            let plistData = try makePlistData()
            try plistData.write(to: agentPlistURL, options: .atomic)
        } else {
            if fileManager.fileExists(atPath: agentPlistURL.path) {
                try fileManager.removeItem(at: agentPlistURL)
            }
        }
    }

    // MARK: - Helpers

    private func ensureDirectory() throws {
        if !fileManager.fileExists(atPath: launchAgentsDirectory.path) {
            try fileManager.createDirectory(at: launchAgentsDirectory, withIntermediateDirectories: true)
        }
    }

    private func makePlistData() throws -> Data {
        let bundle = Bundle.main
        let bundleID = bundle.bundleIdentifier ?? "com.example.ProxySwitch"
        let executableName = (bundle.object(forInfoDictionaryKey: "CFBundleExecutable") as? String) ?? "ProxySwitch"

        // 应用的可执行路径：.../ProxySwitch.app/Contents/MacOS/ProxySwitch
        let bundlePath = bundle.bundlePath
        let executablePath = "\(bundlePath)/Contents/MacOS/\(executableName)"

        let dict: [String: Any] = [
            "Label": bundleID,
            "RunAtLoad": true,
            "KeepAlive": false,
            "ProgramArguments": [executablePath]
        ]

        return try PropertyListSerialization.data(fromPropertyList: dict, format: .xml, options: 0)
    }
}

 
