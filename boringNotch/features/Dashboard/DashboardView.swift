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
import EventKit

/// 效率面板：卡片看板布局。
struct DashboardView: View {
    /// 与 ContentView 共享的专辑封面几何 ID
    var albumArtNamespace: Namespace.ID

    @ObservedObject var musicManager = MusicManager.shared
    @ObservedObject private var hub = NotificationHub.shared
    @Default(.notificationsOnIsland) private var notificationsOnIsland

    var body: some View {
        let layout = dashboardLayout()

        return VStack(spacing: 4) {
            if notificationsOnIsland, hub.hasUnread {
                notificationRow
            }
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

    /// 按卡片 id 构造视图。
    /// 设备/天气是「组件库」驱动的组合卡：设置 → 组件 里勾哪几项读数，
    /// 岛上就渲染哪几项——与设置页预览同一套渲染（所见即所得）。
    /// 音乐/番茄钟/日历保留各自的富内容卡（封面控制 / 倒计时 / 日程列表）。
    @ViewBuilder
    private func cardView(for id: String) -> some View {
        switch id {
        case "music":
            MusicCardView()
                .dashboardCardStyle(tintColor: cardTint)
        case "weather":
            WidgetGroupCardHost(group: .weather)
                .dashboardCardStyle()
        case "pomodoro":
            PomodoroPanelView()
                .dashboardCardStyle()
        case "device":
            WidgetGroupCardHost(group: .device)
                .dashboardCardStyle()
        case "calendar":
            DashboardCalendarCardView()
                .dashboardCardStyle()
        case "frontapp":
            FrontAppCardView()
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
    /// 实时授权状态。manager 缓存会过期（ad-hoc 重装 → TCC 重置；用户事后
    /// 在系统设置里重新开启时 manager 无法感知）——分支判定用实时值，
    /// 非授权态下轮询自愈，状态变化即同步 manager 重载日历
    @State private var liveAuth = EKEventStore.authorizationStatus(for: .event)
    /// 提醒事项授权（待办列）——与日历授权相互独立
    @State private var liveReminderAuth = EKEventStore.authorizationStatus(for: .reminder)
    /// 1 格宽时的单列模式：0=日程 1=待办
    @State private var compactTab = 0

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
        GeometryReader { geo in
            if geo.size.width >= 250 {
                // 2 格+：大日期 + 日程|待办 双列
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Text(todayTitle)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        if liveReminderAuth == .fullAccess, !calendarManager.openTodos.isEmpty {
                            Text("待办 \(calendarManager.openTodos.count)")
                                .font(.system(size: 9, weight: .medium).monospacedDigit())
                                .foregroundStyle(.white.opacity(0.5))
                        }
                    }

                    HStack(alignment: .top, spacing: 10) {
                        // 日程列（日历授权）
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 4) {
                                Text("日程")
                                    .font(.system(size: 9, weight: .medium))
                                    .foregroundStyle(.white.opacity(0.45))
                                Spacer(minLength: 0)
                                Button {
                                    if let url = NSWorkspace.shared.urlForApplication(
                                        withBundleIdentifier: "com.apple.iCal") {
                                        NSWorkspace.shared.open(url)
                                    }
                                } label: {
                                    Image(systemName: "plus.circle.fill")
                                        .font(.system(size: 10))
                                        .foregroundStyle(.white.opacity(0.6))
                                }
                                .buttonStyle(.plain)
                                .help("在日历中添加")
                            }
                            eventsSwitch
                        }
                        .frame(maxWidth: .infinity, alignment: .topLeading)

                        Rectangle()
                            .fill(Color.white.opacity(0.08))
                            .frame(width: 1)

                        // 待办列（提醒事项授权，独立 TCC）
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 4) {
                                Text("待办")
                                    .font(.system(size: 9, weight: .medium))
                                    .foregroundStyle(.white.opacity(0.45))
                                Spacer(minLength: 0)
                                // 添加走原生提醒事项：那边有自然语言日期/清单选择等完整体验
                                Button {
                                    if let url = NSWorkspace.shared.urlForApplication(
                                        withBundleIdentifier: "com.apple.reminders") {
                                        NSWorkspace.shared.open(url)
                                    }
                                } label: {
                                    Image(systemName: "plus.circle.fill")
                                        .font(.system(size: 10))
                                        .foregroundStyle(.white.opacity(0.6))
                                }
                                .buttonStyle(.plain)
                                .help("在提醒事项中添加")
                            }
                            todosContent
                        }
                        .frame(width: 118, alignment: .topLeading)
                    }
                }
            } else {
                // 1 格：单行紧凑头（数字日期 + 分段 tab）+ 所选列表
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Text(compactDateTitle)
                            .font(.system(size: 10, weight: .semibold).monospacedDigit())
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        // 自绘紧凑分段：系统 segmented 的胶囊内边距太肥（两个
                        // 段 ~95pt），1 格 125pt 净宽里日期会被挤成省略号。
                        // 视觉保持「选中灰底胶囊」，宽度砍半（~66pt）
                        HStack(spacing: 2) {
                            ForEach(compactTabs, id: \.key) { tab in
                                Button {
                                    compactTab = tab.key
                                } label: {
                                    Text("\(tab.label)\(tab.count)")
                                        .font(.system(size: 9, weight: compactTab == tab.key ? .semibold : .regular))
                                        .lineLimit(1)
                                        .fixedSize()
                                        .foregroundStyle(
                                            compactTab == tab.key ? .white : .white.opacity(0.45)
                                        )
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 2)
                                        .background(
                                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                                .fill(
                                                    compactTab == tab.key
                                                        ? Color.white.opacity(0.14)
                                                        : Color.clear
                                                )
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    if compactTab == 0 {
                        eventsSwitch
                    } else {
                        todosContent
                    }
                    // 新增入口：调原生 App（日历/提醒事项），跟当前 tab 对应
                    Button {
                        openNativeApp(forTab: compactTab)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "plus.circle.fill")
                                .font(.system(size: 9))
                            Text(compactTab == 0 ? "新增日程" : "新增待办")
                                .font(.system(size: 9, weight: .medium))
                        }
                        .foregroundStyle(.white.opacity(0.5))
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                    .help(compactTab == 0 ? "在日历中添加" : "在提醒事项中添加")
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear {
            syncAuthIfNeeded()
            syncReminderAuthIfNeeded()
            Task { await calendarManager.refreshTodos() }
        }
        .onReceive(Timer.publish(every: 2, on: .main, in: .common).autoconnect()) { _ in
            syncAuthIfNeeded()
            syncReminderAuthIfNeeded()
        }
    }


    /// 1 格紧凑模式：纯数字日期。周几在这里放不下（日期 60 + 双 tab 70
    /// 超出 125pt 净宽），数量显示优先级更高；2 格+的大日期带周几
    private var compactDateTitle: String {
        let month = calendar.component(.month, from: Date())
        let day = calendar.component(.day, from: Date())
        return String(format: "%02d/%02d", month, day)
    }

    /// 紧凑切换标签：数量多的在前；平级时待办在前（更能催人动手）
    private var compactTabs: [(key: Int, label: String, count: Int)] {
        let tabs = [(0, "日程", todayEvents.count), (1, "待办", calendarManager.openTodos.count)]
        return tabs.sorted { a, b in
            if a.2 != b.2 { return a.2 > b.2 }
            return a.0 > b.0
        }
    }

    /// 日程列内容（原单列逻辑收进列容器）。
    @ViewBuilder private var eventsSwitch: some View {
        switch liveAuth {
        case .fullAccess:
            if calendarManager.calendarAuthorizationStatus == .fullAccess {
                if todayEvents.isEmpty {
                    Text(String(localized: "No events today"))
                        .font(.system(size: 9))
                        .foregroundStyle(.white.opacity(0.4))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                } else {
                    eventList
                }
            } else {
                // 权限已开、manager 还在补载日历——紧凑一行加载态
                HStack(spacing: 6) {
                    ProgressView().controlSize(.mini)
                    Text("Loading calendar…")
                        .font(.system(size: 10))
                        .foregroundStyle(.gray)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        default:
            permissionGuide
        }
    }

    /// 待办列内容：未完成待办（逾期优先）+ 快速添加。
    @ViewBuilder private var todosContent: some View {
        switch liveReminderAuth {
        case .fullAccess:
            if calendarManager.openTodos.isEmpty {
                Text(String(localized: "Nothing due today"))
                    .font(.system(size: 9))
                    .foregroundStyle(.white.opacity(0.45))
                    // 与日程空态同一结构：撑满内容区——两个 tab 的 ＋ 按钮
                    // 才会钉在同一个位置（卡底）
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(calendarManager.openTodos.prefix(4)) { todo in
                            todoRow(todo)
                        }
                        if calendarManager.openTodos.count > 4 {
                            Text("+\(calendarManager.openTodos.count - 4)")
                                .font(.system(size: 9, weight: .medium))
                                .foregroundStyle(.white.opacity(0.4))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: .infinity)
            }
        case .denied, .restricted:
            Text(String(localized: "Reminders access denied — enable it in System Settings"))
                .font(.system(size: 9))
                .foregroundStyle(.white.opacity(0.45))
        default:
            // 未决：点一下才弹系统授权框
            Button {
                Task {
                    await calendarManager.checkReminderAuthorization()
                    liveReminderAuth = EKEventStore.authorizationStatus(for: .reminder)
                    await calendarManager.refreshTodos(force: true)
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "checklist")
                        .font(.system(size: 10))
                    Text(String(localized: "Grant"))
                        .font(.system(size: 10, weight: .medium))
                }
                .foregroundStyle(Color.effectiveAccent)
            }
            .buttonStyle(.plain)
            .help("授权读取系统提醒事项")
        }
    }

    /// 待办行：点圈完成——写回系统提醒事项（iCloud 同步到手机）。
    private func todoRow(_ todo: EventModel) -> some View {
        Button {
            Task {
                await calendarManager.completeTodo(todo)
                await calendarManager.refreshTodos(force: true)
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "circle")
                    .font(.system(size: 11, weight: .light))
                    .foregroundStyle(Color.effectiveAccent)
                Text(todo.title.isEmpty ? "—" : todo.title)
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)
                Spacer(minLength: 0)
                if todo.start != .distantFuture, todo.start < Date() {
                    // 逾期标橙
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.system(size: 8))
                        .foregroundStyle(Color.isletStatusWarning)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("点击完成（同步回提醒事项）")
    }

    /// 打开对应的原生 App（新增入口——原生有自然语言日期/清单/受邀人等完整体验）
    private func openNativeApp(forTab tab: Int) {
        let bundleID = tab == 0 ? "com.apple.iCal" : "com.apple.reminders"
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            NSWorkspace.shared.open(url)
        }
    }

    /// 提醒事项授权与缓存不一致（或刚授权）时校准。
    private func syncReminderAuthIfNeeded() {
        let status = EKEventStore.authorizationStatus(for: .reminder)
        guard status != liveReminderAuth else { return }
        liveReminderAuth = status
        if status == .fullAccess {
            Task {
                await calendarManager.checkReminderAuthorization()
                await calendarManager.refreshTodos(force: true)
            }
        }
    }


    /// 实时状态与缓存不一致（或刚授权）时同步 manager。只在状态变化时触发，
    /// 避免轮询期间反复弹权限申请
    private func syncAuthIfNeeded() {
        let status = EKEventStore.authorizationStatus(for: .event)
        // 两处都要一致：真实 TCC 变了要同步 manager；
        // manager 落后（全新启动停在 notDetermined）也要主动校准
        guard status != liveAuth || calendarManager.calendarAuthorizationStatus != status else { return }
        liveAuth = status
        Task { await calendarManager.checkCalendarAuthorization() }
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

    /// 权限引导：说明文案 + 申请/去系统设置（未决态直接弹系统申请框）
    private var permissionGuide: some View {
        // 横向紧凑空态：一行图标 + 文案 + 小按钮，不再用大锁块占满整卡
        HStack(alignment: .center, spacing: 8) {
            Image(systemName: "lock.fill")
                .font(.system(size: 11))
                .foregroundStyle(.gray)
            Text("Calendar access off")
                .font(.system(size: 10))
                .foregroundStyle(.gray)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            Button {
                if liveAuth == .notDetermined {
                    // 未决：走申请流程（弹系统授权框），比跳设置页更直接
                    Task { await calendarManager.checkCalendarAuthorization() }
                } else if let settingsURL = URL(
                    string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars"
                ) {
                    NSWorkspace.shared.open(settingsURL)
                }
            } label: {
                Text(liveAuth == .notDetermined ? "Grant access" : "Enable in Settings")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Color.effectiveAccent)
                    .lineLimit(1)
                    .fixedSize()
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 2)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}


// MARK: - 展开态消息行

extension DashboardView {
    /// 展开态顶部的未读条：一行 chips，点击直接跳到对应 App。
    /// 收起态的最右槽位只做提示（岛身收起时点不到），跳转放这里。
    @ViewBuilder
    var notificationRow: some View {
        HStack(spacing: 6) {
            ForEach(hub.items.prefix(4)) { item in
                Button {
                    hub.openApp(item.bundleID)
                } label: {
                    HStack(spacing: 4) {
                        if let icon = hub.icon(for: item.bundleID) {
                            Image(nsImage: icon)
                                .resizable()
                                .aspectRatio(1, contentMode: .fit)
                                .frame(width: 14, height: 14)
                        } else {
                            Image(systemName: "bell.badge.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(.white.opacity(0.85))
                        }
                        Text(item.name.isEmpty ? item.bundleID : item.name)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.white.opacity(0.85))
                            .lineLimit(1)
                        Text("\(item.count)")
                            .font(.system(size: 10, weight: .semibold).monospacedDigit())
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(
                        Capsule().fill(Color.white.opacity(0.10))
                    )
                }
                .buttonStyle(.plain)
                .help("Open \(item.name.isEmpty ? item.bundleID : item.name)")
            }

            if hub.items.count > 4 {
                Text("+\(hub.items.count - 4)")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.5))
            }

            Spacer(minLength: 0)
        }
        .frame(height: 20)
        .padding(.horizontal, 8)
    }
}
