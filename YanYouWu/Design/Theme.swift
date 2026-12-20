//
//  Theme.swift
//  言有物的品牌与配色（iOS 版 · 液态玻璃设计语言）
//
//  设计取向（遵循 Apple HIG 与 iOS 26 Liquid Glass 人机界面指南）：
//   · 颜色全部由语义化的动态色提供，自动跟随系统浅色 / 深色；
//   · 延续「言有物」的典藏金 + 深空蓝黑 / 暖象牙白品牌底色，但玻璃材质统一交给系统 Liquid Glass
//     （.glassEffect / GlassEffectContainer / 玻璃按钮样式），不再用 CSS 模拟毛玻璃与噪点；
//   · 内容本身保持清晰的不透明可读底色，玻璃只出现在导航、操作与浮层（顶栏、输入胶囊、引用胶囊、示例按钮、弹窗）；
//   · 随「降低透明度」「增强对比度」「动态字体」等辅助功能自动适配（由系统材质与语义字体承担）。
//

import SwiftUI
import UIKit
import CoreText

// MARK: - 动态颜色工具

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: opacity
        )
    }

    /// 浅色 / 深色两种颜色（可分别带透明度），随系统外观实时切换
    init(light: UInt32, dark: UInt32, lightOpacity: Double = 1, darkOpacity: Double = 1) {
        self.init(uiColor: UIColor { trait in
            let isDark = trait.userInterfaceStyle == .dark
            let hex = isDark ? dark : light
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255.0,
                green: CGFloat((hex >> 8) & 0xFF) / 255.0,
                blue: CGFloat(hex & 0xFF) / 255.0,
                alpha: CGFloat(isDark ? darkOpacity : lightOpacity)
            )
        })
    }
}

// MARK: - 品牌色板

enum Brand {
    /// 页面底色：暖象牙白（浅色）/ 深空蓝黑（深色）
    static let background = Color(light: 0xF3EFE6, dark: 0x0B0D13)

    /// 典藏金：浅色下用深棕金保证文字对比度，深色下用亮金
    static let gold = Color(light: 0x9A671F, dark: 0xE9C481)
    static let goldBright = Color(hex: 0xF0C987)

    /// 发送按钮 / 用户气泡的金色原料
    static let sendTop = Color(hex: 0xEDCB8B)
    static let sendBottom = Color(hex: 0xC8944A)
    /// 金色按钮上的深墨色文字（对比度约 9:1）
    static let ink = Color(hex: 0x1B1408)

    static let sendGradient = LinearGradient(
        colors: [sendTop, sendBottom],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    /// 草书「言」徽记的金属金渐变
    static let sigilGradient = LinearGradient(
        colors: [Color(hex: 0xFBE3AF), Color(hex: 0xE2B36A), Color(hex: 0xC28E42)],
        startPoint: .top,
        endPoint: .bottom
    )

    /// 文字层级
    static let textPrimary = Color(light: 0x1B1812, dark: 0xECE7DC)
    static let textSecondary = Color(light: 0x40362A, dark: 0xE2DBCD, lightOpacity: 0.68, darkOpacity: 0.64)
    static let textTertiary = Color(light: 0x40362A, dark: 0xE2DBCD, lightOpacity: 0.44, darkOpacity: 0.40)

    /// 用户消息气泡：金色着色的玻璃 + 对应的高对比文字
    static let userBubbleTint = Color(light: 0xE7BE78, dark: 0xD9A85F, lightOpacity: 0.55, darkOpacity: 0.32)
    static let userBubbleInk = Color(light: 0x241805, dark: 0xFBF4E6)

    /// 状态色
    static let error = Color(light: 0xB23E2C, dark: 0xF2B5A9)
    static let ok = Color(light: 0x2E8B57, dark: 0x7DDC8F)

    /// 页面氛围光（与 Android 版首页的径向柔光呼应）
    static let glowGold = Color(light: 0xD9A85F, dark: 0xD9A85F, lightOpacity: 0.20, darkOpacity: 0.22)
    static let glowBlue = Color(light: 0x8FA9E0, dark: 0x7896DC, lightOpacity: 0.16, darkOpacity: 0.12)
}

// MARK: - 圆角常量

enum Radius {
    static let card: CGFloat = 24
    static let row: CGFloat = 20
    static let bubble: CGFloat = 22
    static let sheet: CGFloat = 30
}

// MARK: - 字体

enum BrandFont {
    /// 柳建毛草（SIL OFL 1.1）：草书「言」徽记与「毛」印章
    static let calligraphy = "LiuJianMaoCao-Regular"

    private static var registered = false

    /// Info.plist 的 UIAppFonts 已经登记过；这里再做一次兜底注册，保证模拟器 / 不同打包方式下都能取到字体
    static func registerIfNeeded() {
        guard !registered else { return }
        registered = true
        if UIFont(name: calligraphy, size: 12) != nil { return }
        for sub in [nil, "Fonts"] as [String?] {
            if let url = Bundle.main.url(forResource: "LiuJianMaoCao-Regular", withExtension: "ttf", subdirectory: sub) {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
                break
            }
        }
    }
}

// MARK: - 全屏背景

/// 品牌底色 + 两团克制的氛围柔光：让 Liquid Glass 的折射与高光有层次可读，同时保持画面安静
struct AppBackground: View {
    var body: some View {
        ZStack {
            Brand.background
            RadialGradient(
                colors: [Brand.glowGold, .clear],
                center: UnitPoint(x: 0.04, y: -0.04),
                startRadius: 0,
                endRadius: 460
            )
            RadialGradient(
                colors: [Brand.glowBlue, .clear],
                center: UnitPoint(x: 1.04, y: 0.04),
                startRadius: 0,
                endRadius: 420
            )
        }
        .ignoresSafeArea()
    }
}

// MARK: - Liquid Glass 便捷写法

extension Glass {
    /// 言有物统一的液态玻璃：常规玻璃 + 可选品牌着色 + 可选交互态（按下时高光 / 弹性形变由系统提供）
    static func yyw(tint: Color? = nil, interactive: Bool = false) -> Glass {
        var glass: Glass = .regular
        if let tint { glass = glass.tint(tint) }
        if interactive { glass = glass.interactive() }
        return glass
    }
}

extension View {
    /// 胶囊玻璃（顶栏按钮、引用胶囊、标签等）
    func glassPill(tint: Color? = nil, interactive: Bool = true) -> some View {
        self.glassEffect(.yyw(tint: tint, interactive: interactive), in: .capsule)
    }

    /// 圆角矩形玻璃（卡片式按钮、示例问题、模型卡片等）
    func glassCard(cornerRadius: CGFloat = Radius.card, tint: Color? = nil, interactive: Bool = true) -> some View {
        self.glassEffect(.yyw(tint: tint, interactive: interactive), in: .rect(cornerRadius: cornerRadius, style: .continuous))
    }
}

/// 按压反馈：轻微缩放 + 透明度，用于自绘的金色发送按钮
struct PressableButtonStyle: ButtonStyle {
    var scale: CGFloat = 0.92
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .opacity(configuration.isPressed ? 0.86 : 1)
            .animation(.snappy(duration: 0.16), value: configuration.isPressed)
    }
}
