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

    private var timer: Timer?
    private var lastBytes: (rx: Int64, tx: Int64)?
    private var lastDate: Date?
    private var observation: Defaults.Observation?

    private init() {
        restartIfNeeded()
        observation = Defaults.observe(.widgetBarShowNetwork, options: []) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.restartIfNeeded()
            }
        }
    }

    func restartIfNeeded() {
        Defaults[.widgetBarShowNetwork] ? start() : stop()
    }

    func start() {
        guard timer == nil else { return }
        sample()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.sample()
            }
        }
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
                // 排除回环，其余物理/虚拟接口一并统计
                if !name.hasPrefix("lo") {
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
            download = max(Double(rx - previous.rx) / elapsed, 0)
            upload = max(Double(tx - previous.tx) / elapsed, 0)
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
