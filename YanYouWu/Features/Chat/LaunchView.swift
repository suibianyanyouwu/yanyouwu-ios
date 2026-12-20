//
//  LaunchView.swift
//  启动加载页（品牌铭牌 + 当前进度 + 离线说明）与启动失败页。
//

import SwiftUI

struct LaunchView: View {
    @Environment(AppModel.self) private var model
    @State private var pulse = false

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            BrandPlate(size: 86)
                .scaleEffect(pulse ? 1.02 : 0.97)
                .opacity(pulse ? 1 : 0.72)
            Text("言有物 · 本地百科助手")
                .font(.system(size: 21, weight: .semibold, design: .serif))
                .foregroundStyle(Brand.gold)
                .padding(.top, 24)
            Text(model.loadingStatus)
                .font(.subheadline)
                .foregroundStyle(Brand.textSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(4)
                .padding(.top, 10)
                .padding(.horizontal, 44)
                .contentTransition(.opacity)
            ProgressView()
                .controlSize(.small)
                .tint(Brand.gold)
                .padding(.top, 20)
            Spacer()
            Text("全部在设备本地运行 · 离线可用 · 数据不出设备")
                .font(.caption2)
                .foregroundStyle(Brand.textTertiary)
                .padding(.bottom, 26)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppBackground())
        .onAppear {
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
    }
}

struct LaunchFailureView: View {
    @Environment(AppModel.self) private var model
    let message: String

    var body: some View {
        VStack(spacing: 14) {
            Spacer()
            BrandPlate(size: 72)
            Text("启动失败")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Brand.textPrimary)
                .padding(.top, 8)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(Brand.textSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(4)
                .padding(.horizontal, 30)
            Button {
                Task { await model.bootstrap() }
            } label: {
                Label("重试", systemImage: "arrow.clockwise")
                    .font(.subheadline.weight(.medium))
            }
            .buttonStyle(.glass)
            .controlSize(.large)
            .padding(.top, 8)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppBackground())
    }
}
