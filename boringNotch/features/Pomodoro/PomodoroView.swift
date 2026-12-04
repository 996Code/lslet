//
//  PomodoroView.swift
//  Islet · 番茄钟
//
//  刘海内的番茄钟展示与展开面板。
//

import SwiftUI
import Defaults

/// 收起状态的番茄钟视图（显示倒计时）。
struct PomodoroCompactView: View {
    @ObservedObject var pomodoroManager: PomodoroManager = .shared

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: pomodoroManager.phase.symbolName)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(accentColor)
            Text(pomodoroManager.remaining.formattedTimer)
                .font(.system(size: 12, weight: .medium).monospacedDigit())
                .foregroundStyle(.white)
        }
    }

    private var accentColor: Color {
        switch pomodoroManager.phase {
        case .idle: return .gray
        case .working: return .orange
        case .shortBreak, .longBreak: return .green
        }
    }
}

/// 展开状态的番茄钟面板。
struct PomodoroPanelView: View {
    @ObservedObject var pomodoroManager: PomodoroManager = .shared

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 9) {
                Image(systemName: pomodoroManager.phase.symbolName)
                    .font(.system(size: 22, weight: .light))
                    .foregroundStyle(accentColor)
                    .frame(width: 26)

                VStack(alignment: .leading, spacing: 0) {
                    Text(pomodoroManager.phase.displayName)
                        .font(.system(size: 10))
                        .foregroundStyle(.gray)
                    Text(pomodoroManager.remaining.formattedTimer)
                        .font(.system(size: 20, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.white)
                }

                Spacer(minLength: 0)

                VStack(alignment: .trailing, spacing: 0) {
                    Text("Today")
                        .font(.system(size: 9))
                        .foregroundStyle(.gray)
                    Text("\(pomodoroManager.completedToday)")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                }
            }

            HStack(spacing: 6) {
                if pomodoroManager.isRunning {
                    Button("Pause") {
                        pomodoroManager.pause()
                    }
                    Button("Skip") {
                        pomodoroManager.skip()
                    }
                    Button("Stop") {
                        pomodoroManager.stop()
                    }
                } else {
                    Button("Start") {
                        pomodoroManager.startWorking()
                    }
                    Button("Reset") {
                        pomodoroManager.stop()
                    }
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.mini)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var accentColor: Color {
        switch pomodoroManager.phase {
        case .idle: return .gray
        case .working: return .orange
        case .shortBreak, .longBreak: return .green
        }
    }
}

extension TimeInterval {
    /// 倒计时格式（mm:ss 或 hh:mm:ss）。
    var formattedTimer: String {
        let total = max(0, Int(self))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }
}
