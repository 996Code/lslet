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
    @ObservedObject private var healthManager = HealthReminderManager.shared

    var body: some View {
        Group {
            Section {
                Defaults.Toggle(key: .enableWaterReminder) {
                    Text("Water reminder")
                }
                Stepper("Every \(waterInterval) minutes", value: $waterInterval, in: 5...180, step: 5)
                    .disabled(!waterEnabled)
            } header: {
                Text("Drink water")
            }

            Section {
                Defaults.Toggle(key: .enableStretchReminder) {
                    Text("Stretch reminder")
                }
                Stepper("Every \(stretchInterval) minutes", value: $stretchInterval, in: 10...180, step: 5)
                    .disabled(!stretchEnabled)
            } header: {
                Text("Stand up")
            } footer: {
                Text("Reminds you to move around after sitting for a while.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Button("Send a test notification") {
                    healthManager.sendTestNotification()
                }
            } header: {
                Text("Notifications")
            } footer: {
                Text("Reminders are delivered as local notifications; you can verify them in System Settings → Notifications → Islet.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
