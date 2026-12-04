//
//  DashboardView.swift
//  Islet · 效率卡片
//
//  展开态卡片看板（对标 Nook X）：
//  第一行 = 音乐卡（常驻、320pt）+ 日历卡；第二行 = 天气/番茄钟/待办（紧凑块，≤250pt，居中）。
//  看板始终生效——不再回落到上游的大音乐视图（那正是"展开超级大"的来源）。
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

    var body: some View {
        GeometryReader { geo in
            let rowTwoCardCount = (showCalendar && enableWeather ? 1 : 0) + (enablePomodoro ? 1 : 0) + (enableTodo ? 1 : 0)
            // 第二行没有卡片时第一行吃满高度上限（音乐卡本身 ~110pt）
            let rowOneHeight = rowTwoCardCount == 0
                ? min(110, geo.size.height)
                : geo.size.height * 0.42
            let rowTwoHeight = rowTwoCardCount == 0 ? 0 : geo.size.height - rowOneHeight - 8

            VStack(spacing: 8) {
                // 第一行：音乐卡（320pt）+ 日历卡（日历开启时平分剩余宽度）
                HStack(spacing: 8) {
                    MusicCardView()
                        .dashboardCardStyle(tintColor: cardTint)
                        .frame(width: 320)

                    if showCalendar {
                        CalendarView()
                            .dashboardCardStyle()
                            .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: rowOneHeight, alignment: .top)
                .frame(maxWidth: .infinity, alignment: .center)

                // 第二行：天气 + 番茄钟 + 待办（紧凑块 ≤250pt，居中排布）
                let available = geo.size.width - 20
                let rowTwoCardWidth = min(250, (available - 8 * CGFloat(max(rowTwoCardCount - 1, 0))) / CGFloat(max(rowTwoCardCount, 1)))
                HStack(alignment: .top, spacing: 8) {
                    if showCalendar, enableWeather {
                        WeatherPanelView()
                            .dashboardCardStyle()
                            .frame(width: rowTwoCardWidth)
                    }
                    if enablePomodoro {
                        PomodoroPanelView()
                            .dashboardCardStyle()
                            .frame(width: rowTwoCardWidth)
                    }
                    if enableTodo {
                        TodoPanelView()
                            .dashboardCardStyle()
                            .frame(width: rowTwoCardWidth)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: rowTwoHeight, alignment: .top)
            }
        }
    }

    /// 渐变主题下音乐卡使用专辑主色
    private var cardTint: Color? {
        Defaults[.cardStyle] == .gradient
            ? Color(nsColor: musicManager.avgColor).ensureMinimumBrightness(factor: 0.35)
            : nil
    }
}
