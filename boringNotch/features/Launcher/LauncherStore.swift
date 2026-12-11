//
//  LauncherStore.swift
//  Islet · 快捷启动
//
//  钉住常用 App：存储 bundle ID 列表，点击用 NSWorkspace 打开。
//  App 选择通过 NSOpenPanel 选择 .app 完成。
//

import AppKit
import Defaults
import Foundation

/// 快捷启动的数据与操作。
@MainActor
final class LauncherStore: ObservableObject {
    static let shared = LauncherStore()

    /// 钉住的 App（bundle ID，顺序即显示顺序）
    @Published var apps: [String] = Defaults[.quickLaunchApps] {
        didSet { Defaults[.quickLaunchApps] = apps }
    }

    /// 可选 App 列表的缓存。原先每次访问 availableApps 都全盘扫
    /// /Applications 与 ~/Applications（几十次目录遍历），设置页每次重绘
    /// 就扫一次——改成「首次访问时扫一次，之后复用」。
    private var cachedAvailableApps: [(name: String, bundleID: String)]?

    /// 本机已安装且未钉住的可选 App（按名称排序，供设置页挑选）
    var availableApps: [(name: String, bundleID: String)] {
        if let cached = cachedAvailableApps { return cached }
        // 列出 /Applications 与 ~/Applications 下的 .app
        var result: [(String, String)] = []
        var seen = Set<String>()
        let searchDirs = FileManager.default.urls(for: .applicationDirectory, in: .localDomainMask)
            + FileManager.default.urls(for: .applicationDirectory, in: .userDomainMask)
            + [URL(fileURLWithPath: "/System/Applications"),
               URL(fileURLWithPath: "/System/Applications/Utilities")]
        for dir in searchDirs {
            let apps = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
            for url in apps where url.pathExtension == "app" {
                let bundle = Bundle(url: url)
                guard let id = bundle?.bundleIdentifier, !seen.contains(id) else { continue }
                let name = (bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String)
                    ?? url.deletingPathExtension().lastPathComponent
                seen.insert(id)
                result.append((name, id))
            }
        }
        let sorted = result.sorted { $0.0.localizedCaseInsensitiveCompare($1.0) == .orderedAscending }
        cachedAvailableApps = sorted
        return sorted
    }

    /// 丢弃缓存（设置页重新出现时调一次，避免装了新 App 看不到）。
    func invalidateAppCache() {
        cachedAvailableApps = nil
    }

    /// 按名称过滤（搜索框用）。
    func availableApps(matching query: String) -> [(name: String, bundleID: String)] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return availableApps }
        return availableApps.filter {
            // 原名 / 全拼 / 首字母 三路命中（"飞书" 能被 feishu、fs 搜到）
            Pinyin.matches(name: $0.name, query: trimmed)
        }
    }

    func launch(_ bundleID: String) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: .init())
    }

    func displayName(for bundleID: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID),
              let bundle = Bundle(url: url) else { return bundleID }
        return bundle.object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? url.deletingPathExtension().lastPathComponent
    }

    func icon(for bundleID: String) -> NSImage? {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        return NSWorkspace.shared.icon(forFile: url.path)
    }

    func add(_ bundleID: String) {
        guard !apps.contains(bundleID) else { return }
        apps.append(bundleID)
    }

    func remove(_ bundleID: String) {
        apps.removeAll { $0 == bundleID }
    }

    /// 把某个 app 移到指定位置（拖拽排序用）。
    func move(_ bundleID: String, to targetIndex: Int) {
        guard let source = apps.firstIndex(of: bundleID) else { return }
        var list = apps
        let item = list.remove(at: source)
        let clamped = min(max(targetIndex, 0), list.count)
        list.insert(item, at: clamped)
        apps = list
    }
}
