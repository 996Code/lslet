//
//  DashboardView.swift
//  Islet · 效率卡片
//
//  展开态卡片看板：按 dashboardLayout() 的自适应结果渲染——
//  贪心分行，行内按每卡 [min, ideal, max] 弹性解宽，行高固定 110pt，面板贴内容。
//

import SwiftUI
import Defaults

/// 效率面板：卡片看板布局。
struct DashboardView: View {
    /// 与 ContentView 共享的专辑封面几何 ID
    var albumArtNamespace: Namespace.ID

    @ObservedObject var musicManager = MusicManager.shared

    var body: some View {
        let layout = dashboardLayout()

        return VStack(spacing: 8) {
            ForEach(layout.rows.indices, id: \.self) { rowIndex in
                HStack(alignment: .top, spacing: 8) {
                    ForEach(Array(layout.rows[rowIndex].enumerated()), id: \.offset) { _, card in
                        cardView(for: card.0)
                            .frame(width: card.1)
                    }
                }
                .frame(height: dashboardRowHeight, alignment: .top)
                .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    /// 按卡片 id 构造视图
    @ViewBuilder
    private func cardView(for id: String) -> some View {
        switch id {
        case "music":
            MusicCardView()
                .dashboardCardStyle(tintColor: cardTint)
        case "weather":
            WeatherPanelView()
                .dashboardCardStyle()
        case "pomodoro":
            PomodoroPanelView()
                .dashboardCardStyle()
        case "device":
            DevicePanelView()
                .dashboardCardStyle()
        case "calendar":
            CalendarView()
                .dashboardCardStyle()
                .frame(height: dashboardRowHeight - 10)
        default:
            EmptyView()
        }
    }

    /// 渐变主题下音乐卡使用专辑主色
    private var cardTint: Color? {
        Defaults[.cardStyle] == .gradient
            ? Color(nsColor: musicManager.avgColor).ensureMinimumBrightness(factor: 0.35)
            : nil
    }
}
