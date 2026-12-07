//
//  PomodoroSettings.swift
//  Islet · 番茄钟
//
//  设置页的番茄钟分区。
//

import SwiftUI
import Defaults

struct PomodoroSettings: View {
    @Default(.enablePomodoro) private var enablePomodoro
    @Default(.pomodoroWorkMinutes) private var workMinutes
    @Default(.pomodoroShortBreakMinutes) private var shortBreakMinutes
    @Default(.pomodoroLongBreakMinutes) private var longBreakMinutes
    @Default(.pomodoroLongBreakInterval) private var longBreakInterval
    @Default(.pomodoroAutoStartBreaks) private var autoStartBreaks

    @ObservedObject private var pomodoroManager = PomodoroManager.shared

    var body: some View {
        Form {
            Section {
                Defaults.Toggle(key: .enablePomodoro) {
                    Text("在刘海中显示番茄钟")
                }
            } header: {
                Text("番茄钟")
            } footer: {
                Text("The timer keeps running while Islet is in the background, and the countdown follows the system clock so it never drifts.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Stepper(value: $workMinutes, in: 1...120, step: 5) {
                    stepperLabel("Focus duration", value: "\(workMinutes) 分钟")
                }
                Stepper(value: $shortBreakMinutes, in: 1...30) {
                    stepperLabel("Short break", value: "\(shortBreakMinutes) 分钟")
                }
                Stepper(value: $longBreakMinutes, in: 1...60, step: 5) {
                    stepperLabel("Long break", value: "\(longBreakMinutes) 分钟")
                }
                Stepper(value: $longBreakInterval, in: 2...12) {
                    stepperLabel("Long break after", value: "\(longBreakInterval) 个番茄")
                }
            } header: {
                Text("时长")
            }

            Section {
                Defaults.Toggle(key: .pomodoroAutoStartBreaks) {
                    Text("自动开始休息")
                }
            } header: {
                Text("行为")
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
                Text("统计")
            }
        }
        .formStyle(.grouped)
        .onChange(of: enablePomodoro) { _, _ in
            NotificationCenter.default.post(name: .expandedSizeChanged, object: nil)
        }
    }

    /// Stepper 的标签行：标题在左，当前值在右。
    private func stepperLabel(_ title: LocalizedStringKey, value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value)
                .foregroundStyle(.secondary)
        }
    }
}
