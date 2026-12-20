//
//  ModelSpec.swift
//  三档内置本地模型（与 Android 版 ModelManager.MODELS 一致）：
//    Qwen3.5-2B（默认·主力）/ Qwen3-1.7B（均衡）/ Qwen3.5-0.8B（极速）
//  模型文件直接放在 App 包 Engine/ 目录里，用 mmap 加载，无需解压。
//

import Foundation

struct ModelSpec: Identifiable, Hashable, Sendable {
    let id: String
    let short: String        // 顶栏胶囊上的短标签：2B / 1.7B / 0.8B
    let name: String         // 卡片标题：主力 · 2B
    let fullName: String     // 完整模型名：Qwen3.5-2B
    let desc: String
    let file: String         // Engine/ 下的文件名
    let defaultNoThink: Bool // 默认「不思考」（深度思考开关关闭）
    let sizeLabel: String
    let isDefault: Bool
}

enum ModelCatalog {
    static let defaultID = "qwen3.5-2b"

    static let all: [ModelSpec] = [
        ModelSpec(id: "qwen3.5-2b", short: "2B", name: "主力 · 2B", fullName: "Qwen3.5-2B",
                  desc: "默认推荐：Qwen3.5 系列，理解与中文更强，回答更细致；一般每问 20~60 秒。",
                  file: "model-2b.gguf", defaultNoThink: true, sizeLabel: "1.28 GB", isDefault: true),
        ModelSpec(id: "qwen3-1.7b", short: "1.7B", name: "均衡 · 1.7B", fullName: "Qwen3-1.7B",
                  desc: "Qwen3 经典款：速度与质量平衡；支持深度思考开关（开思考后回答更周密但更慢）。",
                  file: "model-1.7b.gguf", defaultNoThink: true, sizeLabel: "1.11 GB", isDefault: false),
        ModelSpec(id: "qwen3.5-0.8b", short: "0.8B", name: "极速 · 0.8B", fullName: "Qwen3.5-0.8B",
                  desc: "Qwen3.5 小杯：响应快、占用内存小，适合快速查词；复杂问题建议切 2B。",
                  file: "model-0.8b.gguf", defaultNoThink: true, sizeLabel: "532 MB", isDefault: false)
    ]

    static func spec(_ id: String) -> ModelSpec? {
        all.first { $0.id == id }
    }
}
