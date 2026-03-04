import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var viewModel: ProxyViewModel

    @State private var newName: String = ""
    @State private var newHost: String = ""
    @State private var newPort: String = ""
    @State private var editingProxy: ProxyEndpoint?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("代理列表")
                    .font(.headline)
                Spacer()
                Toggle("启用代理", isOn: Binding(
                    get: { viewModel.isProxyEnabled },
                    set: { viewModel.toggleProxyEnabled($0) }
                ))
                .toggleStyle(.switch)
                .frame(width: 120)
            }

            List(selection: Binding(
                get: { viewModel.selectedProxyID },
                set: { id in
                    if let id, let proxy = viewModel.proxies.first(where: { $0.id == id }) {
                        viewModel.select(proxy: proxy)
                    }
                }
            )) {
                ForEach(viewModel.proxies) { proxy in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(proxy.name)
                                .font(.body)
                            Text("\(proxy.host):\(proxy.port)")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        if viewModel.selectedProxyID == proxy.id, viewModel.isProxyEnabled {
                            Text("当前使用")
                                .font(.caption)
                                .foregroundColor(.green)
                        }
                        Button("编辑") {
                            startEdit(proxy)
                        }
                        .buttonStyle(.link)
                    }
                    .tag(proxy.id as UUID?)
                }
                .onDelete(perform: viewModel.deleteProxy)
            }
            .frame(minHeight: 160, idealHeight: 220)

            VStack(alignment: .leading, spacing: 8) {
                Text(editingProxy == nil ? "添加新的代理" : "编辑代理")
                    .font(.headline)

                HStack {
                    TextField("名称，如：公司代理 / 家里代理", text: $newName)
                    TextField("主机，如：127.0.0.1", text: $newHost)
                        .frame(width: 220)
                    TextField("端口，如：7890", text: $newPort)
                        .frame(width: 120)
                        .multilineTextAlignment(.trailing)
                }

                HStack {
                    Button(editingProxy == nil ? "添加" : "保存") {
                        saveProxy()
                    }
                    .buttonStyle(.borderedProminent)

                    if editingProxy != nil {
                        Button("取消编辑") {
                            clearForm()
                        }
                    }

                    Spacer()

                    Toggle("自动切换不可用代理", isOn: Binding(
                        get: { viewModel.isAutoSwitchEnabled },
                        set: { viewModel.toggleAutoSwitch($0) }
                    ))
                    .toggleStyle(.switch)
                    Toggle("开机自动启动", isOn: Binding(
                        get: { viewModel.launchAtLogin },
                        set: { viewModel.toggleLaunchAtLogin($0) }
                    ))
                    .toggleStyle(.switch)
                }
            }

            Divider()

            HStack {
                Text(viewModel.statusMessage)
                    .font(.footnote)
                    .foregroundColor(.secondary)
                Spacer()
            }
        }
        .padding(12)
        .frame(minWidth: 420)
        .onAppear {
            if viewModel.proxies.isEmpty {
                viewModel.addProxy(name: "本地代理示例", host: "127.0.0.1", port: 7890)
            }
        }
    }

    private func startEdit(_ proxy: ProxyEndpoint) {
        editingProxy = proxy
        newName = proxy.name
        newHost = proxy.host
        newPort = "\(proxy.port)"
    }

    private func saveProxy() {
        guard !newName.trimmingCharacters(in: .whitespaces).isEmpty,
              !newHost.trimmingCharacters(in: .whitespaces).isEmpty,
              let port = Int(newPort), port > 0, port < 65536 else {
            return
        }

        if var editing = editingProxy {
            editing.name = newName.trimmingCharacters(in: .whitespaces)
            editing.host = newHost.trimmingCharacters(in: .whitespaces)
            editing.port = port
            viewModel.updateProxy(editing)
        } else {
            viewModel.addProxy(
                name: newName.trimmingCharacters(in: .whitespaces),
                host: newHost.trimmingCharacters(in: .whitespaces),
                port: port
            )
            if viewModel.selectedProxyID == nil, let first = viewModel.proxies.first {
                viewModel.select(proxy: first)
            }
        }

        clearForm()
    }

    private func clearForm() {
        editingProxy = nil
        newName = ""
        newHost = ""
        newPort = ""
    }
}

