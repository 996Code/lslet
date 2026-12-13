//
//  PomodoroSettings.swift
//  Islet · 番茄钟
//
//  设置页的番茄钟分区。
//

import SwiftUI
import Defaults
import UserNotifications

struct PomodoroSettings: View {
    @Default(.enablePomodoro) private var enablePomodoro
    @Default(.pomodoroWorkMinutes) private var workMinutes
    @Default(.pomodoroShortBreakMinutes) private var shortBreakMinutes
    @Default(.pomodoroLongBreakMinutes) private var longBreakMinutes
    @Default(.pomodoroLongBreakInterval) private var longBreakInterval
    @Default(.pomodoroAutoStartBreaks) private var autoStartBreaks

    @ObservedObject private var pomodoroManager = PomodoroManager.shared
    /// 权限以系统实时状态为准（用户可能事后在系统设置里改过）
    @State private var notificationsDenied = false

    var body: some View {
        IsletSettingsForm(title: "Pomodoro") {
            Section {
                Defaults.Toggle(key: .enablePomodoro) {
                    Text("Show pomodoro in the notch")
                }
            } footer: {
                Text("The timer keeps running while Islet is in the background, and the countdown follows the system clock so it never drifts.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Stepper(value: $workMinutes, in: 1...120, step: 5) {
                    stepperLabel("Focus duration", value: "\(workMinutes) minutes")
                }
                Stepper(value: $shortBreakMinutes, in: 1...30) {
                    stepperLabel("Short break", value: "\(shortBreakMinutes) minutes")
                }
                Stepper(value: $longBreakMinutes, in: 1...60, step: 5) {
                    stepperLabel("Long break", value: "\(longBreakMinutes) minutes")
                }
                Stepper(value: $longBreakInterval, in: 2...12) {
                    stepperLabel("Long break after", value: "\(longBreakInterval) pomodoros")
                }
            } header: {
                 IsletFormSectionHeader("Durations")
                }

            Section {
                Defaults.Toggle(key: .pomodoroAutoStartBreaks) {
                    Text("Auto-start breaks")
                }
            } header: {
                 IsletFormSectionHeader("Behavior")
                }

            Section {
                LabeledContent("Completed today") {
                    Text("\(pomodoroManager.completedToday)")
                        .foregroundStyle(.secondary)
                }
                Button("Reset today's count") {
                    pomodoroManager.resetTodayCount()
                }
            } header: {
                 IsletFormSectionHeader("Statistics")
                }

            if notificationsDenied {
                // 通知权限被拒时后台提醒静默失效——常驻红字引导去开启
                Section {
                    HStack(spacing: 6) {
                        Image(systemName: "bell.slash.fill")
                            .foregroundStyle(.red)
                        Text("Notifications are off; you won't get phase alerts while Islet is in the background")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                    Button("Open notification settings") {
                        // 深链到本 App 的通知子页（实测 ?id= 有效；
                        // 上游的 com.apple.preference.security?Privacy_Notifications
                        // 打开的是「隐私与安全性」，通知从来不在那个页面）
                        let id = Bundle.main.bundleIdentifier ?? "com.islet.app"
                        if let url = URL(
                            string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(id)"
                        ) {
                            NSWorkspace.shared.open(url)
                        }
                    }
                }
            }
        }
        .onAppear {
            Task {
                let settings = await UNUserNotificationCenter.current().notificationSettings()
                notificationsDenied = settings.authorizationStatus == .denied
            }
        }
        .onChange(of: enablePomodoro) { _, _ in
            NotificationCenter.default.post(name: .expandedSizeChanged, object: nil)
        }
    }

    /// Stepper 的标签行：标题在左，当前值在右。
    private func stepperLabel(_ title: LocalizedStringKey, value: LocalizedStringKey) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value)
                .foregroundStyle(.secondary)
        }
    }
}
