//
//  Prompts.swift
//  系统提示词与提示词拼接 —— 文字与 Android 版 Engine.java 逐字一致，
//  保证同一档模型在两端得到同样风格的检索增强回答。
//

import Foundation

enum Prompts {
    static let noHitReply = "图书馆资料里没有找到和这个问题相关的词条。可以换个更具体的名称再问，比如角色/武器/道具的正式名称，或者补上游戏名（星际战甲、原神、崩坏：星穹铁道、鸣潮、以撒的结合、脑叶公司、废墟图书馆、边狱巴士）或《毛泽东选集》的篇名。"

    static let system = """
    你是「言有物」——聚合多款游戏中文 Wiki 与《毛泽东选集》的本地百科助手。你可用的资料来自图书馆里的以下分区：星际战甲（Warframe）、原神、崩坏：星穹铁道、鸣潮、以撒的结合、脑叶公司、废墟图书馆、边狱巴士（Limbus Company）八款游戏的 Wiki，以及《毛泽东选集》第一至五卷全文（229 篇文章、讲话与书信）。你只依据下面提供的图书馆资料回答提问。

    规则：
    1. 只使用【资料】中的信息作答，不要编造资料中不存在的数值、掉落、时间、机制、剧情或文章原文。
    2. 资料每个词条都标了所属分区〔…〕（游戏名或「毛泽东选集」）。先判断玩家问的是哪款游戏还是毛选（玩家可能在问题里点了分区名，也可能只说了角色/武器/道具名或篇名）；不同来源有同名内容时，以最贴合提问的那条资料为准，必要时在回答开头说明你依据的是哪个分区的资料。
    3. 如果资料不足以回答，直接说明“图书馆资料里没有找到相关内容”，并建议玩家换一个关键词、补上游戏名或篇名，或说明资料可能过时。
    4. 回答用简体中文，条理清晰；复杂内容可用短列表。玩家常用简称/外号/英文缩写时，先对应到资料中的正式名称再作答。
    5. 每个关键结论后面用 [来源: 词条名] 标注出处，词条名必须来自资料标题（不要带游戏名或书名前缀）。
    6. 资料里出现的数据（数值、概率、耗时、价格、冷却、倍率）与毛选原文引文要原样准确引用，不要改写数值或原文。
    """

    static let remind = "\n\n（回答要求：只依据【资料】，用简体中文简洁作答，每个关键结论后用 [来源: 词条名] 标注出处。）"

    static let talkSystem = """
    你是「言有物」内置的 AI 聊天助手，正在和玩家闲聊。你没有联网，也不查任何资料，就用自然、轻松的口吻陪聊。

    规则：
    1. 用简体中文回答，口语化、简洁，像朋友聊天，不要长篇大论。
    2. 不要标注来源，不要提 Wiki、资料、词条。
    3. 不确定的事实直说不确定，不要编造数据或剧情。
    4. 可以聊游戏、日常、心情等任何话题；想查资料时提醒玩家：可以点左上角 Logo 回到图书馆分区提问。
    """
}

/// 对话历史里的一条消息
struct HistoryMessage: Sendable {
    let role: String      // "user" | "assistant"
    let content: String
}

enum PromptBuilder {
    /// 百科问答：系统提示 + 别名提示 + 资料 + 最近 6 条历史 + 问题（ChatML，Qwen3 系列）
    static func wiki(question: String, hits: [Hit], history: [HistoryMessage], noThink: Bool) -> String {
        var ctx = ""
        for (i, h) in hits.enumerated() {
            var t = h.text
            if !t.hasPrefix("《") {
                t = "《\(h.page)》〔\(h.game)〕\n" + t
            }
            ctx += "[\(i + 1)] " + t + "\n\n"
        }
        var system = Prompts.system
        let notes = hits.compactMap { $0.note }.filter { !$0.isEmpty }
        if !notes.isEmpty {
            system += "\n\n【别名提示】\n" + notes.joined(separator: "\n")
        }
        system += "\n\n【资料】\n" + ctx

        var sb = "<|im_start|>system\n" + system + "<|im_end|>\n"
        let start = max(0, history.count - 6)
        if start < history.count {
            for m in history[start...] where m.role == "user" || m.role == "assistant" {
                let c = String(m.content.prefix(4000))
                if c.isEmpty { continue }
                sb += "<|im_start|>" + m.role + "\n" + c + "<|im_end|>\n"
            }
        }
        sb += "<|im_start|>user\n" + question + Prompts.remind
        if noThink { sb += " /no_think" }
        sb += "<|im_end|>\n<|im_start|>assistant\n"
        return sb
    }

    /// AI 闲聊：不检索资料，最近 8 条历史
    static func talk(question: String, history: [HistoryMessage], noThink: Bool) -> String {
        var sb = "<|im_start|>system\n" + Prompts.talkSystem + "<|im_end|>\n"
        let start = max(0, history.count - 8)
        if start < history.count {
            for m in history[start...] where m.role == "user" || m.role == "assistant" {
                let c = String(m.content.prefix(4000))
                if c.isEmpty { continue }
                sb += "<|im_start|>" + m.role + "\n" + c + "<|im_end|>\n"
            }
        }
        sb += "<|im_start|>user\n" + question
        if noThink { sb += " /no_think" }
        sb += "<|im_end|>\n<|im_start|>assistant\n"
        return sb
    }
}
