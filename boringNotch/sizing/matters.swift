//
//  sizeMatters.swift
//  boringNotch
//
//  Created by Harsh Vardhan  Goswami  on 05/08/24.
//

import Defaults
import Foundation
import SwiftUI

let downloadSneakSize: CGSize = .init(width: 65, height: 1)
let batterySneakSize: CGSize = .init(width: 160, height: 1)

let shadowPadding: CGFloat = 20
/// 基线展开尺寸（效率卡片全部关闭时的回落值，与上游一致）
let openNotchSize: CGSize = .init(width: 640, height: 190)
let windowSize: CGSize = .init(width: openNotchSize.width, height: openNotchSize.height + shadowPadding)
let cornerRadiusInsets: (opened: (top: CGFloat, bottom: CGFloat), closed: (top: CGFloat, bottom: CGFloat)) = (opened: (top: 19, bottom: 24), closed: (top: 6, bottom: 14))

/// 展开尺寸的取值边界
let expandedWidthRange: ClosedRange<Double> = 520...900
let expandedHeightRange: ClosedRange<Double> = 240...400

/// 效率卡片面板是否启用（任一效率模块或日历开启即启用，展开态切换为卡片看板）
@MainActor var isDashboardEnabled: Bool {
    Defaults[.enableWeather] || Defaults[.enablePomodoro] || Defaults[.enableTodo]
        || Defaults[.showCalendar]
}

/// 卡片看板各卡片的紧凑宽度（对标 Nook X：大部分组件 100~200pt）
let dashboardCardWidths: [String: CGFloat] = [
    "music": 200,
    "launcher": 200,
    "note": 200,
    "clipboard": 180,
    "calendar": 240,
    "weather": 150,
    "pomodoro": 160,
    "todo": 180,
    "ai": 260,
]
/// 卡片行高（固定）
let dashboardRowHeight: CGFloat = 120

/// 展开态面板的固有尺寸：按启用的卡片求宽（超宽时按比例压缩），高度固定 = 行高 + 头部/边距。
/// 刘海面板贴内容，不再使用固定的大底板。
@MainActor func dashboardContentSize() -> CGSize {
    var cards: [CGFloat] = [dashboardCardWidths["music"]!]
    if Defaults[.enableQuickLaunch] { cards.append(dashboardCardWidths["launcher"]!) }
    if Defaults[.enableQuickNote] { cards.append(dashboardCardWidths["note"]!) }
    if Defaults[.enableClipboardHistory] { cards.append(dashboardCardWidths["clipboard"]!) }
    if Defaults[.enableWeather] { cards.append(dashboardCardWidths["weather"]!) }
    if Defaults[.enablePomodoro] { cards.append(dashboardCardWidths["pomodoro"]!) }
    if Defaults[.enableTodo] { cards.append(dashboardCardWidths["todo"]!) }
    if Defaults[.showCalendar] { cards.append(dashboardCardWidths["calendar"]!) }
    if Defaults[.enableAIChat] { cards.append(dashboardCardWidths["ai"]!) }

    let gap: CGFloat = 8
    let padding: CGFloat = 52 // 内容内距 + 阴影缓冲
    let contentWidth = cards.reduce(0, +) + gap * CGFloat(max(cards.count - 1, 0)) + padding
    let maxW = min(max(Defaults[.expandedWidth], expandedWidthRange.lowerBound), expandedWidthRange.upperBound)
    let width = min(max(contentWidth, 380), maxW)

    let height = dashboardRowHeight + 32 + 24 // 头部 + 内外边距
    return CGSize(width: width, height: height)
}

/// 展开态实际尺寸（兼容旧调用点）
@MainActor func expandedSize() -> CGSize {
    dashboardContentSize()
}

/// 窗口总尺寸 = 展开尺寸 + 底部阴影缓冲（窗口始终全尺寸，收起态内容画小药丸，其余透明）
@MainActor func fullWindowSize(showPanel: Bool) -> CGSize {
    let size = expandedSize()
    return CGSize(width: size.width, height: size.height + shadowPadding)
}

enum MusicPlayerImageSizes {
    static let cornerRadiusInset: (opened: CGFloat, closed: CGFloat) = (opened: 13.0, closed: 4.0)
    static let size = (opened: CGSize(width: 90, height: 90), closed: CGSize(width: 20, height: 20))
}

@MainActor func getScreenFrame(_ screenUUID: String? = nil) -> CGRect? {
    var selectedScreen = NSScreen.main

    if let uuid = screenUUID {
        selectedScreen = NSScreen.screen(withUUID: uuid)
    }
    
    if let screen = selectedScreen {
        return screen.frame
    }
    
    return nil
}

@MainActor func getClosedNotchSize(screenUUID: String? = nil) -> CGSize {
    // Default notch size, to avoid using optionals
    var notchHeight: CGFloat = Defaults[.nonNotchHeight]
    var notchWidth: CGFloat = 185

    var selectedScreen = NSScreen.main

    if let uuid = screenUUID {
        selectedScreen = NSScreen.screen(withUUID: uuid)
    }

    // Check if the screen is available
    if let screen = selectedScreen {
        // Calculate and set the exact width of the notch
        if let topLeftNotchpadding: CGFloat = screen.auxiliaryTopLeftArea?.width,
           let topRightNotchpadding: CGFloat = screen.auxiliaryTopRightArea?.width
        {
            notchWidth = screen.frame.width - topLeftNotchpadding - topRightNotchpadding + 4
        }

        // Check if the Mac has a notch
        if screen.safeAreaInsets.top > 0 {
            // This is a display WITH a notch - use notch height settings
            notchHeight = Defaults[.notchHeight]
            if Defaults[.notchHeightMode] == .matchRealNotchSize {
                notchHeight = screen.safeAreaInsets.top
            } else if Defaults[.notchHeightMode] == .matchMenuBar {
                notchHeight = screen.frame.maxY - screen.visibleFrame.maxY
            }
        } else {
            // This is a display WITHOUT a notch - use non-notch height settings
            notchHeight = Defaults[.nonNotchHeight]
            if Defaults[.nonNotchHeightMode] == .matchMenuBar {
                notchHeight = screen.frame.maxY - screen.visibleFrame.maxY
            }
        }
    }

    return .init(width: notchWidth, height: notchHeight)
}
