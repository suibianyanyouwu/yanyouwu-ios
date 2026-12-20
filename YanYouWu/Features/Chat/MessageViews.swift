//
//  MessageViews.swift
//  对话消息的展示：
//   · 用户消息：右对齐、金色着色的交互玻璃气泡；
//   · 助手回答：直接排在画布上的可读正文（不套玻璃卡片），含可折叠「思考过程」、轻量 Markdown 渲染、
//     引用胶囊（点开底部「引用来源」弹层）与复制按钮；
//   · 流式生成中：首个字未到前显示三点脉冲。
//

import SwiftUI
import UIKit

struct TurnView: View {
    let turn: TurnState

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            // 用户气泡
            HStack(alignment: .top) {
                Spacer(minLength: 56)
                Text(turn.question)
                    .font(.body)
                    .foregroundStyle(Brand.userBubbleInk)
                    .multilineTextAlignment(.leading)
                    .padding(.horizontal, 15)
                    .padding(.vertical, 10)
                    .glassEffect(
                        .regular.tint(Brand.userBubbleTint).interactive(),
                        in: .rect(cornerRadius: Radius.bubble, style: .continuous)
                    )
                    .textSelection(.enabled)
            }
            // 助手回答
            AssistantView(turn: turn)
        }
    }
}

struct AssistantView: View {
    @Environment(AppModel.self) private var model
    let turn: TurnState
    @State private var copied = false
    @State private var copyResetTask: Task<Void, Never>?

    var body: some View {
        let split = TextParsing.splitThink(turn.raw)
        let thinking = split.think
        let answer = split.answer

        VStack(alignment: .leading, spacing: 11) {
            if !thinking.isEmpty {
                ThinkingBox(text: thinking, expanded: turn.thinkExpanded) {
                    model.toggleThinking(turnID: turn.id)
                }
            }

            if let error = turn.error {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(Brand.error)
                    Text(error)
                        .font(.subheadline)
                        .foregroundStyle(Brand.error)
                        .multilineTextAlignment(.leading)
                        .textSelection(.enabled)
                }
                .padding(.vertical, 2)
            } else if answer.isEmpty {
                if turn.streaming {
                    TypingDots()
                }
            } else {
                AnswerContentView(text: answer)
                    .textSelection(.enabled)
            }

            if !turn.sources.isEmpty {
                sourcesRow
            }

            if !turn.streaming && turn.error == nil && !answer.isEmpty {
                HStack {
                    Spacer()
                    Button {
                        copyAnswer(answer)
                    } label: {
                        Label(copied ? "已复制" : "复制", systemImage: copied ? "checkmark" : "doc.on.doc")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(copied ? Brand.gold : Brand.textSecondary)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .glassPill()
                    .accessibilityLabel("复制整段回答")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var sourcesRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    Image(systemName: "quote.opening")
                        .font(.caption2)
                    Text("引用 \(turn.sources.count)")
                        .font(.footnote.weight(.semibold))
                }
                .foregroundStyle(Brand.gold)
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .glassPill(tint: Brand.gold.opacity(0.16), interactive: false)

                ForEach(Array(turn.sources.enumerated()), id: \.element.id) { index, source in
                    Button {
                        model.sourcesSheet = SourcesSelection(sources: turn.sources, highlight: index)
                    } label: {
                        Text(source.page)
                            .font(.footnote)
                            .foregroundStyle(Brand.textPrimary)
                            .lineLimit(1)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .glassPill()
                    .accessibilityLabel("查看引用来源：\(source.page)")
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func copyAnswer(_ text: String) {
        UIPasteboard.general.string = text
        copied = true
        model.showToast("已复制回答")
        copyResetTask?.cancel()
        copyResetTask = Task { [self] in
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled else { return }
            copied = false
        }
    }
}

// MARK: - 思考过程（可折叠）

struct ThinkingBox: View {
    let text: String
    let expanded: Bool
    let onToggle: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: onToggle) {
                HStack(spacing: 6) {
                    Image(systemName: "brain.head.profile")
                        .font(.caption)
                    Text("思考过程")
                        .font(.footnote.weight(.medium))
                    Text(expanded ? "收起" : "展开")
                        .font(.caption2)
                        .foregroundStyle(Brand.textTertiary)
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.semibold))
                        .rotationEffect(.degrees(expanded ? 180 : 0))
                }
                .foregroundStyle(Brand.textSecondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .glassPill(interactive: true)
            .accessibilityLabel(expanded ? "收起思考过程" : "展开思考过程")

            if expanded {
                Text(text)
                    .font(.footnote)
                    .foregroundStyle(Brand.textSecondary)
                    .lineSpacing(4)
                    .padding(13)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color.primary.opacity(0.05))
                    )
                    .textSelection(.enabled)
            }
        }
    }
}

// MARK: - 回答正文渲染

struct AnswerContentView: View {
    let text: String
    var fontSize: CGFloat = 17

    var body: some View {
        let blocks = AnswerParser.parse(text)
        VStack(alignment: .leading, spacing: 10) {
            ForEach(blocks) { block in
                switch block.kind {
                case .heading(let title):
                    Text(AnswerParser.inline(title, size: fontSize + 1))
                        .fontWeight(.semibold)
                        .foregroundStyle(Brand.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 4)
                case .paragraph(let line):
                    Text(AnswerParser.inline(line, size: fontSize))
                        .foregroundStyle(Brand.textPrimary)
                        .lineSpacing(6)
                        .fixedSize(horizontal: false, vertical: true)
                case .bullets(let items):
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text("•")
                                    .font(.system(size: fontSize, weight: .bold))
                                    .foregroundStyle(Brand.gold)
                                Text(AnswerParser.inline(item, size: fontSize))
                                    .foregroundStyle(Brand.textPrimary)
                                    .lineSpacing(5)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                case .ordered(let items):
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text("\(index + 1).")
                                    .font(.system(size: fontSize - 1, weight: .semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(Brand.gold)
                                Text(AnswerParser.inline(item, size: fontSize))
                                    .foregroundStyle(Brand.textPrimary)
                                    .lineSpacing(5)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
