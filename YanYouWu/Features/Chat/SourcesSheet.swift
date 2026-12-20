//
//  SourcesSheet.swift
//  底部「引用来源」弹层：列出本轮回答引用的词条（序号、词条名、所属分区标签、片段），每张卡片可点「全文」直达阅读器。
//  被点开的来源卡片以金色着色玻璃高亮。
//

import SwiftUI

struct SourcesSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let selection: SourcesSelection

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    ForEach(Array(selection.sources.enumerated()), id: \.element.id) { index, source in
                        sourceCard(source, index: index, highlighted: index == selection.highlight)
                    }
                    Text("以上为本地知识库检索到的相关片段，回答由设备本地模型生成，请以原文为准。")
                        .font(.caption2)
                        .foregroundStyle(Brand.textTertiary)
                        .multilineTextAlignment(.center)
                        .padding(.top, 4)
                        .padding(.horizontal, 10)
                }
                .padding(.horizontal, 18)
                .padding(.top, 6)
                .padding(.bottom, 26)
            }
            .background(AppBackground())
            .navigationTitle("引用来源")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                        .fontWeight(.medium)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Brand.background)
    }

    private func sourceCard(_ source: SourceItem, index: Int, highlighted: Bool) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(String(format: "%02d", index + 1))
                    .font(.caption.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(Brand.gold)
                Text(source.page)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Brand.textPrimary)
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
                Spacer(minLength: 4)
                if !source.game.isEmpty {
                    Text(source.game)
                        .font(.caption2)
                        .foregroundStyle(Brand.gold)
                        .lineLimit(1)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Brand.gold.opacity(0.14)))
                }
            }
            Text(source.snippet)
                .font(.footnote)
                .foregroundStyle(Brand.textSecondary)
                .lineSpacing(4)
                .lineLimit(highlighted ? 10 : 4)
                .multilineTextAlignment(.leading)
                .textSelection(.enabled)
            HStack {
                Spacer()
                Button {
                    model.openReader(page: source.page)
                } label: {
                    Label("全文", systemImage: "doc.text")
                        .font(.footnote.weight(.medium))
                }
                .buttonStyle(.glass)
                .controlSize(.small)
                .accessibilityLabel("阅读《\(source.page)》全文")
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(
            highlighted ? .regular.tint(Brand.gold.opacity(0.16)) : .regular,
            in: .rect(cornerRadius: 22, style: .continuous)
        )
    }
}
