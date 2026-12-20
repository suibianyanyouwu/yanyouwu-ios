//
//  LibraryView.swift
//  图书馆（全屏模态，NavigationStack）：
//   · 顶部分区标签：全部 + 八款游戏 + 毛泽东选集（选中项为金色着色玻璃）；
//   · 「全部」：九个分区的总览卡片（图标、简介、词条数）；
//   · 游戏分区：系统搜索栏按词条名搜索 + 词条列表（每次 60 条，滚到底自动加载更多）；
//   · 毛选：全书卡片 + 全书总览入口 + 五卷卷次切换 + 篇目列表（编号、字数、节数）。
//  点任意词条 / 篇目 → 推入全文阅读器。
//

import SwiftUI

enum LibraryRoute: Hashable {
    case reader(String)
}

struct LibraryFlowView: View {
    @Environment(AppModel.self) private var model
    @State private var path: [LibraryRoute] = []
    @State private var didInit = false

    var body: some View {
        NavigationStack(path: $path) {
            LibraryHome(initialGame: model.libraryInitialGame)
                .navigationDestination(for: LibraryRoute.self) { route in
                    switch route {
                    case .reader(let page):
                        ReaderView(page: page)
                    }
                }
        }
        .onAppear {
            guard !didInit else { return }
            didInit = true
            if let pending = model.pendingReader {
                model.pendingReader = nil
                path = [.reader(pending.page)]
            }
        }
    }
}

/// 条件化挂载系统搜索栏（「全部」总览页不显示搜索）
private struct LibrarySearchModifier: ViewModifier {
    let enabled: Bool
    @Binding var text: String
    let prompt: String

    @ViewBuilder
    func body(content: Content) -> some View {
        if enabled {
            content.searchable(text: $text, placement: .navigationBarDrawer(displayMode: .always), prompt: prompt)
        } else {
            content
        }
    }
}

struct LibraryHome: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var game: String
    @State private var query = ""
    @State private var meta: LibraryMeta?
    @State private var metaError: String?
    @State private var items: [PageItem] = []
    @State private var total = 0
    @State private var done = false
    @State private var loading = false
    @State private var listError: String?
    @State private var vol = ""
    @State private var loadToken = 0
    @State private var searchTask: Task<Void, Never>?
    @Namespace private var ns

    init(initialGame: String) {
        _game = State(initialValue: initialGame)
    }

    var body: some View {
        VStack(spacing: 0) {
            tabs
            content
        }
        .background(AppBackground())
        .navigationTitle(navTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                }
                .accessibilityLabel("关闭图书馆")
            }
        }
        .task { await loadMetaIfNeeded() }
        .onChange(of: game) { _, _ in handleGameChange() }
        .onChange(of: query) { _, _ in scheduleSearch() }
        .onDisappear {
            searchTask?.cancel()
        }
    }

    // MARK: - 顶部标签

    private var tabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                tabChip(key: "all", label: "全部", symbol: "square.grid.2x2", image: nil)
                ForEach(GameCatalog.library) { info in
                    tabChip(key: info.key, label: info.short, symbol: nil, image: info.key == "maoxuan" ? nil : info.iconName)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
    }

    private func tabChip(key: String, label: String, symbol: String?, image: String?) -> some View {
        let active = game == key
        return Button {
            guard game != key else { return }
            withAnimation(.snappy(duration: 0.25)) { game = key }
        } label: {
            HStack(spacing: 6) {
                if let image {
                    Image(image)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 20, height: 20)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                } else if key == "maoxuan" {
                    SealBadge(size: 20)
                } else if let symbol {
                    Image(systemName: symbol)
                        .font(.caption)
                }
                Text(label)
                    .font(.footnote.weight(active ? .semibold : .regular))
                    .lineLimit(1)
            }
            .foregroundStyle(active ? Brand.gold : Brand.textSecondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .glassPill(tint: active ? Brand.gold.opacity(0.20) : nil, interactive: true)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    // MARK: - 内容

    @ViewBuilder
    private var content: some View {
        Group {
            switch game {
            case "all":
                allBody
            case "maoxuan":
                if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    maoxuanBody
                } else {
                    listBody
                }
            default:
                listBody
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .modifier(LibrarySearchModifier(enabled: game != "all", text: $query, prompt: searchPrompt))
    }

    private var navTitle: String {
        if game == "all" { return "图书馆" }
        return GameCatalog.info(game)?.label ?? "图书馆"
    }

    private var displayLabel: String {
        meta?.games[game]?.label ?? GameCatalog.info(game)?.label ?? game
    }

    private var searchPrompt: String {
        if game == "maoxuan" { return "搜索篇名，如 实践论 / 矛盾论" }
        return "在\(GameCatalog.info(game)?.short ?? "分区")中搜索词条名"
    }

    // MARK: - 全部分区总览

    private var allBody: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                if let meta {
                    let totalCount = meta.order.reduce(0) { $0 + (meta.games[$1]?.pages ?? 0) }
                    HStack(spacing: 4) {
                        Text("共")
                        Text(totalCount.formatted())
                            .fontWeight(.semibold)
                            .foregroundStyle(Brand.gold)
                        Text("个词条 · \(meta.order.count) 个分区")
                        Spacer(minLength: 8)
                        Text("点分区进入").foregroundStyle(Brand.textTertiary)
                    }
                    .font(.footnote)
                    .foregroundStyle(Brand.textSecondary)
                    .padding(.horizontal, 4)
                    .padding(.top, 4)
                    .padding(.bottom, 2)

                    GlassEffectContainer(spacing: 10) {
                        VStack(spacing: 10) {
                            ForEach(meta.order, id: \.self) { key in
                                if let stat = meta.games[key], let info = GameCatalog.info(key) {
                                    Button {
                                        withAnimation(.snappy(duration: 0.25)) { game = key }
                                    } label: {
                                        allCard(info: info, stat: stat)
                                    }
                                    .buttonStyle(.plain)
                                    .glassCard()
                                    .glassEffectID("lib-\(key)", in: ns)
                                }
                            }
                        }
                    }
                } else if let metaError {
                    ErrorStateView(message: metaError) {
                        Task { await loadMeta() }
                    }
                } else {
                    LoadingStateView(text: "正在打开图书馆…")
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 28)
        }
        .id("lib-scroll-all")
    }

    private func allCard(info: GameInfo, stat: GameStat) -> some View {
        HStack(spacing: 12) {
            if info.key == "maoxuan" {
                SealBadge(size: 52)
            } else {
                Image(info.iconName)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 52, height: 52)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(stat.label)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Brand.textPrimary)
                        .lineLimit(1)
                    if info.key == "maoxuan" {
                        Text("五卷")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Brand.gold)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Brand.gold.opacity(0.14)))
                    }
                }
                Text(GameCatalog.libraryDescription(info.key) ?? "")
                    .font(.caption)
                    .foregroundStyle(Brand.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            Text(stat.pages.formatted())
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Brand.textSecondary)
            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Brand.textTertiary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
        .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }

    // MARK: - 词条列表（游戏分区 / 毛选搜索结果）

    private var listBody: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if let listError {
                    ErrorStateView(message: listError) {
                        Task { await reload() }
                    }
                } else if loading && items.isEmpty {
                    LoadingStateView(text: "正在读取\(displayLabel)词条…")
                } else if items.isEmpty {
                    EmptyStateView(
                        icon: query.isEmpty ? "doc.text" : "doc.text.magnifyingglass",
                        title: query.isEmpty ? "这个分区还没有词条" : "没有找到匹配的词条",
                        message: query.isEmpty ? "换一个分区看看吧。" : "换个更短的关键词试试，或点上方其他分区找找。"
                    )
                } else {
                    summaryRow
                    ForEach(items) { item in
                        NavigationLink(value: LibraryRoute.reader(item.page)) {
                            pageRow(item)
                        }
                        .buttonStyle(.plain)
                        .onAppear {
                            if item.id == items.last?.id && !done && !loading {
                                Task { await loadMore() }
                            }
                        }
                        Divider()
                            .overlay(Color.primary.opacity(0.08))
                    }
                    footerRow
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 2)
            .padding(.bottom, 28)
        }
        .id("lib-scroll-\(game)")
    }

    private var summaryRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text("共 \(total.formatted()) 个词条")
            } else {
                Text("“\(query.trimmingCharacters(in: .whitespacesAndNewlines))” 找到 \(total.formatted()) 个词条")
            }
            Spacer(minLength: 8)
            Text(query.isEmpty ? "按名称排序 · 点开看全文" : "点开看全文")
                .foregroundStyle(Brand.textTertiary)
        }
        .font(.footnote)
        .foregroundStyle(Brand.textSecondary)
        .padding(.vertical, 10)
    }

    @ViewBuilder
    private var footerRow: some View {
        if loading {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small).tint(Brand.gold)
                Text("正在加载更多…")
                    .font(.caption)
                    .foregroundStyle(Brand.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
        } else if !done {
            Button {
                Task { await loadMore() }
            } label: {
                Text("加载更多（已显示 \(items.count.formatted()) / \(total.formatted())）")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Brand.gold)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .glassPill()
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
        } else {
            Text("— 已显示全部 \(total.formatted()) 个词条 —")
                .font(.caption2)
                .foregroundStyle(Brand.textTertiary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
        }
    }

    private func pageRow(_ item: PageItem, numbered: Int? = nil) -> some View {
        HStack(spacing: 12) {
            if let numbered {
                Text(String(format: "%02d", numbered))
                    .font(.footnote.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Brand.gold)
                    .frame(width: 26, alignment: .leading)
            } else {
                Image(systemName: "doc.text")
                    .font(.footnote)
                    .foregroundStyle(Brand.textTertiary)
                    .frame(width: 22, alignment: .leading)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(item.page)
                    .font(.body)
                    .foregroundStyle(Brand.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(rowMeta(item))
                    .font(.caption2)
                    .foregroundStyle(Brand.textTertiary)
            }
            Spacer(minLength: 6)
            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Brand.textTertiary)
        }
        .padding(.vertical, 11)
        .contentShape(Rectangle())
    }

    private func rowMeta(_ item: PageItem) -> String {
        var parts = ["\(item.chars.formatted()) 字"]
        if item.chunks > 0 { parts.append("\(item.chunks) 段") }
        if item.secs > 0 { parts.append("\(item.secs) 节") }
        return parts.joined(separator: " · ")
    }

    // MARK: - 毛泽东选集（五卷篇目）

    private var maoxuanBody: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                if let meta {
                    let mx = meta.maoxuan
                    let current = mx.vols.first(where: { $0.vol == vol }) ?? mx.vols.first

                    // 卷首卡片
                    HStack(spacing: 12) {
                        SealBadge(size: 46)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("《毛泽东选集》全五卷")
                                .font(.system(size: 17, weight: .semibold, design: .serif))
                                .foregroundStyle(Brand.textPrimary)
                            Text("第一至五卷 · 共 \(mx.vols.reduce(0) { $0 + $1.count }) 篇文章、讲话与书信")
                                .font(.caption)
                                .foregroundStyle(Brand.textSecondary)
                                .lineLimit(2)
                        }
                        Spacer(minLength: 4)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassCard(cornerRadius: 22, interactive: false)

                    // 全书总览入口
                    HStack(spacing: 10) {
                        NavigationLink(value: LibraryRoute.reader(mx.overview?.page ?? "毛泽东选集")) {
                            Label("全书总览", systemImage: "book.closed")
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(Brand.gold)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .glassPill()
                        Text("先选一卷，再点篇名读全文；篇内可按节跳转")
                            .font(.caption2)
                            .foregroundStyle(Brand.textTertiary)
                            .lineLimit(2)
                        Spacer(minLength: 0)
                    }

                    // 五卷卷次
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(mx.vols) { v in
                                volChip(v, active: v.vol == current?.vol)
                            }
                        }
                        .padding(.vertical, 2)
                    }

                    if let current {
                        HStack(alignment: .firstTextBaseline) {
                            Text("\(current.vol) · \(current.name)")
                                .font(.system(size: 17, weight: .semibold, design: .serif))
                                .foregroundStyle(Brand.textPrimary)
                            Spacer(minLength: 8)
                            Text("\(current.count) 篇")
                                .font(.caption2)
                                .foregroundStyle(Brand.textTertiary)
                        }
                        .padding(.horizontal, 4)
                        .padding(.top, 2)

                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(current.articles.enumerated()), id: \.element.id) { index, article in
                                NavigationLink(value: LibraryRoute.reader(article.page)) {
                                    pageRow(
                                        PageItem(page: article.page, chars: article.chars, chunks: 0, secs: article.secs),
                                        numbered: index + 1
                                    )
                                }
                                .buttonStyle(.plain)
                                Divider()
                                    .overlay(Color.primary.opacity(0.08))
                            }
                        }
                    }
                } else if let metaError {
                    ErrorStateView(message: metaError) {
                        Task { await loadMeta() }
                    }
                } else {
                    LoadingStateView(text: "正在打开图书馆…")
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 28)
        }
        .id("lib-scroll-maoxuan")
    }

    private func volChip(_ v: VolumeInfo, active: Bool) -> some View {
        Button {
            withAnimation(.snappy(duration: 0.25)) { vol = v.vol }
        } label: {
            VStack(spacing: 1) {
                Text(v.vol)
                    .font(.footnote.weight(active ? .semibold : .regular))
                Text("\(v.count) 篇")
                    .font(.caption2)
                    .foregroundStyle(active ? Brand.gold.opacity(0.85) : Brand.textTertiary)
            }
            .foregroundStyle(active ? Brand.gold : Brand.textSecondary)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .glassCard(cornerRadius: 16, tint: active ? Brand.gold.opacity(0.20) : nil)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    // MARK: - 数据加载

    private func loadMetaIfNeeded() async {
        if meta != nil { return }
        await loadMeta()
    }

    private func loadMeta() async {
        metaError = nil
        if let loaded = await model.loadLibraryMeta() {
            meta = loaded
            if game == "maoxuan" && (vol.isEmpty || !loaded.maoxuan.vols.contains(where: { $0.vol == vol })) {
                vol = loaded.maoxuan.vols.first?.vol ?? ""
            }
            if game != "all" {
                await reload()
            }
        } else {
            metaError = "图书馆加载失败，请重试"
        }
    }

    private func handleGameChange() {
        searchTask?.cancel()
        listError = nil
        items = []
        total = 0
        done = false
        loading = false
        if !query.isEmpty {
            query = ""
        }
        if game == "maoxuan" {
            if let meta, (vol.isEmpty || !meta.maoxuan.vols.contains(where: { $0.vol == vol })) {
                vol = meta.maoxuan.vols.first?.vol ?? ""
            }
            return
        }
        guard game != "all" else { return }
        Task { await reload() }
    }

    private func scheduleSearch() {
        searchTask?.cancel()
        guard game != "all" else { return }
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(260))
            guard !Task.isCancelled else { return }
            await reload()
        }
    }

    private func reload() async {
        guard let engine = model.engine else { return }
        let g = game
        let kw = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if g == "all" || (g == "maoxuan" && kw.isEmpty) {
            items = []
            total = 0
            done = false
            loading = false
            return
        }
        loadToken += 1
        let token = loadToken
        loading = true
        listError = nil
        let result = await Task.detached(priority: .userInitiated) {
            engine.libraryPages(game: g, keyword: kw, offset: 0, limit: 60)
        }.value
        guard token == loadToken, g == game else { return }
        items = result.items
        total = result.total
        done = result.done
        loading = false
    }

    private func loadMore() async {
        guard !loading, !done, let engine = model.engine else { return }
        let g = game
        let kw = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard g != "all", !(g == "maoxuan" && kw.isEmpty) else { return }
        loadToken += 1
        let token = loadToken
        loading = true
        let offset = items.count
        let result = await Task.detached(priority: .userInitiated) {
            engine.libraryPages(game: g, keyword: kw, offset: offset, limit: 60)
        }.value
        guard token == loadToken, g == game else { return }
        let existing = Set(items.map { $0.page })
        items.append(contentsOf: result.items.filter { !existing.contains($0.page) })
        total = result.total
        done = result.done || result.items.isEmpty || items.count >= result.total
        loading = false
    }
}
