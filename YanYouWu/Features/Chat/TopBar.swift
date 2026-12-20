//
//  TopBar.swift
//  顶部悬浮玻璃栏：左侧品牌按钮（Logo + 标题 + 离线状态，打开抽屉）/ 右侧模型切换胶囊 + 新对话按钮。
//  三个玻璃控件放在同一个 GlassEffectContainer 里，彼此靠近时可以自然融合与形变（Liquid Glass）。
//

import SwiftUI

struct TopBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                brandButton
                Spacer(minLength: 4)
                modelButton
                newChatButton
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 8)
    }

    private var brandButton: some View {
        Button {
            withAnimation(.snappy(duration: 0.3)) { model.drawerOpen = true }
        } label: {
            HStack(spacing: 9) {
                BrandPlate(size: 32)
                VStack(alignment: .leading, spacing: 1) {
                    Text("言有物")
                        .font(.system(size: 17, weight: .semibold, design: .serif))
                        .tracking(1.2)
                        .foregroundStyle(Brand.textPrimary)
                    HStack(spacing: 4) {
                        Circle()
                            .fill(model.engineReady ? Brand.ok : Brand.gold)
                            .frame(width: 6, height: 6)
                        Text(model.statusSubtitle)
                            .font(.caption2)
                            .foregroundStyle(Brand.textSecondary)
                            .lineLimit(1)
                    }
                }
            }
            .padding(.leading, 7)
            .padding(.trailing, 14)
            .padding(.vertical, 6)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .glassPill()
        .accessibilityLabel("打开图书馆与历史对话")
    }

    private var modelButton: some View {
        Button {
            model.modelSheetPresented = true
        } label: {
            HStack(spacing: 5) {
                if model.switchingModel {
                    ProgressView()
                        .controlSize(.mini)
                        .tint(Brand.gold)
                }
                Text(model.switchingModel ? (ModelCatalog.spec(model.switchTarget)?.short ?? "…") : model.activeModel.short)
                    .font(.footnote.weight(.semibold))
                    .monospacedDigit()
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .bold))
            }
            .foregroundStyle(model.switchingModel ? Brand.gold : Brand.textPrimary)
            .padding(.horizontal, 13)
            .padding(.vertical, 10)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .glassPill()
        .accessibilityLabel("切换本地模型，当前 \(model.activeModel.fullName)")
    }

    private var newChatButton: some View {
        Button {
            model.newChat()
        } label: {
            Image(systemName: "square.and.pencil")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Brand.textPrimary)
                .frame(width: 38, height: 38)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassPill()
        .accessibilityLabel("新对话")
    }
}
