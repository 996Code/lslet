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
        IsletSettingsForm(title: "Health reminders") {
            Section {
                Defaults.Toggle(key: .enableWaterReminder) {
                    Text("Water reminder")
                }
                Stepper("Every \(waterInterval) minutes", value: $waterInterval, in: 5...180, step: 5)
                    .disabled(!waterEnabled)
            } header: {
                IsletFormSectionHeader("Water")
            } footer: {
                Text("A gentle reminder to drink water at the interval you set.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Defaults.Toggle(key: .enableStretchReminder) {
                    Text("Sedentary reminder")
                }
                Stepper("Every \(stretchInterval) minutes", value: $stretchInterval, in: 10...180, step: 5)
                    .disabled(!stretchEnabled)
            } header: {
                IsletFormSectionHeader("Stand up and move")
            } footer: {
                Text("A gentle prompt to stand up and move after sitting too long.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
