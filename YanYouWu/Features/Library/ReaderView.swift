//
//  ReaderView.swift
//  全文阅读器（推入图书馆导航栈）：
//   · 头部：分区标签 + 字数 / 节数 / 段数 + 衬线大标题 + 金色渐变分隔线；
//   · 毛选：篇首可折叠目录、副题、写作日期、「一、二、三……」分节标题（带编号与跳转锚点）、〔注释〕段；
//   · Wiki 词条：启发式小标题 + 段落 + 横滑表格；
//   · 顶栏：目录（弹层，≥2 节时出现）、问AI、复制全文；底部「— 全文完 —」。
//

import SwiftUI
import UIKit

struct ReaderView: View {
    @Environment(AppModel.self) private var model
    let page: String

    @State private var content: PageContent?
    @State private var loading = true
    @State private var loadError: String?
    @State private var copied = false
    @State private var showTOC = false
    @State private var tocExpanded = false
    @State private var scrollTarget: Int?
    @State private var copyResetTask: Task<Void, Never>?

    var body: some View {
        Group {
            if loading {
                readerLoading
            } else if let loadError {
                ErrorStateView(message: loadError) {
                    Task { await load() }
                }
            } else if let content {
                readerBody(content)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppBackground())
        .navigationTitle(page)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let content, !loading {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if content.sections.count >= 2 {
                        Button {
                            showTOC = true
                        } label: {
                            Image(systemName: "list.bullet.indent")
                                .font(.system(size: 14, weight: .semibold))
                        }
                        .accessibilityLabel("本篇目录")
                    }
                    Button("问AI") {
                        model.askFromReader(page: content.page, game: content.game)
                    }
                    .fontWeight(.medium)
                    Button {
                        copyAll(content)
                    } label: {
                        Image(systemName: copied ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(copied ? Brand.gold : Brand.textPrimary)
                    }
                    .accessibilityLabel("复制全文")
                }
            }
        }
        .task(id: page) { await load() }
        .sheet(isPresented: $showTOC) { tocSheet }
    }

    // MARK: - 加载

    private func load() async {
        loading = true
        loadError = nil
        let result = await model.loadPage(page)
        guard !Task.isCancelled else { return }
        if let result, result.ok {
            content = result
            loading = false
        } else {
            loadError = result?.error ?? "加载失败，请重试"
            loading = false
        }
    }

    private var readerLoading: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Capsule().fill(Color.primary.opacity(0.08)).frame(width: 86, height: 22)
                Capsule().fill(Color.primary.opacity(0.06)).frame(width: 54, height: 22)
                Spacer()
            }
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.08))
                .frame(width: 220, height: 30)
            ForEach(0..<7, id: \.self) { i in
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(0.05))
                    .frame(height: 15)
                    .padding(.trailing, i % 2 == 0 ? 0 : 72)
            }
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityLabel("正在加载全文")
    }

    // MARK: - 正文

    private func readerBody(_ c: PageContent) -> some View {
        let sectionsForRender = c.sections.count == 1 ? [] : c.sections
        let blocks: [ArticleBlock] = c.game == "maoxuan"
            ? ArticleParser.parseMao(c.text, sections: sectionsForRender)
            : ArticleParser.parseWiki(c.text)
        return ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    header(c)
                    if c.game == "maoxuan" && c.sections.count >= 2 {
                        tocCard(c)
                    }
                    if blocks.isEmpty {
                        Text("（本篇正文为空）")
                            .font(.body)
                            .foregroundStyle(Brand.textSecondary)
                            .padding(.vertical, 8)
                    } else {
                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(blocks) { block in
                                blockView(block)
                            }
                        }
                    }
                    Text("— 全文完 —")
                        .font(.caption)
                        .foregroundStyle(Brand.textTertiary)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 20)
                        .padding(.bottom, 38)
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
            }
            .scrollIndicators(.hidden)
            .onChange(of: scrollTarget) { _, target in
                guard let target else { return }
                withAnimation(.snappy(duration: 0.35)) {
                    proxy.scrollTo("sec-\(target)", anchor: .top)
                }
                scrollTarget = nil
            }
        }
    }

    private func header(_ c: PageContent) -> some View {
        let label = c.label.isEmpty ? (GameCatalog.info(c.game)?.label ?? c.game) : c.label
        let kicker = label + (c.vol.isEmpty ? "" : " · \(c.vol)")
        let accent = GameCatalog.info(c.game)?.accent ?? Brand.gold
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(kicker)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(accent)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(accent.opacity(0.14)))
                Text("\(c.chars.formatted()) 字")
                    .font(.caption2)
                    .foregroundStyle(Brand.textTertiary)
                if c.sections.count > 1 {
                    Text("\(c.sections.count) 节")
                        .font(.caption2)
                        .foregroundStyle(Brand.textTertiary)
                }
                Text("共 \(c.chunks.formatted()) 段")
                    .font(.caption2)
                    .foregroundStyle(Brand.textTertiary)
                Spacer(minLength: 0)
            }
            Text(c.page)
                .font(.system(size: 28, weight: .bold, design: .serif))
                .foregroundStyle(Brand.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Rectangle()
                .fill(
                    LinearGradient(
                        colors: [Brand.gold.opacity(0.75), Brand.gold.opacity(0.06)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(height: 1.5)
                .padding(.top, 2)
        }
    }

    private func tocCard(_ c: PageContent) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.snappy(duration: 0.25)) { tocExpanded.toggle() }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "list.bullet.indent")
                        .font(.footnote)
                        .foregroundStyle(Brand.gold)
                    Text("本篇目录")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Brand.textPrimary)
                    Spacer(minLength: 6)
                    Text("共 \(c.sections.count) 节 · 点标题跳转")
                        .font(.caption2)
                        .foregroundStyle(Brand.textTertiary)
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Brand.textTertiary)
                        .rotationEffect(.degrees(tocExpanded ? 180 : 0))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tocExpanded ? "收起本篇目录" : "展开本篇目录")

            if tocExpanded {
                Divider().overlay(Color.primary.opacity(0.08))
                VStack(spacing: 0) {
                    ForEach(Array(c.sections.enumerated()), id: \.offset) { index, heading in
                        Button {
                            scrollTarget = index
                        } label: {
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Text(String(format: "%02d", index + 1))
                                    .font(.caption.weight(.bold))
                                    .monospacedDigit()
                                    .foregroundStyle(Brand.gold)
                                    .frame(width: 24, alignment: .leading)
                                Text(heading)
                                    .font(.subheadline)
                                    .foregroundStyle(Brand.textPrimary)
                                    .multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .glassCard(cornerRadius: 20, interactive: false)
        .padding(.top, 2)
    }

    @ViewBuilder
    private func blockView(_ block: ArticleBlock) -> some View {
        switch block.kind {
        case .heading(let title):
            Text(title)
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(Brand.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
        case .subtitle(let text):
            Text(text)
                .font(.system(size: 17, weight: .medium, design: .serif))
                .foregroundStyle(Brand.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        case .date(let text):
            Text(text)
                .font(.subheadline)
                .foregroundStyle(Brand.textSecondary)
        case .section(let index, let title):
            HStack(alignment: .firstTextBaseline, spacing: 9) {
                Text(String(format: "%02d", index + 1))
                    .font(.caption.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(Brand.gold)
                Text(title)
                    .font(.system(size: 19, weight: .bold, design: .serif))
                    .foregroundStyle(Brand.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.top, 16)
            .padding(.bottom, 2)
            .id("sec-\(index)")
        case .note(let text):
            Text(text)
                .font(.footnote)
                .foregroundStyle(Brand.textSecondary)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
        case .paragraph(let text):
            Text(text)
                .font(.system(size: 17))
                .foregroundStyle(Brand.textPrimary)
                .lineSpacing(7)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        case .table(let rows):
            wikiTable(rows)
        }
    }

    @ViewBuilder
    private func wikiTable(_ rows: [[String]]) -> some View {
        let columnCount = rows.map { $0.count }.max() ?? 0
        if columnCount > 0 {
            ScrollView(.horizontal, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { rowIndex, cells in
                        HStack(alignment: .top, spacing: 0) {
                            ForEach(0..<columnCount, id: \.self) { col in
                                Text(col < cells.count ? cells[col] : "")
                                    .font(.footnote.weight(rowIndex == 0 ? .semibold : .regular))
                                    .foregroundStyle(Brand.textPrimary)
                                    .lineLimit(4)
                                    .multilineTextAlignment(.leading)
                                    .frame(minWidth: 92, maxWidth: 190, alignment: .leading)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 8)
                                    .overlay(alignment: .trailing) {
                                        Rectangle()
                                            .fill(Color.primary.opacity(0.08))
                                            .frame(width: 0.5)
                                    }
                            }
                        }
                        .background(rowIndex == 0 ? Brand.gold.opacity(0.08) : Color.clear)
                        .overlay(alignment: .bottom) {
                            Rectangle()
                                .fill(Color.primary.opacity(0.08))
                                .frame(height: 0.5)
                        }
                    }
                }
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.primary.opacity(0.035))
                )
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
                )
                .padding(.vertical, 4)
            }
        }
    }

    // MARK: - 目录弹层

    private var tocSheet: some View {
        let sections = content?.sections ?? []
        return NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(sections.enumerated()), id: \.offset) { index, heading in
                        Button {
                            showTOC = false
                            Task { @MainActor in
                                try? await Task.sleep(for: .milliseconds(280))
                                scrollTarget = index
                            }
                        } label: {
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Text(String(format: "%02d", index + 1))
                                    .font(.caption.weight(.bold))
                                    .monospacedDigit()
                                    .foregroundStyle(Brand.gold)
                                    .frame(width: 24, alignment: .leading)
                                Text(heading)
                                    .font(.body)
                                    .foregroundStyle(Brand.textPrimary)
                                    .multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                            }
                            .padding(.vertical, 12)
                            .padding(.horizontal, 18)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Divider()
                            .padding(.leading, 52)
                    }
                }
                .padding(.top, 4)
                .padding(.bottom, 24)
            }
            .background(AppBackground())
            .navigationTitle("本篇目录 · 共 \(sections.count) 节")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { showTOC = false }
                        .fontWeight(.medium)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Brand.background)
    }

    // MARK: - 复制全文

    private func copyAll(_ c: PageContent) {
        let label = c.label.isEmpty ? (GameCatalog.info(c.game)?.label ?? "") : c.label
        UIPasteboard.general.string = "《\(c.page)》〔\(label)〕\n\n\(c.text)"
        copied = true
        model.showToast("已复制全文")
        copyResetTask?.cancel()
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled else { return }
            copied = false
        }
    }
}
