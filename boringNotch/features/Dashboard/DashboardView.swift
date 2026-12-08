//
//  DashboardView.swift
//  Islet · 效率卡片
//
//  展开态卡片看板：按 dashboardLayout() 的自适应结果渲染——
//  贪心分行，行内按每卡 [min, ideal, max] 弹性解宽，行高固定 110pt，面板贴内容。
//  卡片顺序在 设置 → 效率面板 → 卡片顺序 里调整。
//

import SwiftUI
import AppKit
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
                            .frame(width: card.1, height: dashboardRowHeight - 12)
                    }
                }
                .frame(height: dashboardRowHeight, alignment: .center)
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
            DashboardCalendarCardView()
                .dashboardCardStyle()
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

/// 看板紧凑日历卡：今天的日期 + 当天待办/日程列表（放不下时可滚动）。
struct DashboardCalendarCardView: View {
    @ObservedObject private var calendarManager = CalendarManager.shared

    private var calendar: Calendar { Calendar.current }

    private var todayTitle: String {
        let week = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"][calendar.component(.weekday, from: Date()) - 1]
        let month = calendar.component(.month, from: Date())
        let day = calendar.component(.day, from: Date())
        return "\(month)月\(day)日 \(week)"
    }

    /// 今天的日程/待办（全天优先，其余按开始时间）。
    private var todayEvents: [EventModel] {
        let today = calendar.startOfDay(for: Date())
        return calendarManager.events
            .filter { calendar.isDate($0.start, inSameDayAs: today) }
            .sorted {
                if $0.isAllDay != $1.isAllDay { return $0.isAllDay }
                return $0.start < $1.start
            }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(todayTitle)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)

            switch calendarManager.calendarAuthorizationStatus {
            case .fullAccess:
                if todayEvents.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("No events today")
                            .font(.system(size: 10))
                            .foregroundStyle(.gray)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                } else {
                    eventList
                }
            default:
                // 权限被拒/未决/受限：区分于「今天没有日程」，引导去系统设置开启
                permissionGuide
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// 日程列表（可滚动）。行用 Button 而非 onTapGesture：手势不产生无障碍激活动作
    private var eventList: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 5) {
                ForEach(todayEvents) { event in
                    Button {
                        // 点击跳转日历/提醒事项 App 对应条目。
                        // 不直开 event.url（EKEvent 的 URL 字段可被 .ics
                        // 邀请携带任意 scheme），用安全构造的 ical 深链
                        if let url = event.calendarAppURL() {
                            NSWorkspace.shared.open(url)
                        }
                    } label: {
                        HStack(spacing: 6) {
                            RoundedRectangle(cornerRadius: 1.5)
                                .fill(Color.effectiveAccent)
                                .frame(width: 2.5, height: 12)
                            Text(event.isAllDay
                                 ? String(localized: "All day")
                                 : event.start.formatted(.dateTime.hour().minute()))
                                .font(.system(size: 9).monospacedDigit())
                                .foregroundStyle(.white.opacity(0.6))
                                .frame(width: 36, alignment: .leading)
                            Text(event.title)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Open in Calendar")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxHeight: .infinity)
    }

    /// 权限引导：说明文案 + 打开系统设置隐私页
    private var permissionGuide: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: "lock.fill")
                .font(.system(size: 12))
                .foregroundStyle(.gray)
            Text("Calendar access off")
                .font(.system(size: 10))
                .foregroundStyle(.gray)
                .lineLimit(2)
            Button {
                if let settingsURL = URL(
                    string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars"
                ) {
                    NSWorkspace.shared.open(settingsURL)
                }
            } label: {
                Text("Enable in Settings")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
