//
//  WelcomeHero.swift
//  欢迎页（空对话时显示）：
//   · 默认首页：品牌铭牌 + 本次启动随机的一句《毛泽东选集》语句（配篇名）+ 简介 + 「浏览图书馆全文」+ 示例问题；
//   · 某个游戏 / 毛选分区：分区图标 + 「XX · 图书馆」+ 简介 + 「浏览全部词条 / 浏览毛选篇目」+ 分区专属示例；
//   · AI 闲聊：纯聊天模式说明 + 闲聊示例。
//  示例问题是可交互的液态玻璃按钮（按压时系统提供高光与弹性形变）。
//

import SwiftUI

struct WelcomeHero: View {
    @Environment(AppModel.self) private var model
    @Namespace private var glassNS

    var body: some View {
        let info = model.partition.flatMap { GameCatalog.info($0) }
        VStack(spacing: 16) {
            if model.mode == .talk {
                BrandPlate(size: 80)
                    .padding(.top, 8)
                Text("AI 闲聊")
                    .font(.system(size: 24, weight: .semibold, design: .serif))
                    .foregroundStyle(Brand.textPrimary)
                Text("这里是纯聊天模式——本地模型直接陪你聊，不查图书馆资料、不标来源。想查游戏资料，点左上角 Logo 回到图书馆。")
                    .font(.subheadline)
                    .foregroundStyle(Brand.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                examplesSection(title: "试试这样聊", items: GameCatalog.talkExamples)
            } else if let info {
                Image(info.iconName)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 86, height: 86)
                    .clipShape(RoundedRectangle(cornerRadius: 23, style: .continuous))
                    .shadow(color: .black.opacity(0.18), radius: 16, x: 0, y: 9)
                    .padding(.top, 8)
                    .accessibilityHidden(true)
                Text("\(info.label) · 图书馆")
                    .font(.system(size: 24, weight: .semibold, design: .serif))
                    .foregroundStyle(Brand.textPrimary)
                    .multilineTextAlignment(.center)
                Text(info.desc)
                    .font(.subheadline)
                    .foregroundStyle(Brand.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                browseButton(
                    title: info.key == "maoxuan" ? "浏览毛选篇目" : "浏览全部词条",
                    subtitle: browseSubtitle(info)
                )
                examplesSection(title: "试试这样问", items: info.examples)
            } else {
                BrandPlate(size: 82)
                    .padding(.top, 6)
                VStack(spacing: 9) {
                    Text("“\(model.quote.text)”")
                        .font(.system(size: 23, weight: .semibold, design: .serif))
                        .foregroundStyle(Brand.textPrimary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(6)
                    Text("——《毛泽东选集》· \(model.quote.source)")
                        .font(.footnote)
                        .foregroundStyle(Brand.gold)
                        .multilineTextAlignment(.center)
                }
                Text("星际战甲、原神、星穹铁道、鸣潮、以撒的结合、脑叶公司、废墟图书馆、边狱巴士——八款游戏 Wiki 与《毛泽东选集》全五卷合一，断网也能问。")
                    .font(.subheadline)
                    .foregroundStyle(Brand.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                browseButton(
                    title: "浏览图书馆全文",
                    subtitle: "\(model.totalPages > 0 ? model.totalPages.formatted() + " 个词条" : "全部词条")与毛选五卷 · 逐条逐节阅读"
                )
                examplesSection(title: "试试这样问", items: GameCatalog.defaultExamples)
                Text("内容由设备本地模型依据图书馆资料生成 · 请以引用词条为准")
                    .font(.caption2)
                    .foregroundStyle(Brand.textTertiary)
                    .multilineTextAlignment(.center)
                    .padding(.top, 2)
                    .padding(.horizontal, 12)
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - 子视图

    private func browseSubtitle(_ info: GameInfo) -> String {
        if info.key == "maoxuan" { return "五卷 229 篇 · 按章按节读全文" }
        let n = model.games[info.key]?.pages ?? 0
        return n > 0 ? "\(n.formatted()) 个词条 · 点开即可读全文" : "逐条浏览 · 点开即可读全文"
    }

    private func browseButton(title: String, subtitle: String) -> some View {
        Button {
            model.openLibrary(game: model.partition ?? "all")
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "books.vertical.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Brand.gold)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Brand.gold.opacity(0.14)))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Brand.textPrimary)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(Brand.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Brand.textTertiary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        }
        .buttonStyle(.plain)
        .glassCard(cornerRadius: Radius.card)
        .accessibilityHint("打开图书馆全文浏览")
    }

    private func examplesSection(title: String, items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            SectionHeader(title: title)
            GlassEffectContainer(spacing: 9) {
                VStack(spacing: 9) {
                    ForEach(Array(items.enumerated()), id: \.offset) { index, text in
                        Button {
                            model.ask(text)
                        } label: {
                            exampleRow(text, index: index)
                        }
                        .buttonStyle(.plain)
                        .glassCard(cornerRadius: Radius.row)
                        .glassEffectID("ex-\(title)-\(index)", in: glassNS)
                    }
                }
            }
        }
    }

    private func exampleRow(_ text: String, index: Int) -> some View {
        let icons = ["sparkles", "text.magnifyingglass", "questionmark.circle", "lightbulb"]
        return HStack(spacing: 11) {
            Image(systemName: icons[index % icons.count])
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Brand.gold)
                .frame(width: 22)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(Brand.textPrimary)
                .multilineTextAlignment(.leading)
                .lineLimit(2)
            Spacer(minLength: 4)
            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Brand.textTertiary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .contentShape(RoundedRectangle(cornerRadius: Radius.row, style: .continuous))
    }
}
