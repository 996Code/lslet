//
//  IsletTokens.swift
//  Islet · 设计令牌层
//
//  整个设置窗与组件的视觉常量都从这里取，页面里不再出现硬编码字号、
//  圆角、间距与颜色。
//
//  颜色一律走 **系统语义色**（NSColor → Color 桥接），不写死 hex：
//  这样系统切深色模式时 App 界面自动跟随，不需要维护第二套深色值。
//  只有品牌强调色例外——它本来就由用户自定义（Defaults[.effectiveAccent]）。
//

import SwiftUI
import AppKit

// MARK: - 颜色

extension Color {
    /// 窗口背景（iOS/macOS 语义：systemGroupedBackground 角色）。
    /// 浅色下接近 #F2F2F7，深色下为 #000。
    static var isletBackground: Color { Color(nsColor: .windowBackgroundColor) }

    /// 卡片 / 分组卡底（systemBackground 角色）。
    static var isletCard: Color { Color(nsColor: .controlBackgroundColor) }

    /// 侧栏底色（比内容区略深一档，用 windowBackgroundColor 的次级角色）。
    static var isletSidebar: Color { Color(nsColor: .underPageBackgroundColor) }

    /// 主文字。
    static var isletLabel: Color { Color(nsColor: .labelColor) }

    /// 次级文字（说明、标签）。
    static var isletLabelSecondary: Color { Color(nsColor: .secondaryLabelColor) }

    /// 三级文字（占位、计数）。
    static var isletLabelTertiary: Color { Color(nsColor: .tertiaryLabelColor) }

    /// 发丝分隔线。
    static var isletSeparator: Color { Color(nsColor: .separatorColor) }

    /// 填充块（进度条轨道、标签底）。
    static var isletFill: Color { Color(nsColor: .quaternaryLabelColor) }

    /// 状态色：正常 / 警告 / 严重 / 成功。
    /// 阈值语义与 Raycast 的 60/80/90 一致，越阈才变色，避免多卡并排时的彩虹噪声。
    static var isletStatusNormal: Color { Color(nsColor: .systemGreen) }
    static var isletStatusWarning: Color { Color(nsColor: .systemOrange) }
    static var isletStatusCritical: Color { Color(nsColor: .systemRed) }

    /// 按占用率取状态色（0…1）。≥0.9 严重，≥0.8 警告，其余正常。
    static func isletStatus(for fraction: Double) -> Color {
        if fraction >= 0.9 { return .isletStatusCritical }
        if fraction >= 0.8 { return .isletStatusWarning }
        return .isletStatusNormal
    }

    // MARK: 侧栏彩色图标块

    /// 侧栏图标块的彩色底。彩色图标块只留给侧栏——那是 iOS 设置的签名；
    /// 内容区的行图标一律单色（19 行并排时 19 种彩色底 = 调色盘）。
    static var isletSidebarBlue: Color { Color(nsColor: .systemBlue) }
    static var isletSidebarGreen: Color { Color(nsColor: .systemGreen) }
    static var isletSidebarIndigo: Color { Color(nsColor: .systemIndigo) }
    static var isletSidebarOrange: Color { Color(nsColor: .systemOrange) }
    static var isletSidebarPink: Color { Color(nsColor: .systemPink) }
    static var isletSidebarPurple: Color { Color(nsColor: .systemPurple) }
    static var isletSidebarRed: Color { Color(nsColor: .systemRed) }
    static var isletSidebarTeal: Color { Color(nsColor: .systemTeal) }
    static var isletSidebarMint: Color { Color(nsColor: .systemMint) }
    static var isletSidebarGray: Color { Color(nsColor: .systemGray) }
}

extension NSColor {
    /// 与 `Color.isletStatus(for:)` 同源的阈值判定，供 AppKit 侧复用。
    static func isletStatus(for fraction: Double) -> NSColor {
        if fraction >= 0.9 { return .systemRed }
        if fraction >= 0.8 { return .systemOrange }
        return .systemGreen
    }
}

// MARK: - 字号

/// 字号阶。页面里只允许用这些值，不再随手 `.font(.system(size: 13))`。
///
/// 分档依据：**这版比系统默认小一档**——系统设置的 17pt 行标题在「图标 + 名字 +
/// 开关 + 计数」这种四件套一行里会显得松垮（一行只有一个名字时 17pt 恰好，
/// 但这里每行都带计数和开关）。
enum IsletFont {
    /// 9pt —— 极小角标。
    static let micro = CGFloat(9)
    /// 10pt —— 指标行的数值、计数角标。
    static let caption = CGFloat(10)
    /// 11pt —— 指标行的标签、卡片小标题。
    static let metric = CGFloat(11)
    /// 12pt —— 辅助说明、说明文字。
    static let footnote = CGFloat(12)
    /// 13pt —— 卡片标题。
    static let cardTitle = CGFloat(13)
    /// 14pt —— 列表行标题。
    static let rowTitle = CGFloat(14)
    /// 15pt —— 分组标题（Section header）。
    static let groupHeader = CGFloat(15)
    /// 20pt —— 页面大标题。
    static let pageTitle = CGFloat(20)
    /// 24pt —— 强调数值。
    static let largeNumber = CGFloat(24)
}

// MARK: - 间距

/// 间距阶（2 的倍数，视觉基线对齐）。
enum IsletSpacing {
    static let xxs: CGFloat = 2
    static let xs: CGFloat = 4
    static let s: CGFloat = 6
    static let m: CGFloat = 8
    static let l: CGFloat = 10
    static let xl: CGFloat = 12
    static let xxl: CGFloat = 16
    static let xxxl: CGFloat = 20
    static let huge: CGFloat = 24
}

// MARK: - 圆角

/// 圆角阶。
enum IsletRadius {
    /// 勾选框。
    static let xxs: CGFloat = 4
    /// 行内小图块。
    static let small: CGFloat = 6
    /// 图标块 / 输入框。
    static let tile: CGFloat = 7
    /// 普通控件。
    static let control: CGFloat = 8
    /// 卡片 / 分组卡。
    static let card: CGFloat = 12
    /// 组件卡。
    static let widget: CGFloat = 16
    /// 大卡（岛身展开态面板）。
    static let panel: CGFloat = 20
}

// MARK: - 控件规格

/// 关键控件的实测尺寸（对齐 Apple HIG，避免各处自己写魔数）。
enum IsletMetrics {
    /// iOS/macOS 开关。
    static let switchWidth: CGFloat = 51
    static let switchHeight: CGFloat = 31
    /// 列表行最小高度。系统 HIG 的点按目标是 44pt，但这里是密集型设置窗，
    /// 36pt 已足够（配合 14pt 字号），36~40 之间读起来不挤也不散。
    static let rowHeight: CGFloat = 36
    /// 侧栏行高（比内容行稍高，视觉上区分层级）。
    static let sidebarRowHeight: CGFloat = 36
    /// 侧栏彩色图标块（比 HIG 的 29 略小——侧栏行也收紧了）。
    static let iconTile: CGFloat = 26
    static let iconTileRadius: CGFloat = 6
    /// 组件卡内一行指标的高度（对齐真机 DeviceCardView.usageRow 的 16pt）。
    static let metricRowHeight: CGFloat = 17
    /// 组件卡内标签列宽（对齐真机的 28pt + 留白）。
    static let metricLabelWidth: CGFloat = 52
    /// 指标行迷你进度条高度。
    static let metricBarHeight: CGFloat = 3
}
