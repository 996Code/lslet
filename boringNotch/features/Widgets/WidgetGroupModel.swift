//
//  WidgetGroupModel.swift
//  Islet · 组件分组
//
//  一个组件 = 一个主题分组（设备 / 天气 / 网络 / 番茄钟 / 音乐 / 日历），
//  组内显示哪几项由用户勾选。这与真机现有的「设备卡固定一格、里面列
//  CPU/内存/磁盘/网络」的做法一致——组合卡比每条读数独立一格省 3 倍空间。
//
//  分组只描述「有哪些指标可选」，具体数值由 WidgetGroupValues 现取。
//

import SwiftUI
import Defaults

// MARK: - 分组

/// 组件分组（一个分组 = 岛上一张组合卡）。
enum WidgetGroupID: String, CaseIterable, Identifiable, Defaults.Serializable {
    case device
    case weather
    case pomodoro
    case music
    case calendar

    var id: String { rawValue }

    /// 是否是「多读数组合卡」分组——只有设备与天气的岛上卡片由组件库驱动。
    /// 音乐/番茄钟/日历是专属卡片（封面控制 / 倒计时 / 日程列表），
    /// 没有可勾的读数，因此不进组件页的配置列表（避免出现勾了也没用的死设置）。
    var isMetricCard: Bool {
        switch self {
        case .device, .weather: return true
        case .pomodoro, .music, .calendar: return false
        }
    }

    /// 分组标题。
    var title: LocalizedStringKey {
        switch self {
        case .device: return "Device"
        case .weather: return "Weather"
        case .pomodoro: return "Pomodoro"
        case .music: return "Music"
        case .calendar: return "Calendar"
        }
    }

    /// 卡片头部的图标。
    var icon: String {
        switch self {
        case .device: return "cpu"
        case .weather: return "cloud.sun.fill"
        case .pomodoro: return "timer"
        case .music: return "music.note"
        case .calendar: return "calendar"
        }
    }
}

// MARK: - 指标

/// 组件分组里可选的读数项。
enum WidgetMetricID: String, CaseIterable, Identifiable, Defaults.Serializable {
    // 设备
    case cpu
    case memory
    case gpu
    case disk
    case battery
    case localIP
    case traffic
    // 天气
    case temperature
    case apparent
    case humidity
    case precipitation
    case pressure
    case aqi
    case uvIndex
    case sunrise
    case sunset
    case visibility
    case windSpeed
    // 网络
    case download
    case upload
    case dailyTraffic
    // 番茄钟
    case remaining
    case phase
    case round
    case pomodoroTotal
    // 音乐
    case songTitle
    case artist
    case album
    case progress
    // 日历
    case todayEvents
    case nextEvent
    case weekEvents

    var id: String { rawValue }

    /// 所属分组。
    var group: WidgetGroupID {
        switch self {
        case .cpu, .memory, .gpu, .disk, .battery, .localIP, .traffic,
             .download, .upload, .dailyTraffic:
            return .device
        case .temperature, .apparent, .humidity, .precipitation, .pressure,
             .aqi, .uvIndex, .sunrise, .sunset, .visibility, .windSpeed:
            return .weather
        case .remaining, .phase, .round, .pomodoroTotal:
            return .pomodoro
        case .songTitle, .artist, .album, .progress:
            return .music
        case .todayEvents, .nextEvent, .weekEvents:
            return .calendar
        }
    }

    /// 行标签。
    var label: LocalizedStringKey {
        switch self {
        case .cpu: return "CPU"
        case .memory: return "Memory"
        case .gpu: return "GPU"
        case .disk: return "Disk"
        case .battery: return "Battery"
        case .localIP: return "Local IP"
        case .traffic: return "Traffic"
        case .temperature: return "Temperature"
        case .apparent: return "Feels like"
        case .humidity: return "Humidity"
        case .precipitation: return "Precipitation"
        case .pressure: return "Pressure"
        case .aqi: return "AQI"
        case .uvIndex: return "UV index"
        case .sunrise: return "Sunrise"
        case .sunset: return "Sunset"
        case .visibility: return "Visibility"
        case .windSpeed: return "Wind"
        case .download: return "Download"
        case .upload: return "Upload"
        case .dailyTraffic: return "Daily traffic"
        case .remaining: return "Remaining"
        case .phase: return "Phase"
        case .round: return "Round"
        case .pomodoroTotal: return "Total"
        case .songTitle: return "Title"
        case .artist: return "Artist"
        case .album: return "Album"
        case .progress: return "Progress"
        case .todayEvents: return "Today"
        case .nextEvent: return "Next"
        case .weekEvents: return "This week"
        }
    }

    /// 行图标。
    var icon: String {
        switch self {
        case .cpu: return "cpu"
        case .memory: return "memorychip"
        case .gpu: return "bolt.horizontal"
        case .disk: return "internaldrive"
        case .battery: return "battery.100"
        case .localIP: return "wifi.router"
        case .traffic: return "arrow.up.arrow.down"
        case .temperature: return "thermometer.medium"
        case .apparent: return "thermometer.low"
        case .humidity: return "humidity.fill"
        case .precipitation: return "cloud.rain.fill"
        case .pressure: return "gauge.with.dots.needle.33percent"
        case .aqi: return "aqi.medium"
        case .uvIndex: return "sun.max.fill"
        case .sunrise: return "sunrise.fill"
        case .sunset: return "sunset.fill"
        case .visibility: return "eye.fill"
        case .windSpeed: return "wind"
        case .download: return "arrow.down"
        case .upload: return "arrow.up"
        case .dailyTraffic: return "chart.bar.fill"
        case .remaining: return "timer"
        case .phase: return "flag.fill"
        case .round: return "repeat"
        case .pomodoroTotal: return "checkmark.seal.fill"
        case .songTitle: return "music.note"
        case .artist: return "person.fill"
        case .album: return "square.stack.fill"
        case .progress: return "play.circle.fill"
        case .todayEvents: return "calendar"
        case .nextEvent: return "clock.fill"
        case .weekEvents: return "calendar.badge.clock"
        }
    }

    /// 这一项是否带比例条（对齐真机 usageRow：fraction 为 nil 时不画条）。
    /// 只给「占用率」类指标画条，纯文本读数不画。
    var supportsBar: Bool {
        switch self {
        case .cpu, .memory, .gpu, .disk, .battery, .humidity, .precipitation, .uvIndex, .aqi:
            return true
        default:
            return false
        }
    }

    /// 是否是「占用率」语义：越阈才变告警色（≥0.8 橙 / ≥0.9 红）。
    /// 天气类（湿度/降水/紫外线）只是自然量，100% 降水不是告警，
    /// 套阈值色会把一条正常读数染成红色——只给系统指标用告警色。
    var isUsageMetric: Bool {
        switch self {
        case .cpu, .memory, .gpu, .disk, .battery:
            return true
        default:
            return false
        }
    }

    /// 该分组的全部指标（按展示顺序）。
    static func metrics(in group: WidgetGroupID) -> [WidgetMetricID] {
        allCases.filter { $0.group == group }
    }
}

// MARK: - 默认勾选

extension WidgetMetricID {
    /// 每个分组默认勾选哪几项——默认给足信息量，同时不撑爆一行卡。
    static func defaults(for group: WidgetGroupID) -> [WidgetMetricID] {
        switch group {
        case .device:
            return [.cpu, .memory, .disk, .download]
        case .weather:
            return [.temperature, .apparent, .humidity, .precipitation]
        case .pomodoro:
            return [.remaining, .phase, .round]
        case .music:
            return [.songTitle, .artist, .progress]
        case .calendar:
            return [.todayEvents, .nextEvent]
        }
    }
}
