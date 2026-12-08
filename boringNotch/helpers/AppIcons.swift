//
//  AppIcons.swift
//  boringNotch
//
//  Created by Harsh Vardhan  Goswami  on 16/08/24.
//

import SwiftUI
import AppKit

/// 图标按 bundleID 缓存（LaunchServices 查询 + 图标生成都不便宜，且会被高频调用）
private let appIconCache = NSCache<NSString, NSImage>()

func AppIcon(for bundleID: String) -> Image {
    let workspace = NSWorkspace.shared

    if let cached = appIconCache.object(forKey: bundleID as NSString) {
        return Image(nsImage: cached)
    }
    if let appURL = workspace.urlForApplication(withBundleIdentifier: bundleID) {
        let appIcon = workspace.icon(forFile: appURL.path)
        appIconCache.setObject(appIcon, forKey: bundleID as NSString)
        return Image(nsImage: appIcon)
    }

    return Image(nsImage: workspace.icon(for: .applicationBundle))
}


func AppIconAsNSImage(for bundleID: String) -> NSImage? {
    let workspace = NSWorkspace.shared

    if let appURL = workspace.urlForApplication(withBundleIdentifier: bundleID) {
        let appIcon = workspace.icon(forFile: appURL.path)
        appIcon.size = NSSize(width: 256, height: 256)
        return appIcon
    }
    return nil
}

