//
//  WeatherModels.swift
//  Islet · 天气模块
//
//  天气数据模型与 WMO 天气代码映射。
//

import Foundation

/// 当前天气。
struct CurrentWeather: Equatable {
    /// 温度（摄氏度）
    let temperature: Double
    /// 体感温度（摄氏度）
    let apparentTemperature: Double?
    /// WMO 天气代码
    let weatherCode: Int
    /// 相对湿度（%）
    let humidity: Int?
    /// 风速（m/s）
    let windSpeed: Double?
    /// 气压（hPa）
    let pressure: Double?
    /// 数据更新时间
    let updatedAt: Date?

    /// 天气的 SF Symbol 名称。
    var symbolName: String {
        WeatherSymbol.name(for: weatherCode, isDay: true)
    }

    /// 天气的中文描述。
    var description: String {
        WeatherSymbol.description(for: weatherCode)
    }
}

/// 单日预报。
struct DailyWeather: Equatable, Identifiable {
    let date: Date
    /// 最高温（摄氏度）
    let temperatureMax: Double
    /// 最低温（摄氏度）
    let temperatureMin: Double
    /// WMO 天气代码
    let weatherCode: Int
    /// 日出时刻
    let sunrise: Date?
    /// 日落时刻
    let sunset: Date?
    /// 当日紫外线指数峰值
    let uvIndexMax: Double?
    /// 当日最大降水概率（%）
    let precipitationProbability: Int?

    var id: Date { date }

    var symbolName: String {
        WeatherSymbol.name(for: weatherCode, isDay: true)
    }

    var description: String {
        WeatherSymbol.description(for: weatherCode)
    }
}

/// 一份完整的天气数据。
struct WeatherSnapshot: Equatable {
    let current: CurrentWeather
    let daily: [DailyWeather]
    /// 当前能见度（米）
    let visibility: Double?
    /// 欧洲空气质量指数（0~100+，接口失败为 nil）。
    /// 独立的 air-quality 接口，拉取失败不影响天气本身
    let aqi: Double?
    /// 数据来源标识
    let source: WeatherSource
    /// 地点名称（手动设置城市时展示）
    let locationName: String?

    static let placeholder = WeatherSnapshot(
        current: CurrentWeather(
            temperature: 0,
            apparentTemperature: nil,
            weatherCode: 0,
            humidity: nil,
            windSpeed: nil,
            pressure: nil,
            updatedAt: nil
        ),
        daily: [],
        visibility: nil,
        aqi: nil,
        source: .none,
        locationName: nil
    )
}

/// 天气数据来源。
enum WeatherSource: String, Equatable {
    case openMeteo
    case none

    var displayName: String {
        switch self {
        case .openMeteo: return "Open-Meteo"
        case .none: return "无"
        }
    }
}

/// WMO 天气代码到图标与文案的映射。
enum WeatherSymbol {

    /// 根据 WMO 代码取 SF Symbol。
    ///
    /// - Parameters:
    ///   - code: WMO 天气代码
    ///   - isDay: 是否白天（影响日夜图标）
    static func name(for code: Int, isDay: Bool) -> String {
        switch code {
        case 0:
            return isDay ? "sun.max.fill" : "moon.stars.fill"
        case 1:
            return isDay ? "sun.min.fill" : "moon.fill"
        case 2:
            return isDay ? "cloud.sun.fill" : "cloud.moon.fill"
        case 3:
            return "cloud.fill"
        case 45, 48:
            return "cloud.fog.fill"
        case 51, 53, 55:
            return "cloud.drizzle.fill"
        case 56, 57:
            return "cloud.sleet.fill"
        case 61, 63, 65:
            return "cloud.rain.fill"
        case 66, 67:
            return "cloud.sleet.rain.fill"
        case 71, 73, 75, 77:
            return "cloud.snow.fill"
        case 80, 81, 82:
            return "cloud.heavyrain.fill"
        case 85, 86:
            return "cloud.snow.fill"
        case 95:
            return "cloud.bolt.rain.fill"
        case 96, 99:
            return "cloud.bolt.fill"
        default:
            return "questionmark.circle.fill"
        }
    }

    /// 根据 WMO 代码取中文描述。
    static func description(for code: Int) -> String {
        switch code {
        case 0: return "晴"
        case 1: return "晴间多云"
        case 2: return "多云"
        case 3: return "阴"
        case 45, 48: return "雾"
        case 51, 53, 55: return "毛毛雨"
        case 56, 57: return "冻毛毛雨"
        case 61: return "小雨"
        case 63: return "中雨"
        case 65: return "大雨"
        case 66, 67: return "冻雨"
        case 71: return "小雪"
        case 73: return "中雪"
        case 75: return "大雪"
        case 77: return "米雪"
        case 80: return "阵雨"
        case 81: return "强阵雨"
        case 82: return "暴雨"
        case 85, 86: return "阵雪"
        case 95: return "雷阵雨"
        case 96, 99: return "雷阵雨伴冰雹"
        default: return "未知"
        }
    }
}
