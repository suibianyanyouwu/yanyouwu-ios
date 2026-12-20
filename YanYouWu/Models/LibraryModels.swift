//
//  LibraryModels.swift
//  图书馆浏览与全文阅读的数据结构（与 Android 版 /api/library、/api/library/pages、/api/page 的 JSON 对应）。
//

import Foundation

struct GameStat: Codable, Hashable, Sendable {
    var label: String
    var pages: Int
    var chunks: Int
}

struct ArticleRef: Codable, Hashable, Identifiable, Sendable {
    var page: String
    var chars: Int
    var secs: Int
    var id: String { page }
}

struct VolumeInfo: Codable, Hashable, Identifiable, Sendable {
    var vol: String
    var name: String
    var articles: [ArticleRef]
    var count: Int
    var id: String { vol }
}

struct MaoOverview: Codable, Hashable, Sendable {
    var page: String
    var chars: Int
}

struct MaoMeta: Codable, Hashable, Sendable {
    var vols: [VolumeInfo]
    var overview: MaoOverview?
}

struct LibraryMeta: Codable, Hashable, Sendable {
    var games: [String: GameStat]
    var order: [String]
    var maoxuan: MaoMeta
}

struct PageItem: Codable, Hashable, Identifiable, Sendable {
    var page: String
    var chars: Int
    var chunks: Int
    var secs: Int
    var id: String { page }
}

struct PageListResult: Sendable {
    var label: String
    var total: Int
    var offset: Int
    var limit: Int
    var items: [PageItem]
    var done: Bool
}

struct PageContent: Codable, Hashable, Sendable {
    var ok: Bool
    var error: String?
    var page: String
    var game: String
    var label: String
    var chars: Int
    var chunks: Int
    var secs: Int
    var vol: String
    var text: String
    var sections: [String]
}
