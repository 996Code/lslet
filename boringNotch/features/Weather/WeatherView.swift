//
//  WeatherView.swift
//  Islet · 天气模块
//
//  刘海内的天气展示：收起时显示当前温度，展开时显示今日概览 + 未来几天。
//

import SwiftUI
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
                    .foregroundStyle(.white)
            } else if weatherManager.isLoading {
                ProgressView()
                    .controlSize(.mini)
            } else {
                Image(systemName: "cloud.sun.fill")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.gray)
            }
        }
    }
}

/// 展开状态的天气视图：今日概览 + 未来几天。
struct WeatherPanelView: View {
    @ObservedObject var weatherManager: WeatherManager = .shared

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            currentSection
            if !dailyRows.isEmpty {
                Divider().opacity(0.3)
                dailySection
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var currentSection: some View {
        HStack(alignment: .center, spacing: 9) {
            if let snapshot = weatherManager.snapshot {
                Image(systemName: snapshot.current.symbolName)
                    .font(.system(size: 26, weight: .light))
                    .foregroundStyle(.white)
                    .frame(width: 32)

                VStack(alignment: .leading, spacing: 1) {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text("\(Int(snapshot.current.temperature.rounded()))°")
                            .font(.system(size: 21, weight: .semibold))
                            .foregroundStyle(.white)
                        Text(snapshot.current.description)
                            .font(.system(size: 11))
                            .foregroundStyle(.gray)
                    }
                    HStack(spacing: 5) {
                        if let name = snapshot.locationName {
                            Text(name)
                                .font(.system(size: 9))
                                .foregroundStyle(.gray)
                        }
                        if let apparent = snapshot.current.apparentTemperature {
                            Text("体感 \(Int(apparent.rounded()))°")
                                .font(.system(size: 9))
                                .foregroundStyle(.gray.opacity(0.8))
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
                        .foregroundStyle(.gray.opacity(0.7))
                        .frame(width: 26, alignment: .trailing)
                    Text("\(Int(row.weather.temperatureMax.rounded()))°")
                        .font(.system(size: 10, weight: .medium))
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
