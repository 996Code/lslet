//
//  WeatherManager.swift
//  Islet · 天气模块
//
//  天气数据的编排者：定位 / 手动城市 → Open-Meteo 或和风天气 → 缓存。
//

import AppKit
import Foundation
import Combine
import CoreLocation
import Defaults

@MainActor
final class WeatherManager: NSObject, ObservableObject {

    static let shared = WeatherManager()

    // MARK: - 状态

    @Published private(set) var snapshot: WeatherSnapshot?
    @Published private(set) var isLoading: Bool = false
    @Published private(set) var lastError: String?
    /// 手动设置的城市名（为空表示使用定位）
    @Published var cityName: String = "" {
        didSet {
            Defaults[.weatherCity] = cityName
            if !cityName.isEmpty { Task { await refresh() } }
        }
    }

    private var fetchTask: Task<Void, Never>?
    /// 递增请求代数：被顶替的旧任务不得复位新任务的 isLoading。
    private var fetchGeneration = 0
    private let locationManager = CLLocationManager()
    private var locationContinuation: CheckedContinuation<CLLocation?, Never>?
    private var cachedLocation: CLLocation?
    /// 周期刷新（缓存有效期由 weatherRefreshInterval 把关）
    private var autoRefreshTimer: Timer?
    /// 失败重试（代理抖动等瞬时错误后自动恢复）
    private var retryTimer: Timer?

    private var weatherEnabledObservation: Defaults.Observation?

    private override init() {
        super.init()
        cityName = Defaults[.weatherCity]
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyKilometer
        // 模块开关门控：关天气时不挂 300s 定时器、不做启动定位+请求
        if Defaults[.enableWeather] {
            startAutoRefresh()
        }
        weatherEnabledObservation = Defaults.observe(.enableWeather, options: []) { [weak self] change in
            MainActor.assumeIsolated {
                guard let self else { return }
                if change.newValue {
                    self.startAutoRefresh()
                    Task { await self.refresh() }
                } else {
                    self.autoRefreshTimer?.invalidate()
                    self.autoRefreshTimer = nil
                    self.cancelRetry()
                }
            }
        }
    }

    // MARK: - 配置

    /// 和风天气 API Key（为空时只用 Open-Meteo）。
    var qWeatherKey: String {
        // 粘贴的 key 常带首尾空白——401 静默回退的常见根因
        get { Defaults[.weatherQWeatherKey].trimmingCharacters(in: .whitespacesAndNewlines) }
        set { Defaults[.weatherQWeatherKey] = newValue.trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    /// 是否启用和风天气。
    var useQWeather: Bool {
        get { Defaults[.weatherUseQWeather] }
        set { Defaults[.weatherUseQWeather] = newValue }
    }

    /// 预报天数。
    var forecastDays: Int {
        get { Defaults[.weatherForecastDays] }
        set { Defaults[.weatherForecastDays] = newValue }
    }

    // MARK: - 刷新

    /// 拉取天气（带缓存与去重）。
    func refresh(force: Bool = false) async {
        // 缓存仍在有效期内就不重复请求
        if !force, let snapshot, let updatedAt = snapshot.current.updatedAt {
            let age = Date().timeIntervalSince(updatedAt)
            if age < Defaults[.weatherRefreshInterval] {
                return
            }
        }

        fetchTask?.cancel()
        // 请求代数：被顶替的旧任务的 defer 不得复位新任务的 isLoading
        fetchGeneration += 1
        let generation = fetchGeneration
        fetchTask = Task { [weak self] in
            guard let self else { return }
            self.isLoading = true
            self.lastError = nil
            defer {
                if self.fetchGeneration == generation {
                    self.isLoading = false
                }
            }

            do {
                let snapshot = try await self.loadSnapshot()
                guard !Task.isCancelled else { return }
                self.snapshot = snapshot
                self.cancelRetry()
            } catch {
                guard !Task.isCancelled else { return }
                self.lastError = error.localizedDescription
                // 瞬时网络错误（如代理抖动）3 分钟后自动重试
                self.scheduleRetry()
            }
        }
        await fetchTask?.value
    }

    // MARK: - 自动刷新

    /// 每 5 分钟醒来一次，由缓存有效期（默认 30 分钟）过滤真正的请求。
    private func startAutoRefresh() {
        autoRefreshTimer?.invalidate()
        autoRefreshTimer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            Task { @MainActor in
                await self?.refresh()
            }
        }
    }

    /// 失败后 3 分钟重试，直到成功为止。
    private func scheduleRetry() {
        retryTimer?.invalidate()
        retryTimer = Timer.scheduledTimer(withTimeInterval: 180, repeats: true) { [weak self] _ in
            Task { @MainActor in
                await self?.refresh(force: true)
            }
        }
    }

    private func cancelRetry() {
        retryTimer?.invalidate()
        retryTimer = nil
    }

    private func loadSnapshot() async throws -> WeatherSnapshot {
        // 优先使用和风天气（需要 key）
        if useQWeather, !qWeatherKey.isEmpty {
            do {
                if !cityName.isEmpty {
                    let location = try await QWeatherProvider().locationID(for: cityName, key: qWeatherKey)
                    return try await QWeatherProvider().weather(
                        locationID: location.id,
                        key: qWeatherKey,
                        name: location.name
                    )
                }
                if let location = try await currentLocation() {
                    // 和风的经纬度查询需要 adcode，这里退化为 Open-Meteo
                    return try await fetchOpenMeteo(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude)
                }
                throw WeatherError.locationDenied
            } catch {
                // 和风失败时回退 Open-Meteo：尊重手动城市（原实现无视
                // cityName 直接 GPS 定位，展示着城市名却出别处的天气）
                if !cityName.isEmpty, let coordinate = WeatherCityCatalog.coordinate(for: cityName) {
                    if let snapshot = try? await fetchOpenMeteo(
                        latitude: coordinate.latitude, longitude: coordinate.longitude
                    ) {
                        // 回退成功也留痕：填了 Key 的用户以为在看和风数据
                        lastError = String(localized: "QWeather failed (\(error.localizedDescription)); using Open-Meteo instead")
                        return snapshot
                    }
                }
                if let location = try? await currentLocation() {
                    let snapshot = try await fetchOpenMeteo(
                        latitude: location.coordinate.latitude,
                        longitude: location.coordinate.longitude
                    )
                    return snapshot
                }
                throw error
            }
        }

        // 默认：Open-Meteo
        if !cityName.isEmpty {
            // 手动城市：用内置城市表查经纬度
            if let coordinate = WeatherCityCatalog.coordinate(for: cityName) {
                return try await fetchOpenMeteo(latitude: coordinate.latitude, longitude: coordinate.longitude)
            }
            throw WeatherError.noData
        }

        guard let location = try await currentLocation() else {
            throw WeatherError.locationDenied
        }
        return try await fetchOpenMeteo(
            latitude: location.coordinate.latitude,
            longitude: location.coordinate.longitude
        )
    }

    private func fetchOpenMeteo(latitude: Double, longitude: Double) async throws -> WeatherSnapshot {
        let provider = OpenMeteoProvider(endpoint: Defaults[.weatherOpenMeteoEndpoint])
        var snapshot = try await provider.weather(
            latitude: latitude,
            longitude: longitude,
            days: forecastDays
        )
        if !cityName.isEmpty {
            snapshot = WeatherSnapshot(
                current: snapshot.current,
                daily: snapshot.daily,
                source: snapshot.source,
                locationName: cityName
            )
        }
        return snapshot
    }

    // MARK: - 定位

    /// 在途的定位任务：并发调用共用一次请求，
    /// 避免两个 continuation 抢占同一槽位（旧 continuation 永不 resume 会挂死/trap）。
    private var locationTask: Task<CLLocation?, Never>?

    /// 请求一次定位（10 分钟内复用缓存）。
    func currentLocation() async throws -> CLLocation? {
        // ===== 授权 =====
        let status = locationManager.authorizationStatus
        if status == .notDetermined {
            // LSUIElement 应用需激活，授权弹窗才会显示
            NSApp.activate(ignoringOtherApps: true)
            locationManager.requestWhenInUseAuthorization()
            // 等待用户响应（最多 10s，点"允许"后继续）
            for _ in 0..<50 {
                if locationManager.authorizationStatus != .notDetermined { break }
                try? await Task.sleep(for: .milliseconds(200))
            }
        }
        switch locationManager.authorizationStatus {
        case .denied, .restricted:
            return nil
        default:
            break
        }

        // ===== 定位（macOS 兼容：先 start 预热再 request；10s 超时保护）=====
        if let cached = cachedLocation,
           Date().timeIntervalSince(cached.timestamp) < 600 {
            return cached
        }
        if let inFlight = locationTask {
            return await inFlight.value
        }
        let task = Task { [weak self] () -> CLLocation? in
            guard let self else { return nil }
            return await self.performSingleLocationRequest()
        }
        locationTask = task
        let result = await task.value
        locationTask = nil
        return result
    }

    /// 单次定位请求（保证同时只有一个 continuation 在槽位上）。
    private func performSingleLocationRequest() async -> CLLocation? {
        await withCheckedContinuation { continuation in
            locationContinuation = continuation
            locationManager.startUpdatingLocation()
            locationManager.requestLocation()
            DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in
                guard let self else { return }
                // 无论是否已送达都要停（定位成功后原来的 guard 会跳过 stop，
                // startUpdatingLocation 常驻耗电）
                self.locationManager.stopUpdatingLocation()
                if self.locationContinuation != nil {
                    self.locationContinuation?.resume(returning: nil)
                    self.locationContinuation = nil
                }
            }
        }
    }

    /// 手动设置城市坐标（供设置页使用）。
    func setManualCoordinate(latitude: Double, longitude: Double) {
        cachedLocation = CLLocation(latitude: latitude, longitude: longitude)
    }
}

extension WeatherManager: CLLocationManagerDelegate {
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        Task { @MainActor in
            cachedLocation = location
            locationManager.stopUpdatingLocation()
            locationContinuation?.resume(returning: location)
            locationContinuation = nil
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            locationContinuation?.resume(returning: nil)
            locationContinuation = nil
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            if manager.authorizationStatus == .denied || manager.authorizationStatus == .restricted {
                locationContinuation?.resume(returning: nil)
                locationContinuation = nil
            }
        }
    }
}

/// 内置的常见城市坐标表（手动选择城市时使用，免去地理编码请求）。
enum WeatherCityCatalog {

    struct City: Identifiable {
        let name: String
        let latitude: Double
        let longitude: Double
        var id: String { name }
    }

    static let cities: [City] = [
        City(name: "北京", latitude: 39.9042, longitude: 116.4074),
        City(name: "上海", latitude: 31.2304, longitude: 121.4737),
        City(name: "广州", latitude: 23.1291, longitude: 113.2644),
        City(name: "深圳", latitude: 22.5431, longitude: 114.0579),
        City(name: "杭州", latitude: 30.2741, longitude: 120.1551),
        City(name: "成都", latitude: 30.5728, longitude: 104.0668),
        City(name: "重庆", latitude: 29.5630, longitude: 106.5516),
        City(name: "南京", latitude: 32.0603, longitude: 118.7969),
        City(name: "武汉", latitude: 30.5928, longitude: 114.3055),
        City(name: "西安", latitude: 34.3416, longitude: 108.9398),
        City(name: "天津", latitude: 39.3434, longitude: 117.3616),
        City(name: "苏州", latitude: 31.2989, longitude: 120.5853),
        City(name: "长沙", latitude: 28.2282, longitude: 112.9388),
        City(name: "郑州", latitude: 34.7466, longitude: 113.6254),
        City(name: "青岛", latitude: 36.0671, longitude: 120.3826),
        City(name: "沈阳", latitude: 41.8057, longitude: 123.4315),
        City(name: "哈尔滨", latitude: 45.8038, longitude: 126.5349),
        City(name: "济南", latitude: 36.6512, longitude: 117.1201),
        City(name: "合肥", latitude: 31.8206, longitude: 117.2272),
        City(name: "福州", latitude: 26.0745, longitude: 119.2965),
        City(name: "厦门", latitude: 24.4798, longitude: 118.0894),
        City(name: "昆明", latitude: 25.0389, longitude: 102.7183),
        City(name: "贵阳", latitude: 26.6470, longitude: 106.6302),
        City(name: "南宁", latitude: 22.8170, longitude: 108.3665),
        City(name: "兰州", latitude: 36.0611, longitude: 103.8343),
        City(name: "西宁", latitude: 36.6171, longitude: 101.7782),
        City(name: "银川", latitude: 38.4872, longitude: 106.2309),
        City(name: "乌鲁木齐", latitude: 43.8256, longitude: 87.6168),
        City(name: "拉萨", latitude: 29.6520, longitude: 91.1721),
        City(name: "呼和浩特", latitude: 40.8424, longitude: 111.7490),
        City(name: "太原", latitude: 37.8706, longitude: 112.5489),
        City(name: "石家庄", latitude: 38.0428, longitude: 114.5149),
        City(name: "南昌", latitude: 28.6820, longitude: 115.8579),
        City(name: "东莞", latitude: 23.0207, longitude: 113.7518),
        City(name: "佛山", latitude: 23.0219, longitude: 113.1214),
        City(name: "香港", latitude: 22.3193, longitude: 114.1694),
        City(name: "澳门", latitude: 22.1987, longitude: 113.5439),
        City(name: "台北", latitude: 25.0330, longitude: 121.5654)
    ]

    /// 按名称查找城市坐标。
    static func coordinate(for name: String) -> (latitude: Double, longitude: Double)? {
        guard let city = cities.first(where: { $0.name == name }) else { return nil }
        return (city.latitude, city.longitude)
    }
}
