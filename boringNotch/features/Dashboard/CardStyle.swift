//
//  CardStyle.swift
//  Islet · 效率卡片
//
//  卡片背景风格（对标 Nook X 的主题模式）：纯黑描边 / 专辑色渐变 / 液态玻璃。
//

import SwiftUI
import Defaults

/// 效率卡片的统一背景修饰器。
struct CardBackground: ViewModifier {
    let style: CardStyle
    /// 渐变主题的底色（一般传专辑平均色；nil 时退化为 accent）
    var tintColor: Color?

    func body(content: Content) -> some View {
        content
            .padding(8)
            .background(background)
            .clipShape(RoundedRectangle(cornerRadius: IsletRadius.card, style: .continuous))
            .clipped()
            .overlay(
                RoundedRectangle(cornerRadius: IsletRadius.card, style: .continuous)
                    .stroke(Color.white.opacity(0.06), lineWidth: 1)
            )
    }

    @ViewBuilder
    private var background: some View {
        switch style {
        case .plain:
            // 纯色扁平底：岛身的黑面板上只比底亮一档，不再做玻璃凸起
            RoundedRectangle(cornerRadius: IsletRadius.card, style: .continuous)
                .fill(Color.black.opacity(0.45))
        case .gradient:
            RoundedRectangle(cornerRadius: IsletRadius.card, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [tint.opacity(0.55), tint.opacity(0.15)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        case .liquidGlass:
            RoundedRectangle(cornerRadius: IsletRadius.card, style: .continuous)
                .fill(.ultraThinMaterial)
        }
    }

    private var tint: Color {
        // 用户自定义强调色时跟 effectiveAccent，与刘海内其它强调色一致
        tintColor ?? .effectiveAccent
    }
}

extension View {
    /// 给效率卡片套上统一背景（风格读全局设置）。
    func dashboardCardStyle(tintColor: Color? = nil) -> some View {
        modifier(CardBackground(style: Defaults[.cardStyle], tintColor: tintColor))
    }
}
