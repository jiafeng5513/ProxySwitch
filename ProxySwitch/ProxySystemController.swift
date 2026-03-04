import Foundation

enum ProxySystemError: LocalizedError {
    case commandFailed(String)
    case invalidPort

    var errorDescription: String? {
        switch self {
        case .invalidPort:
            return "端口号不合法"
        case .commandFailed(let output):
            let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                return "调用 networksetup 失败（无输出，可能是沙盒/权限问题）"
            } else {
                return "调用 networksetup 失败：\(trimmed)"
            }
        }
    }
}

/// 负责调用 `networksetup` 修改系统 HTTP/HTTPS 代理，并且检测代理可用性
final class ProxySystemController {
    private let testURL = URL(string: "https://www.apple.com")!

    func setSystemProxy(host: String, port: Int) async throws {
        guard port > 0 && port < 65536 else {
            throw ProxySystemError.invalidPort
        }

        let services = try networkServices()
        for service in services {
            _ = try await runNetworkSetup(arguments: ["-setwebproxy", service, host, "\(port)"])
            _ = try await runNetworkSetup(arguments: ["-setsecurewebproxy", service, host, "\(port)"])
            _ = try await runNetworkSetup(arguments: ["-setwebproxystate", service, "on"])
            _ = try await runNetworkSetup(arguments: ["-setsecurewebproxystate", service, "on"])
        }
    }

    func disableSystemProxy() async throws {
        let services = try networkServices()
        for service in services {
            _ = try await runNetworkSetup(arguments: ["-setwebproxystate", service, "off"])
            _ = try await runNetworkSetup(arguments: ["-setsecurewebproxystate", service, "off"])
        }
    }

    /// 检测某个代理是否可用：通过该代理访问一个固定 URL
    func check(proxy: ProxyEndpoint) async -> Bool {
        var config = URLSessionConfiguration.ephemeral
        let proxyDict: [AnyHashable: Any] = [
            kCFNetworkProxiesHTTPEnable as AnyHashable: 1,
            kCFNetworkProxiesHTTPProxy as AnyHashable: proxy.host,
            kCFNetworkProxiesHTTPPort as AnyHashable: proxy.port,
            kCFNetworkProxiesHTTPSEnable as AnyHashable: 1,
            kCFNetworkProxiesHTTPSProxy as AnyHashable: proxy.host,
            kCFNetworkProxiesHTTPSPort as AnyHashable: proxy.port
        ]
        config.connectionProxyDictionary = proxyDict
        config.timeoutIntervalForRequest = 5
        config.timeoutIntervalForResource = 5

        let session = URLSession(configuration: config)
        var request = URLRequest(url: testURL)
        request.httpMethod = "GET"

        do {
            let (data, response) = try await session.data(for: request)
            if let http = response as? HTTPURLResponse, (200..<400).contains(http.statusCode), !data.isEmpty {
                return true
            }
            return false
        } catch {
            return false
        }
    }

    // MARK: - Helpers

    private func networkServices() throws -> [String] {
        let output = try runSyncNetworkSetup(arguments: ["-listallnetworkservices"])
        let lines = output
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        guard lines.count > 1 else { return [] }

        return lines.dropFirst().filter { !$0.hasPrefix("*") }
    }

    private func runSyncNetworkSetup(arguments: [String]) throws -> String {
        let process = Process()
        process.launchPath = "/usr/sbin/networksetup"
        process.arguments = arguments

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        try process.run()
        process.waitUntilExit()

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        let output = String(data: data, encoding: .utf8) ?? ""

        if process.terminationStatus != 0 {
            throw ProxySystemError.commandFailed(output)
        }

        return output
    }

    private func runNetworkSetup(arguments: [String]) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            process.launchPath = "/usr/sbin/networksetup"
            process.arguments = arguments

            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = pipe

            process.terminationHandler = { process in
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                let output = String(data: data, encoding: .utf8) ?? ""
                if process.terminationStatus == 0 {
                    continuation.resume(returning: output)
                } else {
                    continuation.resume(throwing: ProxySystemError.commandFailed(output))
                }
            }

            do {
                try process.run()
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }

}

