//
//  DashboardView.swift
//  Islet · 效率卡片
//
//  展开态卡片看板（对标 Nook X，单行流式排布）：
//  所有启用的卡片并排一行（音乐 200 / 日历 240 / 天气 150 / 番茄钟 160 / 待办 180），
//  行高固定 110pt；总宽超出面板上限时按比例压缩，面板整体贴内容居中。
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
    @Default(.expandedWidth) private var expandedWidth

    /// 启用卡片的实际宽度：基准宽度超出面板上限时等比压缩
    private var widths: (music: CGFloat, calendar: CGFloat, weather: CGFloat, pomodoro: CGFloat, todo: CGFloat) {
        var cards: [(key: String, base: CGFloat)] = [("music", 200)]
        if showCalendar { cards.append(("calendar", 240)) }
        if enableWeather { cards.append(("weather", 150)) }
        if enablePomodoro { cards.append(("pomodoro", 160)) }
        if enableTodo { cards.append(("todo", 180)) }

        let gaps = 8 * CGFloat(max(cards.count - 1, 0))
        let padding: CGFloat = 52 // 内容内距 + 阴影缓冲
        let maxW = min(max(expandedWidth, expandedWidthRange.lowerBound), expandedWidthRange.upperBound)
        let baseTotal = cards.reduce(CGFloat(0)) { $0 + $1.base } + gaps
        let factor = min(1, (maxW - padding) / max(baseTotal, 1))

        func width(_ key: String) -> CGFloat {
            let base = cards.first { $0.key == key }?.base ?? 0
            return cards.contains { $0.key == key } ? base * factor : 0
        }
        return (width("music"), width("calendar"), width("weather"), width("pomodoro"), width("todo"))
    }

    var body: some View {
        let w = widths

        return HStack(alignment: .top, spacing: 8) {
            if w.music > 0 {
                MusicCardView()
                    .dashboardCardStyle(tintColor: cardTint)
                    .frame(width: w.music)
            }
            if showCalendar, w.calendar > 0 {
                CalendarView()
                    .dashboardCardStyle()
                    .frame(width: w.calendar, height: dashboardRowHeight - 10)
            }
            if enableWeather, w.weather > 0 {
                WeatherPanelView()
                    .dashboardCardStyle()
                    .frame(width: w.weather)
            }
            if enablePomodoro, w.pomodoro > 0 {
                PomodoroPanelView()
                    .dashboardCardStyle()
                    .frame(width: w.pomodoro)
            }
            if enableTodo, w.todo > 0 {
                TodoPanelView()
                    .dashboardCardStyle()
                    .frame(width: w.todo)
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
