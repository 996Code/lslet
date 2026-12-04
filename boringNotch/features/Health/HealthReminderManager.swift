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
    private var scheduledIdentifiers: [String] = []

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

    var sleepEnabled: Bool {
        get { Defaults[.enableSleepReminder] }
        set {
            Defaults[.enableSleepReminder] = newValue
            rescheduleAll()
        }
    }

    var sleepTime: Date {
        get {
            var components = DateComponents()
            components.hour = Defaults[.sleepReminderHour]
            components.minute = Defaults[.sleepReminderMinute]
            return Calendar.current.date(from: components) ?? Date()
        }
        set {
            let components = Calendar.current.dateComponents([.hour, .minute], from: newValue)
            Defaults[.sleepReminderHour] = components.hour ?? 23
            Defaults[.sleepReminderMinute] = components.minute ?? 0
            rescheduleAll()
        }
    }

    var soundEnabled: Bool {
        get { Defaults[.healthReminderSound] }
        set {
            Defaults[.healthReminderSound] = newValue
            rescheduleAll()
        }
    }

    // MARK: - 权限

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
        guard notificationAuthorized else { return }

        if waterEnabled {
            scheduleRepeating(
                identifier: "health.water",
                title: String(localized: "Time to drink water"),
                body: String(localized: "Take a sip of water and stretch a little."),
                interval: TimeInterval(max(1, waterInterval) * 60),
                delay: TimeInterval(max(1, waterInterval) * 60)
            )
        }

        if stretchEnabled {
            scheduleRepeating(
                identifier: "health.stretch",
                title: String(localized: "Time to stand up"),
                body: String(localized: "You've been sitting for a while. Move around for a minute."),
                interval: TimeInterval(max(1, stretchInterval) * 60),
                delay: TimeInterval(max(1, stretchInterval) * 60)
            )
        }

        if sleepEnabled {
            scheduleDaily(
                identifier: "health.sleep",
                title: String(localized: "Time to wind down"),
                body: String(localized: "Consider going to bed soon. Good night!"),
                hour: Defaults[.sleepReminderHour],
                minute: Defaults[.sleepReminderMinute]
            )
        }
    }

    /// 立即触发一次提醒（设置页的「测试通知」）。
    func sendTestNotification() {
        guard notificationAuthorized else { return }

        let content = UNMutableNotificationContent()
        content.title = String(localized: "Health reminder")
        content.body = String(localized: "This is what the reminder looks like.")
        content.sound = soundEnabled ? .default : nil

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)
        let request = UNNotificationRequest(
            identifier: "health.test.\(UUID().uuidString)",
            content: content,
            trigger: trigger
        )
        UNUserNotificationCenter.current().add(request)
    }

    // MARK: - 私有

    private func scheduleRepeating(
        identifier: String,
        title: String,
        body: String,
        interval: TimeInterval,
        delay: TimeInterval
    ) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = soundEnabled ? .default : nil

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: true)
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request)
        scheduledIdentifiers.append(identifier)
    }

    private func scheduleDaily(
        identifier: String,
        title: String,
        body: String,
        hour: Int,
        minute: Int
    ) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = soundEnabled ? .default : nil

        var components = DateComponents()
        components.hour = hour
        components.minute = minute

        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request)
        scheduledIdentifiers.append(identifier)
    }

    private func clearScheduled() {
        let center = UNUserNotificationCenter.current()
        for identifier in scheduledIdentifiers {
            center.removePendingNotificationRequests(withIdentifiers: [identifier])
        }
        scheduledIdentifiers.removeAll()
    }
}
