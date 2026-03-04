//
//  ProxySwitchApp.swift
//  ProxySwitch
//
//  Created by anna on 2026/3/3.
//

import SwiftUI
import AppKit

@main
struct ProxySwitchApp: App {
    @StateObject private var viewModel = ProxyViewModel()

    var body: some Scene {
        // 普通主窗口（启动后就能看到完整 UI）
        WindowGroup {
            ContentView()
                .environmentObject(viewModel)
        }

        // 菜单栏图标，提供一个入口可以重新激活主窗口
        MenuBarExtra("ProxySwitch", systemImage: "network") {
            Button("打开主界面") {
                NSApp.activate(ignoringOtherApps: true)
            }
            Divider()
            Button("退出 ProxySwitch") {
                NSApp.terminate(nil)
            }
        }
    }
}
