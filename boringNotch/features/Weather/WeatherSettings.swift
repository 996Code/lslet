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
                    Text("在刘海中显示天气")
                }
            } header: {
                Text("天气")
            } footer: {
                Text("默认使用 Open-Meteo（免费、无需 API Key）。国内可填和风天气 Key 获得更精准数据。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Picker("城市", selection: $weatherCity) {
                    Text("自动定位").tag("")
                    ForEach(WeatherCityCatalog.cities) { city in
                        Text(city.name).tag(city.name)
                    }
                }
                .onChange(of: weatherCity) { _, newValue in
                    weatherManager.cityName = newValue
                }

                Defaults.Toggle(key: .weatherUseQWeather) {
                    Text("使用和风天气")
                }

                if useQWeather {
                    SecureField("和风天气 API Key", text: $qWeatherKey)
                        .textFieldStyle(.roundedBorder)
                }
            } header: {
                Text("位置")
            }

            Section {
                Picker("预报天数", selection: $forecastDays) {
                    Text("1").tag(1)
                    Text("3").tag(3)
                    Text("5").tag(5)
                    Text("7").tag(7)
                }

                // 存储单位是秒（WeatherManager 直接按秒比较缓存年龄）
                Picker("刷新间隔", selection: $refreshInterval) {
                    Text("15 分钟").tag(900.0)
                    Text("30 分钟").tag(1800.0)
                    Text("1 小时").tag(3600.0)
                    Text("3 小时").tag(10800.0)
                }

                Button("立即刷新") {
                    Task { await weatherManager.refresh(force: true) }
                }
                .disabled(!enableWeather)
            } header: {
                Text("刷新")
            } footer: {
                Text("预报数据本地缓存，仅在缓存过期后请求天气服务。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                if showEndpoints {
                    TextField("", text: $openMeteoEndpoint)
                        .textFieldStyle(.roundedBorder)
                }
                Button(showEndpoints ? "收起接口地址" : "展开接口地址") {
                    withAnimation { showEndpoints.toggle() }
                }
                .buttonStyle(.borderless)
            } header: {
                Text("高级")
            } footer: {
                Text("默认接口无法访问时，可在此填入镜像地址。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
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
            } header: {
                Text("状态")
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
