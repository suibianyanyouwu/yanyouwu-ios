//
//  ChatScreen.swift
//  主对话屏：可滚动内容（欢迎页或消息流） + 顶部悬浮玻璃顶栏 + 底部悬浮玻璃输入区。
//  内容在玻璃顶栏与输入胶囊下方穿透滚动，由系统滚动边缘效果（scroll edge effect）柔化交界。
//

import SwiftUI

struct ChatScreen: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 24) {
                    if model.turns.isEmpty {
                        WelcomeHero()
                            .padding(.top, 4)
                    } else {
                        ForEach(model.turns) { turn in
                            TurnView(turn: turn)
                                .id(turn.id)
                        }
                    }
                    Color.clear
                        .frame(height: 1)
                        .id("chat-bottom")
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 12)
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollIndicators(.hidden)
            .safeAreaInset(edge: .top, spacing: 0) {
                TopBar()
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Composer()
            }
            .onChange(of: model.turns.count) { _, _ in
                guard let last = model.turns.last?.id else { return }
                withAnimation(.easeOut(duration: 0.28)) {
                    proxy.scrollTo(last, anchor: .bottom)
                }
            }
            .onChange(of: model.turns.last?.raw.count ?? 0) { _, _ in
                guard let last = model.turns.last?.id else { return }
                proxy.scrollTo(last, anchor: .bottom)
            }
            .onChange(of: model.turns.last?.sources.count ?? 0) { _, _ in
                guard let last = model.turns.last?.id else { return }
                proxy.scrollTo(last, anchor: .bottom)
            }
        }
        .background(AppBackground())
    }
}
