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

    /// 本机已安装且未钉住的可选 App（按名称排序，供设置页挑选）
    var availableApps: [(name: String, bundleID: String)] {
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
        return result.sorted { $0.0.localizedCaseInsensitiveCompare($1.0) == .orderedAscending }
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
}
