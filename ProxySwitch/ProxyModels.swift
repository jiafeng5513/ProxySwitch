import Foundation
import SwiftUI
import Combine

struct ProxyEndpoint: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var host: String
    var port: Int

    init(id: UUID = UUID(), name: String, host: String, port: Int) {
        self.id = id
        self.name = name
        self.host = host
        self.port = port
    }
}

final class ProxyViewModel: ObservableObject {
    @Published var proxies: [ProxyEndpoint] = []
    @Published var selectedProxyID: UUID?
    @Published var isProxyEnabled: Bool = false
    @Published var isAutoSwitchEnabled: Bool = false
    @Published var statusMessage: String = "未启用代理"
    @Published var launchAtLogin: Bool = false

    private let systemController = ProxySystemController()
    private var autoSwitchTask: Task<Void, Never>?
    private let autoLaunchManager = AutoLaunchManager()

    private let storageKey = "ProxySwitch.proxies"
    private let selectedKey = "ProxySwitch.selectedProxyID"
    private let enabledKey = "ProxySwitch.isProxyEnabled"
    private let autoSwitchKey = "ProxySwitch.isAutoSwitchEnabled"

    init() {
        load()
        // 根据现有 LaunchAgent 判断是否开机启动
        launchAtLogin = autoLaunchManager.isEnabled()
        if isProxyEnabled, let current = currentProxy {
            Task {
                await apply(proxy: current, enable: true)
            }
        }
        if isAutoSwitchEnabled {
            startAutoSwitch()
        }
    }

    var currentProxy: ProxyEndpoint? {
        guard let id = selectedProxyID else { return nil }
        return proxies.first(where: { $0.id == id })
    }

    func addProxy(name: String, host: String, port: Int) {
        let endpoint = ProxyEndpoint(name: name, host: host, port: port)
        proxies.append(endpoint)
        save()
    }

    func updateProxy(_ proxy: ProxyEndpoint) {
        guard let index = proxies.firstIndex(where: { $0.id == proxy.id }) else { return }
        proxies[index] = proxy
        save()
    }

    func deleteProxy(at offsets: IndexSet) {
        proxies.remove(atOffsets: offsets)
        if let currentID = selectedProxyID,
           !proxies.contains(where: { $0.id == currentID }) {
            selectedProxyID = proxies.first?.id
        }
        save()
    }

    func select(proxy: ProxyEndpoint) {
        selectedProxyID = proxy.id
        save()
        if isProxyEnabled {
            Task {
                await apply(proxy: proxy, enable: true)
            }
        }
    }

    func toggleProxyEnabled(_ enabled: Bool) {
        isProxyEnabled = enabled
        save()
        Task {
            if enabled, let proxy = currentProxy {
                await apply(proxy: proxy, enable: true)
            } else {
                await apply(proxy: nil, enable: false)
            }
        }
    }

    func toggleAutoSwitch(_ enabled: Bool) {
        isAutoSwitchEnabled = enabled
        save()
        if enabled {
            startAutoSwitch()
        } else {
            stopAutoSwitch()
        }
    }

    func toggleLaunchAtLogin(_ enabled: Bool) {
        launchAtLogin = enabled
        do {
            try autoLaunchManager.setEnabled(enabled)
            if enabled {
                statusMessage = "已设置为开机自动启动"
            } else {
                statusMessage = "已取消开机自动启动"
            }
        } catch {
            statusMessage = "修改开机启动设置失败：\(error.localizedDescription)"
        }
    }

    private func startAutoSwitch() {
        autoSwitchTask?.cancel()
        autoSwitchTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled, self.isAutoSwitchEnabled {
                guard let current = self.currentProxy, self.isProxyEnabled else {
                    try? await Task.sleep(nanoseconds: 15 * 1_000_000_000)
                    continue
                }

                let ok = await self.systemController.check(proxy: current)
                if !ok {
                    if let next = self.nextProxy(after: current) {
                        self.selectedProxyID = next.id
                        self.save()
                        await self.apply(proxy: next, enable: true)
                    } else {
                        self.statusMessage = "所有代理均不可用，已关闭代理"
                        await self.apply(proxy: nil, enable: false)
                        self.isProxyEnabled = false
                        self.isAutoSwitchEnabled = false
                        self.save()
                        break
                    }
                }

                try? await Task.sleep(nanoseconds: 20 * 1_000_000_000)
            }
        }
    }

    private func stopAutoSwitch() {
        autoSwitchTask?.cancel()
        autoSwitchTask = nil
    }

    private func nextProxy(after proxy: ProxyEndpoint) -> ProxyEndpoint? {
        guard !proxies.isEmpty else { return nil }
        guard let index = proxies.firstIndex(of: proxy) else { return proxies.first }
        let nextIndex = proxies.index(after: index)
        if nextIndex < proxies.endIndex {
            return proxies[nextIndex]
        } else {
            return proxies.first
        }
    }

    private func apply(proxy: ProxyEndpoint?, enable: Bool) async {
        do {
            if enable, let proxy {
                try await systemController.setSystemProxy(host: proxy.host, port: proxy.port)
                statusMessage = "当前代理：\(proxy.name) (\(proxy.host):\(proxy.port))"
            } else {
                try await systemController.disableSystemProxy()
                statusMessage = "代理已关闭"
            }
        } catch {
            if let e = error as? ProxySystemError {
                statusMessage = "切换失败：\(e.localizedDescription)"
            } else {
                statusMessage = "切换失败：\(error.localizedDescription)"
            }
        }
    }

    private func load() {
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: storageKey) {
            if let decoded = try? JSONDecoder().decode([ProxyEndpoint].self, from: data) {
                proxies = decoded
            }
        }
        if let idString = defaults.string(forKey: selectedKey),
           let id = UUID(uuidString: idString) {
            selectedProxyID = id
        }
        isProxyEnabled = defaults.bool(forKey: enabledKey)
        isAutoSwitchEnabled = defaults.bool(forKey: autoSwitchKey)
    }

    private func save() {
        let defaults = UserDefaults.standard
        if let data = try? JSONEncoder().encode(proxies) {
            defaults.set(data, forKey: storageKey)
        }
        defaults.set(selectedProxyID?.uuidString, forKey: selectedKey)
        defaults.set(isProxyEnabled, forKey: enabledKey)
        defaults.set(isAutoSwitchEnabled, forKey: autoSwitchKey)
    }
}

