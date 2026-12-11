//
//  NetworkSpeedManager.swift
//  Islet · 网速显示
//
//  收起态组件条的实时网速：getifaddrs 采样各接口字节计数，
//  每 2 秒差分一次得到上下行速率（排除回环接口）。
//

import Defaults
import Foundation
import SystemConfiguration

@MainActor
final class NetworkSpeedManager: ObservableObject {

    static let shared = NetworkSpeedManager()

    /// 下行速率（字节/秒）。
    @Published private(set) var download: Double = 0
    /// 上行速率（字节/秒）。
    @Published private(set) var upload: Double = 0
    /// 本机 IPv4 地址（局域网）。
    @Published private(set) var localIP: String = ""
    /// 启动以来累计下行流量（字节）。
    @Published private(set) var totalDownload: Int64 = 0
    /// 启动以来累计上行流量（字节）。
    @Published private(set) var totalUpload: Int64 = 0

    private var timer: Timer?
    private var lastBytes: (rx: Int64, tx: Int64)?
    private var lastDate: Date?
    /// 组件条当前是否可见（视图层推送；manager 拿不到 notchState/内容状态）
    private var barVisible = false
    /// 需要实时网速的消费者（岛身展开 / 设置页预览）。引用计数式，避免互相 stop
    private var consumers: Set<String> = []
    private var observation: Defaults.Observation?

    private init() {
        observation = Defaults.observe(.compactWidgetBar, options: []) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.restartIfNeeded()
            }
        }
        restartIfNeeded()
    }

    /// 视图层登记/注销一个需要网速的消费者（岛身、设置预览）。
    func setConsumer(_ id: String, active: Bool) {
        if active { consumers.insert(id) } else { consumers.remove(id) }
        restartIfNeeded()
    }

    /// 视图层推送组件条可见性（ContentView.widgetBarActive 变化时调用）。
    /// 空闲回落小药丸时条整体不渲染，采样随之停止（延续 8333e2c 消灭恒定唤醒）
    func setBarVisible(_ visible: Bool) {
        guard barVisible != visible else { return }
        barVisible = visible
        restartIfNeeded()
    }

    /// 有消费方才采样：可见的组件条网速块，或组件库设备组勾选了网速/IP/流量。
    /// 可见 ⇒ 总开关必开 ⇒ 采样必开，组件条时钟的自走时（TimelineView）不受影响
    func restartIfNeeded() {
        let neededByBar = barVisible && Defaults[.compactWidgetBar]
        let deviceMetrics = Set(WidgetGroupStore.metrics(for: .device).map(\.rawValue))
        // 只有真的在看（岛身展开或设置预览可见）才按卡采样——
        // 之前只看配置，导致模块一开就 2s 轮询，即使岛身从未展开
        let neededByCard = !consumers.isEmpty
            && Defaults[.enableDeviceCard]
            && !deviceMetrics.isDisjoint(with: ["download", "upload", "dailyTraffic", "localIP", "traffic"])
        (neededByBar || neededByCard) ? start() : stop()
    }

    func start() {
        guard timer == nil else { return }
        if localIP.isEmpty { localIP = Self.primaryIPv4() ?? "" }
        sample()
        // .common：菜单跟踪/拖拽期间网速采样不暂停（差分用真实 elapsed，跳拍不产生错值）
        let t = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.sample()
            }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        lastBytes = nil
        lastDate = nil
        download = 0
        upload = 0
    }

    /// 采样一次并差分出速率。
    func sample() {
        var rx: Int64 = 0
        var tx: Int64 = 0
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return }
        defer { freeifaddrs(first) }

        var pointer: UnsafeMutablePointer<ifaddrs>? = first
        while let item = pointer {
            let iface = item.pointee
            if let addr = iface.ifa_addr,
               addr.pointee.sa_family == UInt8(AF_LINK),
               let data = iface.ifa_data {
                let name = String(cString: iface.ifa_name)
                // 排除回环与隧道/桥接：VPN 全隧道下 utun 与物理口会计双份流量，
                // awdl（AirDrop）/bridge 同理
                let lower = name.lowercased()
                if !lower.hasPrefix("lo") && !lower.hasPrefix("utun")
                    && !lower.hasPrefix("awdl") && !lower.hasPrefix("bridge") {
                    let networkData = data.assumingMemoryBound(to: if_data.self).pointee
                    rx += Int64(networkData.ifi_ibytes)
                    tx += Int64(networkData.ifi_obytes)
                }
            }
            pointer = iface.ifa_next
        }

        let now = Date()
        if let previous = lastBytes, let previousDate = lastDate {
            let elapsed = max(now.timeIntervalSince(previousDate), 0.001)
            let dRx = max(rx - previous.rx, 0)
            let dTx = max(tx - previous.tx, 0)
            download = Double(dRx) / elapsed
            upload = Double(dTx) / elapsed
            totalDownload += dRx
            totalUpload += dTx
        }
        lastBytes = (rx, tx)
        lastDate = now
    }

    var downloadText: String {
        Self.speedText(download)
    }

    var uploadText: String {
        Self.speedText(upload)
    }

    /// 主网卡（en0）的 IPv4 地址。
    static func primaryIPv4() -> String? {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return nil }
        defer { freeifaddrs(first) }
        var pointer: UnsafeMutablePointer<ifaddrs>? = first
        var fallback: String?
        while let item = pointer {
            let iface = item.pointee
            if let addr = iface.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET) {
                var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                if getnameinfo(addr, socklen_t(addr.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                    let ip = String(cString: host)
                    if iface.ifa_name.map({ String(cString: $0) }) == "en0" {
                        return ip
                    }
                    if fallback == nil { fallback = ip }
                }
            }
            pointer = iface.ifa_next
        }
        return fallback
    }

    /// 自适应单位：B/s → K/s → M/s。
    static func speedText(_ bytesPerSecond: Double) -> String {
        if bytesPerSecond >= 1_048_576 {
            return String(format: "%.1fM/s", bytesPerSecond / 1_048_576)
        }
        if bytesPerSecond >= 1024 {
            return String(format: "%.0fK/s", bytesPerSecond / 1024)
        }
        return String(format: "%.0fB/s", bytesPerSecond)
    }
}
