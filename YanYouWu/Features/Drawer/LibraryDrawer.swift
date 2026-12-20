//
//  LibraryDrawer.swift
//  左侧滑出的二级面板（对应 Android 版抽屉）：
//   · 顶部：品牌铭牌 + 「言有物」+ 离线状态 + 关闭按钮；
//   · 「AI 闲聊」入口；
//   · 图书馆：八款游戏 + 毛泽东选集（各游戏专属图标 + 词条数，当前分区金色高亮）；
//   · 历史对话：标题 / 轮数 / 时间，当前会话高亮，单条删除，两步确认清空；
//   · 底部：离线知识库统计。
//  大面板使用系统材质 .regularMaterial（而不是 Liquid Glass）——符合 Apple 对玻璃只用于控件层、大表面用材质的建议。
//

import SwiftUI

struct LibraryDrawer: View {
    @Environment(AppModel.self) private var model
    @State private var dragX: CGFloat = 0

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    talkEntry
                    librarySection
                    historySection
                }
                .padding(.horizontal, 14)
                .padding(.top, 2)
                .padding(.bottom, 18)
            }
            .scrollIndicators(.hidden)
            footer
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background {
            UnevenRoundedRectangle(topTrailingRadius: 30, bottomTrailingRadius: 30, style: .continuous)
                .fill(.regularMaterial)
                .ignoresSafeArea()
                .shadow(color: .black.opacity(0.24), radius: 30, x: 10, y: 0)
        }
        .offset(x: dragX)
        .gesture(
            DragGesture(minimumDistance: 24)
                .onChanged { value in
                    if value.translation.width < 0 {
                        dragX = value.translation.width * 0.9
                    }
                }
                .onEnded { value in
                    if value.translation.width < -70 {
                        withAnimation(.snappy(duration: 0.28)) { model.drawerOpen = false }
                    }
                    withAnimation(.snappy(duration: 0.25)) { dragX = 0 }
                }
        )
    }

    // MARK: - 头部

    private var header: some View {
        HStack(spacing: 10) {
            BrandPlate(size: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text("言有物")
                    .font(.system(size: 18, weight: .semibold, design: .serif))
                    .tracking(1)
                    .foregroundStyle(Brand.textPrimary)
                HStack(spacing: 4) {
                    Circle().fill(Brand.ok).frame(width: 6, height: 6)
                    Text("八款游戏 · 毛选 · 离线知识库")
                        .font(.caption2)
                        .foregroundStyle(Brand.textSecondary)
                }
            }
            Spacer(minLength: 4)
            Button {
                withAnimation(.snappy(duration: 0.3)) { model.drawerOpen = false }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Brand.textSecondary)
                    .frame(width: 34, height: 34)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .glassPill()
            .accessibilityLabel("关闭抽屉")
        }
        .padding(.leading, 18)
        .padding(.trailing, 14)
        .padding(.top, 10)
        .padding(.bottom, 10)
    }

    // MARK: - AI 闲聊

    private var talkEntry: some View {
        let active = model.mode == .talk
        return Button {
            model.enterTalkMode()
        } label: {
            HStack(spacing: 11) {
                Image(systemName: "bubble.left.and.bubble.right.fill")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Brand.gold)
                    .frame(width: 30, height: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text("AI 闲聊")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Brand.textPrimary)
                    Text("不查资料 · 直接和模型聊")
                        .font(.caption2)
                        .foregroundStyle(Brand.textSecondary)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Brand.textTertiary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .glassCard(cornerRadius: 18, tint: active ? Brand.gold.opacity(0.18) : nil)
    }

    // MARK: - 图书馆

    private var librarySection: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text("图书馆")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Brand.textSecondary)
                Spacer()
                Button {
                    model.openLibrary(game: "all")
                } label: {
                    HStack(spacing: 2) {
                        Text("浏览全部全文")
                        Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold))
                    }
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Brand.gold)
                    .padding(.vertical, 4)
                    .padding(.horizontal, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 4)

            VStack(spacing: 2) {
                ForEach(GameCatalog.all) { info in
                    Button {
                        model.selectPartition(info.key)
                    } label: {
                        gameRow(info)
                    }
                    .buttonStyle(.plain)
                }
                if let maoxuan = GameCatalog.info("maoxuan") {
                    Button {
                        model.selectPartition(maoxuan.key)
                    } label: {
                        gameRow(maoxuan)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func gameRow(_ info: GameInfo) -> some View {
        let active = model.partition == info.key && model.mode == .wiki
        return HStack(spacing: 11) {
            if info.key == "maoxuan" {
                SealBadge(size: 30)
            } else {
                Image(info.iconName)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 30, height: 30)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            Text(info.label)
                .font(.subheadline.weight(active ? .semibold : .regular))
                .foregroundStyle(active ? Brand.gold : Brand.textPrimary)
                .lineLimit(1)
            Spacer(minLength: 4)
            if let stat = model.games[info.key] {
                Text("\(stat.pages.formatted()) 词条")
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(Brand.textTertiary)
            }
            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Brand.textTertiary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(active ? Brand.gold.opacity(0.13) : Color.clear)
        )
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(active ? [.isButton, .isSelected] : .isButton)
    }

    // MARK: - 历史对话

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text("历史对话")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Brand.textSecondary)
                Spacer()
                if !model.conversations.isEmpty {
                    Button {
                        model.requestClearHistory()
                    } label: {
                        Text(model.clearArmed ? "再点一次清空" : "清空")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(model.clearArmed ? Brand.error : Brand.gold)
                            .padding(.vertical, 4)
                            .padding(.horizontal, 6)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 4)

            if model.conversations.isEmpty {
                Text("还没有历史对话。每次回答完成后会自动保存在本机，离线可用、重启保留。")
                    .font(.caption)
                    .foregroundStyle(Brand.textTertiary)
                    .lineSpacing(3)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                VStack(spacing: 2) {
                    ForEach(model.conversations) { conv in
                        historyRow(conv)
                    }
                }
            }
        }
    }

    private func historyRow(_ conv: Conversation) -> some View {
        let active = model.conversationID == conv.id
        return HStack(spacing: 6) {
            Button {
                model.openConversation(conv.id)
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        if conv.mode == "talk" {
                            Image(systemName: "bubble.left.and.bubble.right")
                                .font(.caption2)
                                .foregroundStyle(Brand.gold)
                        }
                        Text(conv.title)
                            .font(.subheadline.weight(active ? .semibold : .regular))
                            .foregroundStyle(active ? Brand.gold : Brand.textPrimary)
                            .lineLimit(1)
                    }
                    Text("\(conv.turns.count) 轮 · \(TimeFormat.short(conv.updatedAt))")
                        .font(.caption2)
                        .foregroundStyle(Brand.textTertiary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                withAnimation(.snappy(duration: 0.25)) { model.deleteConversation(conv.id) }
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Brand.textTertiary)
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("删除历史对话：\(conv.title)")
        }
        .padding(.leading, 10)
        .padding(.trailing, 4)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(active ? Brand.gold.opacity(0.13) : Color.clear)
        )
    }

    // MARK: - 底部

    private var footer: some View {
        HStack(spacing: 6) {
            Circle().fill(Brand.ok).frame(width: 6, height: 6)
            Text(footerText)
                .font(.caption2)
                .foregroundStyle(Brand.textSecondary)
                .lineLimit(1)
        }
        .padding(.horizontal, 18)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) {
            Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 0.5)
        }
    }

    private var footerText: String {
        let total = model.games.values.reduce(0) { $0 + $1.pages }
        return total > 0 ? "\(total.formatted()) 词条 · 8 款游戏 + 毛选 · 数据不出设备" : "离线知识库 · 数据不出设备"
    }
}
