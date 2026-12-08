//
//  HealthReminderManager.swift
//  Islet · 健康提醒
//
//  喝水 / 久坐 / 入睡三个独立的循环提醒，用本地通知实现。
//

import Foundation
import Combine
import Defaults
import os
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
    /// 键观察必须持有 token，否则返回值释放时观察立即注销（handler 一次都不会触发）
    private var settingsObservation: (any Defaults.Observation)?

    private init() {
        // 设置页通过 @Default 直接写键（绕过 didSet），这里监听键变化统一重排
        settingsObservation = Defaults.observe(
            keys: .enableWaterReminder, .waterReminderInterval,
            .enableStretchReminder, .stretchReminderInterval,
            .islandNotifications,
            options: []
        ) { [weak self] in
            MainActor.assumeIsolated {
                self?.rescheduleAll()
            }
        }
    }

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

    /// 启动时静默检查通知授权（不触发弹窗），随后无条件恢复排期——
    /// 岛上横幅不依赖通知授权，系统通知由 rescheduleAll 内部的授权门禁把关。
    func checkNotificationAuthorizationOnLaunch() {
        UNUserNotificationCenter.current().getNotificationSettings { [weak self] settings in
            Task { @MainActor in
                guard let self else { return }
                self.notificationAuthorized =
                    settings.authorizationStatus == .authorized
                    || settings.authorizationStatus == .provisional
                self.rescheduleAll()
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
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound])
            notificationAuthorized = granted
            Logger(subsystem: "com.islet.app", category: "debug")
                .notice("通知授权结果 granted=\(granted)")
        } catch {
            notificationAuthorized = false
            Logger(subsystem: "com.islet.app", category: "debug")
                .notice("通知授权失败: \(error.localizedDescription)")
        }
        if notificationAuthorized {
            rescheduleAll()
        }
    }

    // MARK: - 排期

    /// 依据当前设置重新排期所有提醒。
    /// 岛上横幅不依赖通知授权；系统通知仅在已授权时排期。
    func rescheduleAll() {
        clearScheduled()

        let waterBody = String(localized: "Take a sip of water and stretch a little.")
        let stretchBody = String(localized: "You've been sitting for a while. Move around for a minute.")

        if waterEnabled {
            if notificationAuthorized {
                scheduleSystemNotification(
                    identifier: "health.water",
                    title: String(localized: "Time to drink water"),
                    body: waterBody,
                    interval: TimeInterval(max(1, waterInterval) * 60)
                )
            }
            scheduleBannerTimer(
                identifier: "health.water",
                body: waterBody,
                icon: "drop.fill",
                interval: TimeInterval(max(1, waterInterval) * 60)
            )
        }

        if stretchEnabled {
            if notificationAuthorized {
                scheduleSystemNotification(
                    identifier: "health.stretch",
                    title: String(localized: "Time to stand up"),
                    body: stretchBody,
                    interval: TimeInterval(max(1, stretchInterval) * 60)
                )
            }
            scheduleBannerTimer(
                identifier: "health.stretch",
                body: stretchBody,
                icon: "figure.walk",
                interval: TimeInterval(max(1, stretchInterval) * 60)
            )
        }

        if (waterEnabled || stretchEnabled) && !notificationAuthorized && !authorizationRequested {
            // 懒申请：仅系统通知需要授权；横幅不受影响
            ensureNotificationAuthorization()
        }
    }

    // MARK: - 私有

    /// 排期系统通知（需授权）。
    private func scheduleSystemNotification(
        identifier: String,
        title: String,
        body: String,
        interval: TimeInterval
    ) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: true)
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request)
        scheduledIdentifiers.append(identifier)
    }

    /// 排期岛上横幅定时器（不依赖通知授权）。
    private func scheduleBannerTimer(
        identifier: String,
        body: String,
        icon: String,
        interval: TimeInterval
    ) {
        guard Defaults[.islandNotifications] else { return }
        // .common：菜单跟踪/拖拽期间计时器不暂停（横幅节奏不受交互打断）
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.showIslandBanner(
                    identifier: identifier,
                    title: "",
                    body: body,
                    icon: icon
                )
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        bannerTimers.append(timer)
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
