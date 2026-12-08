//
//  WeatherView.swift
//  Islet · 天气模块
//
//  刘海内的天气展示：收起时显示当前温度，展开时显示今日概览 + 未来几天。
//

import SwiftUI
import AppKit
import Defaults

/// 刘海内的紧凑天气视图（收起状态）。
struct WeatherCompactView: View {
    @ObservedObject var weatherManager: WeatherManager = .shared

    var body: some View {
        HStack(spacing: 4) {
            if let snapshot = weatherManager.snapshot {
                Image(systemName: snapshot.current.symbolName)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white)
                Text("\(Int(snapshot.current.temperature.rounded()))°")
                    .font(.system(size: 12, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.white)
            } else if weatherManager.isLoading {
                ProgressView()
                    .controlSize(.mini)
            } else {
                // 失败态灰云图标：不再从收起态静默消失，悬停可见失败原因
                Image(systemName: "cloud.sun.fill")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.gray)
                    .help(weatherManager.lastError ?? String(localized: "Weather unavailable"))
            }
        }
    }
}

/// 展开状态的天气视图：今日概览 + 未来几天。
struct WeatherPanelView: View {
    @ObservedObject var weatherManager: WeatherManager = .shared

    var body: some View {
        // 按分配到的实际宽度自适应：窄卡只留温度，宽卡才展开体感与多日预报。
        // 用 Button 而非 onTapGesture：手势不产生无障碍激活动作，VoiceOver 无法点开
        Button {
            Self.openWeatherApp()
        } label: {
            GeometryReader { geo in
                content(width: geo.size.width)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Open the weather app")
        .accessibilityLabel("Open the weather app")
    }

    /// 点击卡片跳转系统天气 App。
    static func openWeatherApp() {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.weather") {
            NSWorkspace.shared.openApplication(at: url, configuration: .init())
        }
    }

    @ViewBuilder
    private func content(width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            // 窄卡（1 格）：位置 + 当前天气 + 未来 2 天
            if width < 200 {
                compactCurrent
                if dailyRows.count >= 3 {
                    compactDayRow(dailyRows[1])
                    compactDayRow(dailyRows[2])
                }
            } else {
                // 宽卡：完整头部 + 多日预报（≥280 全部天数）
                currentSection(compact: false)
                if !dailyRows.isEmpty, width >= 280 {
                    Divider().opacity(0.3)
                    dailySection
                } else if !dailyRows.isEmpty, dailyRows.count >= 3 {
                    Divider().opacity(0.3)
                    compactDayRow(dailyRows[1])
                    compactDayRow(dailyRows[2])
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 窄卡当前行：图标 + 温度 + 位置
    private var compactCurrent: some View {
        HStack(spacing: 6) {
            if let snapshot = weatherManager.snapshot {
                Image(systemName: snapshot.current.symbolName)
                    .font(.system(size: 18, weight: .light))
                    .foregroundStyle(.white)
                Text("\(Int(snapshot.current.temperature.rounded()))°")
                    .font(.system(size: 17, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                if let name = snapshot.locationName {
                    Text(name)
                        .font(.system(size: 9))
                        .foregroundStyle(.gray)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            } else if weatherManager.isLoading {
                ProgressView().controlSize(.small)
            } else {
                Text("Weather unavailable")
                    .font(.system(size: 10))
                    .foregroundStyle(.gray)
                    .lineLimit(1)
            }
        }
    }

    /// 窄卡单日行：星期 + 低/高温
    private func compactDayRow(_ row: DailyRow) -> some View {
        HStack(spacing: 6) {
            Text(row.title)
                .font(.system(size: 9))
                .foregroundStyle(.gray)
                .frame(width: 26, alignment: .leading)
            Spacer(minLength: 0)
            Text("\(Int(row.weather.temperatureMin.rounded()))°")
                .font(.system(size: 9))
                .monospacedDigit()
                .foregroundStyle(.gray.opacity(0.75))
            Text("\(Int(row.weather.temperatureMax.rounded()))°")
                .font(.system(size: 9, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.85))
        }
    }

    private func currentSection(compact: Bool) -> some View {
        HStack(alignment: .center, spacing: 9) {
            if let snapshot = weatherManager.snapshot {
                Image(systemName: snapshot.current.symbolName)
                    .font(.system(size: compact ? 20 : 26, weight: .light))
                    .foregroundStyle(.white)
                    .frame(width: compact ? 24 : 32)

                VStack(alignment: .leading, spacing: 1) {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text("\(Int(snapshot.current.temperature.rounded()))°")
                            .font(.system(size: 21, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                        Text(snapshot.current.description)
                            .font(.system(size: compact ? 10 : 11))
                            .foregroundStyle(.gray)
                            .lineLimit(1)
                    }
                    if !compact {
                        HStack(spacing: 5) {
                            if let name = snapshot.locationName {
                                Text(name)
                                    .font(.system(size: 9))
                                    .foregroundStyle(.gray)
                            }
                            if let apparent = snapshot.current.apparentTemperature {
                                // 查表 key「Feels like %lld°」→ 体感 xx°
                                Text("Feels like \(Int(apparent.rounded()))°")
                                    .font(.system(size: 9))
                                    .monospacedDigit()
                                    .foregroundStyle(.gray.opacity(0.8))
                            }
                        }
                    }
                }
                Spacer(minLength: 0)
            } else if weatherManager.isLoading {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Loading weather…")
                        .font(.subheadline)
                        .foregroundStyle(.gray)
                }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Weather unavailable")
                        .font(.subheadline)
                        .foregroundStyle(.gray)
                    if let error = weatherManager.lastError {
                        Text(error)
                            .font(.caption)
                            .foregroundStyle(.gray.opacity(0.7))
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var dailySection: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(dailyRows) { row in
                HStack(spacing: 8) {
                    Text(row.title)
                        .font(.system(size: 10))
                        .foregroundStyle(.gray)
                        .frame(width: 34, alignment: .leading)
                    Image(systemName: row.weather.symbolName)
                        .font(.system(size: 10))
                        .foregroundStyle(.white)
                        .frame(width: 15)
                    Spacer(minLength: 0)
                    Text("\(Int(row.weather.temperatureMin.rounded()))°")
                        .font(.system(size: 10))
                        .monospacedDigit()
                        .foregroundStyle(.gray.opacity(0.7))
                        .frame(width: 26, alignment: .trailing)
                    Text("\(Int(row.weather.temperatureMax.rounded()))°")
                        .font(.system(size: 10, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .frame(width: 26, alignment: .trailing)
                }
            }
        }
    }

    private struct DailyRow: Identifiable {
        let id: Date
        let title: String
        let weather: DailyWeather
    }

    private var dailyRows: [DailyRow] {
        guard let snapshot = weatherManager.snapshot else { return [] }
        let calendar = Calendar.current
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "EEE"

        return snapshot.daily.prefix(3).map { day in
            let isToday = calendar.isDateInToday(day.date)
            return DailyRow(
                id: day.date,
                title: isToday ? "今天" : formatter.string(from: day.date),
                weather: day
            )
        }
    }
}
