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
                Text("Uses Open-Meteo by default, which is free and needs no API key. Add a QWeather key for more accurate data in China.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Picker("City", selection: $weatherCity) {
                    Text("Current location").tag("")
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

                Picker("Refresh interval", selection: $refreshInterval) {
                    Text("15 minutes").tag(15.0)
                    Text("30 minutes").tag(30.0)
                    Text("1 hour").tag(60.0)
                    Text("3 hours").tag(180.0)
                }

                Button("Refresh now") {
                    Task { await weatherManager.refresh(force: true) }
                }
                .disabled(!enableWeather)
            } header: {
                Text("Refresh")
            } footer: {
                Text("The forecast is cached locally; the app only contacts the weather service when the cache expires.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                DisclosureGroup("Interface address") {
                    TextField("", text: $openMeteoEndpoint)
                        .textFieldStyle(.roundedBorder)
                }
            } header: {
                Text("Advanced")
            } footer: {
                Text("Point this at a mirror if the default endpoint is unreachable.")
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
                Text("Status")
            }
        }
        .navigationTitle("Weather")
        .onAppear {
            weatherManager.cityName = weatherCity
        }
    }
}
