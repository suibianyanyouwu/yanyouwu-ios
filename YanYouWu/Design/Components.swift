//
//  Components.swift
//  跨页面复用的基础组件：草书徽记、品牌铭牌、毛选印章、轻提示、输入中动画、分区标题、空态 / 加载态。
//

import SwiftUI

/// 草书「言」单字（柳建毛草），金属金渐变
struct SigilView: View {
    var size: CGFloat = 40

    var body: some View {
        Text("言")
            .font(.custom(BrandFont.calligraphy, size: size * 1.02))
            .foregroundStyle(Brand.sigilGradient)
            .fixedSize()
            .frame(width: size * 1.18, height: size * 1.12)
            .accessibilityHidden(true)
    }
}

/// 品牌铭牌：深空蓝黑渐变圆角方 + 金边 + 草书「言」（启动页、顶栏、抽屉、欢迎页共用）
struct BrandPlate: View {
    var size: CGFloat = 64

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.29, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0x2B3550), Color(hex: 0x111622)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            RoundedRectangle(cornerRadius: size * 0.29, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [Color(hex: 0xF0C987).opacity(0.55), Color(hex: 0xD9A85F).opacity(0.16)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: max(1, size * 0.022)
                )
            SigilView(size: size * 0.70)
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.26), radius: size * 0.14, x: 0, y: size * 0.07)
        .accessibilityHidden(true)
    }
}

/// 红底金框草书「毛」印章（毛选分区、毛选五卷卡片用）
struct SealBadge: View {
    var size: CGFloat = 44

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0xC8402F), Color(hex: 0x8E1F16)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                .strokeBorder(Color(hex: 0xF0C987).opacity(0.75), lineWidth: max(1, size * 0.03))
            Text("毛")
                .font(.custom(BrandFont.calligraphy, size: size * 0.64))
                .foregroundStyle(Color(hex: 0xFBE3AF))
                .fixedSize()
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// 轻提示（顶部玻璃胶囊，约 1.9 秒自动消失）
struct ToastView: View {
    let text: String

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "checkmark.circle.fill")
                .font(.footnote)
                .foregroundStyle(Brand.gold)
            Text(text)
                .font(.footnote.weight(.medium))
                .foregroundStyle(Brand.textPrimary)
                .lineLimit(1)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .glassPill(interactive: false)
        .shadow(color: .black.opacity(0.18), radius: 18, x: 0, y: 8)
        .accessibilityElement(children: .combine)
    }
}

/// 等待首个字时的三点脉冲
struct TypingDots: View {
    @State private var phase: Double = 0

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<3, id: \.self) { i in
                let wave = max(0, sin(phase - Double(i) * 0.9))
                Circle()
                    .fill(Brand.gold)
                    .frame(width: 7, height: 7)
                    .opacity(0.32 + 0.68 * wave)
                    .scaleEffect(0.85 + 0.25 * wave)
            }
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 13)
        .glassPill(interactive: false)
        .onAppear {
            withAnimation(.linear(duration: 2.2).repeatForever(autoreverses: false)) {
                phase = .pi * 4
            }
        }
        .accessibilityLabel("正在生成回答")
    }
}

/// 小号分区标题（「试试这样问」「图书馆」「历史对话」等）
struct SectionHeader: View {
    let title: String
    var trailing: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Brand.textSecondary)
            Spacer(minLength: 8)
            if let trailing {
                Text(trailing)
                    .font(.caption2)
                    .foregroundStyle(Brand.textTertiary)
            }
        }
        .padding(.horizontal, 4)
    }
}

/// 空状态（图书馆搜索无结果、分区无词条等）
struct EmptyStateView: View {
    let icon: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(Brand.gold.opacity(0.85))
            Text(title)
                .font(.headline)
                .foregroundStyle(Brand.textPrimary)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(Brand.textSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 46)
        .frame(maxWidth: .infinity)
    }
}

/// 加载中状态
struct LoadingStateView: View {
    let text: String

    var body: some View {
        HStack(spacing: 10) {
            ProgressView()
                .controlSize(.small)
                .tint(Brand.gold)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(Brand.textSecondary)
        }
        .padding(.vertical, 46)
        .frame(maxWidth: .infinity)
    }
}

/// 错误状态（带重试按钮）
struct ErrorStateView: View {
    let message: String
    var retryTitle: String = "重试"
    let retry: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(Brand.error)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(Brand.textSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
            Button(retryTitle, action: retry)
                .buttonStyle(.glass)
                .controlSize(.small)
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 44)
        .frame(maxWidth: .infinity)
    }
}
