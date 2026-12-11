//
//  DockBadgeReader.swift
//  Islet · 通知未读
//
//  AX 读取器：在主 App 进程里读，**不走 XPC helper**。
//
//  为什么不走 helper：辅助功能授权是按「可执行文件」登记的，用户在系统设置
//  里勾的是 Islet.app 主进程；XPC helper 是另一个二进制，需要单独授权
//  （ad-hoc 重签后还会被重置）。在主进程读，直接用用户已经给过的授权。
//
//  两路来源：
//  1. Dock 角标 —— AXStatusLabel（微信/QQ 不写这里）
//  2. 状态栏项 —— AXExtrasMenuBar 里的文本尾部数字（微信/QQ 的数字在这里）
//

import AppKit
import ApplicationServices

enum DockBadgeReader {
    /// 当前进程是否有辅助功能权限。
    static var isTrusted: Bool { AXIsProcessTrusted() }

    /// 弹系统授权框（只在用户主动点「去授权」时调用，别在启动时骚扰）。
    /// 必须请求**主进程**的授权——角标读取就在主进程；helper 是另一个
    /// TCC 身份，授权它没用。
    static func requestTrust() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    /// 读取全部未读（未套白名单）：两路合并，同一 App 取较大值。
    static func all() -> [DockBadge] {
        guard isTrusted else { return [] }
        return merge(dockBadges(), menuBarBadges())
    }

    // MARK: - 主 App 归一

    /// 徽标可能挂在嵌套 helper 头上：飞书的未读在 "Lark Helper" 状态项上，
    /// 它是 Lark.app 深处的子 .app（**不在 LaunchServices 注册**，拿它的
    /// bundleID 去打开永远失败）。归一到最外层主 App——点击打开、显示名、
    /// 注册表全部以主 App 为准。
    private static func canonicalBundleID(ofAppAt url: URL) -> String {
        var path = url.path
        // 嵌套形如 /X/Y.app/Contents/…/Helper.app → 截到最外层 Y.app
        if let range = path.range(of: ".app/") {
            let outerPath = String(path[..<range.upperBound].dropLast())
            if let bundle = Bundle(url: URL(fileURLWithPath: outerPath)),
               let id = bundle.bundleIdentifier, !id.isEmpty {
                return id
            }
        }
        return Bundle(url: url)?.bundleIdentifier ?? ""
    }

    // MARK: - Dock 角标

    private static func dockBadges() -> [DockBadge] {
        guard let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else {
            return []
        }
        let app = AXUIElementCreateApplication(dock.processIdentifier)
        guard let children = app.copyAttribute(kAXChildrenAttribute) as? [AXUIElement] else { return [] }

        var result: [DockBadge] = []
        for child in children where child.copyAttribute(kAXRoleAttribute) as? String == "AXList" {
            guard let items = child.copyAttribute(kAXChildrenAttribute) as? [AXUIElement] else { continue }
            for item in items {
                guard let raw = item.copyAttribute("AXStatusLabel") as? String,
                      let count = trailingNumber(raw), count > 0 else { continue }

                let name = (item.copyAttribute(kAXTitleAttribute) as? String) ?? ""
                var bundleID = ""
                if let url = item.copyAttribute("AXURL") as? URL {
                    bundleID = canonicalBundleID(ofAppAt: url)
                }
                // 系统 App 的角标（如系统设置的"有更新"）不是未读消息
                guard !bundleID.hasPrefix("com.apple.") else { continue }
                result.append(DockBadge(bundleID: bundleID, name: name, count: count))
            }
        }
        return result
    }

    // MARK: - 状态栏项

    private static func menuBarBadges() -> [DockBadge] {
        var result: [DockBadge] = []
        for running in NSWorkspace.shared.runningApplications {
            guard let appURL = running.bundleURL else { continue }
            let bundleID = canonicalBundleID(ofAppAt: appURL)
            guard !bundleID.isEmpty else { continue }
            // 跳过自身；跳过系统 App（控制中心的音量/电池数字、系统设置的更新数
            // 都不是"未读消息"，误报率极高）
            guard bundleID != Bundle.main.bundleIdentifier else { continue }
            guard !bundleID.hasPrefix("com.apple.") else { continue }

            let app = AXUIElementCreateApplication(running.processIdentifier)
            guard let barValue = app.copyAttribute("AXExtrasMenuBar") else { continue }
            let bar = barValue as! AXUIElement

            // 只读菜单栏上的图标（AXMenuBarItem）。**不递归**：状态项的
            // 下拉菜单里有版本号、容量百分比之类数字，递归会把 "当前版本2.1.3.215"
            // 当成 215 条未读（实测踩过）。
            var count = 0
            if let items = bar.copyAttribute(kAXChildrenAttribute) as? [AXUIElement] {
                for item in items where count == 0 {
                    for attr in ["AXDescription", "AXTitle", "AXValue", "AXStatusLabel"] {
                        guard let text = item.copyAttribute(attr) as? String,
                              let value = trailingNumber(text), value > 0 else { continue }
                        count = value
                        break
                    }
                }
            }

            if count > 0 {
                result.append(DockBadge(bundleID: bundleID, name: running.localizedName ?? "", count: count))
            }
        }
        return result
    }

    // MARK: - 辅助

    /// 取字符串**末尾**的连续数字（"微信 1" / "3 items" / "1"）。
    /// 只取尾部，避免把 "2024" 这种年份数当作未读。
    private static func trailingNumber(_ text: String) -> Int? {
        let digits = text.reversed().prefix { $0.isNumber }
        guard !digits.isEmpty else { return nil }
        return Int(String(digits.reversed()))
    }

    private static func merge(_ dock: [DockBadge], _ menu: [DockBadge]) -> [DockBadge] {
        var map: [String: DockBadge] = [:]
        for badge in dock + menu {
            let key = badge.bundleID.isEmpty ? badge.name : badge.bundleID
            if let existing = map[key], existing.count >= badge.count { continue }
            map[key] = badge
        }
        return Array(map.values)
    }
}

// MARK: - AX 便捷读取

extension AXUIElement {
    func copyAttribute(_ name: String) -> AnyObject? {
        var value: AnyObject?
        guard AXUIElementCopyAttributeValue(self, name as CFString, &value) == .success else { return nil }
        return value
    }
}

extension DockBadgeReader {
    /// 调试：列出所有 App 状态栏项的原始文本属性（判断哪些能当未读数用）。
    static func debugStatusItems() -> String {
        guard isTrusted else { return "not trusted" }
        var lines: [String] = []
        for running in NSWorkspace.shared.runningApplications {
            guard let appURL = running.bundleURL else { continue }
            let bundleID = canonicalBundleID(ofAppAt: appURL)
            guard !bundleID.isEmpty else { continue }
            let app = AXUIElementCreateApplication(running.processIdentifier)
            guard let barValue = app.copyAttribute("AXExtrasMenuBar") else { continue }
            let bar = barValue as! AXUIElement

            var texts: [String] = []
            func scan(_ el: AXUIElement, depth: Int) {
                guard depth <= 3 else { return }
                for attr in ["AXRole", "AXTitle", "AXDescription", "AXStatusLabel", "AXValue", "AXHelp"] {
                    if let t = el.copyAttribute(attr) as? String, !t.isEmpty {
                        texts.append("\(attr)=\(t)")
                    }
                }
                if let kids = el.copyAttribute(kAXChildrenAttribute) as? [AXUIElement] {
                    for kid in kids { scan(kid, depth: depth + 1) }
                }
            }
            scan(bar, depth: 0)
            if !texts.isEmpty {
                lines.append("\(bundleID) | \(running.localizedName ?? "") | " + texts.joined(separator: " ; "))
            }
        }
        return lines.joined(separator: "\n")
    }
}
