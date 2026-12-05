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
    "calendar": 240,
    "weather": 150,
    "pomodoro": 160,
    "todo": 180,
]
/// 卡片行高（固定）
let dashboardRowHeight: CGFloat = 110

/// 按启用卡片计算看板行布局与面板尺寸（渲染与窗口尺寸的单一事实来源）。
/// 一行放不下时自动换行；卡片保持设计宽度（100~200pt）不压缩，不再互相挤压。
@MainActor func dashboardLayout() -> (rows: [[String]], size: CGSize) {
    var ids: [String] = ["music"]
    if Defaults[.enableWeather] { ids.append("weather") }
    if Defaults[.enablePomodoro] { ids.append("pomodoro") }
    if Defaults[.enableTodo] { ids.append("todo") }
    if Defaults[.showCalendar] { ids.append("calendar") }

    let gap: CGFloat = 8
    let padding: CGFloat = 52 // 内容内距 + 阴影缓冲
    let maxW = min(max(Defaults[.expandedWidth], expandedWidthRange.lowerBound), expandedWidthRange.upperBound)
    let capacity = max(maxW - padding, 240)

    // 贪心分行：当前行放不下就换行
    var rows: [[String]] = [[]]
    var rowWidth: CGFloat = 0
    for id in ids {
        let w = dashboardCardWidths[id] ?? 150
        let prospective = rowWidth > 0 ? rowWidth + gap + w : w
        if rowWidth > 0 && prospective > capacity {
            rows.append([id])
            rowWidth = w
        } else {
            rows[rows.count - 1].append(id)
            rowWidth = prospective
        }
    }

    var maxRowWidth: CGFloat = 380
    for row in rows {
        let w = row.reduce(CGFloat(0)) { $0 + (dashboardCardWidths[$1] ?? 150) } + gap * CGFloat(max(row.count - 1, 0))
        maxRowWidth = max(maxRowWidth, w)
    }
    // 快捷启动标签启用时，头部三个标签需要 ~470pt 才不挤进刘海
    let headerFloor: CGFloat = Defaults[.enableQuickLaunch] ? 470 : 430
    let width = min(max(maxRowWidth + padding, headerFloor), maxW)
    let height = CGFloat(rows.count) * dashboardRowHeight + CGFloat(max(rows.count - 1, 0)) * gap + 56 // 头部 + 内外边距
    return (rows, CGSize(width: width, height: height))
}

/// 展开态面板的固有尺寸（兼容旧调用点）
@MainActor func dashboardContentSize() -> CGSize {
    dashboardLayout().size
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
