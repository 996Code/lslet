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
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: pomodoroManager.phase.symbolName)
                    .font(.system(size: 30, weight: .light))
                    .foregroundStyle(accentColor)
                    .frame(width: 40)

                VStack(alignment: .leading, spacing: 2) {
                    Text(pomodoroManager.phase.displayName)
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text(pomodoroManager.remaining.formattedTimer)
                        .font(.system(size: 24, weight: .medium).monospacedDigit())
                        .foregroundStyle(.white)
                }

                Spacer(minLength: 0)

                VStack(alignment: .trailing, spacing: 2) {
                    Text("Today")
                        .font(.caption)
                        .foregroundStyle(.gray)
                    Text("\(pomodoroManager.completedToday)")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.white)
                }
            }

            HStack(spacing: 8) {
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
            .controlSize(.small)
        }
        .frame(width: 230, alignment: .leading)
        .padding(.vertical, 4)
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
