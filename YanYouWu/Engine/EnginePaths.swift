//
//  EnginePaths.swift
//  内置引擎资源定位：知识库、三档模型与版本清单都在 App 包的 Engine/ 子目录里
//  （由 Xcode 构建阶段 scripts/embed_assets.sh 从工程根目录 EngineAssets/ 拷入）。
//

import Foundation

enum EnginePaths {
    static let subdirectory = "Engine"

    static func url(_ name: String) -> URL? {
        if let u = Bundle.main.url(forResource: name, withExtension: nil, subdirectory: subdirectory) {
            return u
        }
        return Bundle.main.url(forResource: name, withExtension: nil)
    }

    static func exists(_ name: String) -> Bool {
        url(name) != nil
    }
}
