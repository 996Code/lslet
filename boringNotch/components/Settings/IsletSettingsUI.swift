//
//  IsletSettingsUI.swift
//  Islet · 设置窗外壳
//
//  设置窗的排版基座。三件事在这里定死，页面里不再各写各的：
//
//  1. **列宽**：内容不铺满窗口，收进一条有上限的列（macOS 系统设置的做法）。
//     铺满的坏处是「图标 + 名字」和「开关 + 箭头」被推到屏幕两端，中间空一大片。
//  2. **字号阶**：标题 20 / 行标题 14 / 次要 12 / 指标 11。
//     系统默认 Form 的大行（17pt 标题 + 44pt 行高）在这个信息密度下太重。
//  3. **分组卡**：行装进圆角卡里，卡内用发丝线分隔（iOS inset list 的做法），
//     不用 Form 的 Section——Form 的 Section 会自带一大圈上下留白。
//

import SwiftUI

// MARK: - 页面外壳

/// 设置页的外壳：顶部标题 + 可选副标题 + 内容列。
struct IsletSettingsPage<Content: View>: View {
    let title: LocalizedStringKey
    var subtitle: LocalizedStringKey?
    /// 内容列的最大宽度。超出就留白，不铺满。
    var maxWidth: CGFloat = 660
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: IsletSpacing.xxl) {
                VStack(alignment: .leading, spacing: IsletSpacing.xxs) {
                    Text(title)
                        .font(.system(size: IsletFont.pageTitle, weight: .bold))
                        .foregroundStyle(Color.isletLabel)
                    if let subtitle {
                        Text(subtitle)
                            .font(.system(size: IsletFont.footnote))
                            .foregroundStyle(Color.isletLabelSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                content
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: maxWidth, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, IsletSpacing.huge)
            .padding(.vertical, IsletSpacing.xxl)
        }
        .background(Color.isletBackground)
    }

}

/// 页脚说明（内容列底部的说明文字，12pt 三级色）。
struct IsletPageFooter: View {
    let text: LocalizedStringKey

    var body: some View {
        Text(text)
            .font(.system(size: IsletFont.footnote))
            .foregroundStyle(Color.isletLabelTertiary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - 分组卡

/// 一组行的容器：圆角卡 + 卡内发丝线分隔。
struct IsletGroupCard<Content: View>: View {
    var padding: CGFloat = IsletSpacing.xs
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            content
        }
        .padding(.vertical, padding)
        .background(
            RoundedRectangle(cornerRadius: IsletRadius.card, style: .continuous)
                .fill(Color.isletCard)
        )
        .overlay(
            RoundedRectangle(cornerRadius: IsletRadius.card, style: .continuous)
                .strokeBorder(Color.isletSeparator, lineWidth: 0.5)
        )
    }
}

/// 分组卡内的一行：左图标 + 标题（+ 副标题）+ 右侧内容。
struct IsletRow<Leading: View, Trailing: View>: View {
    var spacing: CGFloat = IsletSpacing.xl
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: spacing) {
            leading
            trailing
        }
        .padding(.horizontal, IsletSpacing.xl)
        .frame(minHeight: IsletMetrics.rowHeight)
    }
}

/// 分组卡内的分隔线（只画在文字起点之后，不穿图标）。
struct IsletDivider: View {
    var inset: CGFloat = 38

    var body: some View {
        Rectangle()
            .fill(Color.isletSeparator)
            .frame(height: 0.5)
            .padding(.leading, inset)
    }
}

// MARK: - 行内元素

/// 行首的单色图标（内容区的图标一律单色，不做彩色方块——19 行并排就是调色盘）。
struct IsletRowIcon: View {
    let systemName: String
    var size: CGFloat = 17
    var color: Color = .isletLabelTertiary

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size, weight: .regular))
            .foregroundStyle(color)
            .frame(width: size, height: size)
    }
}

/// 行标题 + 可选副标题（竖排）。
struct IsletRowTitle: View {
    let title: LocalizedStringKey
    var subtitle: LocalizedStringKey?
    var titleColor: Color = .isletLabel

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .font(.system(size: IsletFont.rowTitle))
                .foregroundStyle(titleColor)
                .lineLimit(1)
            if let subtitle {
                Text(subtitle)
                    .font(.system(size: IsletFont.caption))
                    .foregroundStyle(Color.isletLabelSecondary)
                    .lineLimit(1)
            }
        }
    }
}

/// 小节标题（卡片外面那一行「组件 / 岛身模块」）。
struct IsletSectionHeader: View {
    let title: LocalizedStringKey
    var note: LocalizedStringKey?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: IsletSpacing.m) {
            Text(title)
                .font(.system(size: IsletFont.groupHeader, weight: .semibold))
                .foregroundStyle(Color.isletLabelSecondary)
            if let note {
                Text(note)
                    .font(.system(size: IsletFont.caption))
                    .foregroundStyle(Color.isletLabelTertiary)
            }
            Spacer(minLength: 0)
        }
    }
}

/// 勾选框（组件库里的指标勾选用，比系统 Toggle 小一号）。
struct IsletCheckbox: View {
    let isOn: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: IsletRadius.xxs + 1, style: .continuous)
                .strokeBorder(isOn ? Color.clear : Color.isletLabelTertiary, lineWidth: 1.2)
                .background(
                    RoundedRectangle(cornerRadius: IsletRadius.xxs + 1, style: .continuous)
                        .fill(isOn ? Color.effectiveAccent : Color.clear)
                )
                .frame(width: 16, height: 16)

            if isOn {
                Image(systemName: "checkmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: 16, height: 16)
    }
}

// MARK: - 侧栏

/// 侧栏的一行：彩色图标块 + 标题 + 右侧内容。
struct IsletSidebarRow: View {
    let title: LocalizedStringKey
    let icon: String
    let tint: Color
    var badge: String?

    var body: some View {
        HStack(spacing: IsletSpacing.l) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: IsletMetrics.iconTile, height: IsletMetrics.iconTile)
                .background(
                    RoundedRectangle(cornerRadius: IsletMetrics.iconTileRadius, style: .continuous)
                        .fill(tint)
                )

            Text(title)
                .font(.system(size: IsletFont.rowTitle))
                .lineLimit(1)

            Spacer(minLength: 0)

            if let badge {
                Text(badge)
                    .font(.system(size: IsletFont.caption))
                    .monospacedDigit()
                    .foregroundStyle(Color.isletLabelTertiary)
            }
        }
        .frame(minHeight: IsletMetrics.sidebarRowHeight)
    }
}

// MARK: - 行内控件

/// 行内小号开关。原生开关在 36pt 行高里显得笨重，缩一档（controlSize .small）。
struct IsletToggle: View {
    @Binding var isOn: Bool

    var body: some View {
        Toggle("", isOn: $isOn)
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.small)
    }
}

/// 计数角标（勾了几项 / 共几项）。三级色 + 等宽数字，不再用大号灰字抢视线。
struct IsletCountBadge: View {
    let value: Int
    let total: Int

    var body: some View {
        Text("\(value)/\(total)")
            .font(.system(size: IsletFont.metric, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(Color.isletLabelTertiary)
            .padding(.horizontal, IsletSpacing.s)
            .padding(.vertical, IsletSpacing.xxs)
            .background(
                Capsule().fill(Color.isletFill)
            )
    }
}

/// 整行可点（点行任意处触发动作），行内元素不再各自为政。
struct IsletTapRow<Content: View>: View {
    let action: () -> Void
    @ViewBuilder var content: Content

    var body: some View {
        Button(action: action) {
            HStack(spacing: IsletSpacing.xl) {
                content
            }
            .padding(.horizontal, IsletSpacing.xl)
            .frame(minHeight: IsletMetrics.rowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 旧 Form 页的统一外壳

/// 把系统 `Form(.grouped)` 包进新基座：页内大标题 + 统一背景 + 小号控件。
///
/// 为什么保留 Form：这些页面（通用/媒体/高级…）都是密集的开关与选择器，
/// Form 的系统分组行在 macOS 上本来就是最省事、最贴系统的做法。
/// 过去的问题是「没有页内标题、控件偏大、背景不统一」，这三样在这里一次修正，
/// 不必把每页重写成卡片（重写风险高、收益低）。
struct IsletSettingsForm<Content: View>: View {
    let title: LocalizedStringKey
    var subtitle: LocalizedStringKey?
    @ViewBuilder var content: Content

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: IsletSpacing.xxs) {
                    Text(title)
                        .font(.system(size: IsletFont.pageTitle, weight: .bold))
                        .foregroundStyle(Color.isletLabel)
                    if let subtitle {
                        Text(subtitle)
                            .font(.system(size: IsletFont.footnote))
                            .foregroundStyle(Color.isletLabelSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 2, trailing: 0))
                .padding(.bottom, IsletSpacing.xs)
            }

            content
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(Color.isletBackground)
        .controlSize(.small)
        // 页内已自绘标题，工具栏不再重复
        .navigationTitle("")
    }
}

/// Form 页里的小节标题（替代系统 11pt 灰字，统一到 15pt 半粗）。
struct IsletFormSectionHeader: View {
    let title: LocalizedStringKey
    init(_ title: LocalizedStringKey) { self.title = title }

    var body: some View {
        Text(title)
            .font(.system(size: IsletFont.groupHeader, weight: .semibold))
            .foregroundStyle(Color.isletLabelSecondary)
            .textCase(nil)
    }
}

// MARK: - 空态

/// 统一空态：图标 + 一句说明（可选操作）。岛身是深色底，默认用白色系；
/// 设置页可传 `tint: .isletLabelTertiary`。
struct IsletEmptyState: View {
    let icon: String
    let title: LocalizedStringKey
    var tint: Color = .white.opacity(0.45)
    var actionTitle: LocalizedStringKey? = nil
    var action: (() -> Void)? = nil
    /// 图标尺寸（岛上卡内空间小，默认 18）
    var iconSize: CGFloat = 18

    var body: some View {
        VStack(spacing: IsletSpacing.s) {
            Image(systemName: icon)
                .font(.system(size: iconSize, weight: .light))
                .foregroundStyle(tint)
            Text(title)
                .font(.system(size: IsletFont.caption))
                .foregroundStyle(tint)
                .multilineTextAlignment(.center)
                .lineLimit(2)
            if let actionTitle, let action {
                Button(action: action) {
                    Text(actionTitle)
                        .font(.system(size: IsletFont.caption, weight: .medium))
                        .foregroundStyle(Color.effectiveAccent)
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.vertical, IsletSpacing.xs)
    }
}
