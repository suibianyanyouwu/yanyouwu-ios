//
//  YanYouWuApp.swift
//  言有物 · 多游戏本地百科助手（iOS 版）
//  iPhone 专用 · iOS 26+ · SwiftUI + Liquid Glass · 完全离线运行
//

import SwiftUI

@main
struct YanYouWuApp: App {
    @State private var model = AppModel()

    init() {
        BrandFont.registerIfNeeded()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .tint(Brand.gold)
        }
    }
}
