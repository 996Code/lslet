//
//  WeatherSettings.swift
//  Islet · 天气模块
//
//  设置页的天气分区。
//

import SwiftUI
import Defaults

struct WeatherSettings: View {
    @Default(.enableWeather) private var enableWeather
    @Default(.weatherCity) private var weatherCity
    @Default(.weatherUseQWeather) private var useQWeather
    @Default(.weatherQWeatherKey) private var qWeatherKey
    @Default(.weatherForecastDays) private var forecastDays
    @Default(.weatherRefreshInterval) private var refreshInterval
    @Default(.weatherOpenMeteoEndpoint) private var openMeteoEndpoint

    @ObservedObject private var weatherManager: WeatherManager = .shared
    @State private var showEndpoints = false
    @State private var showEndpointEditor = false

    var body: some View {
        Form {
            Section {
                Defaults.Toggle(key: .enableWeather) {
                    Text("Show weather in the notch")
                }
            } header: {
                Text("Weather")
            } footer: {
                Text("Uses Open-Meteo by default (free, no API key). Add a QWeather key for more accurate data in China.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Picker("City", selection: $weatherCity) {
                    Text("Auto location").tag("")
                    ForEach(WeatherCityCatalog.cities) { city in
                        Text(city.name).tag(city.name)
                    }
                }
                .onChange(of: weatherCity) { _, newValue in
                    weatherManager.cityName = newValue
                }

                Defaults.Toggle(key: .weatherUseQWeather) {
                    Text("Use QWeather")
                }

                if useQWeather {
                    SecureField("QWeather API key", text: $qWeatherKey)
                        .textFieldStyle(.roundedBorder)
                }
            } header: {
                Text("Location")
            }

            Section {
                Picker("Forecast days", selection: $forecastDays) {
                    Text("1").tag(1)
                    Text("3").tag(3)
                    Text("5").tag(5)
                    Text("7").tag(7)
                }

                // 存储单位是秒（WeatherManager 直接按秒比较缓存年龄）
                Picker("Refresh interval", selection: $refreshInterval) {
                    Text("15 min").tag(900.0)
                    Text("30 min").tag(1800.0)
                    Text("1 hour").tag(3600.0)
                    Text("3 hours").tag(10800.0)
                }

                Button("Refresh now") {
                    Task { await weatherManager.refresh(force: true) }
                }
                .disabled(!enableWeather)
            } header: {
                Text("Refresh")
            } footer: {
                Text("Forecast data is cached locally; the weather service is only contacted after the cache expires.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                if showEndpoints {
                    TextField("", text: $openMeteoEndpoint)
                        .textFieldStyle(.roundedBorder)
                }
                Button(showEndpoints ? "Hide endpoints" : "Show endpoints") {
                    withAnimation { showEndpoints.toggle() }
                }
                .buttonStyle(.borderless)
            } header: {
                Text("Advanced")
            } footer: {
                Text("If the default endpoint is unreachable, enter a mirror URL here.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                if let error = weatherManager.lastError {
                    // 错误信息上设置页：天气失败原因此前只有宽卡能看到一眼
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(weatherManager.snapshot == nil ? .red : .orange)
                }
                LabeledContent("Current temperature") {
                    if let snapshot = weatherManager.snapshot {
                        Text("\(Int(snapshot.current.temperature.rounded()))°")
                            .foregroundStyle(.secondary)
                    } else {
                        Text("—").foregroundStyle(.secondary)
                    }
                }
                LabeledContent("Source") {
                    Text(weatherManager.snapshot?.source.displayName ?? "—")
                        .foregroundStyle(.secondary)
                }
                if let updatedAt = weatherManager.snapshot?.current.updatedAt {
                    LabeledContent("Last updated") {
                        Text(updatedAt.formatted(.dateTime.hour().minute().second()))
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Status")
            }
        }
        .onAppear {
            weatherManager.cityName = weatherCity
        }
        .formStyle(.grouped)
        .onChange(of: enableWeather) { _, _ in
            // 模块开关影响展开尺寸（卡片面板 ↔ 经典主页），同步窗口
            NotificationCenter.default.post(name: .expandedSizeChanged, object: nil)
        }
    }
}
