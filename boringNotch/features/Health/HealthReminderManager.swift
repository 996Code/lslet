//
//  HealthReminderManager.swift
//  Islet · 健康提醒
//
//  喝水 / 久坐 / 入睡三个独立的循环提醒，用本地通知实现。
//

import Foundation
import Combine
import Defaults
import UserNotifications

@MainActor
final class HealthReminderManager: ObservableObject {

    static let shared = HealthReminderManager()

    private var notificationAuthorized = false
    /// 防止重复发起权限申请
    private var authorizationRequested = false
    private var scheduledIdentifiers: [String] = []
    /// 岛上通知展开态的触发定时器（与系统通知同节奏）
    private var bannerTimers: [Timer] = []

    private init() {}

    // MARK: - 配置

    var waterEnabled: Bool {
        get { Defaults[.enableWaterReminder] }
        set {
            Defaults[.enableWaterReminder] = newValue
            rescheduleAll()
        }
    }

    var waterInterval: Int {
        get { Defaults[.waterReminderInterval] }
        set {
            Defaults[.waterReminderInterval] = newValue
            rescheduleAll()
        }
    }

    var stretchEnabled: Bool {
        get { Defaults[.enableStretchReminder] }
        set {
            Defaults[.enableStretchReminder] = newValue
            rescheduleAll()
        }
    }

    var stretchInterval: Int {
        get { Defaults[.stretchReminderInterval] }
        set {
            Defaults[.stretchReminderInterval] = newValue
            rescheduleAll()
        }
    }


    // MARK: - 权限

    /// 启动时静默检查已授予的通知权限（不触发弹窗），已授权则恢复排期。
    func checkNotificationAuthorizationOnLaunch() {
        UNUserNotificationCenter.current().getNotificationSettings { [weak self] settings in
            Task { @MainActor in
                guard let self else { return }
                self.notificationAuthorized =
                    settings.authorizationStatus == .authorized
                    || settings.authorizationStatus == .provisional
                if self.notificationAuthorized {
                    self.rescheduleAll()
                }
            }
        }
    }

    /// 懒申请：任一提醒开关打开且尚未授权时才请求。
    private func ensureNotificationAuthorization() {
        guard !authorizationRequested else { return }
        authorizationRequested = true
        Task { await self.requestNotificationAuthorization() }
    }

    /// 请求通知权限。
    func requestNotificationAuthorization() async {
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        notificationAuthorized = granted
        if granted {
            rescheduleAll()
        }
    }

    // MARK: - 排期

    /// 依据当前设置重新排期所有提醒。
    func rescheduleAll() {
        clearScheduled()
        guard notificationAuthorized else {
            // 懒申请：有提醒开启但尚未授权时才弹权限请求
            if waterEnabled || stretchEnabled {
                ensureNotificationAuthorization()
            }
            return
        }

        if waterEnabled {
            scheduleRepeating(
                identifier: "health.water",
                title: String(localized: "Time to drink water"),
                body: String(localized: "Take a sip of water and stretch a little."),
                icon: "drop.fill",
                interval: TimeInterval(max(1, waterInterval) * 60),
                delay: TimeInterval(max(1, waterInterval) * 60)
            )
        }

        if stretchEnabled {
            scheduleRepeating(
                identifier: "health.stretch",
                title: String(localized: "Time to stand up"),
                body: String(localized: "You've been sitting for a while. Move around for a minute."),
                icon: "figure.walk",
                interval: TimeInterval(max(1, stretchInterval) * 60),
                delay: TimeInterval(max(1, stretchInterval) * 60)
            )
        }

    }

    // MARK: - 私有

    private func scheduleRepeating(
        identifier: String,
        title: String,
        body: String,
        icon: String,
        interval: TimeInterval,
        delay: TimeInterval
    ) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: true)
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request)
        scheduledIdentifiers.append(identifier)

        // 岛上通知展开态：与系统通知同节奏，在岛上展开提示
        if Defaults[.islandNotifications] {
            let timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    self?.showIslandBanner(
                        identifier: identifier,
                        title: title,
                        body: body,
                        icon: icon
                    )
                }
            }
            bannerTimers.append(timer)
        }
    }

    /// 在小岛展开健康提醒，并移除刚送达的系统通知避免重复打扰。
    private func showIslandBanner(identifier: String, title: String, body: String, icon: String) {
        BoringViewCoordinator.shared.toggleExpandingView(
            status: true,
            type: .health,
            message: body.isEmpty ? title : body,
            icon: icon
        )
        let center = UNUserNotificationCenter.current()
        center.getDeliveredNotifications { notifications in
            let ids = notifications
                .map(\.request.identifier)
                .filter { $0.hasPrefix("health.") }
            center.removeDeliveredNotifications(withIdentifiers: ids)
        }
    }

    private func clearScheduled() {
        let center = UNUserNotificationCenter.current()
        for identifier in scheduledIdentifiers {
            center.removePendingNotificationRequests(withIdentifiers: [identifier])
        }
        scheduledIdentifiers.removeAll()
        for timer in bannerTimers {
            timer.invalidate()
        }
        bannerTimers.removeAll()
    }
}
