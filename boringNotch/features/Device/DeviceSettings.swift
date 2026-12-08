//
//  DeviceSettings.swift
//  Islet · 设备卡片
//
//  设置页的设备信息分区：开关 + 显示指标勾选（最多 4 个）。
//

import Defaults
import SwiftUI

struct DeviceSettings: View {
    @Default(.enableDeviceCard) private var enableDeviceCard
    @Default(.deviceCardMetrics) private var visibleMetrics

    var body: some View {
        Form {
            Section {
                Defaults.Toggle(key: .enableDeviceCard) {
                    Text("Show device info card in the dashboard")
                }
            } header: {
                Text("Device")
            } footer: {
                Text("Metrics sample every 2 seconds. Temperatures come from the SMC and may be unavailable on some models (shown as —).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            DeviceMetricsPicker()
        }
        .formStyle(.grouped)
        .onChange(of: enableDeviceCard) { _, _ in
            NotificationCenter.default.post(name: .expandedSizeChanged, object: nil)
        }
    }
}

/// 设备卡显示内容勾选（最多 4 个，超出自动挤掉最早勾选的）。
struct DeviceMetricsPicker: View {
    @Default(.deviceCardMetrics) private var visibleMetrics
    @State private var showLimitAlert = false

    var body: some View {
        Section {
            ForEach(DeviceMetric.allCases) { metric in
                Toggle(isOn: binding(for: metric)) {
                    Label(metric.label, systemImage: metric.icon)
                }
            }
        } header: {
            Text("Visible metrics")
        } footer: {
            Text("Pick the metrics shown on the device card; at most 4 at a time.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .alert("At most 4 metrics", isPresented: $showLimitAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Turn one off before enabling another.")
        }
    }

    private func binding(for metric: DeviceMetric) -> Binding<Bool> {
        Binding(
            get: { visibleMetrics.contains(metric.rawValue) },
            set: { on in
                var list = visibleMetrics
                if on {
                    // 已满 4 个：不自动关闭，提示用户先关一个
                    if !list.contains(metric.rawValue) {
                        if list.count >= 4 {
                            showLimitAlert = true
                            return
                        }
                        list.append(metric.rawValue)
                    }
                } else {
                    list.removeAll { $0 == metric.rawValue }
                }
                visibleMetrics = list
            }
        )
    }
}
