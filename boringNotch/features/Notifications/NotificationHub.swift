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
    /// 「监听的应用」固定列表：已见过的全部带角标 App（只增不减，按显示名排序）。
    /// 之前设置页用"当轮有角标的 App"凑行——顺序和条目每轮漂移、取消勾选
    /// 又没未读的 App 直接消失（勾不回来）。注册表持久化，行稳定。
    @Published private(set) var knownApps: [DockBadge] = []

    /// 未读总数（多个 App 求和，超过 99 仍显示真实值，由 UI 决定是否折成 99+）
    var total: Int { items.reduce(0) { $0 + $1.count } }
    var hasUnread: Bool { total > 0 }

    /// 轮询节奏：空闲 3s 一采；检测到用户切换/打开 App（正在清消息）时
    /// 加速到 1s 一采，持续 8s——清完消息数字几乎立即跟上，空闲功耗不变。
    /// Dock 角标变化没有可靠的通知，只能短周期读。
    private let pollInterval: TimeInterval = 3
    private let boostInterval: TimeInterval = 1
    private let boostDuration: TimeInterval = 8
    private var timer: Timer?
    private var consumers: Set<String> = []
    private var polling = false
    private var lastPollAt: TimeInterval = 0
    private var boostUntil: TimeInterval = 0
    private var activationObserver: NSObjectProtocol?
    private var knownBundleIDs: Set<String>

    private init() {
        knownBundleIDs = Set(Defaults[.notificationKnownApps])
    }

    // MARK: 消费者

    /// 登记一个"正在看"的消费者（岛身展开 / 收起条激活 / 设置预览）。
    func setConsumer(_ id: String, active: Bool) {
        if active { consumers.insert(id) } else { consumers.remove(id) }
        restartIfNeeded()
    }

    private func restartIfNeeded() {
        let wanted = !consumers.isEmpty && Defaults[.notificationsOnIsland]
        if wanted, timer == nil {
            poll(force: true)
            // 1s 基准节拍；poll 内部按「空闲 ≥3s / 加速 ≥1s」自我门控
            let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.poll() }
            }
            RunLoop.main.add(t, forMode: .common)
            timer = t
            startActivationWatch()
        } else if !wanted {
            timer?.invalidate()
            timer = nil
            stopActivationWatch()
            if !items.isEmpty { items = [] }
        }
    }

    /// 用户切换/打开 App = 很可能马上清消息 → 立即采样 + 进入 8s 加速窗。
    /// 也覆盖从岛上点击图标启动 App 的场景（openApp 里会再触发一次）。
    private func startActivationWatch() {
        guard activationObserver == nil else { return }
        let center = NSWorkspace.shared.notificationCenter
        activationObserver = center.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.boost() }
        }
    }

    private func stopActivationWatch() {
        if let observer = activationObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            activationObserver = nil
        }
    }

    /// 进入加速窗并立即采样（绕过最小间隔，最多每 0.5s 一次防事件风暴）。
    func boost() {
        boostUntil = Date().timeIntervalSinceReferenceDate + boostDuration
        let now = Date().timeIntervalSinceReferenceDate
        guard now - lastPollAt >= 0.5 else { return }
        poll(force: true)
    }

    // MARK: 采样

    /// 1s 基准节拍进来后按节奏门控：空闲 ≥3s、加速窗内 ≥1s；
    /// force 绕过门控（启动首轮 / boost 触发）。
    private func poll(force: Bool = false) {
        guard !polling else { return }
        let now = Date().timeIntervalSinceReferenceDate
        let minGap = (now < boostUntil ? boostInterval : pollInterval) - 0.05
        if !force, now - lastPollAt < minGap { return }
        lastPollAt = now
        polling = true
        // AX 逐 App 查询是同步 IPC，几十个 App 扫一遍要上百毫秒——
        // 必须放后台线程，占主线程会把日历加载/全部 UI 卡死
        Task.detached(priority: .utility) { [weak self] in
            // 只有 AX 扫描放后台；过滤/发布回主线程（hub 是 MainActor 隔离）
            let badges = DockBadgeReader.all()
            guard let self else { return }

            await MainActor.run {
                self.polling = false
                // 名称归一：两路来源给的 name 可能不一致（本地化名/英文名），
                // 谁的 count 大谁上位时 name 会跟着抖——统一改用文件系统显示名。
                // 排序在归一之后做：未读数降序，平级按显示名 ICU 序（中文按拼音）
                let filtered = self.applyWhitelist(badges)
                    .map { badge -> DockBadge in
                        let stable = self.displayName(for: badge.bundleID)
                        let name = (badge.bundleID.isEmpty || stable.isEmpty) ? badge.name : stable
                        return DockBadge(bundleID: badge.bundleID, name: name, count: badge.count)
                    }
                    .sorted { a, b in
                        if a.count != b.count { return a.count > b.count }
                        let an = a.name.isEmpty ? a.bundleID : a.name
                        let bn = b.name.isEmpty ? b.bundleID : b.name
                        return an.localizedStandardCompare(bn) == .orderedAscending
                    }
                // 注册表只增不减；白名单语义不变（空 = 全部跟随）
                var registryChanged = false
                for badge in badges where !self.knownBundleIDs.contains(badge.bundleID) {
                    self.knownBundleIDs.insert(badge.bundleID)
                    registryChanged = true
                }
                // 清理打不开的旧条目（典型：归一前的嵌套 helper id，不在
                // LaunchServices，永远没有计数）。白名单里的手动条目不清理。
                let whitelistNow = Set(Defaults[.notificationAppWhitelist])
                var pruned = false
                for id in self.knownBundleIDs
                where !whitelistNow.contains(id)
                    && !badges.contains(where: { $0.bundleID == id })
                    && NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) == nil {
                    self.knownBundleIDs.remove(id)
                    pruned = true
                }
                if registryChanged || pruned {
                    Defaults[.notificationKnownApps] = Array(self.knownBundleIDs)
                }
                self.syncKnownApps(with: filtered)

                guard filtered != self.items else { return }
                withAnimation(.smooth(duration: 0.2)) {
                    self.items = filtered
                }
                // 展开态多出/少掉消息行时，面板高度要跟着变
                NotificationCenter.default.post(name: .expandedSizeChanged, object: nil)
            }
        }
    }

    /// 白名单：空 = 自动（全部非系统 App）；非空 = 只留清单里的 bundleID。
    private func applyWhitelist(_ badges: [DockBadge]) -> [DockBadge] {
        let whitelist = Defaults[.notificationAppWhitelist]
        guard !whitelist.isEmpty else { return badges }
        return badges.filter { whitelist.contains($0.bundleID) }
    }

    /// 设置页写入白名单后立即重算（不等轮询），否则勾选后要等 2 秒才有反馈。
    func setWhitelist(_ list: [String]) {
        Defaults[.notificationAppWhitelist] = list
        let badges = DockBadgeReader.all()
        // 手动添加的 App 也进注册表（还没角标也要在列表里有行）
        var registryChanged = false
        for id in list where !knownBundleIDs.contains(id) {
            knownBundleIDs.insert(id)
            registryChanged = true
        }
        if registryChanged {
            Defaults[.notificationKnownApps] = Array(knownBundleIDs)
        }
        items = applyWhitelist(badges)
            .map { badge -> DockBadge in
                let stable = displayName(for: badge.bundleID)
                let name = (badge.bundleID.isEmpty || stable.isEmpty) ? badge.name : stable
                return DockBadge(bundleID: badge.bundleID, name: name, count: badge.count)
            }
            .sorted { a, b in
                if a.count != b.count { return a.count > b.count }
                let an = a.name.isEmpty ? a.bundleID : a.name
                let bn = b.name.isEmpty ? b.bundleID : b.name
                return an.localizedStandardCompare(bn) == .orderedAscending
            }
        syncKnownApps(with: items)
    }

    /// 注册表快照（名字归一 + 当前未读数，按显示名稳定排序），变了才发布
    private func syncKnownApps(with current: [DockBadge]) {
        let snapshot = knownBundleIDs
            .map { id -> DockBadge in
                let stable = displayName(for: id)
                let count = current.first { $0.bundleID == id }?.count ?? 0
                return DockBadge(bundleID: id, name: stable.isEmpty ? id : stable, count: count)
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        if snapshot != knownApps { knownApps = snapshot }
    }

    // MARK: 操作

    /// 打开某个 App（点击消息行 / 槽位时用）。
    /// 打开后用户多半马上清消息 → 立即进加速窗（App 激活事件也会触发一次，
    /// 但目标 App 已在前台时可能不重发激活事件，这里显式补上）。
    func openApp(_ bundleID: String) {
        guard !bundleID.isEmpty else { return }
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            NSWorkspace.shared.openApplication(at: url, configuration: .init())
            boost()
            return
        }
        // LS 没登记的兜底：激活正在运行的该 App
        if let running = NSWorkspace.shared.runningApplications
            .first(where: { $0.bundleIdentifier == bundleID }) {
            running.activate()
            boost()
        }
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