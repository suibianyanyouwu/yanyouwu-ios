//
//  ChatModels.swift
//  会话 / 展示层数据结构与时间格式化。
//

import Foundation

/// 一条引用来源（词条名 + 所属分区 + 片段）
struct SourceItem: Codable, Hashable, Identifiable, Sendable {
    var page: String
    var game: String = ""
    var snippet: String = ""
    var sim: Double = 0
    var id: String { page }
}

/// 落盘的问答轮次（history.json）：a 保存完整原文（含思考过程），重开时可折叠展示
struct StoredTurn: Codable, Hashable, Sendable {
    var q: String
    var a: String
    var ts: Double
    var sources: [SourceItem]
}

/// 落盘的历史会话
struct Conversation: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var title: String
    var mode: String        // "wiki" | "talk"
    var createdAt: Double
    var updatedAt: Double
    var turns: [StoredTurn]
}

/// 当前页面上正在展示（或正在流式生成）的一轮问答
struct TurnState: Identifiable {
    let id = UUID()
    var question: String
    var raw: String = ""
    var sources: [SourceItem] = []
    var ts: Double
    var streaming: Bool = false
    var error: String? = nil
    var thinkExpanded: Bool = false
}

/// 首页欢迎语：《毛泽东选集》语句 + 出处
struct MaoQuote: Hashable, Sendable {
    let text: String
    let source: String
}

/// 引用来源弹层的展示选择
struct SourcesSelection: Identifiable {
    let id = UUID()
    var sources: [SourceItem]
    var highlight: Int
}

/// 从引用来源面板跳转到「全文阅读」的待处理请求
struct PendingReader: Identifiable, Equatable {
    let id = UUID()
    let page: String
}

struct ToastMessage: Identifiable, Equatable {
    let id = UUID()
    let text: String
}

extension Date {
    /// 毫秒时间戳（与 Web 端 Date.now() 一致）
    static var nowMs: Double { Date().timeIntervalSince1970 * 1000 }
}

enum TimeFormat {
    private static let pad: (Int) -> String = { $0 < 10 ? "0\($0)" : "\($0)" }

    /// 列表里的相对时间：今天 14:05 / 昨天 09:30 / 3月5日 18:22 / 2025年12月1日
    static func short(_ ms: Double) -> String {
        let d = Date(timeIntervalSince1970: ms / 1000)
        let cal = Calendar.current
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "HH:mm"
        let hm = f.string(from: d)
        if cal.isDateInToday(d) { return "今天 \(hm)" }
        if cal.isDateInYesterday(d) { return "昨天 \(hm)" }
        let comps = cal.dateComponents([.year, .month, .day], from: d)
        let now = cal.dateComponents([.year], from: Date())
        if comps.year == now.year {
            return "\(comps.month ?? 1)月\(comps.day ?? 1)日 \(hm)"
        }
        return "\(comps.year ?? 0)年\(comps.month ?? 1)月\(comps.day ?? 1)日"
    }
}
