//
//  ModelSheet.swift
//  切换本地模型弹层：三档卡片（当前 / 默认标记、完整模型名、简介、体积、切换进度）。
//  点选任一颗卡片即开始热切换：先打断正在进行的生成 → 加载新模型 → 成功后释放旧模型并记住选择。
//

import SwiftUI

struct ModelSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    if let loadError = model.modelLoadError {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.footnote)
                                .foregroundStyle(Brand.error)
                            Text("当前没有加载成功的模型：\(loadError)")
                                .font(.footnote)
                                .foregroundStyle(Brand.error)
                                .multilineTextAlignment(.leading)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Brand.error.opacity(0.08)))
                    }

                    ForEach(model.models) { spec in
                        Button {
                            model.switchModel(to: spec.id)
                        } label: {
                            ModelCard(
                                spec: spec,
                                isActive: spec.id == model.activeModelID,
                                isTarget: spec.id == model.switchTarget,
                                switching: model.switchingModel,
                                phase: model.switchPhase
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(model.switchingModel)
                    }

                    if !model.switchError.isEmpty {
                        Text(model.switchError)
                            .font(.footnote)
                            .foregroundStyle(Brand.error)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 4)
                    }

                    Text("三档模型都内置在 App 内，切换只在本机重新加载模型文件，不联网。下次启动会自动使用上次选择的档位。")
                        .font(.caption)
                        .foregroundStyle(Brand.textTertiary)
                        .lineSpacing(3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4)
                        .padding(.top, 2)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .background(AppBackground())
            .navigationTitle("切换本地模型")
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
}

struct ModelCard: View {
    let spec: ModelSpec
    let isActive: Bool
    let isTarget: Bool
    let switching: Bool
    let phase: String

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                Text(spec.name)
                    .font(.headline)
                    .foregroundStyle(isActive ? Brand.gold : Brand.textPrimary)
                Text(spec.fullName)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Brand.textSecondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.primary.opacity(0.06)))
                Spacer(minLength: 4)
                if isActive {
                    Text("当前")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Brand.ink)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(Capsule().fill(Brand.sendGradient))
                } else if spec.isDefault {
                    Text("默认")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Brand.gold)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .overlay(Capsule().strokeBorder(Brand.gold.opacity(0.5), lineWidth: 1))
                }
            }
            Text(spec.desc)
                .font(.footnote)
                .foregroundStyle(Brand.textSecondary)
                .lineSpacing(3)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                Text("约 \(spec.sizeLabel)")
                    .font(.caption2)
                    .foregroundStyle(Brand.textTertiary)
                Spacer(minLength: 6)
                if isTarget && switching {
                    ProgressView()
                        .controlSize(.mini)
                        .tint(Brand.gold)
                    Text(phase.isEmpty ? "正在切换…" : phase)
                        .font(.caption)
                        .foregroundStyle(Brand.gold)
                        .lineLimit(1)
                } else if isActive {
                    Label("使用中", systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Brand.gold)
                } else {
                    Text(switching ? "请稍候…" : "点按切换")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(switching ? Brand.textTertiary : Brand.gold)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(
            isActive
                ? .regular.tint(Brand.gold.opacity(0.20)).interactive(!switching)
                : .regular.interactive(!switching),
            in: .rect(cornerRadius: Radius.card, style: .continuous)
        )
        .opacity(switching && !isTarget ? 0.5 : 1)
        .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}
