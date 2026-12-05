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
    Defaults[.enableWeather] || Defaults[.enablePomodoro]
        || Defaults[.showCalendar] || Defaults[.enableDeviceCard]
}

/// 卡片看板各卡片的紧凑宽度（对标 Nook X：大部分组件 100~200pt）
let dashboardCardWidths: [String: CGFloat] = [
    "music": 200,
    "calendar": 240,
    "weather": 150,
    "pomodoro": 160,
    "device": 170,
]
/// 卡片行高（固定）
let dashboardRowHeight: CGFloat = 110

/// 卡片规格：最小 / 理想 / 最大宽度（对标 Nook X 组件密度）
struct DashboardCardSpec {
    let id: String
    let minW: CGFloat
    let idealW: CGFloat
    let maxW: CGFloat
}

/// 按启用卡片计算看板行布局与每卡实际宽度。
///
/// 自适应算法：
/// 1. 贪心分行：按理想宽度顺序排，一行超出容量就换行
/// 2. 行内宽度解：目标行宽下，富余按弹性（max−ideal）加权分配给各卡，
///    不足时按（ideal−min）加权收缩，每卡始终落在 [min, max] 区间
/// 3. 面板宽 = 最宽行 + 边距（受展开宽度上限约束），高 = 行数 × 行高 + 头部
@MainActor func dashboardLayout() -> (rows: [[(String, CGFloat)]], size: CGSize) {
    let allSpecs: [DashboardCardSpec] = [
        .init(id: "music", minW: 180, idealW: 200, maxW: 300),
        .init(id: "weather", minW: 130, idealW: 150, maxW: 200),
        .init(id: "pomodoro", minW: 140, idealW: 160, maxW: 200),
        .init(id: "device", minW: 150, idealW: 170, maxW: 220),
        .init(id: "calendar", minW: 200, idealW: 240, maxW: 280),
    ]
    var specs = allSpecs.filter { spec -> Bool in
        switch spec.id {
        case "weather": return Defaults[.enableWeather]
        case "pomodoro": return Defaults[.enablePomodoro]
        case "device": return Defaults[.enableDeviceCard]
        case "calendar": return Defaults[.showCalendar]
        default: return true // 音乐卡常驻
        }
    }

    let gap: CGFloat = 8
    let padding: CGFloat = 52 // 内容内距 + 阴影缓冲
    let cap = min(max(Defaults[.expandedWidth], expandedWidthRange.lowerBound), expandedWidthRange.upperBound)
    // 快捷启动标签需要更宽的头部
    let panelWidth = max(cap, Defaults[.enableQuickLaunch] ? 550 : 0)
    let capacity = max(panelWidth - padding, 240)

    // 1) 贪心分行（按理想宽度）
    var rows: [[DashboardCardSpec]] = [[]]
    var rowWidth: CGFloat = 0
    for spec in specs {
        let prospective = rowWidth > 0 ? rowWidth + gap + spec.idealW : spec.idealW
        if rowWidth > 0 && prospective > capacity {
            rows.append([spec])
            rowWidth = spec.idealW
        } else {
            rows[rows.count - 1].append(spec)
            rowWidth += (rowWidth > 0 ? gap : 0) + spec.idealW
        }
    }

    // 2) 行内宽度解：目标行宽下加权分配，每卡落在 [min, max]
    var result: [[(String, CGFloat)]] = []
    var maxRowWidth: CGFloat = 380
    for (index, row) in rows.enumerated() {
        let isLast = index == rows.count - 1
        let idealSum = row.reduce(CGFloat(0)) { $0 + $1.idealW }
        let rowGaps = gap * CGFloat(max(row.count - 1, 0))
        // 整行（非末行）目标 = 容量（拉伸填满）；末行目标 = 理想 + 40 呼吸
        let target = isLast ? min(capacity, idealSum + 60) : capacity
        let available = target - rowGaps
        let deficit = available - idealSum

        let minSum = row.reduce(CGFloat(0)) { $0 + $1.minW }
        let maxSum = row.reduce(CGFloat(0)) { $0 + $1.maxW }
        let shrinkSlack = max(idealSum - minSum, 1)
        let growSlack = max(maxSum - idealSum, 1)

        var widths: [(String, CGFloat)] = []
        for spec in row {
            var w = spec.idealW
            if deficit > 0, maxSum > idealSum {
                w += deficit * (spec.maxW - spec.idealW) / growSlack
            } else if deficit < 0, idealSum > minSum {
                w += deficit * (spec.idealW - spec.minW) / shrinkSlack
            }
            w = min(max(w, spec.minW), spec.maxW)
            widths.append((spec.id, w))
        }
        // 重新按解出的宽度归一（clamp 后总宽可能偏离 target）
        let solvedSum = widths.reduce(CGFloat(0)) { $0 + $1.1 }
        if deficit > 0, solvedSum > available, idealSum > 0 {
            let k = (available - rowGaps) / solvedSum
            widths = widths.map { ($0.0, max($0.1 * k, $0.0 == "music" ? 180 : 130)) }
        }

        let actual = widths.reduce(CGFloat(0)) { $0 + $1.1 } + rowGaps
        maxRowWidth = max(maxRowWidth, actual)
        result.append(widths)
    }

    // 3) 面板尺寸：宽 = 最宽行 + 边距（夹在 [430, panelWidth]），高 = 行数 × 行高 + 头部
    let width = min(max(maxRowWidth + padding, 430), panelWidth)
    let height = CGFloat(rows.count) * dashboardRowHeight + CGFloat(max(rows.count - 1, 0)) * gap + 56
    return (result, CGSize(width: width, height: height))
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
