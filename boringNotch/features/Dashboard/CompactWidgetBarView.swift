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

    @Default(.enableWeather) private var enableWeather
    @Default(.enablePomodoro) private var enablePomodoro
    @Default(.widgetBarShowClock) private var showClock
    @Default(.widgetBarShowMusic) private var showMusic
    @Default(.widgetBarShowWeather) private var showWeather
    @Default(.widgetBarShowPomodoro) private var showPomodoro
    @Default(.widgetBarShowNetwork) private var showNetwork

    /// 组件条高度（收起态与硬件刘海齐平，无感嵌入）
    var height: CGFloat
    /// 物理刘海宽度（铆钉占位宽度）
    var notchWidth: CGFloat

    private var musicActive: Bool {
        showMusic && (musicManager.isPlaying || !musicManager.isPlayerIdle)
    }
    private var weatherOn: Bool {
        showWeather && enableWeather && weatherManager.snapshot != nil
    }
    private var pomodoroOn: Bool {
        showPomodoro && enablePomodoro && pomodoroManager.isRunning
    }
    private var networkOn: Bool { showNetwork }
    private var attentionOn: Bool { pomodoroManager.awaitingAttention }
    private var hasLeftCluster: Bool {
        musicActive || showClock
    }
    private var hasRightCluster: Bool {
        weatherOn || pomodoroOn || networkOn || attentionOn
    }

    var body: some View {
        let clockOn = showClock
        let musicOn = musicActive
        let attentionOn = attentionOnFlag

        // 左右段宽度求和（含内边距与项间距）；表情/专辑logo 槽位恒定 26pt
        let leftSum = BarMetrics.hPadding
            + (clockOn ? BarMetrics.clock : 0)
            + ((clockOn || musicOn) ? BarMetrics.itemSpacing + BarMetrics.music : 0)
        let weatherPart: CGFloat = weatherOn ? BarMetrics.weather : 0
        let pomodoroPart: CGFloat = pomodoroOn ? BarMetrics.pomodoro : 0
        let networkPart: CGFloat = networkOn ? BarMetrics.network : 0
        let attentionPart: CGFloat = attentionOn ? 22 : 0
        let rightSum = BarMetrics.hPadding
            + weatherPart
            + (weatherOn && (pomodoroOn || networkOn || attentionOn) ? BarMetrics.itemSpacing : 0)
            + pomodoroPart
            + (pomodoroOn && (networkOn || attentionOn) ? BarMetrics.itemSpacing : 0)
            + networkPart
            + (networkOn && attentionOn ? BarMetrics.itemSpacing : 0)
            + attentionPart

        return HStack(spacing: 0) {
            // 左段：日期时间 + 音乐logo/空闲表情（右缘贴刘海左沿，无缝）
            HStack(spacing: BarMetrics.itemSpacing) {
                if clockOn { clockBlock }
                if musicOn { musicBlock } else { idleFaceBlock }
            }
            .padding(.leading, BarMetrics.hPadding)
            .frame(width: leftSum, alignment: .trailing)

            // 铆钉：物理刘海占位，居中钉在屏幕正中，绝不排内容
            Color.clear.frame(width: notchWidth)

            // 右段：天气 + 番茄钟 + 网速 + 提醒角标（左缘贴刘海右沿，无缝）
            HStack(spacing: BarMetrics.itemSpacing) {
                if weatherOn {
                    if let snapshot = weatherManager.snapshot {
                        weatherBlock(snapshot)
                    }
                }
                if pomodoroOn { pomodoroBlock }
                if networkOn { networkBlock }
                if attentionOn {
                    Image(systemName: "bell.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.orange)
                }
            }
            .padding(.trailing, BarMetrics.hPadding)
            .frame(width: rightSum, alignment: .leading)
        }
        .frame(height: height)
        .background(backgroundpill)
        .frame(width: leftSum + notchWidth + rightSum)
        // 左右段宽度不等时整体平移，使铆钉（刘海占位）对准屏幕正中
        .offset(x: (rightSum - leftSum) / 2)
    }

    private var attentionOnFlag: Bool { pomodoroManager.awaitingAttention }

    private var backgroundpill: some View {
        // 与展开态同款形状：顶部沿屏幕边以内凹肩线过渡，底部圆角收尾
        NotchShape(topCornerRadius: 6, bottomCornerRadius: 10)
            .fill(Color.black.opacity(0.92))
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
        TimelineView(.periodic(from: .now, by: 0.1)) { context in
            let phase = context.date.timeIntervalSinceReferenceDate
                .truncatingRemainder(dividingBy: 3.4)
            let blinking = phase < 0.24
            HStack(spacing: 5) {
                Capsule()
                    .fill(Color.white.opacity(blinking ? 0.5 : 0.85))
                    .frame(width: blinking ? 7 : 6, height: blinking ? 1.5 : 8)
                Capsule()
                    .fill(Color.white.opacity(blinking ? 0.5 : 0.85))
                    .frame(width: blinking ? 7 : 6, height: blinking ? 1.5 : 8)
            }
            .frame(width: 26, height: 26)
            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 6))
            .animation(.easeInOut(duration: 0.12), value: blinking)
        }
    }

    // MARK: - 时钟块（日期小字在上 + 时间大字在下）

    private var clockBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(Date().formatted(.dateTime.month().day().weekday()))
                .font(.system(size: 8))
                .foregroundStyle(.gray)
                .lineLimit(1)
            Text(Date().formatted(.dateTime.hour().minute()))
                .font(.system(size: 15, weight: .semibold).monospacedDigit())
                .foregroundStyle(.white)
                .lineLimit(1)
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
                        .foregroundStyle(.gray)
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
            Text(pomodoroManager.phase == .working ? "专注中" : "休息中")
                .font(.system(size: 8, weight: .medium))
                .foregroundStyle(pomodoroManager.phase == .working ? .orange : .green)
            Text(pomodoroManager.remaining.formattedTimer)
                .font(.system(size: 15, weight: .semibold).monospacedDigit())
                .foregroundStyle(.white)
        }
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
        static let weather: CGFloat = 60
        static let pomodoro: CGFloat = 52
        static let network: CGFloat = 44
        static let itemSpacing: CGFloat = 12
        static let hPadding: CGFloat = 12
    }
}
