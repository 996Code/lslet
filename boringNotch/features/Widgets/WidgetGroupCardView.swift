//
//  WidgetGroupCardView.swift
//  Islet · 组件分组
//
//  组合卡：一张卡 = 一个主题（设备 / 天气 / 网络 / 番茄钟 / 音乐 / 日历），
//  卡内多行读数。行结构对齐真机 DeviceCardView.usageRow：
//  图标 13 + 标签列 52 + 迷你条 3 + 数值，行高 17。
//
//  为什么是组合卡而不是每条读数一张卡：4 条读数拆成 4 张独立卡要 344px，
//  合成一张卡只要 114px——同一块地方能塞的读数多 3 倍。
//

import SwiftUI
import Defaults

// MARK: - 岛上的深色底版本

/// 组合卡的深色版本：画在岛身的黑色底上，文字反白。
/// 与设置窗里的浅色版同一套排版，只换配色。
/// 行高 15 + 行距 4 + 头 16：4 行读数 + 头 = 92pt，恰好装进看板行的 98pt 净高。
///
/// 窄卡自适应：卡宽不足时自动退到「无比例条」的窄行，
/// 数值列优先（layoutPriority），避免「图标+标签+条」把数值挤成省略号。
struct WidgetGroupCardDarkView: View {
    let group: WidgetGroupID
    var meta: String?
    var readings: [(WidgetMetricID, WidgetReading)] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: IsletSpacing.s) {
                Image(systemName: group.icon)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.67))
                    .frame(width: 16, height: 16)
                Text(group.title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                if let meta {
                    Text(meta)
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.5))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }

            ForEach(readings, id: \.0) { metric, reading in
                ViewThatFits(in: .horizontal) {
                    wideRow(metric: metric, reading: reading)
                    narrowRow(metric: metric, reading: reading)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 宽卡行：图标 + 标签 + 固定宽比例条 + 数值。
    @ViewBuilder
    private func wideRow(metric: WidgetMetricID, reading: WidgetReading) -> some View {
        HStack(spacing: IsletSpacing.s) {
            Image(systemName: metric.icon)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(iconColor(metric, reading))
                .frame(width: 12)
            Text(metric.label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.55))
                .frame(width: 46, alignment: .leading)
                .lineLimit(1)
            if let fraction = reading.fraction {
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.14))
                    Capsule().fill(barColor(metric, fraction))
                        .frame(width: max(2, (40 - 4) * min(max(fraction, 0), 1)))
                }
                .frame(width: 40, height: 3)
            }
            Text(reading.text)
                .font(.system(size: 10, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.8))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .frame(height: 15)
    }

    /// 窄卡行：不画条。
    @ViewBuilder
    private func narrowRow(metric: WidgetMetricID, reading: WidgetReading) -> some View {
        HStack(spacing: IsletSpacing.s) {
            Image(systemName: metric.icon)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(iconColor(metric, reading))
                .frame(width: 12)
            Text(metric.label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.55))
                .frame(width: 46, alignment: .leading)
                .lineLimit(1)
            Text(shortValue(reading.text))
                .font(.system(size: 10, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.8))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .frame(height: 15)
    }

    /// 窄卡短数值："28.5G/128G" → "28.5G"（宽度不够时不显示分母）。
    private func shortValue(_ text: String) -> String {
        guard let slash = text.firstIndex(of: "/") else { return text }
        return String(text[text.startIndex..<slash])
    }

    /// 阈值告警色只给占用率语义的指标；天气类永远中性白。
    private func barColor(_ metric: WidgetMetricID, _ fraction: Double) -> Color {
        guard metric.isUsageMetric else { return .white.opacity(0.7) }
        if fraction >= 0.9 { return .isletStatusCritical }
        if fraction >= 0.8 { return .isletStatusWarning }
        return .white.opacity(0.7)
    }

    private func iconColor(_ metric: WidgetMetricID, _ reading: WidgetReading) -> Color {
        guard let fraction = reading.fraction else { return .white.opacity(0.55) }
        guard metric.isUsageMetric else { return .white.opacity(0.55) }
        if fraction >= 0.9 { return .isletStatusCritical }
        if fraction >= 0.8 { return .isletStatusWarning }
        return .white.opacity(0.55)
    }
}

// MARK: - 岛上宿主

/// 岛上分组卡的宿主：观察数据源让读数动起来，并在卡片可见时启停采样器。
/// 设备/天气/番茄钟/音乐/日历都从「组件库」的勾选取读数——设置页预览与
/// 真机渲染同一套（所见即所得）。
struct WidgetGroupCardHost: View {
    let group: WidgetGroupID

    @ObservedObject private var deviceManager = DeviceManager.shared
    @ObservedObject private var networkManager = NetworkSpeedManager.shared
    @ObservedObject private var batteryModel = BatteryStatusViewModel.shared
    @ObservedObject private var weatherManager = WeatherManager.shared
    @ObservedObject private var pomodoroManager = PomodoroManager.shared
    @ObservedObject private var musicManager = MusicManager.shared
    @ObservedObject private var calendarManager = CalendarManager.shared
    /// 勾选变化时刷新卡内读数
    @Default(.widgetGroupMetrics) private var metricMap

    /// 卡片头右侧的摘要（GPU 型号 / 地点 / 阶段 / 歌名）。
    private var meta: String? {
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

    var body: some View {
        WidgetGroupCardDarkView(
            group: group,
            meta: meta,
            readings: WidgetGroupValues.readings(for: group)
        )
        .onAppear { setSamplers(active: true) }
        .onDisappear { setSamplers(active: false) }
    }

    /// 采样有代价（CPU/IORegistry/SMC），只在卡真的可见时开。
    /// 网速采样在 manager 里按组件条可见性 + 组件库勾选统一门控。
    private func setSamplers(active: Bool) {
        guard group == .device else { return }
        DeviceManager.shared.setConsumer("island-device", active: active)
    }
}
