//
//  RAGEngine.swift
//  检索增强核心：FTS5 + 标题/别名加权检索、提示词拼接、流式生成、模型切换，
//  以及「图书馆」浏览所需的 SQL 查询。逻辑与 Android 版 Engine.java + LocalServer.java 逐条对应。
//
//  线程模型：
//   · 生成 / 检索 / 切换模型 → 串行队列 `queue`（同一时刻只有一个任务，天然加锁）；
//   · 图书馆查询 → KnowledgeBase 自己的串行队列，可与生成并发；
//   · abort() 可从任意线程调用（记录请求编号 + 通知原生中断标志）。
//

import Foundation

enum ChatMode: String, Codable {
    case wiki
    case talk
}

enum EngineEvent: Sendable {
    case sources([SourceItem])
    case delta(String)
    case error(String)
    case done
}

/// 一条检索命中的分块
struct Hit: Sendable {
    var id: Int
    var page: String
    var text: String
    var snippet: String
    var score: Double
    var game: String
    var note: String?
}

final class RAGEngine: @unchecked Sendable {
    static let nCtx = 4096
    static let nBatch = 512

    private let kb: KnowledgeBase
    private let queue = DispatchQueue(label: "com.yanyouwu.engine", qos: .userInitiated)
    private let stateLock = NSLock()
    private var llm: LocalLLM?
    private var requestSeq = 0
    private var abortedRequests = Set<Int>()

    // 检索索引（init 时构建后只读；检索只在引擎队列上执行）
    private var titles: [String] = []
    private var titleSet = Set<String>()
    private var titleToks: [String: Set<String>] = [:]
    private var aliases: [Alias] = []
    private var pageCidCache: [String: [Int]] = [:]
    private(set) var meta: [String: String] = [:]

    private struct Alias {
        let alias: String
        let target: String
        let toks: Set<String>
    }

    private struct TitleCand {
        let page: String
        var name: String
        var score: Double
    }

    // MARK: - 初始化

    init(kbPath: String) throws {
        self.kb = try KnowledgeBase(path: kbPath)

        guard let rows = kb.rows("SELECT DISTINCT page FROM chunks") else {
            throw EngineError.kbOpen("知识库为空或已损坏")
        }
        for r in rows {
            if let p = r.first, !p.isEmpty { titles.append(p) }
        }
        guard !titles.isEmpty else { throw EngineError.kbOpen("知识库为空或已损坏") }
        titleSet = Set(titles)
        for t in titles {
            titleToks[t] = Set(Tokenizer.tokenize(t))
        }

        if let arows = kb.rows("SELECT alias, target FROM aliases") {
            for r in arows where r.count >= 2 {
                let alias = r[0], target = r[1]
                if titleSet.contains(target) && alias != target {
                    aliases.append(Alias(alias: alias, target: target, toks: Set(Tokenizer.tokenize(alias))))
                }
            }
        }

        if let mrows = kb.rows("SELECT k, v FROM meta") {
            for r in mrows where r.count >= 2 {
                meta[r[0]] = r[1]
            }
        }
    }

    // MARK: - 模型加载 / 切换 / 释放

    /// 启动时加载初始模型（应在后台线程调用）
    func loadModel(path: String, threads: Int) throws {
        let model = try LocalLLM(modelPath: path, nCtx: Self.nCtx, threads: threads, nBatch: Self.nBatch)
        stateLock.lock()
        let old = llm
        llm = model
        stateLock.unlock()
        old?.close()
    }

    /// 运行中切换模型：排到引擎队列（若正在生成，先被 abort 打断后才轮到它）；先加载成功再释放旧模型
    func switchModel(path: String, threads: Int, completion: @escaping (Result<Void, Error>) -> Void) {
        queue.async { [weak self] in
            guard let self else { return }
            do {
                let model = try LocalLLM(modelPath: path, nCtx: Self.nCtx, threads: threads, nBatch: Self.nBatch)
                self.stateLock.lock()
                let old = self.llm
                self.llm = model
                self.stateLock.unlock()
                old?.close()
                completion(.success(()))
            } catch {
                completion(.failure(error))
            }
        }
    }

    var isModelLoaded: Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        return llm != nil
    }

    func close() {
        stateLock.lock()
        let old = llm
        llm = nil
        stateLock.unlock()
        old?.close()
        kb.close()
    }

    /// 请求中断当前生成（可从任意线程调用）
    func abort() {
        stateLock.lock()
        if requestSeq > 0 { abortedRequests.insert(requestSeq) }
        let current = llm
        stateLock.unlock()
        current?.abort()
    }

    private func isAborted(_ id: Int) -> Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        return abortedRequests.contains(id)
    }

    // MARK: - 对话

    /// 发起一次问答（异步；事件在引擎队列上回调，调用方自行切回主线程）
    func chat(question: String,
              mode: ChatMode,
              history: [HistoryMessage],
              think: Bool,
              onEvent: @escaping @Sendable (EngineEvent) -> Void) {
        stateLock.lock()
        requestSeq += 1
        let reqId = requestSeq
        stateLock.unlock()

        queue.async { [weak self] in
            guard let self else { return }
            self.runChat(reqId: reqId, question: question, mode: mode, history: history, think: think, onEvent: onEvent)
            self.stateLock.lock()
            self.abortedRequests.remove(reqId)
            self.stateLock.unlock()
        }
    }

    private func runChat(reqId: Int,
                         question: String,
                         mode: ChatMode,
                         history: [HistoryMessage],
                         think: Bool,
                         onEvent: @escaping @Sendable (EngineEvent) -> Void) {
        stateLock.lock()
        let model = llm
        stateLock.unlock()
        guard let model else {
            onEvent(.error("引擎尚未就绪"))
            onEvent(.done)
            return
        }
        let noThink = !think

        if mode == .talk {
            onEvent(.sources([]))
            if isAborted(reqId) { onEvent(.done); return }
            let prompt = PromptBuilder.talk(question: question, history: history, noThink: noThink)
            _ = stream(llm: model, prompt: prompt, maxTokens: 384, onEvent: onEvent)
            onEvent(.done)
            return
        }

        // 百科问答：检索 → 按词条去重作为「引用来源」→ 拼接提示词生成
        let hits = search(question, topK: 8)
        if isAborted(reqId) { onEvent(.done); return }
        var uniq: [SourceItem] = []
        var seen = Set<String>()
        for h in hits where seen.insert(h.page).inserted {
            uniq.append(SourceItem(page: h.page, game: h.game, snippet: h.snippet))
        }
        onEvent(.sources(uniq))
        if hits.isEmpty {
            onEvent(.delta(Prompts.noHitReply))
            onEvent(.done)
            return
        }

        var keep = hits.count
        for _ in 0..<4 {
            let sub = Array(hits.prefix(keep))
            let prompt = PromptBuilder.wiki(question: question, hits: sub, history: history, noThink: noThink)
            let rc = stream(llm: model, prompt: prompt, maxTokens: 512, onEvent: onEvent)
            if rc == -2 {
                // prompt 超上下文：逐步减少资料条数重试（对应 Android 端 keep -= 2）
                if keep <= 1 {
                    onEvent(.error("问题内容过长，超出本地模型上下文"))
                    break
                }
                keep = max(1, keep - 2)
                continue
            }
            if rc < 0 {
                onEvent(.error("本地模型生成失败（code=\(rc)）"))
            }
            break
        }
        onEvent(.done)
    }

    private func stream(llm: LocalLLM, prompt: String, maxTokens: Int, onEvent: @escaping @Sendable (EngineEvent) -> Void) -> Int {
        llm.generate(prompt: prompt, maxTokens: maxTokens) { text in
            onEvent(.delta(text))
        }
    }

    // MARK: - 检索（对应 Engine.search）

    private func ftsSearch(_ query: String, limit: Int) -> [Int] {
        var uniq: [String] = []
        var seen = Set<String>()
        for t in Tokenizer.tokenize(query) where !Tokenizer.stopTokens.contains(t) {
            if seen.insert(t).inserted { uniq.append(t) }
            if uniq.count >= 40 { break }
        }
        if uniq.isEmpty { return [] }
        let expr = uniq.map { "\"" + $0.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
            .joined(separator: " OR ")
        return kb.ftsSearch(expr: expr, limit: limit)
    }

    private func pageCids(_ page: String) -> [Int] {
        if let cached = pageCidCache[page] { return cached }
        var ids: [Int] = []
        if let rows = kb.rows("SELECT id FROM chunks WHERE page = ? ORDER BY seq", bind: [page]) {
            for r in rows {
                if let v = Int(r.first ?? "") { ids.append(v) }
            }
        }
        pageCidCache[page] = ids
        return ids
    }

    private static let cleanRE = try! NSRegularExpression(pattern: "[\\s，。？！、,.?!:：;；()（）\"'“”]+")

    private static func cleanQuery(_ s: String) -> String {
        let lower = s.lowercased()
        let ns = lower as NSString
        return cleanRE.stringByReplacingMatches(in: lower, range: NSRange(location: 0, length: ns.length), withTemplate: "")
    }

    private func consider(name: String,
                          target: String,
                          toks: Set<String>,
                          weight: Double,
                          isAlias: Bool,
                          qt: Set<String>,
                          qn: String,
                          best: inout [String: TitleCand]) {
        let tl = name.lowercased().replacingOccurrences(of: " ", with: "")
        if tl.isEmpty { return }
        var ov = 0
        for t in toks where qt.contains(t) { ov += 1 }
        let exact = qn.contains(tl)
        if ov == 0 && !exact { return }
        var cov = 0.0
        if exact && !qn.isEmpty {
            cov = min(1.0, Double(tl.count) * 2.2 / Double(qn.count))
        }
        if isAlias && exact { cov = max(cov, 0.75) }
        let s = (Double(ov) + 3.5 * cov) * weight
        if var old = best[target] {
            if s > old.score {
                old.score = s
                old.name = name
                best[target] = old
            }
        } else {
            best[target] = TitleCand(page: target, name: name, score: s)
        }
    }

    private func titleMatch(_ query: String, limit: Int) -> [TitleCand] {
        let qn = Self.cleanQuery(query)
        var qt = Set<String>()
        for t in Tokenizer.tokenize(query) where !Tokenizer.stopTokens.contains(t) {
            qt.insert(t)
        }
        if qt.isEmpty { return [] }
        var best: [String: TitleCand] = [:]

        for t in titles {
            consider(name: t, target: t, toks: titleToks[t] ?? [], weight: 1.0, isAlias: false, qt: qt, qn: qn, best: &best)
        }
        for a in aliases {
            consider(name: a.alias, target: a.target, toks: a.toks, weight: 0.95, isAlias: true, qt: qt, qn: qn, best: &best)
        }
        var ranked = Array(best.values)
        ranked.sort { a, b in
            if a.score != b.score { return a.score > b.score }
            return a.name.count < b.name.count
        }
        return Array(ranked.prefix(limit))
    }

    /// 检索：FTS 关键词召回 + 标题/别名精确加权，返回按得分降序的分块（最多 topK 条）
    func search(_ query: String, topK: Int) -> [Hit] {
        let ftsIds = ftsSearch(query, limit: 40)
        var score: [Int: Double] = [:]
        for (i, id) in ftsIds.enumerated() {
            score[id, default: 0] += 1.0 / Double(60 + i + 1)
        }

        let tps = titleMatch(query, limit: 4)
        var notes: [String] = []
        if !tps.isEmpty {
            let mults = [2.4, 0.7, 0.45, 0.3]
            for (i, t) in tps.enumerated() {
                if t.name != t.page {
                    if notes.count < 2 {
                        notes.append("玩家说的「\(t.name)」在 Wiki 中对应词条《\(t.page)》")
                    }
                }
                let mult = i < mults.count ? mults[i] : 0.3
                let cnt = (i == 0) ? 5 : 3
                let ids = pageCids(t.page)
                for k in 0..<min(ids.count, cnt) {
                    score[ids[k], default: 0] += mult / Double(60 + (i + 1))
                }
            }
        }
        if score.isEmpty { return [] }

        var ordered = score.map { (id: $0.key, value: $0.value) }.sorted { $0.value > $1.value }
        if ordered.count > 80 { ordered = Array(ordered.prefix(80)) }

        let topPage = tps.first?.page
        var perPage: [String: Int] = [:]
        var hits: [Hit] = []
        for e in ordered {
            guard let pair = kb.chunk(id: e.id) else { continue }
            let page = pair.page
            let text = pair.text
            var glabel = ""
            if text.hasPrefix("《"), let lb = text.firstIndex(of: "〔"), let rb = text.firstIndex(of: "〕") {
                let dist = text.distance(from: lb, to: rb)
                if lb > text.startIndex && dist > 0 && dist <= 12 {
                    glabel = String(text[text.index(after: lb)..<rb])
                }
            }
            let lim = (page == topPage) ? 5 : 3
            let cnt = perPage[page, default: 0]
            if cnt >= lim { continue }
            perPage[page] = cnt + 1
            let snippet = String(text.prefix(180)).replacingOccurrences(of: "\n", with: " ")
            hits.append(Hit(id: e.id, page: page, text: text, snippet: snippet, score: e.value, game: glabel, note: nil))
            if hits.count >= topK { break }
        }
        if !hits.isEmpty && !notes.isEmpty {
            hits[0].note = notes.joined(separator: "；") + "，请直接对应作答。"
        }
        return hits
    }

    // MARK: - 图书馆（对应 LocalServer 的 /api/library、/api/library/pages、/api/page）

    /// 各分区词条数与《毛泽东选集》五卷篇目
    func libraryMeta() -> LibraryMeta {
        var games: [String: GameStat] = [:]
        if let rows = kb.rows("SELECT game, label, COUNT(*), COALESCE(SUM(chunks),0) FROM pages GROUP BY game") {
            for r in rows where r.count >= 4 {
                games[r[0]] = GameStat(label: r[1], pages: Int(r[2]) ?? 0, chunks: Int(r[3]) ?? 0)
            }
        }
        let order = GameCatalog.libraryOrder.filter { games[$0] != nil }

        var vols: [VolumeInfo] = []
        var volIndex: [String: Int] = [:]
        let volSQL = "SELECT v.vol, v.name, v.page, COALESCE(p.chars,0), COALESCE(p.secs,0) "
            + "FROM maoxuan_volumes v LEFT JOIN pages p ON p.page=v.page ORDER BY v.ord"
        if let rows = kb.rows(volSQL) {
            for r in rows where r.count >= 5 {
                let vol = r[0]
                let article = ArticleRef(page: r[2], chars: Int(r[3]) ?? 0, secs: Int(r[4]) ?? 0)
                if let i = volIndex[vol] {
                    vols[i].articles.append(article)
                    vols[i].count = vols[i].articles.count
                } else {
                    volIndex[vol] = vols.count
                    vols.append(VolumeInfo(vol: vol, name: r[1], articles: [article], count: 1))
                }
            }
        }

        var overview: MaoOverview?
        if let rows = kb.rows("SELECT page, chars FROM pages WHERE page='毛泽东选集' LIMIT 1"),
           let r = rows.first, r.count >= 2 {
            overview = MaoOverview(page: r[0], chars: Int(r[1]) ?? 0)
        }
        return LibraryMeta(games: games, order: order, maoxuan: MaoMeta(vols: vols, overview: overview))
    }

    /// 分区词条名列表 / 按词条名搜索（分页）
    func libraryPages(game: String, keyword: String, offset: Int, limit: Int) -> PageListResult {
        let g = GameCatalog.libraryOrder.contains(game) ? game : "warframe"
        let kw = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        var whereClause = "game=\(Self.sqlString(g))"
        if !kw.isEmpty {
            whereClause += " AND instr(lower(page), lower(\(Self.sqlString(kw)))) > 0"
        }
        var label = g
        if let rows = kb.rows("SELECT label FROM pages WHERE game=\(Self.sqlString(g)) LIMIT 1"), let r = rows.first {
            label = r.first ?? label
        }
        var total = 0
        if let rows = kb.rows("SELECT COUNT(*) FROM pages WHERE \(whereClause)"), let r = rows.first {
            total = Int(r.first ?? "") ?? 0
        }
        var items: [PageItem] = []
        let listSQL = "SELECT page, chars, chunks, secs FROM pages WHERE \(whereClause) ORDER BY page LIMIT \(limit) OFFSET \(offset)"
        if let rows = kb.rows(listSQL) {
            for r in rows where r.count >= 4 {
                items.append(PageItem(page: r[0], chars: Int(r[1]) ?? 0, chunks: Int(r[2]) ?? 0, secs: Int(r[3]) ?? 0))
            }
        }
        return PageListResult(label: label, total: total, offset: offset, limit: limit, items: items,
                              done: offset + items.count >= total)
    }

    /// 单个词条全文（去掉分块前缀与重叠行）+ 毛选分节标题
    func pageContent(_ page: String) -> PageContent {
        let empty = PageContent(ok: false, error: nil, page: page, game: "", label: "", chars: 0,
                                chunks: 0, secs: 0, vol: "", text: "", sections: [])
        if page.isEmpty {
            var e = empty
            e.error = "缺少词条名"
            return e
        }
        let metaSQL = "SELECT page, game, label, chars, chunks, secs, vol FROM pages WHERE page=\(Self.sqlString(page)) LIMIT 1"
        guard let metaRows = kb.rows(metaSQL), let m = metaRows.first, m.count >= 6 else {
            var e = empty
            e.error = "词条不存在"
            return e
        }

        var sb = ""
        var lastLine: String?
        if let rows = kb.rows("SELECT text FROM chunks WHERE page=\(Self.sqlString(page)) ORDER BY seq") {
            for r in rows {
                var t = r.first ?? ""
                // 去掉每块统一前缀「《词条》〔游戏〕」（第一行）
                if t.hasPrefix("《"), let nl = t.firstIndex(of: "\n") {
                    t = String(t[t.index(after: nl)...])
                }
                let lines = t.components(separatedBy: "\n")
                var start = 0
                // 分块时会把上一块最后一行带到下一块开头，拼接时跳过重叠行
                if let ll = lastLine, let first = lines.first, first == ll { start = 1 }
                if start < lines.count {
                    for i in start..<lines.count {
                        if !sb.isEmpty { sb.append("\n") }
                        sb.append(lines[i])
                    }
                }
                if let last = lines.last { lastLine = last }
            }
        }

        var sections: [String] = []
        if m[1] == "maoxuan" {
            if let srows = kb.rows("SELECT heading FROM maoxuan_sections WHERE page=\(Self.sqlString(page)) ORDER BY seq") {
                for r in srows {
                    if let h = r.first, !h.isEmpty { sections.append(h) }
                }
            }
        }

        return PageContent(ok: true, error: nil, page: m[0], game: m[1], label: m[2],
                           chars: Int(m[3]) ?? 0, chunks: Int(m[4]) ?? 0, secs: Int(m[5]) ?? 0,
                           vol: m.count > 6 ? m[6] : "", text: sb, sections: sections)
    }

    private static func sqlString(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "''") + "'"
    }
}
