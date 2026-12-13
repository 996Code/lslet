//
//  HomeDashboardView.swift
//  Islet · 主页台面
//
//  设置窗的「主页」页 = 岛身工作台：
//    1. 收起态岛身预览（真机组件条原样缩放）
//    2. 岛身模块开关
//    3. 组件卡预览 —— **可直接拖拽排序、点击改宽度**（原「排版」页并入这里）
//    4. 面板设置（展开宽度 / 行高 / 卡片风格）
//
//  为什么把排版并进首页：卡片预览本来就在眼前，想调顺序/宽度时却要跳到另一页，
//  还得记住卡片长什么样——纯属割裂。Nook X、Stats 这类工具都把「看板布局」
//  做在预览上直接拖。页内所见 = 岛上所见。
//

import SwiftUI
import Defaults

/// 主页台面。
struct HomeDashboardView: View {
    @ObservedObject private var musicManager = MusicManager.shared
    @ObservedObject private var weatherManager = WeatherManager.shared
    @ObservedObject private var pomodoroManager = PomodoroManager.shared
    @ObservedObject private var networkManager = NetworkSpeedManager.shared
    @ObservedObject private var deviceManager = DeviceManager.shared

    @Default(.musicLiveActivityEnabled) private var showMusicUI
    @Default(.enableWeather) private var enableWeather
    @Default(.enablePomodoro) private var enablePomodoro
    @Default(.enableDeviceCard) private var enableDeviceCard
    @Default(.showCalendar) private var showCalendar
    @Default(.showFrontAppCard) private var showFrontAppCard

    @Default(.enableQuickLaunch) private var enableQuickLaunch
    @Default(.compactWidgetBar) private var compactWidgetBar
    @Default(.widgetBarShowIdleFace) private var widgetBarShowIdleFace
    @Default(.islandNotifications) private var islandNotifications
    @Default(.notificationsOnIsland) private var notificationsOnIsland
    @Default(.notificationAppWhitelist) private var whitelist
    @ObservedObject private var hub = NotificationHub.shared
    @State private var axAuthorized = false

    // 原先「排版」页的设置，并入本页
    @Default(.cardStyle) private var cardStyle
    @Default(.dashboardCardOrder) private var savedOrder
    @Default(.dashboardCardSpans) private var spans
    /// 读数勾选变更时刷新预览
    @Default(.widgetGroupMetrics) private var metricMap

    @State private var selectedCard: String?
    @State private var draggingCard: String?
    @State private var showReadings = false
    @State private var showAppPicker = false

    var body: some View {
        IsletSettingsPage(
            title: "Home",
            subtitle: "Everything about the island in one place — preview, modules and layout."
        ) {
            islandSection
            componentsSection
            modulesSection
            widgetBarSection
            notificationsSection

            IsletPageFooter(text: "Turning a module off removes it from the island and from the cards below.")
        }
        .onAppear {
            DeviceManager.shared.setConsumer("settingsPreview", active: true)
            NetworkSpeedManager.shared.setConsumer("settingsPreview", active: true)
            NotificationHub.shared.setConsumer("settings-preview", active: true)
            // 权限状态查主进程（DockBadgeReader）——角标读取就在主进程；
            // 之前查的是 XPC helper 的授权（独立 TCC 身份），用户勾了主 App
            // 它还是 false，出现「角标正常显示却提示需要授权」的错位
            axAuthorized = DockBadgeReader.isTrusted
        }
        .onReceive(NotificationCenter.default.publisher(for: .accessibilityAuthorizationChanged)) { _ in
            axAuthorized = DockBadgeReader.isTrusted
        }
        // 从系统设置授权完切回来时自动复查，权限行即时消失
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            axAuthorized = DockBadgeReader.isTrusted
        }
        .onDisappear {
            DeviceManager.shared.setConsumer("settingsPreview", active: false)
            NetworkSpeedManager.shared.setConsumer("settingsPreview", active: false)
            NotificationHub.shared.setConsumer("settings-preview", active: false)
        }
        // 页内已自绘 20pt 大标题，工具栏不再重复出标题
        .navigationTitle("")
    }

    // MARK: - 岛身预览

    private var islandSection: some View {
        VStack(alignment: .leading, spacing: IsletSpacing.m) {
            IsletSectionHeader(title: "Island preview")

            ZStack {
                // 屏幕顶边示意（岛身贴在顶边）
                Rectangle()
                    .fill(Color.isletFill)
                    .frame(height: 6)

                if compactWidgetBar {
                    CompactWidgetBarView(
                        height: 32,
                        notchWidth: 185
                    )
                    .scaleEffect(0.62, anchor: .center)
                    .frame(height: 40)
                } else {
                    ClassicPillPreview()
                        .frame(width: 220, height: 32)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .background(
                RoundedRectangle(cornerRadius: IsletRadius.card, style: .continuous)
                    .fill(Color.black)
            )
        }
    }

    // MARK: - 岛身模块

    private var modulesSection: some View {
        VStack(alignment: .leading, spacing: IsletSpacing.m) {
            IsletSectionHeader(title: "Island modules")

            IsletGroupCard {
                moduleRow("music.note", "Music", showMusicUI, .musicLiveActivityEnabled)
                IsletDivider()
                moduleRow("cloud.sun.fill", "Weather", enableWeather, .enableWeather)
                IsletDivider()
                moduleRow("timer", "Pomodoro", enablePomodoro, .enablePomodoro)
                IsletDivider()
                moduleRow("calendar", "Calendar", showCalendar, .showCalendar)
                IsletDivider()
                moduleRow("macwindow.on.rectangle", "Front app", showFrontAppCard, .showFrontAppCard)
                IsletDivider()
                moduleRow("cpu", "Device", enableDeviceCard, .enableDeviceCard)
                IsletDivider()
                moduleRow("square.grid.2x2", "Quick launch", enableQuickLaunch, .enableQuickLaunch)
                    .onChange(of: enableQuickLaunch) { _, _ in
                        // 快捷启动影响面板宽度
                        NotificationCenter.default.post(name: .expandedSizeChanged, object: nil)
                    }
            }
        }
    }

    // MARK: - 组件条（原「组件条」页并入）

    private var widgetBarSection: some View {
        VStack(alignment: .leading, spacing: IsletSpacing.m) {
            IsletSectionHeader(title: "Widget bar")

            IsletGroupCard {
                moduleRow("rectangle.bottomthird.inset.filled",
                          "Show widget bar when collapsed",
                          compactWidgetBar, .compactWidgetBar)
                IsletDivider()
                moduleRow("face.smiling", "Show the blinking face when idle",
                          widgetBarShowIdleFace, .widgetBarShowIdleFace)
                IsletDivider()
                moduleRow("bell.badge", "Show alerts on the notch",
                          islandNotifications, .islandNotifications)
            }

            IsletPageFooter(text: "Shows only with content (music, weather, a running pomodoro); the clock and network speed ride along. Falls back to the classic pill when idle.")
        }
    }

    // MARK: - 通知未读

    private var notificationsSection: some View {
        VStack(alignment: .leading, spacing: IsletSpacing.m) {
            IsletSectionHeader(title: "Notifications")

            IsletGroupCard {
                moduleRow("bell.badge", "Show unread badges on the island",
                          notificationsOnIsland, .notificationsOnIsland)
                    .onChange(of: notificationsOnIsland) { _, on in
                        // 只有用户主动开启时才弹系统授权（避免每次启动都打扰）
                        if on, !DockBadgeReader.isTrusted {
                            DockBadgeReader.requestTrust()
                        }
                    }

                if notificationsOnIsland {
                    IsletDivider()
                    permissionRow
                }
            }

            if notificationsOnIsland, axAuthorized {
                appFilterSection
            }

            IsletPageFooter(text: "Reads unread counts from Dock badges only — never message content, and nothing leaves this Mac.")
        }
    }

    /// 可监听的 App 多选：只显示勾选的那些（不勾 = 全部非系统 App）。
    private var appFilterSection: some View {
        // 注册表快照：全部见过的 App，按显示名稳定排序（不随轮询漂移）
        let rows: [DockBadge] = hub.knownApps

        return VStack(alignment: .leading, spacing: IsletSpacing.s) {
            IsletSectionHeader(title: "Apps to watch")

            if rows.isEmpty {
                Text("No apps with unread badges right now")
                    .font(.system(size: IsletFont.footnote))
                    .foregroundStyle(Color.isletLabelTertiary)
                    .padding(.horizontal, IsletSpacing.xl)
                    .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: IsletRadius.card, style: .continuous)
                            .fill(Color.isletCard)
                    )
            } else {
                IsletGroupCard {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, app in
                        if index > 0 { IsletDivider(inset: 44) }
                        appFilterRow(app)
                    }
                }
            }

            HStack(spacing: IsletSpacing.m) {
                Button {
                    showAppPicker = true
                } label: {
                    Label("Add app manually", systemImage: "plus.circle")
                        .font(.system(size: IsletFont.footnote, weight: .medium))
                }
                .buttonStyle(.borderless)

                Text("Apps in the list show their unread count on the island")
                    .font(.system(size: IsletFont.caption))
                    .foregroundStyle(Color.isletLabelTertiary)
                Spacer(minLength: 0)
            }
            .popover(isPresented: $showAppPicker) {
                InstalledAppPicker(isSelected: { whitelist.contains($0) }) { bundleID in
                    toggleWhitelist(bundleID)
                }
                .frame(width: 320, height: 380)
            }
        }
    }

    private func appFilterRow(_ app: DockBadge) -> some View {
        // 白名单为空时视为"全部跟随"，此时勾选状态显示为开
        let isOn = whitelist.isEmpty || whitelist.contains(app.bundleID)
        return Button {
            var next = whitelist
            if whitelist.isEmpty {
                // 首次勾选：把已见 App 全部落成显式清单，再关掉这一个
                next = hub.knownApps.map(\.bundleID).filter { $0 != app.bundleID }
            } else if let index = next.firstIndex(of: app.bundleID) {
                next.remove(at: index)
                if next.isEmpty { next = [] }  // 全关 = 回到"全部"
            } else {
                next.append(app.bundleID)
            }
            whitelist = next
        } label: {
            HStack(spacing: IsletSpacing.xl) {
                if let icon = hub.icon(for: app.bundleID) {
                    Image(nsImage: icon)
                        .resizable()
                        .aspectRatio(1, contentMode: .fit)
                        .frame(width: 20, height: 20)
                } else {
                    IsletRowIcon(systemName: "app.dashed", size: 15)
                }

                Text(app.name.isEmpty ? app.bundleID : app.name)
                    .font(.system(size: IsletFont.rowTitle))
                    .foregroundStyle(Color.isletLabel)
                    .lineLimit(1)

                Spacer(minLength: 0)

                Text(app.count > 0 ? "\(app.count)" : "—")
                    .font(.system(size: IsletFont.caption, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(Color.isletLabelTertiary)

                IsletCheckbox(isOn: isOn)
            }
            .padding(.horizontal, IsletSpacing.xl)
            .frame(minHeight: IsletMetrics.rowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var permissionRow: some View {
        HStack(spacing: IsletSpacing.xl) {
            IsletRowIcon(systemName: axAuthorized ? "checkmark.circle.fill" : "exclamationmark.triangle.fill",
                         size: 15)
                .foregroundStyle(axAuthorized ? Color.isletStatusNormal : Color.isletStatusWarning)

            VStack(alignment: .leading, spacing: 1) {
                Text(axAuthorized ? "Accessibility access granted" : "Accessibility access needed")
                    .font(.system(size: IsletFont.rowTitle))
                    .foregroundStyle(Color.isletLabel)
                Text(axAuthorized
                     ? "Unread counts update every 3 seconds."
                     : "Dock badges are only readable with this permission.")
                    .font(.system(size: IsletFont.caption))
                    .foregroundStyle(Color.isletLabelSecondary)
            }

            Spacer(minLength: 0)

            if !axAuthorized {
                Button {
                    DockBadgeReader.requestTrust()
                } label: {
                    Text("Grant")
                        .font(.system(size: IsletFont.footnote, weight: .medium))
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
        }
        .padding(.horizontal, IsletSpacing.xl)
        .frame(minHeight: IsletMetrics.rowHeight)
    }

    private func moduleRow(
        _ icon: String,
        _ title: LocalizedStringKey,
        _ isOn: Bool,
        _ key: Defaults.Key<Bool>
    ) -> some View {
        // Toggle 的 label 就是整行（点行任意处都能切），开关缩一档贴右缘
        Defaults.Toggle(key: key) {
            HStack(spacing: IsletSpacing.xl) {
                IsletRowIcon(systemName: icon, size: 15)
                Text(title)
                    .font(.system(size: IsletFont.rowTitle))
                    .foregroundStyle(Color.isletLabel)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, IsletSpacing.xl)
            .frame(minHeight: 32)
            .contentShape(Rectangle())
        }
        .toggleStyle(.switch)
        .controlSize(.small)
    }

    // MARK: - 组件卡（可拖拽排序 / 点选改宽度）

    private var componentsSection: some View {
        let layout = dashboardLayout()
        let cardHeight = dashboardRowHeight - 12

        return VStack(alignment: .leading, spacing: IsletSpacing.m) {
            IsletSectionHeader(title: "Components", note: "Drag to reorder · click to resize")

            // 所有卡放进一块深色面板里——岛身展开就是这块面板。
            // 之前每张卡各自一个黑底，白底上像打了几个洞，非常突兀。
            VStack(spacing: IsletSpacing.m) {
                ForEach(layout.rows.indices, id: \.self) { rowIndex in
                    HStack(spacing: IsletSpacing.m) {
                        ForEach(layout.rows[rowIndex], id: \.0) { card in
                            cardCell(id: card.0, width: card.1, height: cardHeight)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                }
            }
            .padding(IsletSpacing.xl)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: IsletRadius.widget, style: .continuous)
                    .fill(Color.black)
            )
            .overlay(
                RoundedRectangle(cornerRadius: IsletRadius.widget, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.06), lineWidth: 1)
            )

            // 宽度行常驻：没选卡片时提示先选一张，选了就出分段控件 + 读数配置
            if let id = selectedCard, let group = WidgetGroupID(rawValue: id) {
                inspectorRow(id: id, group: group)
            } else {
                HStack(spacing: IsletSpacing.s) {
                    Image(systemName: "hand.tap")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.isletLabelTertiary)
                    Text("Select a card above to change its width")
                        .font(.system(size: IsletFont.footnote))
                        .foregroundStyle(Color.isletLabelTertiary)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, IsletSpacing.xl)
                .frame(minHeight: IsletMetrics.rowHeight)
                .background(
                    RoundedRectangle(cornerRadius: IsletRadius.control, style: .continuous)
                        .fill(Color.isletCard)
                )
            }
        }
    }

    /// 单个预览卡：点选 + 拖拽换位；选中时角上显示格数。
    private func cardCell(id: String, width: CGFloat, height: CGFloat) -> some View {
        let isSelected = selectedCard == id
        let group = WidgetGroupID(rawValue: id)
        // frontapp 不在 WidgetGroupID 里，单独渲染（兜底会错画成设备卡）
        let preview = Group {
            if id == "frontapp" {
                FrontAppCardView()
                    .frame(width: width, height: height)
                    .dashboardCardStyle()
            } else {
                IslandCardPreview(
                    group: group ?? .device,
                    meta: group.map { metaText(for: $0) } ?? nil,
                    readings: group.map { WidgetGroupValues.readings(for: $0) } ?? [],
                    width: width,
                    height: height
                )
            }
        }
        return preview
        .overlay(
            RoundedRectangle(cornerRadius: IsletRadius.card + 2, style: .continuous)
                .strokeBorder(isSelected ? Color.effectiveAccent : Color.white.opacity(0.06), lineWidth: 2)
                .padding(-2)
        )
        .overlay(alignment: .topTrailing) {
            if isSelected {
                Text("\(dashboardSpan(for: id)) cells")
                    .font(.system(size: IsletFont.micro, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.effectiveAccent))
                    .padding(5)
                    .allowsHitTesting(false)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { selectedCard = isSelected ? nil : id }
        .onDrag {
            draggingCard = id
            return NSItemProvider(object: id as NSString)
        }
        .onDrop(of: [.text], delegate: CardReorderDropDelegate(
            savedOrder: $savedOrder,
            visible: visibleCards,
            isEnabled: isEnabled,
            dragging: $draggingCard,
            target: id
        ))
    }

    /// 选中卡片后的检查器：宽度分段控件 + 「配置读数」（仅组合卡）。
    @ViewBuilder
    private func inspectorRow(id: String, group: WidgetGroupID) -> some View {
        HStack(spacing: IsletSpacing.m) {
            Text("Width")
                .font(.system(size: IsletFont.footnote))
                .foregroundStyle(Color.isletLabelSecondary)

            Picker("Width", selection: Binding(
                get: { dashboardSpan(for: id) },
                set: { setSpan(id, $0) }
            )) {
                Text("1 cell").tag(1)
                Text("2 cells").tag(2)
                Text("3 cells").tag(3)
                Text("4 cells").tag(4)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 260)

            Spacer(minLength: 0)

            if group.isMetricCard {
                Button {
                    showReadings.toggle()
                } label: {
                    Label("Configure readings", systemImage: "slider.horizontal.3")
                        .font(.system(size: IsletFont.footnote))
                }
                .buttonStyle(.borderless)
                .popover(isPresented: $showReadings, arrowEdge: .bottom) {
                    WidgetMetricEditor(group: group)
                }
            } else {
                Text("Dedicated card")
                    .font(.system(size: IsletFont.caption))
                    .foregroundStyle(Color.isletLabelTertiary)
                    .help("Music, Pomodoro and Calendar use their own cards.")
            }
        }
        .padding(.horizontal, IsletSpacing.xl)
        .padding(.vertical, IsletSpacing.s)
        .background(
            RoundedRectangle(cornerRadius: IsletRadius.control, style: .continuous)
                .fill(Color.isletCard)
        )
        .onChange(of: selectedCard) { _, _ in showReadings = false }
    }

    // MARK: - 布局数据

    /// 当前启用卡片的顺序（与岛上 dashboardGridRows 一致）。
    private var visibleCards: [String] { dashboardGridRows().flatMap { $0 } }

    private func isEnabled(_ id: String) -> Bool {
        switch id {
        case "music": return showMusicUI
        case "weather": return enableWeather
        case "pomodoro": return enablePomodoro
        case "device": return enableDeviceCard
        case "calendar": return showCalendar
        case "frontapp": return showFrontAppCard
        default: return true
        }
    }

    /// 勾选/取消一个监听应用（选择器与列表共用同一套语义）。
    /// 空白名单 = 全部跟随；显式清单里全删光 = 回到"全部跟随"。
    func toggleWhitelist(_ bundleID: String) {
        var next = whitelist
        if whitelist.isEmpty {
            // 首次显式化：把已见 App 全部落进清单，再按操作增删
            next = hub.knownApps.map(\.bundleID)
        }
        if let index = next.firstIndex(of: bundleID) {
            next.remove(at: index)
        } else {
            next.append(bundleID)
        }
        hub.setWhitelist(next)
    }

    private func setSpan(_ id: String, _ value: Int) {
        var map = spans
        map[id] = value
        spans = map
        NotificationCenter.default.post(name: .expandedSizeChanged, object: nil)
    }

    private func metaText(for group: WidgetGroupID) -> String? {
        switch group {
        case .device:
            return deviceManager.snapshot.gpuName.isEmpty ? nil : deviceManager.snapshot.gpuName
        case .weather:
            return weatherManager.snapshot?.locationName
        case .pomodoro:
            return pomodoroManager.isRunning ? pomodoroManager.phase.displayName : nil
        case .music:
            return musicManager.songTitle.isEmpty ? nil : musicManager.songTitle
        case .calendar:
            return nil
        }
    }
}

/// 预览卡拖拽换位的落点代理（与岛上顺序共用 dashboardCardOrder）。
private struct CardReorderDropDelegate: DropDelegate {
    @Binding var savedOrder: [String]
    let visible: [String]
    let isEnabled: (String) -> Bool
    @Binding var dragging: String?
    let target: String

    func dropEntered(info: DropInfo) {
        guard let dragging, dragging != target,
              let from = visible.firstIndex(of: dragging),
              let to = visible.firstIndex(of: target) else { return }
        var order = savedOrder.filter { isEnabled($0) }
        for id in visible where !order.contains(id) { order.append(id) }
        guard let i = order.firstIndex(of: dragging), let j = order.firstIndex(of: target) else { return }
        withAnimation(.easeInOut(duration: 0.15)) {
            order.swapAt(i, j)
            savedOrder = order
        }
        _ = (from, to)
        NotificationCenter.default.post(name: .expandedSizeChanged, object: nil)
    }

    func performDrop(info: DropInfo) -> Bool {
        dragging = nil
        return true
    }
}

/// 经典小药丸（组件条关闭时的收起形态）。
private struct ClassicPillPreview: View {
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "music.note")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.7))
            Image(systemName: "calendar")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.7))
            Image(systemName: "gearshape")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.7))
        }
        .padding(.horizontal, 14)
        .frame(height: 32)
        .background(
            RoundedRectangle(cornerRadius: IsletRadius.widget, style: .continuous)
                .fill(Color.black.opacity(0.92))
        )
    }
}

/// 岛身卡片的原样预览：设备/天气走组合卡，音乐/番茄钟/日历走各自专属卡，
/// 并按岛上真实宽高渲染（宽度来自 dashboardLayout，含格数设置）。
struct IslandCardPreview: View {
    let group: WidgetGroupID
    var meta: String?
    var readings: [(WidgetMetricID, WidgetReading)] = []
    var width: CGFloat = 141
    var height: CGFloat = 98

    var body: some View {
        Group {
            switch group {
            case .device, .weather:
                WidgetGroupCardDarkView(group: group, meta: meta, readings: readings)
                    .dashboardCardStyle()
            case .pomodoro:
                PomodoroPanelView()
                    .dashboardCardStyle()
            case .music:
                MusicCardView()
                    .dashboardCardStyle()
            case .calendar:
                DashboardCalendarCardView()
                    .dashboardCardStyle()
            }
        }
        // 岛上的卡底是「黑上叠半透明黑」，在浅色设置窗里会变成灰底、白字发虚——
        // 垫一层不透明黑，预览才和真机一样是纯黑卡。
        .background(
            RoundedRectangle(cornerRadius: IsletRadius.card, style: .continuous)
                .fill(Color.black)
        )
        .frame(width: width, height: height, alignment: .topLeading)
        .frame(maxWidth: .infinity)
    }
}


/// 组件读数勾选 + 顺序调整（主页卡片上的 popover 内容）。
/// 上面是已勾选的读数（岛上的显示顺序），↑↓ 调整；下面是未勾选的可补选。
private struct WidgetMetricEditor: View {
    let group: WidgetGroupID
    @State private var selected: [WidgetMetricID] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(group.title)
                .font(.system(size: IsletFont.cardTitle, weight: .semibold))
                .foregroundStyle(Color.isletLabel)
                .padding(.bottom, IsletSpacing.s)

            // 已勾选：岛上的显示顺序，↑↓ 调整
            ForEach(selected.indices, id: \.self) { index in
                let metric = selected[index]
                metricRow(metric) {
                    HStack(spacing: IsletSpacing.xs) {
                        orderButton("arrow.up", metric, -1)
                        orderButton("arrow.down", metric, 1)
                    }
                }
            }

            if !selected.isEmpty {
                Divider()
                    .padding(.vertical, IsletSpacing.xs)
            }

            // 未勾选：补选
            ForEach(unselected, id: \.self) { metric in
                metricRow(metric) { EmptyView() }
            }

            Text("Up to 4 readings")
                .font(.system(size: IsletFont.caption))
                .foregroundStyle(Color.isletLabelTertiary)
                .padding(.top, IsletSpacing.s)
        }
        .padding(IsletSpacing.xxl)
        .frame(width: 252)
        .onAppear { selected = WidgetGroupStore.metrics(for: group) }
    }

    /// 未勾选的读数（自然顺序），补选用。
    private var unselected: [WidgetMetricID] {
        WidgetMetricID.metrics(in: group).filter { !selected.contains($0) }
    }

    /// 一行读数：图标 + 标签 + 尾部控件（勾选 + 可选的排序按钮）。
    private func metricRow(
        _ metric: WidgetMetricID,
        @ViewBuilder trailing: () -> some View
    ) -> some View {
        let isOn = selected.contains(metric)
        let full = !isOn && selected.count >= WidgetGroupStore.metricLimit

        return Button {
            WidgetGroupStore.toggle(metric, in: group)
            selected = WidgetGroupStore.metrics(for: group)
            NotificationCenter.default.post(name: .expandedSizeChanged, object: nil)
        } label: {
            HStack(spacing: IsletSpacing.s) {
                Image(systemName: metric.icon)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(isOn ? Color.isletLabel : Color.isletLabelTertiary)
                    .frame(width: 16)
                Text(metric.label)
                    .font(.system(size: IsletFont.footnote))
                    .foregroundStyle(full ? Color.isletLabelTertiary : Color.isletLabel)
                Spacer(minLength: 0)
                if full {
                    Text("Full")
                        .font(.system(size: IsletFont.caption))
                        .foregroundStyle(Color.isletLabelTertiary)
                }
                trailing()
                IsletCheckbox(isOn: isOn)
            }
            .padding(.vertical, IsletSpacing.xs)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(full)
    }

    /// 排序按钮：点击上移/下移一条（到边界自动禁用）。
    private func orderButton(
        _ icon: String,
        _ metric: WidgetMetricID,
        _ offset: Int
    ) -> some View {
        let index = selected.firstIndex(of: metric) ?? 0
        let enabled = selected.indices.contains(index + offset)
        return Button {
            WidgetGroupStore.move(metric, in: group, offset: offset)
            selected = WidgetGroupStore.metrics(for: group)
        } label: {
            Image(systemName: icon)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(enabled ? Color.isletLabelSecondary : Color.isletLabelTertiary.opacity(0.4))
                .frame(width: 14, height: 14)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}


/// 从本机已安装应用里挑一个加进监听清单。
struct InstalledAppPicker: View {
    /// 是否已在监听清单里。
    let isSelected: (String) -> Bool
    /// 点击行为（加 / 移）。
    let onToggle: (String) -> Void

    @ObservedObject private var store = LauncherStore.shared
    @State private var query = ""

    private var apps: [(name: String, bundleID: String)] {
        store.availableApps(matching: query)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: IsletSpacing.s) {
            Text("Add an app to watch")
                .font(.system(size: IsletFont.cardTitle, weight: .semibold))
                .foregroundStyle(Color.isletLabel)

            HStack(spacing: IsletSpacing.m) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.isletLabelTertiary)
                TextField("Search apps", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: IsletFont.footnote))
            }
            .padding(.horizontal, IsletSpacing.l)
            .frame(height: 30)
            .background(
                RoundedRectangle(cornerRadius: IsletRadius.control, style: .continuous)
                    .fill(Color.isletFill)
            )

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(apps, id: \.bundleID) { app in
                        let added = isSelected(app.bundleID)
                        Button {
                            onToggle(app.bundleID)
                        } label: {
                            HStack(spacing: IsletSpacing.l) {
                                if let icon = store.icon(for: app.bundleID) {
                                    Image(nsImage: icon)
                                        .resizable()
                                        .aspectRatio(1, contentMode: .fit)
                                        .frame(width: 26, height: 26)
                                } else {
                                    RoundedRectangle(cornerRadius: IsletRadius.small, style: .continuous)
                                        .fill(Color.isletFill)
                                        .frame(width: 26, height: 26)
                                }
                                Text(app.name)
                                    .font(.system(size: IsletFont.footnote))
                                    .foregroundStyle(added ? Color.effectiveAccent : Color.isletLabel)
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                                if added {
                                    Text("已添加")
                                        .font(.system(size: IsletFont.caption))
                                        .foregroundStyle(Color.effectiveAccent)
                                }
                            }
                            .padding(.horizontal, IsletSpacing.l)
                            .frame(minHeight: 36)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(added ? "Remove from watch list" : "Add to watch list")
                    }
                }
            }
        }
        .padding(IsletSpacing.xl)
        .onAppear { store.invalidateAppCache() }
    }
}
