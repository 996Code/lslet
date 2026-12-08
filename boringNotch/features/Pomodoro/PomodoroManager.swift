//
//  PomodoroManager.swift
//  Islet · 番茄钟
//
//  番茄钟的状态机与计时。计时基于绝对时间戳计算，避免计时器漂移。
//

import Foundation
import Combine
import Defaults
import UserNotifications

@MainActor
final class PomodoroManager: ObservableObject {

    static let shared = PomodoroManager()

    // MARK: - 状态

    /// 番茄钟阶段。
    enum Phase: String, Equatable {
        case idle
        case working
        case shortBreak
        case longBreak

        var displayName: String {
            switch self {
            case .idle: return "空闲"
            case .working: return "专注中"
            case .shortBreak: return "短休息"
            case .longBreak: return "长休息"
            }
        }

        var symbolName: String {
            switch self {
            case .idle: return "timer"
            case .working: return "brain.head.profile"
            case .shortBreak: return "cup.and.saucer.fill"
            case .longBreak: return "bed.double.fill"
            }
        }
    }

    @Published private(set) var phase: Phase = .idle
    /// 当前阶段的结束时间（绝对时间戳）
    @Published private(set) var phaseEndDate: Date?
    /// 当前阶段的剩余秒数
    @Published private(set) var remaining: TimeInterval = 0
    /// 今日已完成的番茄数
    @Published private(set) var completedToday: Int = 0
    /// 连续完成的工作番茄数（用于决定何时进入长休息）
    @Published private(set) var streak: Int = 0
    /// 阶段结束后等待用户处理（未自动开始下一阶段）——收起条右端显示提醒角标
    @Published private(set) var awaitingAttention: Bool = false
    /// 通知权限被拒（设置页显示引导；此前被拒后静默失效零反馈）
    @Published private(set) var notificationDenied = false

    /// 记录上一个阶段，用于暂停后继续。
    private var lastPhase: Phase = .working

    private var ticker: Task<Void, Never>?
    private var notificationAuthorized = false
    /// 防止重复发起权限申请
    private var authorizationRequested = false

    private init() {
        remaining = 0
        loadTodayCount()
    }

    // MARK: - 配置

    var workDuration: Int {
        get { Defaults[.pomodoroWorkMinutes] }
        set { Defaults[.pomodoroWorkMinutes] = newValue }
    }

    var shortBreakMinutes: Int {
        get { Defaults[.pomodoroShortBreakMinutes] }
        set { Defaults[.pomodoroShortBreakMinutes] = newValue }
    }

    var longBreakMinutes: Int {
        get { Defaults[.pomodoroLongBreakMinutes] }
        set { Defaults[.pomodoroLongBreakMinutes] = newValue }
    }

    /// 长休息前需要完成的工作番茄数。
    var longBreakInterval: Int {
        get { Defaults[.pomodoroLongBreakInterval] }
        set { Defaults[.pomodoroLongBreakInterval] = newValue }
    }

    var autoStartBreaks: Bool {
        get { Defaults[.pomodoroAutoStartBreaks] }
        set { Defaults[.pomodoroAutoStartBreaks] = newValue }
    }

    /// 是否正在计时。
    var isRunning: Bool { phase != .idle }

    // MARK: - 控制

    /// 开始工作阶段。
    func startWorking() {
        transition(to: .working, minutes: workDuration)
    }

    /// 开始短休息。
    func startShortBreak() {
        transition(to: .shortBreak, minutes: shortBreakMinutes)
    }

    /// 开始长休息。
    func startLongBreak() {
        transition(to: .longBreak, minutes: longBreakMinutes)
    }

    /// 暂停（保留剩余时间）。
    func pause() {
        guard isRunning else { return }
        remaining = max(0, phaseEndDate?.timeIntervalSinceNow ?? remaining)
        phaseEndDate = nil
        phase = .idle
        stopTicker()
        cancelScheduledNotifications()
    }

    /// 继续未完成的阶段。
    func resume() {
        guard phase == .idle, remaining > 0 else { return }
        transition(to: lastPhase, seconds: remaining)
    }

    /// 停止并复位。
    func stop() {
        stopTicker()
        phase = .idle
        phaseEndDate = nil
        remaining = 0
        cancelScheduledNotifications()
    }

    /// 跳过当前阶段：专注未完成——不计入今日完成、不推进长休息节奏。
    func skip() {
        advance()
    }

    private func transition(to newPhase: Phase, minutes: Int) {
        transition(to: newPhase, seconds: TimeInterval(minutes * 60))
    }

    private func transition(to newPhase: Phase, seconds: TimeInterval) {
        phase = newPhase
        lastPhase = newPhase
        awaitingAttention = false
        remaining = max(1, seconds)
        phaseEndDate = Date().addingTimeInterval(remaining)
        startTicker()
        ensureNotificationAuthorization()
        scheduleNotification(for: newPhase, after: remaining)
    }

    /// 跳过路径（仅 skip() 调用）：专注不完整不计数，直接进入短休息。
    private func advance() {
        switch phase {
        case .working:
            transition(to: .shortBreak, minutes: shortBreakMinutes)
        case .shortBreak, .longBreak:
            if autoStartBreaks {
                transition(to: .working, minutes: workDuration)
            } else {
                phase = .idle
                phaseEndDate = nil
                remaining = 0
                stopTicker()
            }
        case .idle:
            break
        }
    }

    // MARK: - 计时

    private func startTicker() {
        stopTicker()
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(200))
                guard let self, !Task.isCancelled else { return }

                guard let end = self.phaseEndDate else { return }
                let left = end.timeIntervalSinceNow
                if left <= 0 {
                    self.handlePhaseComplete()
                    return
                }
                // 只在显示整秒变化时发布（1Hz）——200ms 每发会让整树 5Hz 重算
                if Int(left.rounded()) != Int(self.remaining.rounded()) {
                    self.remaining = left
                }
            }
        }
    }

    private func stopTicker() {
        ticker?.cancel()
        ticker = nil
    }

    private func handlePhaseComplete() {
        let finishedPhase = phase
        NotificationCenter.default.post(name: .pomodoroPhaseCompleted, object: nil)

        // 岛上通知展开态：阶段结束在小岛展开提示（对标 Nook X 实时通知）
        if Defaults[.islandNotifications] {
            let message = finishedPhase == .working
                ? String(localized: "Focus session finished. Time for a break.")
                : String(localized: "Break finished. Back to work.")
            BoringViewCoordinator.shared.toggleExpandingView(
                status: true,
                type: .pomodoro,
                message: message,
                icon: finishedPhase == .working ? "cup.and.saucer.fill" : "briefcase.fill"
            )
        }

        if finishedPhase == .working {
            streak += 1
            rollOverIfNeeded()
            completedToday += 1
            saveTodayCount()
            // 长休息判定：连续番茄数自增后按间隔取模（跳过不计数，不参与判定）
            let interval = max(1, longBreakInterval)
            let next: Phase = streak % interval == 0 ? .longBreak : .shortBreak
            if autoStartBreaks {
                transition(to: next, minutes: next == .longBreak ? longBreakMinutes : shortBreakMinutes)
            } else {
                phase = .idle
                phaseEndDate = nil
                remaining = 0
                stopTicker()
                awaitingAttention = true
            }
        } else {
            if autoStartBreaks {
                transition(to: .working, minutes: workDuration)
            } else {
                phase = .idle
                phaseEndDate = nil
                remaining = 0
                stopTicker()
                awaitingAttention = true
            }
        }

        playCompletionSound()
    }

    // MARK: - 通知

    /// 启动时静默检查已授予的通知权限（不触发弹窗）。
    func checkNotificationAuthorizationOnLaunch() {
        UNUserNotificationCenter.current().getNotificationSettings { [weak self] settings in
            Task { @MainActor in
                self?.notificationAuthorized =
                    settings.authorizationStatus == .authorized
                    || settings.authorizationStatus == .provisional
            }
        }
    }

    /// 懒申请：真正开始计时时才请求通知权限。
    private func ensureNotificationAuthorization() {
        guard !notificationAuthorized, !authorizationRequested else { return }
        authorizationRequested = true
        Task { await self.requestNotificationAuthorization() }
    }

    /// 请求通知权限。
    func requestNotificationAuthorization() async {
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        notificationAuthorized = granted
        if !granted {
            // 权限被拒此前零反馈：后台场景阶段提醒直接失效，用户却以为会收到。
            // 岛上通知横幅说清后果（渲染端自带 islandNotifications 开关门控）
            notificationDenied = true
            BoringViewCoordinator.shared.toggleExpandingView(
                status: true,
                type: .pomodoro,
                message: String(localized: "Notifications are off; you won't get phase alerts while Islet is in the background"),
                icon: "bell.slash.fill"
            )
        } else {
            notificationDenied = false
        }
        // 授权成功时当前阶段可能已在计时，补排一次阶段结束通知
        if granted, isRunning, let end = phaseEndDate {
            scheduleNotification(for: phase, after: max(1, end.timeIntervalSinceNow))
        }
    }

    private func scheduleNotification(for phase: Phase, after seconds: TimeInterval) {
        guard notificationAuthorized else { return }

        let content = UNMutableNotificationContent()
        content.title = String(localized: "Pomodoro")
        switch phase {
        case .working:
            content.body = String(localized: "Focus session finished. Time for a break.")
        case .shortBreak:
            content.body = String(localized: "Short break finished. Back to work.")
        case .longBreak:
            content.body = String(localized: "Long break finished. Back to work.")
        case .idle:
            return
        }
        content.sound = .default

        // 固定 identifier：新排期自动顶替旧排期，暂停/停止时按 id 撤销，
        // 避免暂停后旧通知照发、反复暂停越积越多
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, seconds), repeats: false)
        let request = UNNotificationRequest(
            identifier: Self.phaseNotificationIdentifier,
            content: content,
            trigger: trigger
        )
        UNUserNotificationCenter.current().add(request)
    }

    /// 撤销已排期的阶段结束通知（暂停/停止时调用）。
    private func cancelScheduledNotifications() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(
            withIdentifiers: [Self.phaseNotificationIdentifier])
    }

    private func playCompletionSound() {
        AudioPlayer().play(fileName: "boring", fileExtension: "m4a")
    }

    // MARK: - 统计

    /// 阶段结束通知的固定 identifier（新排期顶替旧排期）。
    private static let phaseNotificationIdentifier = "pomodoro-phase"

    /// 今日所属日期键（固定公历 + POSIX，防系统非公历日历导致日期键漂移）。
    private static let dayKeyFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private var todayKey: String { Self.dayKeyFormatter.string(from: Date()) }

    private func loadTodayCount() {
        // 连续番茄数跨天保留（决定长休息节奏，不属于"今日"统计）
        streak = Defaults[.pomodoroStreak]
        // 存储的日期不是今天（隔夜/跨天）→ 今日计数清零
        if Defaults[.pomodoroCountDate] != todayKey {
            completedToday = 0
            Defaults[.pomodoroCompletedToday] = 0
            Defaults[.pomodoroCountDate] = todayKey
            return
        }
        completedToday = Defaults[.pomodoroCompletedToday]
    }

    private func saveTodayCount() {
        Defaults[.pomodoroCompletedToday] = completedToday
        Defaults[.pomodoroCountDate] = todayKey
        Defaults[.pomodoroStreak] = streak
    }

    /// 应用持续运行跨过午夜时，先清零昨日计数。
    private func rollOverIfNeeded() {
        if todayKey != Defaults[.pomodoroCountDate] {
            completedToday = 0
            Defaults[.pomodoroCountDate] = todayKey
        }
    }

    /// 重置今日统计（设置页手动触发）。
    func resetTodayCount() {
        completedToday = 0
        saveTodayCount()
    }
}

extension Notification.Name {
    static let pomodoroPhaseCompleted = Notification.Name("pomodoroPhaseCompleted")
}
