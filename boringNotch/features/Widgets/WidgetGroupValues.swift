//
//  WidgetGroupValues.swift
//  Islet · 组件分组
//
//  把「指标 id」翻译成「此刻的真实读数」。取值口径与真机现有卡片一致：
//  设备卡读 DeviceManager 快照，网速读 NetworkSpeedManager，天气读
//  WeatherManager 快照，番茄钟读 PomodoroManager，音乐读 MusicManager，
//  日历读 CalendarManager。
//
//  采样有代价（CPU/IORegistry/SMC 每 2s 一次），因此**按需采样**：
//  只有当某个分组真的被启用、且其指标被勾选时，才启动对应的采样器。
//

import SwiftUI
import Defaults

// MARK: - 读数

/// 一条读数：文本 + 可选的占用率（0…1，用于迷你条）。
struct WidgetReading: Equatable {
    var text: String
    /// 占用率 0…1；nil 表示这条读数不带比例条。
    var fraction: Double?

    init(_ text: String, fraction: Double? = nil) {
        self.text = text
        self.fraction = fraction
    }
}

// MARK: - 存储

/// 组件分组的勾选状态读写。
enum WidgetGroupStore {
    /// 分组是否启用（缺省全启用）。
    static func isEnabled(_ group: WidgetGroupID) -> Bool {
        let map = Defaults[.widgetGroupsEnabled]
        return map[group.rawValue] ?? true
    }

    static func setEnabled(_ group: WidgetGroupID, _ enabled: Bool) {
        var map = Defaults[.widgetGroupsEnabled]
        map[group.rawValue] = enabled
        Defaults[.widgetGroupsEnabled] = map
    }

    /// 分组勾选的指标（缺省用该分组的默认项）。
    static func metrics(for group: WidgetGroupID) -> [WidgetMetricID] {
        let map = Defaults[.widgetGroupMetrics]
        if let raw = map[group.rawValue] {
            let ids = raw.compactMap { WidgetMetricID(rawValue: $0) }
                .filter { $0.group == group }
            // 存了空数组 = 用户全部取消，尊重之；存的是无效值 = 回落到默认
            return raw.isEmpty ? [] : ids.isEmpty ? WidgetMetricID.defaults(for: group) : ids
        }
        return WidgetMetricID.defaults(for: group)
    }

    static func setMetrics(_ group: WidgetGroupID, _ metrics: [WidgetMetricID]) {
        var map = Defaults[.widgetGroupMetrics]
        map[group.rawValue] = metrics.map(\.rawValue)
        Defaults[.widgetGroupMetrics] = map
    }

    /// 勾选一项（上限 4 项——卡净高 98pt 只装得下 4 行读数）。
    static let metricLimit = 4

    static func toggle(_ metric: WidgetMetricID, in group: WidgetGroupID) {
        var current = metrics(for: group)
        if let index = current.firstIndex(of: metric) {
            current.remove(at: index)
        } else {
            guard current.count < metricLimit else { return }
            // 新勾的排在末尾——显示顺序由「编辑器里的 ↑↓」决定，不按
            // 自然顺序重排（用户要的是可配置的显示顺序）
            current.append(metric)
        }
        setMetrics(group, current)
    }

    /// 上移/下移一条读数（编辑器的 ↑↓ 按钮）。offset 为 -1 上移、+1 下移。
    static func move(_ metric: WidgetMetricID, in group: WidgetGroupID, offset: Int) {
        var current = metrics(for: group)
        guard let index = current.firstIndex(of: metric) else { return }
        let target = index + offset
        guard current.indices.contains(target) else { return }
        current.swapAt(index, target)
        setMetrics(group, current)
    }
}

// MARK: - 取值

/// 各指标此刻的真实读数。
@MainActor
enum WidgetGroupValues {
    /// 取某个分组里被勾选的那些读数。
    static func readings(for group: WidgetGroupID) -> [(WidgetMetricID, WidgetReading)] {
        metrics(for: group).compactMap { metric in
            guard let reading = reading(for: metric) else { return nil }
            return (metric, reading)
        }
    }

    private static func metrics(for group: WidgetGroupID) -> [WidgetMetricID] {
        WidgetGroupStore.metrics(for: group)
    }

    private static func reading(for metric: WidgetMetricID) -> WidgetReading? {
        switch metric {
        // MARK: 设备
        case .cpu:
            let value = DeviceManager.shared.snapshot.cpuUsage
            return WidgetReading("\(Int(value.rounded()))%", fraction: min(value / 100, 1))
        case .memory:
            let snapshot = DeviceManager.shared.snapshot
            return WidgetReading(
                "\(formatBytes(snapshot.memoryUsed))/\(formatBytes(snapshot.memoryTotal))",
                fraction: snapshot.memoryFraction
            )
        case .gpu:
            guard let value = DeviceManager.shared.snapshot.gpuUsage else { return WidgetReading("—") }
            return WidgetReading("\(Int(value.rounded()))%", fraction: min(value / 100, 1))
        case .disk:
            let snapshot = DeviceManager.shared.snapshot
            return WidgetReading(
                "\(formatBytes(snapshot.diskUsed))/\(formatBytes(snapshot.diskTotal))",
                fraction: snapshot.diskFraction
            )
        case .battery:
            let level = BatteryStatusViewModel.shared.levelBattery
            guard level.isFinite, level > 0 else { return WidgetReading("—") }
            return WidgetReading("\(Int(level.rounded()))%", fraction: min(Double(level) / 100, 1))
        case .localIP:
            let ip = NetworkSpeedManager.shared.localIP
            return WidgetReading(ip.isEmpty ? "—" : ip)
        case .traffic:
            let manager = NetworkSpeedManager.shared
            return WidgetReading(
                "\(formatBytes(Double(manager.totalDownload)))/\(formatBytes(Double(manager.totalUpload)))"
            )

        // MARK: 天气
        case .temperature:
            guard let snapshot = WeatherManager.shared.snapshot else { return WidgetReading("—") }
            return WidgetReading("\(Int(snapshot.current.temperature.rounded()))°")
        case .apparent:
            guard let value = WeatherManager.shared.snapshot?.current.apparentTemperature else {
                return WidgetReading("—")
            }
            return WidgetReading("\(Int(value.rounded()))°")
        case .humidity:
            guard let value = WeatherManager.shared.snapshot?.current.humidity else { return WidgetReading("—") }
            return WidgetReading("\(value)%", fraction: min(Double(value) / 100, 1))
        case .precipitation:
            guard let value = WeatherManager.shared.snapshot?.daily.first?.precipitationProbability else {
                return WidgetReading("—")
            }
            return WidgetReading("\(value)%", fraction: min(Double(value) / 100, 1))
        case .pressure:
            guard let value = WeatherManager.shared.snapshot?.current.pressure else { return WidgetReading("—") }
            return WidgetReading(String(format: "%.1f", value))
        case .aqi:
            guard let value = WeatherManager.shared.snapshot?.aqi else { return WidgetReading("—") }
            // 欧洲 AQI 0~100+，>150 已严重污染；比例条封顶 150
            return WidgetReading("\(Int(value.rounded()))", fraction: min(value / 150, 1))
        case .uvIndex:
            guard let value = WeatherManager.shared.snapshot?.daily.first?.uvIndexMax else {
                return WidgetReading("—")
            }
            return WidgetReading(String(format: "%.1f", value), fraction: min(value / 11, 1))
        case .sunrise:
            guard let date = WeatherManager.shared.snapshot?.daily.first?.sunrise else { return WidgetReading("—") }
            return WidgetReading(date.formatted(.dateTime.hour().minute()))
        case .sunset:
            guard let date = WeatherManager.shared.snapshot?.daily.first?.sunset else { return WidgetReading("—") }
            return WidgetReading(date.formatted(.dateTime.hour().minute()))
        case .visibility:
            guard let meters = WeatherManager.shared.snapshot?.visibility else { return WidgetReading("—") }
            return WidgetReading(String(format: "%.1fkm", meters / 1000))
        case .windSpeed:
            guard let value = WeatherManager.shared.snapshot?.current.windSpeed else { return WidgetReading("—") }
            return WidgetReading(String(format: "%.1f", value))

        // MARK: 网络
        case .download:
            return WidgetReading(NetworkSpeedManager.shared.downloadText)
        case .upload:
            return WidgetReading(NetworkSpeedManager.shared.uploadText)
        case .dailyTraffic:
            let manager = NetworkSpeedManager.shared
            return WidgetReading(formatBytes(Double(manager.totalDownload)))

        // MARK: 番茄钟
        case .remaining:
            return WidgetReading(PomodoroManager.shared.remaining.formattedTimer)
        case .phase:
            return WidgetReading(PomodoroManager.shared.phase.displayName)
        case .round:
            let manager = PomodoroManager.shared
            return WidgetReading("\(manager.completedToday) / \(manager.workDuration)")
        case .pomodoroTotal:
            return WidgetReading("\(Defaults[.pomodoroCompletedToday])")

        // MARK: 音乐
        case .songTitle:
            let title = MusicManager.shared.songTitle
            return WidgetReading(title.isEmpty ? "—" : title)
        case .artist:
            let artist = MusicManager.shared.artistName
            return WidgetReading(artist.isEmpty ? "—" : artist)
        case .album:
            let album = MusicManager.shared.album
            return WidgetReading(album.isEmpty ? "—" : album)
        case .progress:
            let manager = MusicManager.shared
            guard manager.songDuration > 0 else { return WidgetReading("0:00") }
            let elapsed = manager.estimatedPlaybackPosition()
            return WidgetReading(
                "\(formatTime(elapsed)) / \(formatTime(manager.songDuration))",
                fraction: min(elapsed / manager.songDuration, 1)
            )

        // MARK: 日历
        case .todayEvents:
            return WidgetReading("\(todayEventCount)")
        case .nextEvent:
            guard let next = nextEventTitle else { return WidgetReading("—") }
            return WidgetReading(next)
        case .weekEvents:
            return WidgetReading("\(weekEventCount)")
        }
    }

    // MARK: 辅助

    private static var todayEventCount: Int {
        let calendar = Calendar.current
        return CalendarManager.shared.events.filter { calendar.isDateInToday($0.start) }.count
    }

    private static var weekEventCount: Int {
        let calendar = Calendar.current
        guard let interval = calendar.dateInterval(of: .weekOfYear, for: Date()) else { return 0 }
        return CalendarManager.shared.events.filter { interval.contains($0.start) }.count
    }

    private static var nextEventTitle: String? {
        let calendar = Calendar.current
        let now = Date()
        let next = CalendarManager.shared.events
            .filter { $0.start >= now }
            .sorted { $0.start < $1.start }
            .first
        guard let next else { return nil }
        let time = next.start.formatted(.dateTime.hour().minute())
        return "\(time) \(next.title)"
    }

    /// 字节格式化（与真机 DeviceCardView 一致：GB/T 两档）。
    static func formatBytes(_ bytes: Double) -> String {
        let gb = bytes / 1_073_741_824
        if gb >= 1024 { return String(format: "%.2fT", gb / 1024) }
        if gb >= 100 { return String(format: "%.0fG", gb) }
        return String(format: "%.1fG", gb)
    }

    private static func formatTime(_ seconds: TimeInterval) -> String {
        let total = Int(max(0, seconds.rounded()))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
