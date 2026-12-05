//
//  CompactWidgetBarView.swift
//  Islet · 效率卡片
//
//  收起态组件条（对标 Nook X）：
//  组件分列在物理刘海两侧——左簇（音乐+时钟）右缘贴刘海左沿，
//  右簇（天气/番茄钟/待办）左缘贴刘海右沿，中间刘海区留空。
//  物理刘海会遮挡屏幕中央的像素，所以内容绝不能画在刘海正上方。
//  空闲时无内容 → 不渲染，回落经典小药丸。
//

import SwiftUI
import Defaults

/// 收起态组件条：刘海左右两簇。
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

    /// 组件条高度（收起态由外层约束，略高于刘海）
    var height: CGFloat
    /// 物理刘海宽度（用于把两簇推到刘海两侧）
    var notchWidth: CGFloat

    /// 刘海半宽
    private var notchInset: CGFloat { notchWidth / 2 }

    private var musicActive: Bool {
        showMusic && (musicManager.isPlaying || !musicManager.isPlayerIdle)
    }
    private var hasLeftCluster: Bool {
        musicActive || showClock
    }
    private var hasRightCluster: Bool {
        (showWeather && enableWeather && weatherManager.snapshot != nil)
            || (showPomodoro && enablePomodoro && pomodoroManager.isRunning)
            || showNetwork
    }

    var body: some View {
        // 各组件宽度为设计定值，整条宽度 = 已开组件宽度之和 + 刘海占位，
        // 左右不均衡时用偏移补偿，保证刘海占位对准屏幕正中。
        let clockOn = showClock
        let musicOn = musicActive
        let weatherOn = showWeather && enableWeather && weatherManager.snapshot != nil
        let pomodoroOn = showPomodoro && enablePomodoro && pomodoroManager.isRunning
        let networkOn = showNetwork

        let leftSum = BarMetrics.hPadding
            + (clockOn ? BarMetrics.clock : 0)
            + (musicOn ? BarMetrics.itemSpacing + BarMetrics.music : 0)
        let rightSum = BarMetrics.hPadding
            + (weatherOn ? BarMetrics.weather + ((pomodoroOn || networkOn) ? BarMetrics.itemSpacing : 0) : 0)
            + (pomodoroOn ? BarMetrics.pomodoro + (networkOn ? BarMetrics.itemSpacing : 0) : 0)
            + (networkOn ? BarMetrics.network : 0)

        HStack(spacing: 0) {
            // 左段：日期时间 + 音乐
            HStack(spacing: BarMetrics.itemSpacing) {
                if clockOn { clockBlock }
                if musicOn { musicBlock }
            }
            .frame(width: leftSum - BarMetrics.hPadding, alignment: .trailing)
            .padding(.leading, BarMetrics.hPadding)

            // 物理刘海占位：这段像素被硬件遮挡（或显示为仿真刘海），不排内容
            Color.clear.frame(width: notchWidth)

            // 右段：天气 + 番茄钟 + 网速
            HStack(spacing: BarMetrics.itemSpacing) {
                if weatherOn {
                    if let snapshot = weatherManager.snapshot {
                        weatherBlock(snapshot)
                    }
                }
                if pomodoroOn { pomodoroBlock }
                if networkOn { networkBlock }
            }
            .frame(width: rightSum - BarMetrics.hPadding, alignment: .leading)
            .padding(.trailing, BarMetrics.hPadding)
        }
        .frame(height: height)
        .background(backgroundpill)
        .frame(width: leftSum + notchWidth + rightSum)
        .offset(x: (rightSum - leftSum) / 2)
    }

    /// 收起态各组件的设计定宽（整条宽度按开关动态求和）
    private enum BarMetrics {
        static let clock: CGFloat = 64
        static let music: CGFloat = 26
        static let weather: CGFloat = 60
        static let pomodoro: CGFloat = 52
        static let network: CGFloat = 44
        static let itemSpacing: CGFloat = 12
        static let hPadding: CGFloat = 12
    }

    private var backgroundpill: some View {
        // 与展开态同款形状：顶部沿屏幕边以内凹肩线过渡，底部圆角收尾
        NotchShape(topCornerRadius: 6, bottomCornerRadius: 10)
            .fill(Color.black.opacity(0.92))
    }

    // MARK: - 音乐块（封面 + 歌名/歌手）

    private var musicBlock: some View {
        // 收起态只显示封面 logo，信息展开再看
        Image(nsImage: musicManager.albumArt)
            .resizable()
            .aspectRatio(1, contentMode: .fit)
            .frame(width: 26, height: 26)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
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

    // MARK: - 天气块（图标 + 地名小字 + 温度大字）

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

    // MARK: - 网速块（↓下行 ↑上行）

    private var networkBlock: some View {
        // 上下分割：↓ 下行在上，↑ 上行在下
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

    // MARK: - 番茄钟块（阶段小字（着色）+ 倒计时大字）

    private var pomodoroBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(pomodoroManager.phase == .working ? "Focusing" : "On break")
                .font(.system(size: 8, weight: .medium))
                .foregroundStyle(pomodoroManager.phase == .working ? .orange : .green)
            Text(pomodoroManager.remaining.formattedTimer)
                .font(.system(size: 15, weight: .semibold).monospacedDigit())
                .foregroundStyle(.white)
        }
    }
}
