//
//  CompactWidgetBarView.swift
//  Islet · 效率卡片
//
//  收起态组件条（对标 Nook X）：铆钉式布局——
//  [左段：时钟|音乐logo/表情] ▓物理刘海▓ [右段：天气|番茄钟|网速|提醒角标]
//  整条宽度 = 左段 + 刘海占位 + 右段（按开关动态求和），
//  并按左右差值平移，使「刘海占位」永远钉在屏幕正中（铆钉点）。
//  物理刘海会遮挡屏幕中央像素，占位区绝不排内容。
//  空闲时无内容 → 不渲染，回落经典小药丸。
//
//  菜单栏智能避让：MenuBarAvoidMonitor 判定某侧翼压住菜单栏内容
//  （前台 App 菜单 / 其他 App 状态图标）或鼠标移入菜单栏时，该侧翼
//  整段收回（宽度按 0 参与铆钉计算）让位，空出后自动还原。
//

import SwiftUI
import Defaults

// MARK: - 组件条活动快照（渲染与避让检测的单一事实源）

/// 组件条此刻的活动状态。视图用它渲染、MenuBarAvoidMonitor 用它算
/// 避让矩形——两边必须严格一致，否则会出现「检测说没挡、渲染其实在挡」。
struct WidgetBarActivity: Equatable {
    var musicActive: Bool      // 音乐槽显示封面
    var idleFaceOn: Bool       // 音乐不活跃时的表情占位
    var weatherOn: Bool        // 天气块（加载中/失败也占位）
    var pomodoroOn: Bool
    var attentionOn: Bool      // 番茄钟需要关注（铃铛）
    var noticeOn: Bool         // 未读平铺槽占位
    var noticeWidth: CGFloat   // 未读平铺实宽（随未读 App 数量变化）

    /// 从各 manager 与 Defaults 取当前快照（主线程调用）。
    /// 调用方传入自己观察的 manager 实例即完成依赖注册（SwiftUI 观察不变）。
    @MainActor static func current(
        music: MusicManager = .shared,
        weather: WeatherManager = .shared,
        pomodoro: PomodoroManager = .shared,
        hub: NotificationHub = .shared
    ) -> WidgetBarActivity {
        let showMusicUI = Defaults[.musicLiveActivityEnabled]
        return WidgetBarActivity(
            musicActive: showMusicUI && (music.isPlaying || !music.isPlayerIdle),
            idleFaceOn: Defaults[.widgetBarShowIdleFace],
            weatherOn: Defaults[.enableWeather]
                && (weather.snapshot != nil || weather.isLoading || weather.lastError != nil),
            pomodoroOn: Defaults[.enablePomodoro] && pomodoro.isRunning,
            attentionOn: pomodoro.awaitingAttention,
            noticeOn: Defaults[.notificationsOnIsland] && hub.hasUnread,
            noticeWidth: noticeFlatWidth(of: hub)
        )
    }

    /// 通知平铺宽度：每个未读 App 一个「图标 + 数字」，逐个并排（对标
    /// 菜单栏的状态项排布，而不是聚合成一个铃铛）。最多平铺 5 个，超出加 "+N"。
    @MainActor static func noticeFlatWidth(of hub: NotificationHub) -> CGFloat {
        let shown = hub.items.prefix(5)
        var width: CGFloat = 0
        for item in shown {
            let digits = item.count > 99 ? 3 : (item.count > 9 ? 2 : 1)
            // +4 = 按钮 .padding(.horizontal, 2) 的两侧余量，漏算会挤压右翼
            width += 16 + 3 + CGFloat(digits) * 6 + 4
        }
        width += CGFloat(max(shown.count - 1, 0)) * BarMetrics.itemSpacing
        if hub.items.count > 5 {
            width += BarMetrics.itemSpacing + 14
        }
        return width
    }

    /// 左翼实宽：时钟恒在 + 音乐/表情槽（音乐槽关掉时间距一并收回）。
    var leftWidth: CGFloat {
        BarMetrics.hPadding + BarMetrics.clock
            + ((musicActive || idleFaceOn) ? BarMetrics.itemSpacing + BarMetrics.music : 0)
    }

    /// 右翼实宽：网速恒在 + 天气/番茄钟/提醒/通知平铺。
    var rightWidth: CGFloat {
        let weatherPart: CGFloat = weatherOn ? BarMetrics.weather : 0
        let pomodoroPart: CGFloat = pomodoroOn ? BarMetrics.pomodoro : 0
        let networkPart: CGFloat = BarMetrics.network
        let attentionPart: CGFloat = attentionOn ? 22 : 0
        let noticePart: CGFloat = noticeOn ? noticeWidth : 0
        return BarMetrics.hPadding
            + weatherPart
            + (weatherOn && (pomodoroOn || networkPart > 0 || attentionOn || noticeOn) ? BarMetrics.itemSpacing : 0)
            + pomodoroPart
            + (pomodoroOn && (networkPart > 0 || attentionOn || noticeOn) ? BarMetrics.itemSpacing : 0)
            + networkPart
            + (networkPart > 0 && (attentionOn || noticeOn) ? BarMetrics.itemSpacing : 0)
            + attentionPart
            + (attentionOn && noticeOn ? BarMetrics.itemSpacing : 0)
            + noticePart
    }
}

/// 收起态各组件的设计定宽与间距（真机尺寸，不随内容变——铆钉必须钉死）。
/// 视图与 MenuBarAvoidMonitor 共用。
enum BarMetrics {
    static let clock: CGFloat = 64
    static let music: CGFloat = 26
    static let weather: CGFloat = 56
    static let pomodoro: CGFloat = 52
    static let network: CGFloat = 46
    static let notification: CGFloat = 40
    static let itemSpacing: CGFloat = 8
    static let hPadding: CGFloat = 10
}

/// 收起态组件条：刘海左右两段。
struct CompactWidgetBarView: View {
    @ObservedObject var musicManager: MusicManager = .shared
    @ObservedObject var weatherManager: WeatherManager = .shared
    @ObservedObject var pomodoroManager: PomodoroManager = .shared
    @ObservedObject var networkManager: NetworkSpeedManager = .shared
    @ObservedObject var hub: NotificationHub = .shared
    @ObservedObject var avoid: MenuBarAvoidMonitor = .shared

    /// 组件条高度（收起态与硬件刘海齐平，无感嵌入）
    var height: CGFloat
    /// 物理刘海宽度（铆钉占位宽度）
    var notchWidth: CGFloat
    /// 所在屏幕（避让状态按屏查询；nil 按主屏语义——设置页预览用）
    var screenUUID: String? = nil

    // 下方 @Default 只为响应式服务：开关变化触发 body 重绘，
    // 快照的取值逻辑统一收在 WidgetBarActivity.current()。
    @Default(.enableWeather) private var enableWeather
    @Default(.enablePomodoro) private var enablePomodoro
    @Default(.widgetBarShowIdleFace) private var showIdleFace
    /// 「显示音乐」总闸（媒体设置）：关掉后音乐槽只剩空闲表情可显示
    @Default(.musicLiveActivityEnabled) private var showMusicUI
    @Default(.notificationsOnIsland) private var notificationsOnIsland

    var body: some View {
        // 快照从已观察的 manager 取——读它们的属性同时完成依赖注册
        let activity = WidgetBarActivity.current(
            music: musicManager, weather: weatherManager,
            pomodoro: pomodoroManager, hub: hub)
        let sides = avoid.collapsedSides(on: screenUUID)
        // 避让收起的侧翼按 0 宽参与铆钉计算，铆钉点永远钉在屏幕正中
        let leftSum = sides.left ? 0 : activity.leftWidth
        let rightSum = sides.right ? 0 : activity.rightWidth

        return HStack(spacing: 0) {
            if !sides.left {
                leftWing(activity)
            }

            // 铆钉：物理刘海占位，绝不排内容
            Color.clear.frame(width: notchWidth)
                .allowsHitTesting(false)

            if !sides.right {
                rightWing(activity)
            }
        }
        .frame(height: height)
        .background {
            // 黑带不参与命中：岛身「悬停/点击打开」依赖穿透
            backgroundpill.allowsHitTesting(false)
        }
        .overlay { bandDividers(activity, sides).allowsHitTesting(false) }
        .frame(width: leftSum + notchWidth + rightSum)
        // 铆钉式：占位区钉在窗口中心（窗口已按物理刘海中心锚定），
        // 带宽 = 左段+刘海+右段，随模块增减动态伸缩
        .offset(x: (rightSum - leftSum) / 2)
    }

    // MARK: - 两翼

    /// 左翼：整块区域可点——
    ///   放音乐时点封面 → 打开音乐 App；空闲时点时钟 → 打开时钟 App。
    /// 两翼不在刘海正上方，可交互不会挡「悬停打开岛身」（那个依赖的是
    /// 刘海占位区和黑带背景的穿透，两者仍显式禁命中）。
    @ViewBuilder private func leftWing(_ activity: WidgetBarActivity) -> some View {
        HStack(spacing: BarMetrics.itemSpacing) {
            clockBlock
            if activity.musicActive {
                musicBlock
            } else if activity.idleFaceOn {
                idleFaceBlock
            }
        }
        .padding(.leading, BarMetrics.hPadding)
        .frame(width: activity.leftWidth, alignment: .trailing)
        .contentShape(Rectangle())
        .onTapGesture {
            if activity.musicActive {
                Self.openApp("com.apple.Music") ?? Self.openApp("com.apple.Spotify")
            } else {
                Self.openClock()
            }
        }
        .help(activity.musicActive ? "Open Music" : "Open Clock")
    }

    /// 右翼：ZStack 分两层——
    ///   底层整块可点（打开天气 App）；通知槽位浮在上层，
    ///   点击优先打开未读最多的 App。
    @ViewBuilder private func rightWing(_ activity: WidgetBarActivity) -> some View {
        ZStack(alignment: .trailing) {
            HStack(spacing: BarMetrics.itemSpacing) {
                if activity.weatherOn {
                    if let snapshot = weatherManager.snapshot {
                        weatherBlock(snapshot)
                    } else if weatherManager.isLoading {
                        ProgressView()
                            .controlSize(.mini)
                    } else {
                        Image(systemName: "cloud.sun.fill")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(.gray)
                            .help(weatherManager.lastError ?? String(localized: "Weather unavailable"))
                    }
                }
                if activity.pomodoroOn { pomodoroBlock }
                // 网速恒在
                networkBlock
                if activity.attentionOn {
                    Image(systemName: "bell.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.orange)
                }
            }
            .padding(.trailing, BarMetrics.hPadding + (activity.noticeOn ? activity.noticeWidth + BarMetrics.itemSpacing : 0))
            .contentShape(Rectangle())
            .onTapGesture { Self.openWeather() }
            .help("Open Weather")
            .frame(width: activity.rightWidth, alignment: .leading)

            if activity.noticeOn {
                // 平铺块内部每个 App 都是独立按钮（点哪个开哪个），
                // 整块命中区撑满槽位高度
                notificationBlock
                    .padding(.trailing, BarMetrics.hPadding)
                    .frame(minHeight: height)
            }
        }
        .frame(width: activity.rightWidth, alignment: .leading)
    }

    // MARK: - 连续底带的分隔线

    /// 底带上的 1px 竖分隔线（Nook X / OpenNotch 的做法：一条连续底带，
    /// 每格之间一条白 .10 的竖线，而不是每格各自一块底）。
    /// 分隔线只落在模块之间的空档正中，不画进物理刘海占位区。
    private func bandDividers(_ activity: WidgetBarActivity, _ sides: MenuBarAvoidMonitor.CollapsedSides) -> some View {
        GeometryReader { geo in
            ZStack {
                ForEach(bandDividerOffsets(activity, sides), id: \.self) { offset in
                    Rectangle()
                        .fill(Color.white.opacity(0.10))
                        .frame(width: 1, height: 14)
                        .offset(x: offset)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .leading)
        }
        .allowsHitTesting(false)
    }

    /// 每条分隔线相对底带左沿的 x 位置。
    /// 按各模块的真实定宽累加（BarMetrics），不是等分——时钟 64 与音乐 26
    /// 差 2.5 倍，等分会画歪。收起的侧翼不参与（无翼即无分隔线）。
    private func bandDividerOffsets(_ activity: WidgetBarActivity, _ sides: MenuBarAvoidMonitor.CollapsedSides) -> [CGFloat] {
        var offsets: [CGFloat] = []
        let gapHalf = BarMetrics.itemSpacing / 2
        let leftSum = sides.left ? 0 : activity.leftWidth

        // 左段：时钟 ↔ 音乐槽
        // 只在真的在放音乐（封面块）时画分隔线；空闲表情是装饰性占位，
        // 在时钟和表情之间画一条线看起来像渲染瑕疵。
        if !sides.left, activity.musicActive {
            let clockEnd = BarMetrics.hPadding + BarMetrics.clock
            offsets.append(clockEnd + gapHalf - 0.5)
        }

        // 右段：逐个模块累加（相邻两模块都存在时才有间距）
        var x = leftSum + notchWidth
        var modules: [(width: CGFloat, gapBefore: Bool)] = []
        if !sides.right {
            if activity.weatherOn { modules.append((BarMetrics.weather, false)) }
            if activity.pomodoroOn { modules.append((BarMetrics.pomodoro, activity.weatherOn)) }
            modules.append((BarMetrics.network, activity.pomodoroOn))          // 网速恒在
            if activity.attentionOn { modules.append((22, true)) }
            if activity.noticeOn { modules.append((activity.noticeWidth, true)) }
        }

        for module in modules {
            if module.gapBefore {
                offsets.append(x + gapHalf - 0.5)
            }
            x += (module.gapBefore ? BarMetrics.itemSpacing : 0) + module.width
        }
        return offsets
    }

    private var backgroundpill: some View {
        // 与展开态同款形状：顶部沿屏幕边以内凹肩线过渡，底部圆角收尾
        NotchShape(topCornerRadius: 6, bottomCornerRadius: 10)
            .fill(Color.black.opacity(0.92))
    }

    // MARK: - 点击跳转

    /// 打开系统时钟（macOS 14+ 自带）；没有则回落日历。
    static func openClock() {
        openApp("com.apple.clock") ?? openApp("com.apple.iCal")
    }

    static func openWeather() {
        openApp("com.apple.weather")
    }

    @discardableResult
    private static func openApp(_ bundleID: String) -> Bool {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return false }
        NSWorkspace.shared.openApplication(at: url, configuration: .init())
        return true
    }

    // MARK: - 音乐块（封面 logo）

    private var musicBlock: some View {
        Image(nsImage: musicManager.albumArt)
            .resizable()
            .aspectRatio(1, contentMode: .fit)
            .frame(width: 26, height: 26)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }

    // MARK: - 空闲表情块（会眨眼的极简脸；音乐 logo 的空闲替身）

    private var idleFaceBlock: some View {
        BlinkingFaceView()
    }

    // MARK: - 时钟块（日期小字在上 + 时间大字在下）

    private var clockBlock: some View {
        // 自走时（1s 周期）：此前时钟靠网速 @Published 每 2s 的发布驱动重绘，
        // 网速采样挂门控后若停采，时钟会冻结在最后一绘的分钟
        TimelineView(.periodic(from: .now, by: 1)) { context in
            // 日期与时间相对居中（之前左对齐，两条线左缘参差）
            VStack(alignment: .center, spacing: 0) {
                Text(context.date.formatted(.dateTime.month().day().weekday()))
                    .font(.system(size: 8))
                    // 8pt 小字在 black.opacity(0.92) 上，gray(≈白0.5) 对比度不足
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
                Text(context.date.formatted(.dateTime.hour().minute()))
                    .font(.system(size: 15, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
        }
    }

    // MARK: - 天气块（图标 + 温度大字；位置小字定宽截断，不挤温度）

    private func weatherBlock(_ snapshot: WeatherSnapshot) -> some View {
        HStack(spacing: 5) {
            Image(systemName: snapshot.current.symbolName)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.white)
            VStack(alignment: .leading, spacing: 0) {
                if let name = snapshot.locationName {
                    Text(name)
                        .font(.system(size: 8))
                        .foregroundStyle(.white.opacity(0.6))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        // 定宽：地名长短不齐，不约束会把整块撑出右翼
                        // 固定宽度，把温度挤没了（温度是这块的主要信息）
                        .frame(width: 28, alignment: .leading)
                }
                Text("\(Int(snapshot.current.temperature.rounded()))°")
                    .font(.system(size: 15, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white)
                    .fixedSize()
            }
        }
        .frame(width: BarMetrics.weather, alignment: .leading)
    }

    // MARK: - 番茄钟块（阶段小字着色 + 倒计时大字）

    private var pomodoroBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 走 LocalizedStringKey 进目录（三元 String 字面量会退化为不查表）
            if pomodoroManager.phase == .working {
                Text("Focusing")
                    .font(.system(size: 8, weight: .medium))
                    .foregroundStyle(.orange)
            } else {
                Text("On break")
                    .font(.system(size: 8, weight: .medium))
                    .foregroundStyle(.green)
            }
            Text(pomodoroManager.remaining.formattedTimer)
                .font(.system(size: 15, weight: .semibold).monospacedDigit())
                .foregroundStyle(.white)
        }
    }

    // MARK: - 未读通知块（最右侧）

    /// 通知平铺块：每个未读 App 一个「图标 + 数字」，逐个并排
    /// （对标菜单栏状态项的排布）。**点击哪个 App 就打开哪个**——
    /// 点图标或数字都行，命中区含周围 2pt 余量。
    private var notificationBlock: some View {
        HStack(spacing: BarMetrics.itemSpacing) {
            ForEach(hub.items.prefix(5)) { item in
                Button {
                    hub.openApp(item.bundleID)
                } label: {
                    HStack(spacing: 3) {
                        if let icon = hub.icon(for: item.bundleID) {
                            Image(nsImage: icon)
                                .resizable()
                                .aspectRatio(1, contentMode: .fit)
                                .frame(width: 16, height: 16)
                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        } else {
                            Image(systemName: "bell.badge.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(.white.opacity(0.85))
                        }
                        Text(item.count > 99 ? "99+" : "\(item.count)")
                            .font(.system(size: 9, weight: .semibold).monospacedDigit())
                            .foregroundStyle(.white)
                            .fixedSize()
                    }
                    .padding(.horizontal, 2)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Open \(item.name.isEmpty ? item.bundleID : item.name)")
            }
            if hub.items.count > 5 {
                Text("+\(hub.items.count - 5)")
                    .font(.system(size: 9, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white)
            }
        }
    }

    // MARK: - 网速块（上下分割两行；数值定宽，避免把天气挤没）

    private var networkBlock: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 3) {
                Image(systemName: "arrow.down")
                    .font(.system(size: 7, weight: .bold))
                    .foregroundStyle(.green)
                Text(networkManager.downloadText)
                    .font(.system(size: 9, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            HStack(spacing: 3) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 7, weight: .bold))
                    .foregroundStyle(.blue)
                Text(networkManager.uploadText)
                    .font(.system(size: 9, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .frame(width: BarMetrics.network, alignment: .leading)
    }
}

/// 眨眼表情：3.4s 周期眨 0.24s。Task 驱动（约 0.6Hz 唤醒），
/// 替代原 TimelineView 0.1s 常驻轮询（10Hz）。
private struct BlinkingFaceView: View {
    @State private var blinking = false

    var body: some View {
        // 布局帧恒定（6×8），眨眼只做视觉变换：宽度参与布局的话，
        // 左段右对齐会把时钟向左顶 2pt，眨一次错位一次
        HStack(spacing: 5) {
            eye
            eye
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3.4))
                guard !Task.isCancelled else { break }
                withAnimation(.easeInOut(duration: 0.1)) { blinking = true }
                try? await Task.sleep(for: .milliseconds(240))
                withAnimation(.easeInOut(duration: 0.1)) { blinking = false }
            }
        }
    }

    /// 单只眼睛：固定 6×8 布局帧，眨眼用 scaleEffect 纵向压缩（不参与布局）。
    private var eye: some View {
        Capsule()
            .fill(Color.white.opacity(blinking ? 0.5 : 0.85))
            .frame(width: 6, height: 8)
            .scaleEffect(y: blinking ? 0.2 : 1, anchor: .center)
    }
}

// MARK: - 可见岛身宽度（供审批卡「和上面的刘海一样宽」对齐）

/// 收起态屏幕上真正可见的黑色岛身宽度：**左翼 + 物理刘海 + 右翼**。
///
/// 组件条启用且有内容时，它比物理刘海宽得多（时钟/天气/网速排在两翼），
/// 这就是用户眼里的「上面的刘海」。审批卡要跟它同宽，就必须用同一份
/// 快照与避让逻辑来算，而不是拿物理刘海宽度（185）了事。
/// 组件条没显示时，可见岛身回落到物理刘海宽度。
struct IslandBarMetrics {
    var width: CGFloat
    /// 相对窗口中心的水平位移。组件条把「刘海占位」钉在屏幕正中，
    /// 整条按 (右翼 − 左翼)/2 平移，所以视觉中心不等于窗口中心——
    /// 审批卡要跟它严丝合缝对齐，必须带上同样的位移。
    var offsetX: CGFloat
}

@MainActor
func collapsedIslandBarMetrics(screenUUID: String? = nil) -> IslandBarMetrics {
    let notch = getClosedNotchSize(screenUUID: screenUUID).width
    guard Defaults[.compactWidgetBar] else { return IslandBarMetrics(width: notch, offsetX: 0) }
    // 与 ContentView.widgetBarHasContent 同口径：无内容时组件条不渲染
    let music = MusicManager.shared.isPlaying || !MusicManager.shared.isPlayerIdle
    let weather = Defaults[.enableWeather] && WeatherManager.shared.snapshot != nil
    let pomodoro = Defaults[.enablePomodoro] && PomodoroManager.shared.isRunning
    guard music || weather || pomodoro else { return IslandBarMetrics(width: notch, offsetX: 0) }

    let activity = WidgetBarActivity.current()
    let sides = MenuBarAvoidMonitor.shared.collapsedSides(on: screenUUID)
    let left = sides.left ? 0 : activity.leftWidth
    let right = sides.right ? 0 : activity.rightWidth
    return IslandBarMetrics(width: left + notch + right, offsetX: (right - left) / 2)
}
