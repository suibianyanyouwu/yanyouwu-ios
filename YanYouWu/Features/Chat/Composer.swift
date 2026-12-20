//
//  Composer.swift
//  底部悬浮玻璃输入区：
//   · 上方「深度思考」开关胶囊（开启时金色高亮 + 轻提示）；
//   · 下方输入胶囊：多行输入 + 圆形金色发送按钮（生成中变为停止按钮）。
//  键盘弹出时整块输入区随安全区自动上浮到键盘之上。
//

import SwiftUI

struct Composer: View {
    @Environment(AppModel.self) private var model
    @FocusState private var focused: Bool

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 8) {
            thinkRow(model: model)
            inputBar(model: model)
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 6)
    }

    // MARK: - 深度思考

    private func thinkRow(model: AppModel) -> some View {
        @Bindable var model = model
        return HStack(spacing: 8) {
            Text("深度思考")
                .font(.footnote.weight(.medium))
                .foregroundStyle(model.think ? Brand.gold : Brand.textSecondary)
            Toggle("深度思考", isOn: $model.think)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
                .tint(Brand.gold)
            Text(model.think ? "已开启：回答更周密，生成更慢" : "开启后回答更周密，但会慢一些")
                .font(.caption2)
                .foregroundStyle(Brand.textTertiary)
                .lineLimit(1)
        }
        .padding(.leading, 14)
        .padding(.trailing, 10)
        .padding(.vertical, 5)
        .glassPill(interactive: false)
        .onChange(of: model.think) { _, enabled in
            model.showToast(enabled ? "已开启深度思考" : "已关闭深度思考")
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - 输入胶囊

    private func inputBar(model: AppModel) -> some View {
        @Bindable var model = model
        return HStack(alignment: .bottom, spacing: 8) {
            TextField("问点什么…", text: $model.draft, axis: .vertical)
                .lineLimit(1...5)
                .font(.body)
                .foregroundStyle(Brand.textPrimary)
                .focused($focused)
                .padding(.leading, 16)
                .padding(.vertical, 11)
                .padding(.trailing, 2)

            trailingButton(model: model)
        }
        .padding(.trailing, 5)
        .glassPill(interactive: false)
    }

    @ViewBuilder
    private func trailingButton(model: AppModel) -> some View {
        let trimmed = model.draft.trimmingCharacters(in: .whitespacesAndNewlines)
        if model.switchingModel {
            ProgressView()
                .controlSize(.small)
                .tint(Brand.gold)
                .frame(width: 40, height: 40)
                .accessibilityLabel("正在切换本地模型")
        } else if model.busy {
            Button {
                model.stopGeneration()
            } label: {
                Image(systemName: "stop.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Brand.ink)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Brand.sendGradient))
                    .shadow(color: Color(hex: 0xC8944A).opacity(0.35), radius: 8, x: 0, y: 4)
            }
            .buttonStyle(PressableButtonStyle())
            .accessibilityLabel("停止生成")
        } else {
            Button {
                let question = model.draft
                focused = false
                model.ask(question)
            } label: {
                Image(systemName: "arrow.up")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Brand.ink.opacity(trimmed.isEmpty ? 0.4 : 1))
                    .frame(width: 40, height: 40)
                    .background {
                        if trimmed.isEmpty {
                            Circle().fill(Color.primary.opacity(0.10))
                        } else {
                            Circle().fill(Brand.sendGradient)
                                .shadow(color: Color(hex: 0xC8944A).opacity(0.38), radius: 8, x: 0, y: 4)
                        }
                    }
            }
            .buttonStyle(PressableButtonStyle())
            .disabled(trimmed.isEmpty)
            .accessibilityLabel("发送")
        }
    }
}
