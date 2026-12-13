//
//  FrontAppManager.swift
//  Islet · 前台应用
//
//  前台 App 追踪 + 今日使用时长。**事件驱动**：只在 App 切换时结算上一位
//  的停留时长并落盘，零轮询——空闲/挂机零成本。
//
//  时长按天存 Defaults（bundleID → 秒），跨启动累计；数据不出本机。
//

import AppKit
import Defaults
import SwiftUI

/// 一条今日使用记录。
struct FrontAppUsage: Identifiable, Equatable {
    let bundleID: String
    let name: String
    let seconds: Int
    let icon: NSImage?

    var id: String { bundleID }

    /// 展示时长：1h24m / 34m / <1m。
    var durationText: String {
        let minutes = seconds / 60
        if minutes < 1 { return "<1m" }
        if minutes < 60 { return "\(minutes)m" }
        return "\(minutes / 60)h\(minutes % 60)m"
    }
}

@MainActor
final class FrontAppManager: ObservableObject {
    static let shared = FrontAppManager()

    /// 当前前台 App（名称 + bundleID + 图标）。
    @Published private(set) var current: FrontAppUsage?
    /// 今日使用 Top（当前 App 置顶，其余按时长降序）。
    @Published private(set) var topApps: [FrontAppUsage] = []

    private var observer: NSObjectProtocol?
    private var activeBundleID: String?
    private var activeSince: Date?

    private init() {
        startTracking()
    }

    /// 事件监听常开（成本≈0，纯事件回调）；是否累计由模块开关决定。
    private func startTracking() {
        guard observer == nil else { return }
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            // 该通知的 userInfo 键（部分 SDK 未导出嵌套常量，直接用键字符串）
            let app = note.userInfo?["NSWorkspaceApplicationKey"] as? NSRunningApplication
            Task { @MainActor in self?.handleActivation(of: app) }
        }
        // 起始状态：当前前台 App
        handleActivation(of: NSWorkspace.shared.frontmostApplication)
    }

    /// 切换前台：结算上一个 App 的停留时长，切到新的。
    private func handleActivation(of app: NSRunningApplication?) {
        let now = Date()
        settle(at: now)

        if let app, let bundleID = app.bundleIdentifier, !bundleID.isEmpty {
            let name = app.localizedName ?? bundleID
            current = FrontAppUsage(
                bundleID: bundleID,
                name: name,
                seconds: todaySeconds(for: bundleID),
                icon: app.icon
            )
            activeBundleID = bundleID
            activeSince = now
        } else {
            current = nil
            activeBundleID = nil
            activeSince = now
        }
        publishTopApps()
    }

    /// 结算 activeSince → now 的时长给 activeBundleID。
    private func settle(at now: Date) {
        guard Defaults[.showFrontAppCard],
              let id = activeBundleID,
              let since = activeSince else {
            activeSince = now
            return
        }
        let seconds = now.timeIntervalSince(since)
        activeSince = now
        guard seconds >= 1, Defaults[.showFrontAppCard] else { return }
        accumulate(id: id, seconds: seconds)
    }

    // MARK: 存储

    private var usageDate: String {
        get { Defaults[.frontAppUsageDate] }
        set { Defaults[.frontAppUsageDate] = newValue }
    }

    private func todaySeconds(for bundleID: String) -> Int {
        rolloverIfNeeded()
        return Int(Defaults[.frontAppUsage][bundleID] ?? 0)
    }

    private func accumulate(id bundleID: String, seconds: TimeInterval) {
        rolloverIfNeeded()
        var map = Defaults[.frontAppUsage]
        map[bundleID, default: 0] += seconds
        Defaults[.frontAppUsage] = map
    }

    /// 跨天清零。
    private func rolloverIfNeeded() {
        let today = Self.dayKey(Date())
        if usageDate != today {
            usageDate = today
            Defaults[.frontAppUsage] = [:]
        }
    }

    private nonisolated static func dayKey(_ date: Date) -> String {
        DateFormatter.localizedString(from: date, dateStyle: .short, timeStyle: .none)
    }

    // MARK: 展示

    /// 卡片刷新入口（onAppear 调用）：结算挂起时长并重建 Top 列表。
    func refresh() {
        settle(at: Date())
        publishTopApps()
    }

    private func publishTopApps() {
        rolloverIfNeeded()
        let map = Defaults[.frontAppUsage]
        var usages = map.map { bundleID, seconds -> FrontAppUsage in
            let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first
            let name = app?.localizedName
                ?? (NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
                    .map { FileManager.default.displayName(atPath: $0.path) })
                ?? bundleID
            return FrontAppUsage(
                bundleID: bundleID,
                name: name,
                seconds: Int(seconds),
                icon: app?.icon ?? NSWorkspace.shared
                    .urlForApplication(withBundleIdentifier: bundleID)
                    .map { NSWorkspace.shared.icon(forFile: $0.path) }
            )
        }
        usages.sort { $0.seconds > $1.seconds }
        // 当前 App 置顶（即使今天刚开始用）
        if let current, !usages.contains(where: { $0.bundleID == current.bundleID }) {
            usages.insert(current, at: 0)
        } else if let current, let index = usages.firstIndex(where: { $0.bundleID == current.bundleID }) {
            usages.remove(at: index)
            usages.insert(current, at: 0)
        }
        topApps = Array(usages.prefix(5))
    }
}
