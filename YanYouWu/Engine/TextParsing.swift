//
//  TextParsing.swift
//  回答与正文的解析：
//   · cleanAnswer / splitThink —— 与 web/index.html 一致地剔除 / 分离 Qwen3 的 <think> 思考块；
//   · AnswerParser —— 把回答的轻量 Markdown（标题、列表、粗体、行内代码、[来源: 词条]）解析成渲染块；
//   · ArticleParser —— 把 Wiki 词条正文（小标题 + 表格）与毛选正文（副题、日期、分节标题、注释）解析成渲染块。
//

import SwiftUI

enum TextParsing {
    // MARK: - 思考块处理

    /// 剔除完整的 <think>…</think> 与末尾未闭合的 <think 前缀，并去掉开头空白
    static func cleanAnswer(_ text: String) -> String {
        var s = text
        while let open = s.range(of: "<think>"), let close = s.range(of: "</think>", range: open.upperBound..<s.endIndex) {
            s.removeSubrange(open.lowerBound..<close.upperBound)
        }
        if let last = s.range(of: "<think", options: .backwards),
           s.range(of: "</think>", range: last.upperBound..<s.endIndex) == nil {
            s = String(s[..<last.lowerBound])
        }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 把思考过程与正文分开（思考内容可折叠展示）
    static func splitThink(_ text: String) -> (think: String, answer: String) {
        var s = text
        var thinks: [String] = []
        while let open = s.range(of: "<think"),
              let close = s.range(of: "</think>", range: open.upperBound..<s.endIndex) {
            let inner = String(s[open.upperBound..<close.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !inner.isEmpty { thinks.append(inner) }
            s.removeSubrange(open.lowerBound..<close.upperBound)
        }
        if let open = s.range(of: "<think", options: .backwards),
           s.range(of: "</think>", range: open.upperBound..<s.endIndex) == nil {
            let inner = String(s[open.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !inner.isEmpty { thinks.append(inner) }
            s = String(s[..<open.lowerBound])
        }
        let answer = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return (thinks.joined(separator: "\n"), answer)
    }

    // MARK: - 标题工具

    static func normHeading(_ s: String) -> String {
        s.replacingOccurrences(of: "\u{3000}", with: " ")
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }

    /// 与 web 端 isWikiHeading 相同的启发式：判断一行是否为 Wiki 正文的小标题
    static func isWikiHeading(_ s: String) -> Bool {
        let n = s.count
        if n < 2 || n > 26 { return false }
        if s.contains("|") || s.contains("｜") { return false }
        if s.rangeOfCharacter(from: CharacterSet(charactersIn: "。，；：！？,.;:!?、")) != nil { return false }
        if s.range(of: "^[–—\\-•·\\d０-９%()（）\\[\\]【】《》「」『』\"“”'‘’]+$", options: .regularExpression) != nil { return false }
        if s.range(of: "^[《【\\[（(〔]", options: .regularExpression) != nil { return false }
        if s.range(of: "^(点击|详见|参见|主条目|另见|参考|注释|注：)", options: .regularExpression) != nil { return false }
        return true
    }
}

// MARK: - 回答（Markdown 轻量解析）

struct ParsedAnswerBlock: Identifiable {
    enum Kind {
        case heading(String)
        case paragraph(String)
        case bullets([String])
        case ordered([String])
    }
    let id: Int
    let kind: Kind
}

enum AnswerParser {
    private static let headingRE = try! NSRegularExpression(pattern: "^#{1,4}\\s+(.*)$")
    private static let bulletRE = try! NSRegularExpression(pattern: "^[-*•]\\s+(.*)$")
    private static let orderedRE = try! NSRegularExpression(pattern: "^\\d+[.、)]\\s+(.*)$")
    private static let inlineRE = try! NSRegularExpression(
        pattern: "\\*\\*([^*]+)\\*\\*|`([^`]+)`|\\[来源[:：]\\s*([^\\]]+)\\]|【来源[:：]\\s*([^】]+)】"
    )

    static func parse(_ text: String) -> [ParsedAnswerBlock] {
        let lines = text.replacingOccurrences(of: "\r", with: "").components(separatedBy: "\n")
        var blocks: [ParsedAnswerBlock] = []
        var bullets: [String] = []
        var ordered: [String] = []
        var nextID = 0
        func flush() {
            if !bullets.isEmpty {
                blocks.append(ParsedAnswerBlock(id: nextID, kind: .bullets(bullets)))
                nextID += 1
                bullets = []
            }
            if !ordered.isEmpty {
                blocks.append(ParsedAnswerBlock(id: nextID, kind: .ordered(ordered)))
                nextID += 1
                ordered = []
            }
        }
        for rawLine in lines {
            let t = rawLine.trimmingCharacters(in: .whitespaces)
            if t.isEmpty { flush(); continue }
            if let m = firstGroup(t, headingRE) {
                flush()
                blocks.append(ParsedAnswerBlock(id: nextID, kind: .heading(m)))
                nextID += 1
            } else if let m = firstGroup(t, bulletRE) {
                if !ordered.isEmpty {
                    blocks.append(ParsedAnswerBlock(id: nextID, kind: .ordered(ordered)))
                    nextID += 1
                    ordered = []
                }
                bullets.append(m)
            } else if let m = firstGroup(t, orderedRE) {
                if !bullets.isEmpty {
                    blocks.append(ParsedAnswerBlock(id: nextID, kind: .bullets(bullets)))
                    nextID += 1
                    bullets = []
                }
                ordered.append(m)
            } else {
                flush()
                blocks.append(ParsedAnswerBlock(id: nextID, kind: .paragraph(t)))
                nextID += 1
            }
        }
        flush()
        return blocks
    }

    private static func firstGroup(_ s: String, _ re: NSRegularExpression) -> String? {
        let ns = s as NSString
        guard let m = re.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)), m.numberOfRanges > 1 else { return nil }
        return ns.substring(with: m.range(at: 1))
    }

    /// 行内样式：**粗体**、`代码`、[来源: 词条] / 【来源：词条】→ 金色「来源 · 词条」标签
    static func inline(_ text: String, size: CGFloat = 17) -> AttributedString {
        let ns = text as NSString
        var out = AttributedString()
        var cursor = 0
        let full = NSRange(location: 0, length: ns.length)
        for m in inlineRE.matches(in: text, range: full) {
            if m.range.location > cursor {
                out.append(plain(ns.substring(with: NSRange(location: cursor, length: m.range.location - cursor)), size: size))
            }
            if m.range(at: 1).location != NSNotFound {
                var a = AttributedString(ns.substring(with: m.range(at: 1)))
                a.font = .system(size: size, weight: .semibold)
                out.append(a)
            } else if m.range(at: 2).location != NSNotFound {
                var a = AttributedString(ns.substring(with: m.range(at: 2)))
                a.font = .system(size: size - 1, weight: .regular, design: .monospaced)
                a.foregroundColor = Brand.gold
                out.append(a)
            } else if m.range(at: 3).location != NSNotFound {
                out.append(citation(ns.substring(with: m.range(at: 3)), size: size))
            } else if m.range(at: 4).location != NSNotFound {
                out.append(citation(ns.substring(with: m.range(at: 4)), size: size))
            }
            cursor = m.range.location + m.range.length
        }
        if cursor < ns.length {
            out.append(plain(ns.substring(with: NSRange(location: cursor, length: ns.length - cursor)), size: size))
        }
        return out
    }

    private static func plain(_ s: String, size: CGFloat) -> AttributedString {
        var a = AttributedString(s)
        a.font = .system(size: size)
        return a
    }

    private static func citation(_ name: String, size: CGFloat) -> AttributedString {
        var a = AttributedString("来源 · \(name.trimmingCharacters(in: .whitespaces))")
        a.font = .system(size: max(11, size - 3), weight: .semibold)
        a.foregroundColor = Brand.gold
        return a
    }
}

// MARK: - 正文（Wiki 词条 / 毛选文章）

struct ArticleBlock: Identifiable {
    enum Kind {
        case heading(String)
        case paragraph(String)
        case table([[String]])
        case subtitle(String)
        case date(String)
        case section(index: Int, title: String)
        case note(String)
    }
    let id: String
    let kind: Kind
}

enum ArticleParser {
    /// Wiki 词条正文：含「|」的行合并成横滑表格，其余行按 isWikiHeading 判断小标题 / 段落
    static func parseWiki(_ text: String) -> [ArticleBlock] {
        let lines = text.replacingOccurrences(of: "\r", with: "").components(separatedBy: "\n")
        var out: [ArticleBlock] = []
        var table: [[String]] = []
        var counter = 0
        func closeTable() {
            guard !table.isEmpty else { return }
            out.append(ArticleBlock(id: "t\(counter)", kind: .table(table)))
            counter += 1
            table = []
        }
        for raw in lines {
            let s = raw.trimmingCharacters(in: .whitespaces)
            if s.isEmpty { closeTable(); continue }
            if s.contains("|") {
                let cells = s.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
                if cells.count >= 2 && cells.contains(where: { !$0.isEmpty }) {
                    table.append(cells)
                    continue
                }
            }
            closeTable()
            if TextParsing.isWikiHeading(s) {
                out.append(ArticleBlock(id: "h\(counter)", kind: .heading(s)))
            } else {
                out.append(ArticleBlock(id: "p\(counter)", kind: .paragraph(s)))
            }
            counter += 1
        }
        closeTable()
        return out
    }

    private static let dateLineRE = try! NSRegularExpression(pattern: "^[（(][^（）()]{0,28}年[^（）()]{0,16}[）)]$")

    private static func matches(_ s: String, _ re: NSRegularExpression) -> Bool {
        re.firstMatch(in: s, range: NSRange(location: 0, length: (s as NSString).length)) != nil
    }

    private static func trailingTrim(_ s: String) -> String {
        s.replacingOccurrences(of: "\\s+$", with: "", options: .regularExpression)
    }

    /// 《毛泽东选集》文章正文：去掉卷首说明行，识别副题、写作日期、按节标题与〔注释〕段
    static func parseMao(_ text: String, sections rawSections: [String]) -> [ArticleBlock] {
        let lines = text.replacingOccurrences(of: "\r", with: "").components(separatedBy: "\n").map { trailingTrim($0) }
        let secs = rawSections.map { TextParsing.normHeading($0) }
        var i = 0
        func trimBlank() {
            while i < lines.count && lines[i].trimmingCharacters(in: .whitespaces).isEmpty { i += 1 }
        }
        func line(_ idx: Int) -> String { lines[idx].trimmingCharacters(in: .whitespaces) }

        var out: [ArticleBlock] = []
        var counter = 0
        trimBlank()
        if i < lines.count && line(i).hasPrefix("（收入《毛泽东选集》") { i += 1 }
        trimBlank()

        // 副题（如《实践论》的「论认识和实践的关系——知和行的关系」）
        if i < lines.count && i < lines.count {
            let t = line(i)
            let isDate = t.range(of: "^[（(].*年.*[）)]$", options: .regularExpression) != nil
            if !isDate && t.count <= 42 && t.range(of: "[。；！？]$", options: .regularExpression) == nil
                && TextParsing.normHeading(t) != secs.first {
                out.append(ArticleBlock(id: "sub\(counter)", kind: .subtitle(t)))
                counter += 1
                i += 1
                trimBlank()
            }
        }
        // 写作日期（如「（一九三八年五月）」）
        if i < lines.count {
            let t = line(i)
            if matches(t, dateLineRE) {
                out.append(ArticleBlock(id: "date\(counter)", kind: .date(t)))
                counter += 1
                i += 1
            }
        }
        // 正文：按节标题顺序匹配，匹配到就切成 section 块
        var si = 0
        while i < lines.count {
            let raw = line(i)
            i += 1
            if raw.isEmpty { continue }
            let key = TextParsing.normHeading(raw)
            if si < secs.count && !key.isEmpty && key == secs[si] {
                out.append(ArticleBlock(id: "sec-\(si)", kind: .section(index: si, title: key)))
                si += 1
                continue
            }
            if raw.range(of: "^〔\\d+〕", options: .regularExpression) != nil {
                out.append(ArticleBlock(id: "note\(counter)", kind: .note(raw)))
            } else {
                out.append(ArticleBlock(id: "p\(counter)", kind: .paragraph(raw)))
            }
            counter += 1
        }
        return out
    }
}
