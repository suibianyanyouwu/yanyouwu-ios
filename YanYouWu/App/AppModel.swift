//
//  AppModel.swift
//  全局状态与业务编排（@MainActor @Observable）：
//   启动加载（知识库 → 模型） / 问答流式状态 / 模型热切换 / 历史会话 / 抽屉与弹层 / 轻提示。
//

import Foundation
import SwiftUI
import Observation

@MainActor
@Observable
final class AppModel {

    enum Phase: Equatable {
        case loading
        case ready
        case failed(String)
    }

    // MARK: - 启动

    var phase: Phase = .loading
    var loadingStatus: String = "正在启动…"
    @ObservationIgnored var engine: RAGEngine?
    @ObservationIgnored private var didBootstrap = false

    // MARK: - 知识库统计

    var games: [String: GameStat] = [:]
    var totalPages = 0
    var totalChunks = 0

    // MARK: - 本地模型

    let models: [ModelSpec] = ModelCatalog.all
    var activeModelID: String
    var switchingModel = false
    var switchTarget = ""
    var switchPhase = ""
    var switchError = ""
    /// 模型未能加载时的原因（知识库仍可用：还能浏览图书馆与历史；界面会明确提示）
    var modelLoadError: String?

    var activeModel: ModelSpec {
        models.first { $0.id == activeModelID } ?? models[0]
    }

    /// 知识库与模型都就绪
    var engineReady: Bool { engine != nil && modelLoadError == nil }

    // MARK: - 当前会话

    var turns: [TurnState] = []
    var conversationID: String?
    var mode: ChatMode = .wiki
    var partition: String?
    var think = false
    var busy = false
    var draft = ""

    // MARK: - 历史会话

    var conversations: [Conversation] = []
    var clearArmed = false

    // MARK: - 界面状态

    var drawerOpen = false
    var modelSheetPresented = false
    var sourcesSheet: SourcesSelection?
    var libraryPresented = false
    var libraryInitialGame = "all"
    var pendingReader: PendingReader?
    var toast: ToastMessage?
    let quote: MaoQuote

    @ObservationIgnored private var toastTask: Task<Void, Never>?
    @ObservationIgnored private var clearArmTask: Task<Void, Never>?
    @ObservationIgnored private var libraryMetaCache: LibraryMeta?

    private static let activeModelKey = "yyw.activeModelID"
    private static let quoteIndexKey = "yyw.quoteIndex"

    // MARK: - 初始化

    init() {
        let saved = UserDefaults.standard.string(forKey: Self.activeModelKey) ?? ModelCatalog.defaultID
        self.activeModelID = ModelCatalog.spec(saved) != nil ? saved : ModelCatalog.defaultID
        self.quote = Self.pickQuote()
        self.conversations = ConversationStore.load()
    }

    /// 每次启动随机换一句《毛泽东选集》语句（与上次不同；同一次打开内保持不变）
    private static func pickQuote() -> MaoQuote {
        let quotes = GameCatalog.quotes
        guard !quotes.isEmpty else { return MaoQuote(text: "", source: "") }
        let defaults = UserDefaults.standard
        let last = defaults.object(forKey: quoteIndexKey) as? Int ?? -1
        var idx = Int.random(in: 0..<quotes.count)
        if quotes.count > 1 && idx == last {
            idx = (idx + 1) % quotes.count
        }
        defaults.set(idx, forKey: quoteIndexKey)
        return quotes[idx]
    }

    // MARK: - 启动流程

    func bootstrapIfNeeded() async {
        guard !didBootstrap else { return }
        didBootstrap = true
        await bootstrap()
    }

    /// 加载顺序：打开知识库（建标题 / 别名索引）→ 读统计 → 加载上次选择的模型 → 就绪
    func bootstrap() async {
        phase = .loading
        loadingStatus = "正在打开离线知识库…"

        guard let kbURL = EnginePaths.url("kb.sqlite") else {
            phase = .failed("应用包内缺少内置知识库 Engine/kb.sqlite。\n请先在 Mac 上运行 scripts/sync_assets.sh 准备资源并重新编译。")
            return
        }
        let spec = activeModel
        guard let modelURL = EnginePaths.url(spec.file) else {
            phase = .failed("应用包内缺少模型文件 Engine/\(spec.file)。\n请先在 Mac 上运行 scripts/sync_assets.sh 准备资源并重新编译。")
            return
        }

        let kbPath = kbURL.path
        let modelPath = modelURL.path
        let threads = Self.threadCount()

        let openResult: Result<RAGEngine, Error> = await Task.detached(priority: .userInitiated) {
            do { return .success(try RAGEngine(kbPath: kbPath)) } catch { return .failure(error) }
        }.value
        guard let opened = try? openResult.get() else {
            if case .failure(let err) = openResult {
                phase = .failed(err.localizedDescription)
            }
            return
        }
        engine = opened

        let meta = await Task.detached(priority: .userInitiated) { opened.libraryMeta() }.value
        games = meta.games
        totalPages = meta.order.reduce(0) { $0 + (meta.games[$1]?.pages ?? 0) }
        totalChunks = meta.games.values.reduce(0) { $0 + $1.chunks }

        loadingStatus = "正在加载知识库与本地模型（\(spec.short)）…"
        let loadResult: Result<Void, Error> = await Task.detached(priority: .userInitiated) {
            do {
                try opened.loadModel(path: modelPath, threads: threads)
                return .success(())
            } catch {
                return .failure(error)
            }
        }.value
        switch loadResult {
        case .success:
            modelLoadError = nil
        case .failure(let err):
            modelLoadError = err.localizedDescription
        }
        phase = .ready
    }

    /// 与 Android 端一致：性能核留一个给系统，最多 6 线程
    static func threadCount() -> Int {
        max(2, min(6, ProcessInfo.processInfo.activeProcessorCount - 1))
    }

    // MARK: - 顶栏状态文案

    var statusSubtitle: String {
        if mode == .talk { return "AI 闲聊 · 不查资料" }
        if let key = partition, let info = GameCatalog.info(key) {
            let n = games[key]?.pages ?? 0
            return n > 0 ? "\(info.label) · \(n.formatted()) 词条 · 离线" : "\(info.label) · 离线"
        }
        if totalPages > 0 {
            return "八款游戏 · 毛选 · \(totalPages.formatted()) 词条"
        }
        return "正在准备离线知识库…"
    }

    // MARK: - 提问与生成

    func ask(_ raw: String) {
        let question = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !busy else { return }
        if switchingModel {
            showToast("正在切换本地模型，请稍候…")
            return
        }
        guard let engine else {
            showToast("引擎尚未就绪")
            return
        }
        draft = ""
        let turn = TurnState(question: question, ts: Date.nowMs, streaming: true)
        turns.append(turn)
        busy = true
        sourcesSheet = nil

        // 模型未加载（例如尚未编入 llama.cpp）：保留提问气泡并给出明确错误说明
        if let reason = modelLoadError {
            updateTurn(turn.id) { t in
                t.streaming = false
                t.error = "本地模型尚未加载：\(reason)"
            }
            busy = false
            return
        }

        let payload = makeHistoryPayload()
        let mode = self.mode
        let think = self.think
        engine.chat(question: question, mode: mode, history: payload, think: think) { [weak self] event in
            Task { @MainActor [weak self] in
                self?.handle(event, for: turn.id)
            }
        }
    }

    private func handle(_ event: EngineEvent, for id: UUID) {
        switch event {
        case .sources(let sources):
            updateTurn(id) { $0.sources = sources }
        case .delta(let text):
            updateTurn(id) { $0.raw += text }
        case .error(let message):
            updateTurn(id) { $0.error = message }
        case .done:
            finishTurn(id)
        }
    }

    private func updateTurn(_ id: UUID, _ change: (inout TurnState) -> Void) {
        guard let idx = turns.firstIndex(where: { $0.id == id }) else { return }
        change(&turns[idx])
    }

    /// 展开 / 收起某一轮的「思考过程」（保持用户自己的选择，不随流式更新重置）
    func toggleThinking(turnID: UUID) {
        updateTurn(turnID) { $0.thinkExpanded.toggle() }
    }

    private func finishTurn(_ id: UUID) {
        guard let idx = turns.firstIndex(where: { $0.id == id }) else { return }
        turns[idx].streaming = false
        busy = false
        let raw = turns[idx].raw
        let cleaned = TextParsing.cleanAnswer(raw)
        if cleaned.isEmpty && turns[idx].error == nil {
            turns[idx].error = "模型没有返回内容，请稍后重试。"
        }
        if !cleaned.isEmpty && turns[idx].error == nil {
            recordTurn(turns[idx])
        }
    }

    /// 停止生成：立即打断本地模型输出（已生成的部分仍会保留并记入历史）
    func stopGeneration() {
        guard busy else { return }
        engine?.abort()
        showToast("已停止生成")
    }

    /// 构造提示词所需历史：最近 12 条消息（每轮 = user + assistant），请求时服务端只取最后 6 条
    private func makeHistoryPayload() -> [HistoryMessage] {
        var out: [HistoryMessage] = []
        for t in turns where !t.streaming && t.error == nil {
            let answer = TextParsing.cleanAnswer(t.raw)
            if answer.isEmpty { continue }
            out.append(HistoryMessage(role: "user", content: t.question))
            out.append(HistoryMessage(role: "assistant", content: answer))
        }
        if out.count > 12 { out = Array(out.suffix(12)) }
        return out
    }

    // MARK: - 会话切换

    func newChat() {
        if busy {
            showToast("回答生成中，请稍候…")
            return
        }
        resetChat()
    }

    /// 清空当前对话回到欢迎页（与 Web 端 resetChat 一致：回到百科模式，保留当前分区）
    private func resetChat() {
        turns = []
        conversationID = nil
        mode = .wiki
        sourcesSheet = nil
    }

    /// 选择图书馆分区（抽屉里点游戏或毛选）：新开该分区的百科问答
    func selectPartition(_ key: String) {
        if busy {
            showToast("等当前回答完成后再切换")
            return
        }
        resetChat()
        partition = key
        mode = .wiki
        drawerOpen = false
    }

    /// 进入 AI 闲聊模式（不查资料）
    func enterTalkMode() {
        if busy {
            showToast("等当前回答完成后再切换")
            return
        }
        resetChat()
        mode = .talk
        partition = nil
        drawerOpen = false
    }

    /// 载入一条历史会话并接着追问
    func openConversation(_ id: String) {
        if busy {
            showToast("回答生成中，请稍候…")
            return
        }
        guard let conv = conversations.first(where: { $0.id == id }) else { return }
        conversationID = conv.id
        partition = nil
        mode = conv.mode == "talk" ? .talk : .wiki
        turns = conv.turns.map { t in
            TurnState(question: t.q, raw: t.a, sources: t.sources, ts: t.ts)
        }
        sourcesSheet = nil
        drawerOpen = false
    }

    func deleteConversation(_ id: String) {
        conversations.removeAll { $0.id == id }
        if conversationID == id {
            conversationID = nil
            turns = []
        }
        ConversationStore.save(conversations)
    }

    /// 「清空」历史：第一次点进入待确认态，3 秒内再点一次才真正清空
    func requestClearHistory() {
        if clearArmed {
            clearAllConversations()
            return
        }
        clearArmed = true
        clearArmTask?.cancel()
        clearArmTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            self?.clearArmed = false
        }
    }

    private func clearAllConversations() {
        clearArmTask?.cancel()
        clearArmed = false
        conversations = []
        conversationID = nil
        turns = []
        ConversationStore.save([])
    }

    private func recordTurn(_ turn: TurnState) {
        var conv: Conversation
        if let cid = conversationID, let existing = conversations.first(where: { $0.id == cid }) {
            conv = existing
        } else {
            let id = "c" + String(Int(Date.nowMs), radix: 36) + String(UUID().uuidString.prefix(4)).lowercased()
            conv = Conversation(
                id: id,
                title: Self.makeTitle(turn.question),
                mode: mode == .talk ? "talk" : "wiki",
                createdAt: Date.nowMs,
                updatedAt: Date.nowMs,
                turns: []
            )
            conversationID = id
        }
        let storedSources = Array(turn.sources.prefix(6)).map { s in
            SourceItem(page: s.page, game: s.game, snippet: String(s.snippet.prefix(260)), sim: s.sim)
        }
        conv.turns.append(StoredTurn(q: turn.question, a: turn.raw, ts: turn.ts, sources: storedSources))
        if conv.turns.count > ConversationStore.maxTurns {
            conv.turns = Array(conv.turns.suffix(ConversationStore.maxTurns))
        }
        conv.updatedAt = Date.nowMs
        conversations.removeAll { $0.id == conv.id }
        conversations.insert(conv, at: 0)
        if conversations.count > ConversationStore.maxConversations {
            conversations = Array(conversations.prefix(ConversationStore.maxConversations))
        }
        ConversationStore.save(conversations)
    }

    static func makeTitle(_ question: String) -> String {
        let t = question.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return "未命名对话" }
        return t.count > 26 ? String(t.prefix(26)) + "…" : t
    }

    // MARK: - 本地模型热切换

    func switchModel(to id: String) {
        guard !switchingModel, let spec = ModelCatalog.spec(id) else { return }
        guard id != activeModelID else { return }
        guard let engine else { return }

        engine.abort()   // 若正在生成，先打断，切换任务才能排上引擎队列
        switchingModel = true
        switchTarget = id
        switchError = ""
        switchPhase = "正在准备 \(spec.short) 模型…"

        let threads = Self.threadCount()
        Task { [weak self] in
            guard let self else { return }
            guard let url = EnginePaths.url(spec.file) else {
                self.switchError = "应用包内缺少 \(spec.file)"
                self.switchingModel = false
                self.switchTarget = ""
                self.switchPhase = ""
                return
            }
            self.switchPhase = "正在加载 \(spec.short) 模型…"
            let failure: Error? = await withCheckedContinuation { (cont: CheckedContinuation<Error?, Never>) in
                engine.switchModel(path: url.path, threads: threads) { result in
                    switch result {
                    case .success: cont.resume(returning: nil)
                    case .failure(let err): cont.resume(returning: err)
                    }
                }
            }
            if let err = failure {
                self.switchError = "切换到 \(spec.short) 失败：\(err.localizedDescription)"
            } else {
                self.activeModelID = id
                self.modelLoadError = nil
                UserDefaults.standard.set(id, forKey: Self.activeModelKey)
                self.showToast("已切换到 \(spec.short) 模型")
            }
            self.switchingModel = false
            self.switchTarget = ""
            self.switchPhase = ""
        }
    }

    // MARK: - 图书馆

    func openLibrary(game: String? = nil, readerPage: String? = nil) {
        drawerOpen = false
        libraryInitialGame = game ?? "all"
        pendingReader = readerPage.map { PendingReader(page: $0) }
        libraryPresented = true
    }

    /// 从「引用来源」卡片点「全文」：收起面板后打开图书馆并直达阅读器
    func openReader(page: String) {
        sourcesSheet = nil
        pendingReader = PendingReader(page: page)
        libraryInitialGame = "all"
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(340))
            self?.libraryPresented = true
        }
    }

    func loadLibraryMeta() async -> LibraryMeta? {
        if let cached = libraryMetaCache { return cached }
        guard let engine else { return nil }
        let meta = await Task.detached(priority: .userInitiated) { engine.libraryMeta() }.value
        libraryMetaCache = meta
        return meta
    }

    func loadPage(_ page: String) async -> PageContent? {
        guard let engine else { return nil }
        return await Task.detached(priority: .userInitiated) { engine.pageContent(page) }.value
    }

    /// 阅读器里点「问AI」：关闭图书馆，直接就该篇提问（与 Web 端 rdAskBtn 一致）
    @discardableResult
    func askFromReader(page: String, game: String) -> Bool {
        if busy {
            showToast("回答生成中，请稍候…")
            return false
        }
        libraryPresented = false
        if mode == .talk { resetChat() }
        let q = game == "maoxuan" ? "《\(page)》主要讲了什么？" : "《\(page)》的主要内容是什么？"
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(360))
            self?.ask(q)
        }
        return true
    }

    // MARK: - 轻提示

    func showToast(_ text: String) {
        let message = ToastMessage(text: text)
        withAnimation(.snappy(duration: 0.28)) { toast = message }
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.9))
            guard !Task.isCancelled else { return }
            guard let self, self.toast?.id == message.id else { return }
            withAnimation(.easeOut(duration: 0.2)) { self.toast = nil }
        }
    }
}
