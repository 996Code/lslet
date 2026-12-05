//
//  DeviceCardView.swift
//  Islet · 设备卡片
//
//  看板中的设备信息卡：CPU / 内存 / GPU / 磁盘迷你条 + 温度。
//

import Defaults
import SwiftUI

struct DevicePanelView: View {
    @ObservedObject var deviceManager: DeviceManager = .shared

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            deviceRows
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var deviceRows: some View {
        Group {
            let cpuDetail = cpuDetailText
            usageRow(
                icon: "cpu",
                label: "CPU",
                fraction: deviceManager.snapshot.cpuUsage / 100,
                detail: cpuDetail
            )

            usageRow(
                icon: "memorychip",
                label: "Memory",
                fraction: deviceManager.snapshot.memoryFraction,
                detail: bytePairText(used: deviceManager.snapshot.memoryUsed, total: deviceManager.snapshot.memoryTotal)
            )

            if let gpuUsage = deviceManager.snapshot.gpuUsage {
                usageRow(
                    icon: "bolt.horizontal",
                    label: "GPU",
                    fraction: gpuUsage / 100,
                    detail: temperatureText(deviceManager.snapshot.gpuTemp) ?? percentText(gpuUsage)
                )
            }

            usageRow(
                icon: "internaldrive",
                label: "Disk",
                fraction: deviceManager.snapshot.diskFraction,
                detail: bytePairText(used: deviceManager.snapshot.diskUsed, total: deviceManager.snapshot.diskTotal)
            )
        }
    }

    /// CPU 行数值：SMC 温度可用显示「18% 45°」；否则热状态异常时定性提示。
    private var cpuDetailText: String {
        var text = percentText(deviceManager.snapshot.cpuUsage)
        if let temp = deviceManager.snapshot.cpuTemp {
            text += " \(Int(temp.rounded()))°"
        } else {
            switch deviceManager.snapshot.thermalState {
            case .fair: text += " " + String(localized: "Warm")
            case .serious: text += " " + String(localized: "Hot")
            case .critical: text += " " + String(localized: "Overheated")
            case .nominal: break
            @unknown default: break
            }
        }
        return text
    }

    /// 单行指标：图标 + 标签 + 迷你条 + 右侧数值。
    private func usageRow(icon: String, label: String, fraction: Double, detail: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 9))
                .foregroundStyle(.white.opacity(0.55))
                .frame(width: 12)

            Text(LocalizedStringKey(label))
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.8))
                .frame(width: 30, alignment: .leading)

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
                .frame(width: 62, alignment: .trailing)
                .lineLimit(1)
        }
        .frame(height: 16)
    }

    private func percentText(_ value: Double) -> String {
        "\(Int(value.rounded()))%"
    }

    private func temperatureText(_ value: Double?) -> String? {
        guard let value else { return nil }
        return "\(Int(value.rounded()))°"
    }

    /// 字节对展示："12.3 / 24 GB"。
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
