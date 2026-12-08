//
//  DeviceCardView.swift
//  Islet · 设备卡片
//
//  看板中的设备信息卡：按 设置 → 设备 里勾选的指标渲染（最多 4 个）。
//  窄卡（1 格）用纯文本行，宽卡（2 格+）带比例条。
//

import Defaults
import SwiftUI

struct DevicePanelView: View {
    @ObservedObject var deviceManager: DeviceManager = .shared
    @ObservedObject var networkManager: NetworkSpeedManager = .shared
    @ObservedObject var batteryModel: BatteryStatusViewModel = .shared
    @Default(.deviceCardMetrics) private var visibleMetrics

    var body: some View {
        // 宽度自适应：≥240pt 用比例条，更窄用纯文本行
        GeometryReader { geo in
            let showBars = geo.size.width >= 240
            VStack(alignment: .leading, spacing: 5) {
                ForEach(visibleMetrics.prefix(4), id: \.self) { raw in
                    if let metric = DeviceMetric(rawValue: raw) {
                        metricRow(metric, showBars: showBars)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        // 生命周期门控：设备卡只在展开看板可见——不可见时（收起态/其它标签）
        // 停采样，省掉每 2s 的 host_processor/IORegistry/SMC 调用。
        // 总闸（模块开关）在 manager 的 restartIfNeeded；start 幂等可重入
        .onAppear { DeviceManager.shared.start() }
        .onDisappear { DeviceManager.shared.stop() }
    }

    // MARK: - 指标行

    @ViewBuilder
    private func metricRow(_ metric: DeviceMetric, showBars: Bool) -> some View {
        let snapshot = deviceManager.snapshot
        switch metric {
        case .cpu:
            usageRow(
                icon: DeviceMetric.cpu.icon,
                label: "CPU",
                fraction: showBars ? snapshot.cpuUsage / 100 : nil,
                detail: {
                    var text = percentText(snapshot.cpuUsage)
                    if showBars, let temp = snapshot.cpuTemp {
                        text += " \(Int(temp.rounded()))°"
                    }
                    return text
                }()
            )
        case .memory:
            usageRow(
                icon: DeviceMetric.memory.icon,
                label: String(localized: "Memory"),
                fraction: showBars ? snapshot.memoryFraction : nil,
                detail: bytePairText(used: snapshot.memoryUsed, total: snapshot.memoryTotal)
            )
        case .gpu:
            usageRow(
                icon: DeviceMetric.gpu.icon,
                label: "GPU",
                fraction: showBars ? snapshot.gpuUsage.map { $0 / 100 } : nil,
                detail: snapshot.gpuUsage.map { percentText($0) } ?? "—"
            )
        case .disk:
            usageRow(
                icon: DeviceMetric.disk.icon,
                label: String(localized: "Disk"),
                fraction: showBars ? snapshot.diskFraction : nil,
                detail: bytePairText(used: snapshot.diskUsed, total: snapshot.diskTotal)
            )
        case .network:
            usageRow(
                icon: DeviceMetric.network.icon,
                label: String(localized: "Network"),
                fraction: nil,
                detail: "↓\(networkManager.downloadText) ↑\(networkManager.uploadText)"
            )
        case .battery:
            let level = Int(batteryModel.levelBattery.isFinite ? batteryModel.levelBattery.rounded() : 0)
            usageRow(
                icon: DeviceMetric.battery.icon,
                label: String(localized: "Battery"),
                fraction: (showBars && batteryModel.levelBattery > 0)
                    ? Double(batteryModel.levelBattery) / 100 : nil,
                detail: batteryModel.levelBattery > 0
                    ? "\(level)%\(batteryModel.isCharging ? " ⚡" : "")"
                    : "—"
            )
        case .ip:
            usageRow(
                icon: DeviceMetric.ip.icon,
                label: String(localized: "Local IP"),
                fraction: nil,
                detail: networkManager.localIP.isEmpty ? "—" : networkManager.localIP
            )
        case .traffic:
            usageRow(
                icon: DeviceMetric.traffic.icon,
                label: String(localized: "Traffic"),
                fraction: nil,
                detail: "\(formatGB(Double(networkManager.totalDownload)))/\(formatGB(Double(networkManager.totalUpload)))"
            )
        }
    }

    /// 单行指标：图标 + 标签 + 迷你条（fraction 为 nil 时不画条）+ 右侧数值。
    private func usageRow(icon: String, label: String, fraction: Double?, detail: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 9))
                .foregroundStyle(.white.opacity(0.55))
                .frame(width: 10)

            Text(LocalizedStringKey(label))
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.8))
                .frame(width: 28, alignment: .leading)
                .lineLimit(1)

            if let fraction {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.14))
                        Capsule().fill(Color.white.opacity(0.7))
                            .frame(width: max(2, geo.size.width * min(max(fraction, 0), 1)))
                    }
                    .frame(height: 4)
                    .frame(maxHeight: .infinity, alignment: .center)
                }

                Text(detail)
                    .font(.system(size: 9, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.65))
                    .lineLimit(1)
                    .frame(alignment: .trailing)
            } else {
                Spacer(minLength: 0)
                Text(detail)
                    .font(.system(size: 9, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.65))
                    .lineLimit(1)
            }
        }
        .frame(height: 16)
    }

    private func percentText(_ value: Double) -> String {
        "\(Int(value.rounded()))%"
    }

    /// 字节对展示："26.6G/128G"、"1.13/1.81T"。
    private func bytePairText(used: Double, total: Double) -> String {
        "\(formatGB(used))/\(formatGB(total))"
    }

    private func formatGB(_ bytes: Double) -> String {
        let gb = bytes / 1_073_741_824
        if gb >= 1024 { return String(format: "%.2fT", gb / 1024) }
        if gb >= 100 { return String(format: "%.0fG", gb) }
        return String(format: "%.1fG", gb)
    }

}
