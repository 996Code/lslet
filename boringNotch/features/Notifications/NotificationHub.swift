//
//  NotificationHub.swift
//  Islet · 通知未读
//
//  Dock 角标（AX）→ 未读汇总 → 收起条最右槽位 / 展开态消息条。
//
//  为什么读 Dock 而不用 UNUserNotificationCenter：后者只能取本 App 自己的
//  通知，别的 App（微信/QQ/ZCode…）在 macOS 上没有任何公开接口可读。
//  Dock 的 AX 树里每个 App 图标暴露 AXStatusLabel（就是角标数字），
//  这是唯一"只要辅助功能权限、只拿数字"的稳定旁路。
//
//  采样按需：只有岛身可见 / 设置预览可见时才轮询，空闲零唤醒。
//

import AppKit
import Defaults
import SwiftUI

// MARK: - 数据

/// Dock 里一个带未读的 App。
struct DockBadge: Identifiable, Equatable {
    let bundleID: String
    let name: String
    let count: Int

    var id: String { bundleID.isEmpty ? name : bundleID }
}

// MARK: - Hub

/// 未读汇总：唯一对外暴露的数据源。
@MainActor
final class NotificationHub: ObservableObject {
    static let shared = NotificationHub()

    @Published private(set) var items: [DockBadge] = []
    /// 未套白名单的完整候选（设置页列举"可监听的应用"用）
    @Published private(set) var candidates: [DockBadge] = []
    /// 白名单里手动添加、但当前没有未读的 App（设置页要显示这些行，计数 0）
    @Published private(set) var pinnedManual: [DockBadge] = []

    /// 未读总数（多个 App 求和，超过 99 仍显示真实值，由 UI 决定是否折成 99+）
    var total: Int { items.reduce(0) { $0 + $1.count } }
    var hasUnread: Bool { total > 0 }

    /// 轮询间隔（Dock 角标变化没有可靠的通知，只能短周期读）
    private let pollInterval: TimeInterval = 3
    private var timer: Timer?
    private var consumers: Set<String> = []
    private var polling = false

    private init() {}

    // MARK: 消费者

    /// 登记一个"正在看"的消费者（岛身展开 / 收起条激活 / 设置预览）。
    func setConsumer(_ id: String, active: Bool) {
        if active { consumers.insert(id) } else { consumers.remove(id) }
        restartIfNeeded()
    }

    private func restartIfNeeded() {
        let wanted = !consumers.isEmpty && Defaults[.notificationsOnIsland]
        if wanted, timer == nil {
            poll()
            let t = Timer(timeInterval: pollInterval, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.poll() }
            }
            RunLoop.main.add(t, forMode: .common)
            timer = t
        } else if !wanted {
            timer?.invalidate()
            timer = nil
            if !items.isEmpty { items = [] }
            if !candidates.isEmpty { candidates = [] }
        }
    }

    // MARK: 采样

    private func poll() {
        guard !polling else { return }
        polling = true
        Task { [weak self] in
            // 在主进程直接读 AX（用户给的是 Islet 主进程的授权；
            // helper 是另一个二进制，需要单独授权，这里不用它）
            let badges = DockBadgeReader.all()
            guard let self else { return }
            self.polling = false
            let filtered = self.applyWhitelist(badges).sorted { $0.count > $1.count }
            if self.candidates != badges { self.candidates = badges }
            let whitelist = Defaults[.notificationAppWhitelist]
            let manual = whitelist
                .filter { bundleID in !badges.contains { $0.bundleID == bundleID } }
                .map { DockBadge(bundleID: $0, name: self.displayName(for: $0), count: 0) }
            if self.pinnedManual != manual { self.pinnedManual = manual }
            guard filtered != self.items else { return }
            withAnimation(.smooth(duration: 0.2)) {
                self.items = filtered
            }
            // 展开态多出/少掉消息行时，面板高度要跟着变
            NotificationCenter.default.post(name: .expandedSizeChanged, object: nil)
        }
    }

    /// 合并两路来源：同 bundleID 取较大未读数。
    private static func merge(_ dock: [DockBadge], _ menu: [DockBadge]) -> [DockBadge] {
        var map: [String: DockBadge] = [:]
        for badge in dock + menu {
            let key = badge.bundleID.isEmpty ? badge.name : badge.bundleID
            if let existing = map[key] {
                if badge.count > existing.count { map[key] = badge }
            } else {
                map[key] = badge
            }
        }
        return Array(map.values)
    }

    /// 白名单：空 = 自动（全部非系统 App）；非空 = 只留清单里的 bundleID。
    private func applyWhitelist(_ badges: [DockBadge]) -> [DockBadge] {
        let whitelist = Defaults[.notificationAppWhitelist]
        guard !whitelist.isEmpty else { return badges }
        return badges.filter { whitelist.contains($0.bundleID) }
    }

    /// 设置页写入白名单后立即重算（不等 3s 轮询），否则勾选后要等 2 秒才有反馈。
    func setWhitelist(_ list: [String]) {
        Defaults[.notificationAppWhitelist] = list
        let badges = DockBadgeReader.all()
        items = applyWhitelist(badges).sorted { $0.count > $1.count }
        candidates = badges
        let manual = list
            .filter { bundleID in !badges.contains { $0.bundleID == bundleID } }
            .map { DockBadge(bundleID: $0, name: displayName(for: $0), count: 0) }
        pinnedManual = manual
    }

    // MARK: 操作

    /// 打开某个 App（点击消息行 / 槽位时用）。
    func openApp(_ bundleID: String) {
        guard !bundleID.isEmpty,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: .init())
    }

    /// 应用图标（NSWorkspace 缓存）。
    func icon(for bundleID: String) -> NSImage? {
        guard !bundleID.isEmpty,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        return NSWorkspace.shared.icon(forFile: url.path)
    }

    /// 应用显示名（白名单手动添加、当前无未读的 App 用）。
    func displayName(for bundleID: String) -> String {
        guard !bundleID.isEmpty,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return bundleID }
        let name = FileManager.default.displayName(atPath: url.path)
        return (name as NSString).deletingPathExtension
    }
}