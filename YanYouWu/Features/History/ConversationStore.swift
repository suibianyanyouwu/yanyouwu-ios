//
//  ConversationStore.swift
//  历史对话落盘：Application Support/history.json（与 Android 版 files/history.json 对等，离线、覆盖安装保留）。
//  最多 50 个会话、单会话最多 60 轮。
//

import Foundation

enum ConversationStore {
    static let maxConversations = 50
    static let maxTurns = 60

    static var fileURL: URL {
        let fm = FileManager.default
        let dir = (try? fm.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true))
            ?? fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        if !fm.fileExists(atPath: dir.path) {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir.appendingPathComponent("history.json")
    }

    static func load() -> [Conversation] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        guard let list = try? JSONDecoder().decode([Conversation].self, from: data) else { return [] }
        return list
            .filter { !$0.turns.isEmpty }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    static func save(_ conversations: [Conversation]) {
        let encoder = JSONEncoder()
        guard let data = try? encoder.encode(conversations) else { return }
        try? data.write(to: fileURL, options: [.atomic])
    }
}
