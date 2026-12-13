//
//  WeatherProviders.swift
//  Islet · 天气模块
//
//  天气数据源：Open-Meteo（默认，免费无 key）+ 和风天气（可选）。
//

import Foundation

/// 天气网络：优先不走系统代理直连（open-meteo / 和风均可直连，
/// 避免代理抖动导致 TLS 失败），直连失败时兜底走系统代理。
enum WeatherNetworking {
    static let directSession: URLSession = {
        let config = URLSessionConfiguration.default
        config.connectionProxyDictionary = [:]
        config.timeoutIntervalForRequest = 15
        return URLSession(configuration: config)
    }()
}

/// Open-Meteo 天气提供方（完全免费，无需 API key）。
struct OpenMeteoProvider {
    /// open-meteo 返回的当地日期（yyyy-MM-dd，无时区）——按本地时区解析
    private static let localDayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    /// open-meteo 的当地时刻（yyyy-MM-dd'T'HH:mm，无时区）
    private static let localDateTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"
        return formatter
    }()

    /// open-meteo 的小时刻度（yyyy-MM-dd'T'HH:mm），用于定位「当前小时」
    private static let localHourFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"
        return formatter
    }()


    let endpoint: String
    let session: URLSession

    init(endpoint: String = "https://api.open-meteo.com/v1/forecast", session: URLSession = WeatherNetworking.directSession) {
        self.endpoint = endpoint
        self.session = session
    }

    // MARK: - 响应模型

    private struct Response: Decodable {
        struct Current: Decodable {
            let time: String?
            let temperature_2m: Double?
            let apparent_temperature: Double?
            let relative_humidity_2m: Int?
            let wind_speed_10m: Double?
            let pressure_msl: Double?
            let weather_code: Int?
        }
        struct Daily: Decodable {
            let time: [String]
            let temperature_2m_max: [Double?]
            let temperature_2m_min: [Double?]
            let weather_code: [Int?]
            let sunrise: [String]?
            let sunset: [String]?
            let uv_index_max: [Double?]?
            let precipitation_probability_max: [Int?]?
        }
        struct Hourly: Decodable {
            let time: [String]
            let visibility: [Double?]?
        }
        let current: Current?
        let daily: Daily?
        let hourly: Hourly?
        let timezone: String?
    }

    // MARK: - 查询

    /// 拉取天气。
    ///
    /// - Parameters:
    ///   - latitude: 纬度
    ///   - longitude: 经度
    ///   - days: 预报天数
    /// 欧洲空气质量指数（独立接口，拉取失败返回 nil，不拖累天气快照）。
    func airQuality(latitude: Double, longitude: Double) async -> Double? {
        guard var components = URLComponents(string: "https://air-quality-api.open-meteo.com/v1/air-quality") else {
            return nil
        }
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(latitude)),
            URLQueryItem(name: "longitude", value: String(longitude)),
            URLQueryItem(name: "current", value: "european_aqi"),
            URLQueryItem(name: "timezone", value: "auto"),
        ]
        guard let url = components.url else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        // 与天气同一套「直连优先、失败走系统代理」
        let candidates: [URLSession] = session === WeatherNetworking.directSession
            ? [WeatherNetworking.directSession, URLSession.shared]
            : [session]
        for currentSession in candidates {
            if let (data, response) = try? await currentSession.data(for: request),
               let http = response as? HTTPURLResponse, http.statusCode == 200,
               let decoded = try? JSONDecoder().decode(AirQualityResponse.self, from: data) {
                return decoded.current.european_aqi
            }
        }
        return nil
    }

    struct AirQualityResponse: Decodable {
        struct Current: Decodable {
            let european_aqi: Double?
        }
        let current: Current
    }

    func weather(latitude: Double, longitude: Double, days: Int = 3) async throws -> WeatherSnapshot {
        guard var components = URLComponents(string: endpoint) else {
            throw WeatherError.invalidURL
        }

        components.queryItems = (components.queryItems ?? []) + [
            URLQueryItem(name: "latitude", value: String(latitude)),
            URLQueryItem(name: "longitude", value: String(longitude)),
            URLQueryItem(
                name: "current",
                value: "temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m,pressure_msl,weather_code"
            ),
            URLQueryItem(
                name: "daily",
                value: "temperature_2m_max,temperature_2m_min,weather_code,sunrise,sunset,uv_index_max,precipitation_probability_max"
            ),
            URLQueryItem(name: "hourly", value: "visibility"),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "forecast_days", value: String(max(1, days)))
        ]

        guard let url = components.url else { throw WeatherError.invalidURL }

        var request = URLRequest(url: url)
        request.timeoutInterval = 15

        // 直连优先，失败兜底走系统代理
        let candidates: [URLSession] = session === WeatherNetworking.directSession
            ? [WeatherNetworking.directSession, URLSession.shared]
            : [session]
        var data = Data()
        for (attempt, currentSession) in candidates.enumerated() {
            do {
                let (d, r) = try await currentSession.data(for: request)
                guard let http = r as? HTTPURLResponse, http.statusCode == 200 else {
                    throw WeatherError.badStatus
                }
                data = d
                break
            } catch {
                if attempt == candidates.count - 1 { throw error }
                try? await Task.sleep(for: .seconds(1.5))
            }
        }

        let decoded = try JSONDecoder().decode(Response.self, from: data)

        guard let current = decoded.current, let temperature = current.temperature_2m else {
            throw WeatherError.noData
        }

        let daily = decoded.daily.map { daily in
            daily.time.enumerated().compactMap { index, dateString -> DailyWeather? in
                guard let max = daily.temperature_2m_max[safe: index] ?? nil,
                      let min = daily.temperature_2m_min[safe: index] ?? nil,
                      let code = daily.weather_code[safe: index] ?? nil else { return nil }

                // open-meteo 返回的是当地日期（无时区）——按本地时区解析，
                // 否则负时区用户的预报整体差一天
                let date = Self.localDayFormatter.date(from: dateString) ?? Date()
                return DailyWeather(
                    date: date,
                    temperatureMax: max,
                    temperatureMin: min,
                    weatherCode: code,
                    sunrise: daily.sunrise?[safe: index].flatMap { Self.localDateTimeFormatter.date(from: $0) },
                    sunset: daily.sunset?[safe: index].flatMap { Self.localDateTimeFormatter.date(from: $0) },
                    uvIndexMax: daily.uv_index_max?[safe: index] ?? nil,
                    precipitationProbability: daily.precipitation_probability_max?[safe: index] ?? nil
                )
            }
        } ?? []

        // 能见度：hourly 数组里取「当前小时」那一条（与 current 同源）
        let visibility = decoded.hourly.flatMap { hourly -> Double? in
            guard let values = hourly.visibility else { return nil }
            let nowHour = Self.localHourFormatter.string(from: Date())
            if let index = hourly.time.firstIndex(of: nowHour) {
                return values[safe: index] ?? nil
            }
            // 时区/时点错位时退化为最近的一条非空值
            return values.compactMap { $0 }.last
        }

        return WeatherSnapshot(
            current: CurrentWeather(
                temperature: temperature,
                apparentTemperature: current.apparent_temperature,
                weatherCode: current.weather_code ?? 0,
                humidity: current.relative_humidity_2m,
                windSpeed: current.wind_speed_10m,
                pressure: current.pressure_msl,
                // 服务端时间常无时区解析失败——用取回时刻兜底（缓存判断依赖它）
                updatedAt: Date()
            ),
            daily: daily,
            visibility: visibility,
            aqi: nil,
            source: .openMeteo,
            locationName: nil
        )
    }
}
/// 天气模块错误。
enum WeatherError: LocalizedError {
    case invalidURL
    case badStatus
    case noData
    case missingAPIKey
    case locationDenied

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "天气接口地址无效"
        case .badStatus: return "天气接口返回异常"
        case .noData: return "天气接口没有返回数据"
        case .missingAPIKey: return "请先填写和风天气 API Key"
        case .locationDenied: return "无法获取位置，请手动选择城市"
        }
    }
}

extension Array {
    /// 安全下标访问。
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
