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
                Text("设备")
            } footer: {
                Text("指标每 2 秒采样一次。温度读取自 SMC，部分机型可能不可用（显示 —）。")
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
            Text("显示内容")
        } footer: {
            Text("勾选在设备卡中显示的指标，最多同时显示 4 个。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .alert("最多同时显示 4 个指标", isPresented: $showLimitAlert) {
            Button("好的", role: .cancel) {}
        } message: {
            Text("请先关闭一个指标，再开启新的。")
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
