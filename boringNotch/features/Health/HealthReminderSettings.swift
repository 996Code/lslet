//
//  HealthReminderSettings.swift
//  Islet · 健康提醒
//
//  设置页的健康提醒分区。
//

import SwiftUI
import Defaults

struct HealthReminderSettings: View {
    @Default(.enableWaterReminder) private var waterEnabled
    @Default(.waterReminderInterval) private var waterInterval
    @Default(.enableStretchReminder) private var stretchEnabled
    @Default(.stretchReminderInterval) private var stretchInterval

    var body: some View {
        Form {
            Section {
                Defaults.Toggle(key: .enableWaterReminder) {
                    Text("喝水提醒")
                }
                Stepper("每 \(waterInterval) 分钟", value: $waterInterval, in: 5...180, step: 5)
                    .disabled(!waterEnabled)
            } header: {
                Text("喝水")
            }

            Section {
                Defaults.Toggle(key: .enableStretchReminder) {
                    Text("久坐提醒")
                }
                Stepper("每 \(stretchInterval) 分钟", value: $stretchInterval, in: 10...180, step: 5)
                    .disabled(!stretchEnabled)
            } header: {
                Text("站起来活动")
            } footer: {
                Text("久坐后提醒你起来活动一下。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
