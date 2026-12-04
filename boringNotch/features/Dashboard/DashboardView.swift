//
//  DashboardView.swift
//  Islet · 效率卡片
//
//  展开态卡片看板（对标 Nook X，单行流式排布）：
//  启用的卡片并排一行（音乐 200 / 快捷启动 200 / 速记 200 / 剪贴板 180 /
//  天气 150 / 番茄钟 160 / 待办 180 / 日历 240 / AI 260），行高固定 120pt。
//  总宽超出面板上限时按比例压缩，面板整体贴内容居中（宽度由 dashboardContentSize 决定）。
//

import SwiftUI
import Defaults

/// 效率面板：卡片看板布局。
struct DashboardView: View {
    /// 与 ContentView 共享的专辑封面几何 ID
    var albumArtNamespace: Namespace.ID

    @ObservedObject var musicManager = MusicManager.shared
    @Default(.showCalendar) private var showCalendar
    @Default(.enableWeather) private var enableWeather
    @Default(.enablePomodoro) private var enablePomodoro
    @Default(.enableTodo) private var enableTodo
    @Default(.enableQuickLaunch) private var enableQuickLaunch
    @Default(.enableQuickNote) private var enableQuickNote
    @Default(.enableClipboardHistory) private var enableClipboardHistory
    @Default(.enableAIChat) private var enableAIChat
    @Default(.expandedWidth) private var expandedWidth

    /// 启用卡片的规格（id + 内容视图），宽度按 dashboardCardWidths 取基准值
    private var cards: [(id: String, view: AnyView)] {
        var list: [(String, AnyView)] = []
        list.append(("music", AnyView(
            MusicCardView()
                .dashboardCardStyle(tintColor: cardTint)
        )))
        if enableQuickLaunch {
            list.append(("launcher", AnyView(LauncherCardView().dashboardCardStyle())))
        }
        if enableQuickNote {
            list.append(("note", AnyView(QuickNoteCardView().dashboardCardStyle())))
        }
        if enableClipboardHistory {
            list.append(("clipboard", AnyView(ClipboardCardView().dashboardCardStyle())))
        }
        if enableWeather {
            list.append(("weather", AnyView(WeatherPanelView().dashboardCardStyle())))
        }
        if enablePomodoro {
            list.append(("pomodoro", AnyView(PomodoroPanelView().dashboardCardStyle())))
        }
        if enableTodo {
            list.append(("todo", AnyView(TodoPanelView().dashboardCardStyle())))
        }
        if showCalendar {
            list.append(("calendar", AnyView(
                CalendarView()
                    .dashboardCardStyle()
                    .frame(height: dashboardRowHeight - 10)
            )))
        }
        if enableAIChat {
            list.append(("ai", AnyView(AIChatCardView().dashboardCardStyle())))
        }
        return list
    }

    var body: some View {
        let cards = cards
        let gap: CGFloat = 8
        let padding: CGFloat = 52
        let maxW = min(max(expandedWidth, expandedWidthRange.lowerBound), expandedWidthRange.upperBound)
        let baseTotal = cards.reduce(CGFloat(0)) { $0 + (dashboardCardWidths[$1.id] ?? 150) } + gap * CGFloat(max(cards.count - 1, 0))
        let factor = min(1, (maxW - padding) / max(baseTotal, 1))

        return HStack(alignment: .top, spacing: gap) {
            ForEach(cards.indices, id: \.self) { index in
                cards[index].view
                    .frame(width: (dashboardCardWidths[cards[index].id] ?? 150) * factor)
            }
        }
        .frame(height: dashboardRowHeight, alignment: .top)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    /// 渐变主题下音乐卡使用专辑主色
    private var cardTint: Color? {
        Defaults[.cardStyle] == .gradient
            ? Color(nsColor: musicManager.avgColor).ensureMinimumBrightness(factor: 0.35)
            : nil
    }
}
