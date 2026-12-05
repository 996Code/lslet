//
//  DeviceSettings.swift
//  Islet · 设备卡片
//
//  设置页的设备信息分区。
//

import Defaults
import SwiftUI

struct DeviceSettings: View {
    @Default(.enableDeviceCard) private var enableDeviceCard

    var body: some View {
        Section {
            Defaults.Toggle(key: .enableDeviceCard) {
                Text("Show device info card in the dashboard")
            }
        } header: {
            Text("Device")
        } footer: {
            Text("CPU, memory, GPU and disk usage sampled every 2 seconds. Temperatures are read from SMC and may be unavailable on some Macs.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .onChange(of: enableDeviceCard) { _, _ in
            NotificationCenter.default.post(name: .expandedSizeChanged, object: nil)
        }
    }
}
