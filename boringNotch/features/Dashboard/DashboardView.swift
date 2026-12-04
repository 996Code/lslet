//
//  DashboardView.swift
//  Islet · 效率卡片
//
//  展开态卡片看板（对标 Nook X 效率岛）：
//  第一行 = 音乐卡（常驻）+ 日历卡；第二行 = 天气卡 + 番茄钟卡 + 待办卡。
//  没有任何效率模块启用时回落到基座的经典主页。
//

import SwiftUI
import Defaults

/// 效率面板：卡片看板布局。
struct DashboardView: View {
    /// 与 ContentView 共享的专辑封面几何 ID（回落经典主页时传给 NotchHomeView）
    var albumArtNamespace: Namespace.ID

    @ObservedObject var musicManager = MusicManager.shared
    @Default(.showCalendar) private var showCalendar
    @Default(.enableWeather) private var enableWeather
    @Default(.enablePomodoro) private var enablePomodoro
    @Default(.enableTodo) private var enableTodo

    /// 是否有任何效率模块启用（决定走卡片流还是回落经典主页）
    private var hasDashboardModules: Bool {
        enableWeather || enablePomodoro || enableTodo
    }

    var body: some View {
        if hasDashboardModules {
            cardBoard
        } else {
            NotchHomeView(albumArtNamespace: albumArtNamespace)
        }
    }

    /// 卡片看板：两行布局（对标 Nook X）。
    /// 第一行 = 音乐卡 + 日历卡（日历关闭时由天气卡补位），行高占 42%。
    /// 第二行 = 天气/番茄钟/待办（日历启用时天气仍在第二行），行高占 58%。
    private var cardBoard: some View {
        GeometryReader { geo in
            let rowTwoCardCount = (showCalendar && enableWeather ? 1 : 0) + (enablePomodoro ? 1 : 0) + (enableTodo ? 1 : 0)
            let rowOneHasPartner = showCalendar || enableWeather
            // 第二行没有卡片时第一行吃满高度（如只开了天气）
            let rowOneHeight = rowTwoCardCount == 0
                ? geo.size.height
                : (rowOneHasPartner ? geo.size.height * 0.42 : min(100, geo.size.height * 0.42))
            let rowTwoHeight = rowTwoCardCount == 0 ? 0 : geo.size.height - rowOneHeight - 8

            VStack(spacing: 8) {
                // 第一行：音乐 + 日历（或日历关闭时与天气并排）
                HStack(spacing: 8) {
                    MusicCardView()
                        .dashboardCardStyle(tintColor: cardTint)
                        .frame(maxWidth: .infinity)

                    if showCalendar {
                        CalendarView()
                            .dashboardCardStyle()
                            .frame(maxWidth: .infinity)
                    } else if enableWeather {
                        WeatherPanelView()
                            .dashboardCardStyle()
                            .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: rowOneHeight)

                // 第二行：天气 + 番茄钟 + 待办（对标 Nook X 的组件密度）。
                // 单内容卡按紧凑宽度（≤250pt）居中排布，多卡平分可用宽度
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
