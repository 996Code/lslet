//
//  DashboardView.swift
//  Islet · 效率面板
//
//  展开刘海时的效率面板：天气 + 番茄钟 + 待办清单并排展示。
//

import SwiftUI
import Defaults

/// 效率面板：把天气、番茄钟、待办清单并排放在展开的刘海里。
struct DashboardView: View {
    @ObservedObject var weatherManager = WeatherManager.shared
    @ObservedObject var pomodoroManager = PomodoroManager.shared
    @ObservedObject var todoManager = TodoManager.shared

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            if Defaults[.enableWeather] {
                WeatherPanelView()
                    .frame(width: 200)
                    .padding(.trailing, 12)
            }

            if Defaults[.enablePomodoro] {
                PomodoroPanelView()
                    .frame(width: 200)
                    .padding(.trailing, 12)
            }

            if Defaults[.enableTodo] {
                TodoPanelView()
                    .frame(width: 200)
            }
        }
        .frame(height: 150, alignment: .top)
        .padding(.horizontal, 8)
    }
}
