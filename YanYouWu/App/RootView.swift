//
//  RootView.swift
//  根视图：启动加载页 → 主界面；主界面之上叠放侧边抽屉、轻提示，并挂载模型弹层、引用来源弹层与图书馆全屏页。
//

import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ZStack {
            switch model.phase {
            case .loading:
                LaunchView()
                    .transition(.opacity)
            case .failed(let message):
                LaunchFailureView(message: message)
                    .transition(.opacity)
            case .ready:
                mainContent
                    .transition(.opacity)
            }
        }
        .background(AppBackground())
        .animation(.easeInOut(duration: 0.3), value: model.phase)
        .task { await model.bootstrapIfNeeded() }
    }

    @ViewBuilder
    private var mainContent: some View {
        @Bindable var model = model
        GeometryReader { proxy in
            let drawerWidth = min(360, proxy.size.width * 0.86)
            ZStack {
                ChatScreen()

                // 左侧抽屉（图书馆分区 + 历史对话）
                if model.drawerOpen {
                    Color.black.opacity(0.38)
                        .ignoresSafeArea()
                        .contentShape(Rectangle())
                        .onTapGesture {
                            withAnimation(.snappy(duration: 0.3)) { model.drawerOpen = false }
                        }
                        .accessibilityLabel("关闭图书馆与历史对话")
                        .accessibilityAddTraits(.isButton)
                        .transition(.opacity)

                    HStack(spacing: 0) {
                        LibraryDrawer()
                            .frame(width: drawerWidth)
                            .transition(.move(edge: .leading))
                        Spacer(minLength: 0)
                    }
                    .frame(width: proxy.size.width, height: proxy.size.height)
                }

                // 轻提示
                if let toast = model.toast {
                    VStack {
                        ToastView(text: toast.text)
                            .padding(.top, 56)
                        Spacer()
                    }
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .allowsHitTesting(false)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .animation(.snappy(duration: 0.3), value: model.drawerOpen)
        .animation(.snappy(duration: 0.28), value: model.toast)
        .sheet(isPresented: $model.modelSheetPresented) {
            ModelSheet()
        }
        .sheet(item: $model.sourcesSheet) { selection in
            SourcesSheet(selection: selection)
        }
        .fullScreenCover(isPresented: $model.libraryPresented) {
            LibraryFlowView()
        }
    }
}
