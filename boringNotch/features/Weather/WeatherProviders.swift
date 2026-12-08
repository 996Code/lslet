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
            let weather_code: Int?
        }
        struct Daily: Decodable {
            let time: [String]
            let temperature_2m_max: [Double?]
            let temperature_2m_min: [Double?]
            let weather_code: [Int?]
        }
        let current: Current?
        let daily: Daily?
        let timezone: String?
    }

    // MARK: - 查询

    /// 拉取天气。
    ///
    /// - Parameters:
    ///   - latitude: 纬度
    ///   - longitude: 经度
    ///   - days: 预报天数
    func weather(latitude: Double, longitude: Double, days: Int = 3) async throws -> WeatherSnapshot {
        guard var components = URLComponents(string: endpoint) else {
            throw WeatherError.invalidURL
        }

        components.queryItems = (components.queryItems ?? []) + [
            URLQueryItem(name: "latitude", value: String(latitude)),
            URLQueryItem(name: "longitude", value: String(longitude)),
            URLQueryItem(
                name: "current",
                value: "temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m,weather_code"
            ),
            URLQueryItem(
                name: "daily",
                value: "temperature_2m_max,temperature_2m_min,weather_code"
            ),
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
                    weatherCode: code
                )
            }
        } ?? []

        return WeatherSnapshot(
            current: CurrentWeather(
                temperature: temperature,
                apparentTemperature: current.apparent_temperature,
                weatherCode: current.weather_code ?? 0,
                humidity: current.relative_humidity_2m,
                windSpeed: current.wind_speed_10m,
                // 服务端时间常无时区解析失败——用取回时刻兜底（缓存判断依赖它）
                updatedAt: Date()
            ),
            daily: daily,
            source: .openMeteo,
            locationName: nil
        )
    }
}

/// 和风天气提供方（需要 API key，国内数据更精准）。
struct QWeatherProvider {

    let geoEndpoint: String
    let weatherEndpoint: String
    let session: URLSession

    init(
        geoEndpoint: String = "https://geoapi.qweather.com/v2/city/lookup",
        weatherEndpoint: String = "https://devapi.qweather.com/v7/weather/3d",
        session: URLSession = WeatherNetworking.directSession
    ) {
        self.geoEndpoint = geoEndpoint
        self.weatherEndpoint = weatherEndpoint
        self.session = session
    }

    // MARK: - 响应模型

    private struct GeoResponse: Decodable {
        struct Location: Decodable {
            let name: String
            let id: String
            let lat: String
            let lon: String
        }
        let location: [Location]?
    }

    private struct WeatherResponse: Decodable {
        struct Now: Decodable {
            let temp: String?
            let feelsLike: String?
            let humidity: String?
            let windSpeed: String?
            let text: String?
            let icon: String?
        }
        struct DailyItem: Decodable {
            let date: String?
            let tempMax: String?
            let tempMin: String?
            let textDay: String?
            let icon: String?
        }
        struct Daily: Decodable {
            let forecast: [DailyItem]?
        }
        let now: Now?
        let daily: Daily?
    }

    // MARK: - 查询

    /// 通过城市名查找 LocationID。
    func locationID(for city: String, key: String) async throws -> (id: String, name: String) {
        guard var components = URLComponents(string: geoEndpoint) else {
            throw WeatherError.invalidURL
        }
        components.queryItems = (components.queryItems ?? []) + [
            URLQueryItem(name: "location", value: city),
            URLQueryItem(name: "key", value: key)
        ]
        guard let url = components.url else { throw WeatherError.invalidURL }

        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw WeatherError.badStatus
        }

        let decoded = try JSONDecoder().decode(GeoResponse.self, from: data)
        guard let location = decoded.location?.first else {
            throw WeatherError.noData
        }
        return (location.id, location.name)
    }

    /// 拉取天气。
    func weather(locationID: String, key: String, name: String?) async throws -> WeatherSnapshot {
        guard var components = URLComponents(string: weatherEndpoint) else {
            throw WeatherError.invalidURL
        }
        components.queryItems = (components.queryItems ?? []) + [
            URLQueryItem(name: "location", value: locationID),
            URLQueryItem(name: "key", value: key)
        ]
        guard let url = components.url else { throw WeatherError.invalidURL }

        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw WeatherError.badStatus
        }

        let decoded = try JSONDecoder().decode(WeatherResponse.self, from: data)
        guard let now = decoded.now,
              let temp = Double(now.temp ?? ""),
              // "NaN"/"inf" 会被 Double(String) 成功解析，下游 Int() 即 trap
              temp.isFinite, temp.magnitude < 300 else {
            throw WeatherError.noData
        }

        let daily = decoded.daily?.forecast?.enumerated().compactMap { index, item -> DailyWeather? in
            guard let max = Double(item.tempMax ?? ""),
                  let min = Double(item.tempMin ?? ""),
                  // current 的 temp 已守卫，daily 同样可能带出 "NaN"/"inf"，
                  // 下游 Int(x.rounded()) 遇 NaN 直接 trap
                  max.isFinite, min.isFinite,
                  max.magnitude < 300, min.magnitude < 300 else { return nil }

            let date = item.date.flatMap { value -> Date? in
                let formatter = DateFormatter()
                formatter.dateFormat = "yyyy-MM-dd"
                formatter.locale = Locale(identifier: "en_US_POSIX")
                return formatter.date(from: value)
            } ?? Date(timeIntervalSinceNow: Double(index) * 86400)

            return DailyWeather(
                date: date,
                temperatureMax: max,
                temperatureMin: min,
                weatherCode: QWeatherProvider.code(fromIcon: item.icon)
            )
        } ?? []

        return WeatherSnapshot(
            current: CurrentWeather(
                temperature: temp,
                apparentTemperature: Double(now.feelsLike ?? "").flatMap { $0.isFinite ? $0 : nil },
                weatherCode: QWeatherProvider.code(fromIcon: now.icon),
                humidity: Int(now.humidity ?? ""),
                windSpeed: Double(now.windSpeed ?? "").flatMap { $0.isFinite ? $0 : nil },
                // 取数成功时刻即缓存时间戳：留 nil 会让 WeatherManager 的
                // 刷新间隔守卫直接短路，QWeather 路径每 5 分钟都实打 API
                updatedAt: Date()
            ),
            daily: daily,
            source: .qWeather,
            locationName: name
        )
    }

    /// 把和风的图标编号（如 100、103、300）映射到 WMO 风格代码。
    static func code(fromIcon icon: String?) -> Int {
        guard let icon, !icon.isEmpty else { return 0 }
        switch icon {
        case "100", "150": return 0
        case "101": return 1
        case "102": return 2
        case "103", "104": return 3
        case "200", "201": return 45
        case "202": return 48
        case "300": return 51
        case "301": return 53
        case "302": return 55
        case "303", "304": return 61
        case "305", "306": return 63
        case "307": return 65
        case "308": return 66
        case "400": return 71
        case "401": return 73
        case "402": return 75
        case "403": return 77
        case "404": return 85
        case "405": return 86
        case "406": return 82
        case "407": return 82
        case "500": return 95
        case "502": return 96
        case "509": return 96
        case "510": return 99
        default: return 0
        }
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
