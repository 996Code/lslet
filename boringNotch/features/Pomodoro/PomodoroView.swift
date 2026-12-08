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
        // 按分配宽度自适应：窄卡（1 格）精简为一行计时 + 开始按钮
        GeometryReader { geo in
            if geo.size.width < 190 {
                compactPanel
            } else {
                fullPanel
            }
        }
    }

    /// 窄卡（1 格）：两行布局——上行计时与阶段，下行启动类型按钮
    private var compactPanel: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: pomodoroManager.phase.symbolName)
                    .font(.system(size: 15, weight: .light))
                    .foregroundStyle(accentColor)

                Text(pomodoroManager.remaining.formattedTimer)
                    .font(.system(size: 16, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)

                Spacer(minLength: 0)

                Text("Today")
                    .font(.system(size: 8))
                    .foregroundStyle(.gray)
                Text("\(pomodoroManager.completedToday)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
            }

            HStack(spacing: 10) {
                if pomodoroManager.isRunning {
                    compactCircleButton("pause.fill", help: "Pause", tint: Color.white.opacity(0.12)) {
                        pomodoroManager.pause()
                    }
                    compactCircleButton("forward.fill", help: "Skip", tint: Color.white.opacity(0.12)) {
                        pomodoroManager.skip()
                    }
                    compactCircleButton("stop.fill", help: "Stop", tint: Color.white.opacity(0.12)) {
                        pomodoroManager.stop()
                    }
                } else {
                    compactCircleButton("play.fill", help: "Focus", tint: Color.effectiveAccent.opacity(0.85)) {
                        pomodoroManager.startWorking()
                    }
                    compactCircleButton("cup.and.saucer.fill", help: "Short break", tint: Color.green.opacity(0.75)) {
                        pomodoroManager.startShortBreak()
                    }
                    compactCircleButton("bed.double.fill", help: "Long break", tint: Color.blue.opacity(0.7)) {
                        pomodoroManager.startLongBreak()
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }

    /// 紧凑圆形按钮。28pt 命中区（Apple HIG 建议最小 28pt，原 24pt 偏小）。
    private func compactCircleButton(_ icon: String, help: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(tint, in: Circle())
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
    }

    /// 宽卡：完整面板（图标 + 倒计时 + 今日统计 + 全部按钮）
    private var fullPanel: some View {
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
                    // 开始类型可选：专注 / 短休息 / 长休息
                    Button("Focus") {
                        pomodoroManager.startWorking()
                    }
                    Button("Short break") {
                        pomodoroManager.startShortBreak()
                    }
                    Button("Long break") {
                        pomodoroManager.startLongBreak()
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
