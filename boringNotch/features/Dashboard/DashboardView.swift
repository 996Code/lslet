//
//  DashboardView.swift
//  Islet · 效率卡片
//
//  展开态卡片看板（对标 Nook X，紧凑流式排布）：
//  启用的卡片按设计宽度（100~200pt）并排，一行放不下自动换行，
//  行高固定 110pt；行布局与面板尺寸由 dashboardLayout() 统一决定（贴内容）。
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
                    ForEach(layout.rows[rowIndex], id: \.self) { id in
                        card(for: id)
                            .frame(width: dashboardCardWidths[id] ?? 150)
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
    private func card(for id: String) -> some View {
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
        case "todo":
            TodoPanelView()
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
