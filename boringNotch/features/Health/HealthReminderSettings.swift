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
    @Default(.enableSleepReminder) private var sleepEnabled
    @Default(.sleepReminderHour) private var sleepHour
    @Default(.sleepReminderMinute) private var sleepMinute
    @Default(.healthReminderSound) private var soundEnabled

    @ObservedObject private var healthManager = HealthReminderManager.shared
    @State private var sleepTime = Date()

    var body: some View {
        Form {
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
                Defaults.Toggle(key: .enableSleepReminder) {
                    Text("Bedtime reminder")
                }
                DatePicker(
                    "Reminder time",
                    selection: $sleepTime,
                    displayedComponents: .hourAndMinute
                )
                .disabled(!sleepEnabled)
                .onChange(of: sleepTime) { _, newValue in
                    let components = Calendar.current.dateComponents([.hour, .minute], from: newValue)
                    sleepHour = components.hour ?? 23
                    sleepMinute = components.minute ?? 0
                }
            } header: {
                Text("Bedtime")
            } footer: {
                Text("Sends a gentle reminder at the set time every day.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Defaults.Toggle(key: .healthReminderSound) {
                    Text("Play a sound")
                }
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
        .navigationTitle("Health reminders")
        .onAppear {
            var components = DateComponents()
            components.hour = sleepHour
            components.minute = sleepMinute
            sleepTime = Calendar.current.date(from: components) ?? Date()
        }
    }
}
