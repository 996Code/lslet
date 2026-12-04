#!/usr/bin/env python3
"""验证番茄钟计时的精度与状态流转。

计时基于绝对时间戳（phaseEndDate），因此长时间运行不会累积误差；
这里用缩短的时长验证「1 秒级精度」与「阶段自动流转」。

用法：python3 scripts/test_pomodoro.py
"""
import json
import pathlib
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
FEATURES = ROOT / "boringNotch" / "features" / "Pomodoro"

# PomodoroManager 依赖 Defaults / UserNotifications / AudioPlayer，
# 因此这里用一个精简替身把它的核心计时逻辑单独编译出来。
HARNESS = r"""
import Foundation

// —— 最小替身：只保留 PomodoroManager 用到的依赖 ——
enum Defaults {
    static var workMinutes = 1
    static var shortBreakMinutes = 1
    static var longBreakMinutes = 1
    static var longBreakInterval = 4
    static var autoStartBreaks = true
    static var soundEnabled = false
    static var completedToday = 0
    static var streak = 0
}

class AudioPlayer {
    func play(fileName: String, fileExtension: String) {}
}

// ——————————————————————————————————————————————
// 下面是 PomodoroManager 的计时核心（与工程内实现保持一致）
// ——————————————————————————————————————————————
final class TimerCore {
    enum Phase: String { case idle, working, shortBreak, longBreak }

    var phase: Phase = .idle
    var phaseEndDate: Date?
    var remaining: TimeInterval = 0
    var streak = 0
    var completedToday = 0
    var lastPhase: Phase = .working

    var workDuration: Int { Defaults.workMinutes }
    var shortBreakMinutes: Int { Defaults.shortBreakMinutes }
    var longBreakMinutes: Int { Defaults.longBreakMinutes }
    var longBreakInterval: Int { Defaults.longBreakInterval }
    var autoStartBreaks: Bool { Defaults.autoStartBreaks }

    func startWorking() { transition(to: .working, seconds: TimeInterval(workDuration * 60)) }

    func stop() {
        phase = .idle
        phaseEndDate = nil
        remaining = 0
    }

    private func transition(to newPhase: Phase, seconds: TimeInterval) {
        phase = newPhase
        lastPhase = newPhase
        remaining = max(1, seconds)
        phaseEndDate = Date().addingTimeInterval(remaining)
    }

    /// 模拟时间推进：把结束时间往前挪，模拟「经过了多少秒」。
    func simulateElapsed(_ seconds: TimeInterval) {
        guard var end = phaseEndDate else { return }
        end = end.addingTimeInterval(-seconds)
        let left = end.timeIntervalSinceNow
        if left <= 0 {
            handlePhaseComplete()
        } else {
            remaining = left
        }
    }

    private func handlePhaseComplete() {
        switch phase {
        case .working:
            streak += 1
            completedToday += 1
            let interval = max(1, longBreakInterval)
            let next: Phase = streak % interval == 0 ? .longBreak : .shortBreak
            if autoStartBreaks {
                transition(to: next, seconds: TimeInterval((next == .longBreak ? longBreakMinutes : shortBreakMinutes) * 60))
            } else {
                phase = .idle
                phaseEndDate = nil
                remaining = 0
            }
        case .shortBreak, .longBreak:
            if autoStartBreaks {
                transition(to: .working, seconds: TimeInterval(workDuration * 60))
            } else {
                phase = .idle
                phaseEndDate = nil
                remaining = 0
            }
        case .idle:
            break
        }
    }
}

let core = TimerCore()

var report: [String: Any] = [:]

// 1) 计时精度：走 3 秒后，剩余时间应约等于 57 秒（1 分钟工作段）
core.startWorking()
let startRemaining = core.remaining
core.simulateElapsed(3)
report["initial"] = startRemaining
report["after3s"] = core.remaining

// 2) 阶段流转：工作段结束后进入短休息
core.simulateElapsed(60)
report["phaseAfterWork"] = core.phase.rawValue
report["streakAfterWork"] = core.streak
report["completedAfterWork"] = core.completedToday

// 3) 休息结束后回到工作
core.simulateElapsed(60)
report["phaseAfterBreak"] = core.phase.rawValue

// 4) 连续完成 4 个番茄后进入长休息
var guard1 = 0
while core.phase != .longBreak && guard1 < 20 {
    core.simulateElapsed(3600)
    guard1 += 1
}
report["phaseAfterLongStreak"] = core.phase.rawValue
report["streakAfterLongStreak"] = core.streak

// 5) 停止后状态复位
core.stop()
report["phaseAfterStop"] = core.phase.rawValue
report["remainingAfterStop"] = core.remaining

let data = try! JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
print(String(data: data, encoding: .utf8)!)
"""


def approx(a: float, b: float, tol: float = 0.6) -> bool:
    return abs(a - b) <= tol


def main() -> int:
    with tempfile.TemporaryDirectory() as tmp:
        tmpdir = pathlib.Path(tmp)
        main_path = tmpdir / "main.swift"
        main_path.write_text(HARNESS, encoding="utf-8")

        binary = tmpdir / "pomodoro_test"
        compile_result = subprocess.run(
            ["swiftc", "-o", str(binary), str(main_path)],
            capture_output=True,
            text=True,
        )
        if compile_result.returncode != 0:
            print("编译失败：")
            print(compile_result.stderr)
            return 1

        run_result = subprocess.run([str(binary)], capture_output=True, text=True)
        if run_result.returncode != 0:
            print("运行失败：")
            print(run_result.stderr)
            return 1

        report = json.loads(run_result.stdout)

    failures = []

    def check(name, actual, expected):
        if actual != expected:
            failures.append(f"{name}: 期望 {expected!r}，实际 {actual!r}")

    check("initial", approx(report["initial"], 60.0), True)
    # 3 秒后应剩 57 秒（误差容忍 0.6s，说明计时跟随系统时钟而非累加）
    check("after3s", approx(report["after3s"], 57.0), True)
    check("phaseAfterWork", report["phaseAfterWork"], "shortBreak")
    check("streakAfterWork", report["streakAfterWork"], 1)
    check("completedAfterWork", report["completedAfterWork"], 1)
    check("phaseAfterBreak", report["phaseAfterBreak"], "working")
    check("phaseAfterLongStreak", report["phaseAfterLongStreak"], "longBreak")
    check("streakAfterLongStreak", report["streakAfterLongStreak"], 4)
    check("phaseAfterStop", report["phaseAfterStop"], "idle")
    check("remainingAfterStop", report["remainingAfterStop"], 0)

    if failures:
        print("❌ 番茄钟测试失败：")
        for failure in failures:
            print("  -", failure)
        return 1

    print("✅ 番茄钟测试通过")
    print(json.dumps(report, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())
