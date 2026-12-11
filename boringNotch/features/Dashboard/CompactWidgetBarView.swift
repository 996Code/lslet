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

import SwiftUI
import Defaults

/// 收起态组件条：刘海左右两段。
struct CompactWidgetBarView: View {
    @ObservedObject var musicManager: MusicManager = .shared
    @ObservedObject var weatherManager: WeatherManager = .shared
    @ObservedObject var pomodoroManager: PomodoroManager = .shared
    @ObservedObject var networkManager: NetworkSpeedManager = .shared
    @ObservedObject var hub: NotificationHub = .shared

    @Default(.enableWeather) private var enableWeather
    @Default(.enablePomodoro) private var enablePomodoro
    @Default(.widgetBarShowIdleFace) private var showIdleFace
    /// 「显示音乐」总闸（媒体设置）：关掉后音乐槽只剩空闲表情可显示
    @Default(.musicLiveActivityEnabled) private var showMusicUI
    @Default(.notificationsOnIsland) private var notificationsOnIsland

    /// 组件条高度（收起态与硬件刘海齐平，无感嵌入）
    var height: CGFloat
    /// 物理刘海宽度（铆钉占位宽度）
    var notchWidth: CGFloat

    private var musicActive: Bool {
        showMusicUI && (musicManager.isPlaying || !musicManager.isPlayerIdle)
    }
    private var weatherOn: Bool {
        // 天气块直接跟随「天气」模块开关（编排开关已移除）；
        // 加载中/失败也占位：此前失败即从右翼静默消失，用户无从分辨
        enableWeather
            && (weatherManager.snapshot != nil || weatherManager.isLoading || weatherManager.lastError != nil)
    }
    private var pomodoroOn: Bool {
        enablePomodoro && pomodoroManager.isRunning
    }
    private var networkOn: Bool { true }

    /// 组件条各段的定宽与总宽（真机尺寸，不随内容变——铆钉必须钉死）。
    /// 音乐槽（封面/表情）关掉时间距一并收回，左段才真正缩窄。
    private var leftSectionWidth: CGFloat {
        BarMetrics.hPadding + BarMetrics.clock
            + (musicSlotOn ? BarMetrics.itemSpacing + BarMetrics.music : 0)
    }

    private var rightSectionWidth: CGFloat {
        let weatherPart: CGFloat = weatherOn ? BarMetrics.weather : 0
        let pomodoroPart: CGFloat = pomodoroOn ? BarMetrics.pomodoro : 0
        let networkPart: CGFloat = networkOn ? BarMetrics.network : 0
        let attentionOn = pomodoroManager.awaitingAttention
        let attentionPart: CGFloat = attentionOn ? 22 : 0
        let noticeOn = notificationOn
        let noticePart: CGFloat = noticeOn ? notificationFlatWidth : 0
        return BarMetrics.hPadding
            + weatherPart
            + (weatherOn && (pomodoroOn || networkOn || attentionOn || noticeOn) ? BarMetrics.itemSpacing : 0)
            + pomodoroPart
            + (pomodoroOn && (networkOn || attentionOn || noticeOn) ? BarMetrics.itemSpacing : 0)
            + networkPart
            + (networkOn && (attentionOn || noticeOn) ? BarMetrics.itemSpacing : 0)
            + attentionPart
            + (attentionOn && noticeOn ? BarMetrics.itemSpacing : 0)
            + noticePart
    }

    /// 通知平铺宽度：每个未读 App 一个「图标 + 数字」，逐个并排（对标
    /// 菜单栏的状态项排布，而不是聚合成一个铃铛）。最多平铺 5 个，超出加 "+N"。
    private var notificationFlatWidth: CGFloat {
        let shown = hub.items.prefix(5)
        var width: CGFloat = 0
        for item in shown {
            let digits = item.count > 99 ? 3 : (item.count > 9 ? 2 : 1)
            width += 16 + 3 + CGFloat(digits) * 6
        }
        width += CGFloat(max(shown.count - 1, 0)) * BarMetrics.itemSpacing
        if hub.items.count > 5 {
            width += BarMetrics.itemSpacing + 14
        }
        return width
    }

    /// 通知槽是否占位：开关开 + 有未读。
    private var notificationOn: Bool {
        notificationsOnIsland && hub.hasUnread
    }

    /// 音乐槽是否占位（播放中，或空闲表情开关开着）。
    private var musicSlotOn: Bool {
        musicActive || showIdleFace
    }

    var body: some View {
        // 时钟常驻（无开关）；音乐槽=封面（播放中）或空闲表情（表情开关开）
        let musicOn = musicActive
        let faceOn = showIdleFace
        let leftSum = leftSectionWidth
        let rightSum = rightSectionWidth

        return HStack(spacing: 0) {
            // 左翼：整块区域可点——
            //   放音乐时点封面 → 打开音乐 App；空闲时点时钟 → 打开时钟 App。
            // 两翼不在刘海正上方，可交互不会挡「悬停打开岛身」（那个依赖的是
            // 刘海占位区和黑带背景的穿透，两者仍显式禁命中）。
            HStack(spacing: BarMetrics.itemSpacing) {
                clockBlock
                if musicOn { musicBlock } else if faceOn { idleFaceBlock }
            }
            .padding(.leading, BarMetrics.hPadding)
            .frame(width: leftSum, alignment: .trailing)
            .contentShape(Rectangle())
            .onTapGesture {
                if musicOn {
                    Self.openApp("com.apple.Music") ?? Self.openApp("com.apple.Spotify")
                } else {
                    Self.openClock()
                }
            }
            .help(musicOn ? "Open Music" : "Open Clock")

            // 铆钉：物理刘海占位，绝不排内容
            Color.clear.frame(width: notchWidth)
                .allowsHitTesting(false)

            // 右翼：ZStack 分两层——
            //   底层整块可点（打开天气 App）；通知槽位浮在上层，
            //   点击优先打开未读最多的 App。
            ZStack(alignment: .trailing) {
                HStack(spacing: BarMetrics.itemSpacing) {
                    if weatherOn {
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
                    if pomodoroOn { pomodoroBlock }
                    if networkOn { networkBlock }
                    if pomodoroManager.awaitingAttention {
                        Image(systemName: "bell.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(.orange)
                    }
                }
                .padding(.trailing, BarMetrics.hPadding + (notificationOn ? notificationFlatWidth + BarMetrics.itemSpacing : 0))
                .contentShape(Rectangle())
                .onTapGesture { Self.openWeather() }
                .help("Open Weather")
                .frame(width: rightSum, alignment: .leading)

                if notificationOn {
                    notificationBlock
                        .padding(.trailing, BarMetrics.hPadding)
                        // 命中区撑满整条高度（32pt）：不用精确点到图标
                        .frame(minHeight: height)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if let latest = hub.items.max(by: { $0.count < $1.count }) {
                                hub.openApp(latest.bundleID)
                            }
                        }
                        .help(tooltip)
                }
            }
            .frame(width: rightSum, alignment: .leading)
        }
        .frame(height: height)
        .background {
            // 黑带不参与命中：岛身「悬停/点击打开」依赖穿透
            backgroundpill.allowsHitTesting(false)
        }
        .overlay { bandDividers.allowsHitTesting(false) }
        .frame(width: leftSum + notchWidth + rightSum)
        // 铆钉式：占位区钉在窗口中心（窗口已按物理刘海中心锚定），
        // 带宽 = 左段+刘海+右段，随模块增减动态伸缩
        .offset(x: (rightSum - leftSum) / 2)
    }

    // MARK: - 连续底带的分隔线

    /// 底带上的 1px 竖分隔线（Nook X / OpenNotch 的做法：一条连续底带，
    /// 每格之间一条白 .10 的竖线，而不是每格各自一块底）。
    /// 分隔线只落在模块之间的空档正中，不画进物理刘海占位区。
    private var bandDividers: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(bandDividerOffsets, id: \.self) { offset in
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
    /// 差 2.5 倍，等分会画歪。
    private var bandDividerOffsets: [CGFloat] {
        var offsets: [CGFloat] = []
        let gapHalf = BarMetrics.itemSpacing / 2

        // 左段：时钟 ↔ 音乐槽
        // 只在真的在放音乐（封面块）时画分隔线；空闲表情是装饰性占位，
        // 在时钟和表情之间画一条线看起来像渲染瑕疵。
        if musicActive {
            let clockEnd = BarMetrics.hPadding + BarMetrics.clock
            offsets.append(clockEnd + gapHalf - 0.5)
        }

        // 右段：逐个模块累加（相邻两模块都存在时才有间距）
        var x = leftSectionWidth + notchWidth
        var modules: [(width: CGFloat, gapBefore: Bool)] = []
        if weatherOn { modules.append((BarMetrics.weather, false)) }
        if pomodoroOn { modules.append((BarMetrics.pomodoro, weatherOn)) }
        if networkOn { modules.append((BarMetrics.network, pomodoroOn)) }
        if pomodoroManager.awaitingAttention { modules.append((22, networkOn)) }
        if notificationOn {
            modules.append((notificationFlatWidth, networkOn || pomodoroManager.awaitingAttention))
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

    // MARK: - 天气块（图标 + 温度大字 + 位置小字）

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
                }
                Text("\(Int(snapshot.current.temperature.rounded()))°")
                    .font(.system(size: 15, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white)
            }
        }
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
    /// （对标菜单栏状态项的排布）。整块可点，打开未读最多的 App。
    private var notificationBlock: some View {
        HStack(spacing: BarMetrics.itemSpacing) {
            ForEach(hub.items.prefix(5)) { item in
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
            }
            if hub.items.count > 5 {
                Text("+\(hub.items.count - 5)")
                    .font(.system(size: 9, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white)
            }
        }
        .help(tooltip)
    }

    /// 悬停提示：按未读数列出各 App。
    private var tooltip: String {
        hub.items.map { "\($0.name.isEmpty ? $0.bundleID : $0.name) \($0.count)" }
            .joined(separator: " · ")
    }

    // MARK: - 网速块（上下分割两行）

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
            }
            HStack(spacing: 3) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 7, weight: .bold))
                    .foregroundStyle(.blue)
                Text(networkManager.uploadText)
                    .font(.system(size: 9, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
        }
    }

    /// 收起态各组件的设计定宽与间距
    private enum BarMetrics {
        static let clock: CGFloat = 64
        static let music: CGFloat = 26
        static let weather: CGFloat = 54
        static let pomodoro: CGFloat = 52
        static let network: CGFloat = 42
        static let notification: CGFloat = 40
        static let itemSpacing: CGFloat = 8
        static let hPadding: CGFloat = 10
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
