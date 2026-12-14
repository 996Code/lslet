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

/// 底缘阴影留白：SwiftUI .shadow 在含动态内容的视图上反复重栅格化
/// 会产生 1Hz 底缘闪烁（无解），去掉阴影后不需要预留透明区
let shadowPadding: CGFloat = 0
/// 基线展开尺寸（效率卡片全部关闭时的回落值，与上游一致）
let openNotchSize: CGSize = .init(width: 640, height: 190)
let windowSize: CGSize = .init(width: openNotchSize.width, height: openNotchSize.height + shadowPadding)
let cornerRadiusInsets: (opened: (top: CGFloat, bottom: CGFloat), closed: (top: CGFloat, bottom: CGFloat)) = (opened: (top: 19, bottom: 24), closed: (top: 6, bottom: 14))

/// 展开尺寸的取值边界
/// 镜子页：640×480 与前摄 4:3 完全同比例——填满模式下零裁切
let mirrorExpandedHeight: CGFloat = 480

let expandedWidthRange: ClosedRange<Double> = 520...900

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
/// 看板行高。**固定值**：这个参数此前暴露成滑条，但没有实际收益
/// （110 在 4 行读数与呼吸感之间已是平衡点），改为常量后顺带免疫历史误配。
let dashboardRowHeight: CGFloat = 120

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
    let gap: CGFloat = 8
    let padding: CGFloat = 52
    // 面板宽度上限固定 640：与 900pt 设置窗的内容列（660）匹配，
    // 4 张 1 格卡（141×4 + 间距）正好排满不溢出。此前是滑条，容易被调成
    // 880 导致预览与真机卡都超出内容列。
    let cap: CGFloat = 640
    let panelWidth = max(cap, Defaults[.enableQuickLaunch] ? 550 : 0)
    let capacity = max(panelWidth - padding, 240)
    // 列宽扣除行内最大间隙（4 卡一行有 3 个间隙），保证满行时不溢出不挤压
    let columnWidth = (capacity - 3 * gap) / 4

    // 行与顺序来自栅格模型（4 格一行，卡片按格数占宽）
    let rows = dashboardGridRows()

    var result: [[(String, CGFloat)]] = []
    var maxRowWidth: CGFloat = 380
    for row in rows {
        var widths: [(String, CGFloat)] = []
        var rowUsed: CGFloat = 0
        for id in row {
            // 宽度 = 格数 × 单格宽。内容自适应压缩（音乐/日历卡自带窄版布局）；
            // 行打包按格数预算，4×1格 必然一行
            let width = columnWidth * CGFloat(dashboardSpan(for: id))
            widths.append((id, width))
            rowUsed += width
        }
        rowUsed += gap * CGFloat(max(row.count - 1, 0))
        result.append(widths)
        maxRowWidth = max(maxRowWidth, rowUsed)
    }

    // 面板宽度固定：格数切换时宽度不再跳变（用户要求固定宽）。
    // 栅格容量按 panelWidth 计算，最宽行天然 ≤ 容量，不会溢出。
    let width = panelWidth
    // 消息条（有未读且开关开时）占一行 24pt（胶囊高 20 + 上下间距 4）。
    // 高度账：头部 32 + 头部间距 8 + 消息条 24 + 卡片行 120 + 底边距 8，
    // 常数 48 = 32+8+8；之前 52+30 比实际内容多 10pt，全部沉成底部大空隙。
    let noticeRow: CGFloat = (Defaults[.notificationsOnIsland] && NotificationHub.shared.hasUnread) ? 24 : 0
    let height = CGFloat(rows.count) * dashboardRowHeight + CGFloat(max(rows.count - 1, 0)) * gap + 48 + noticeRow
    return (result, CGSize(width: width, height: height))
}

/// 卡片宽度格数（用户设置，缺省按卡片类型）
@MainActor func dashboardSpan(for id: String) -> Int {
    let spans = Defaults[.dashboardCardSpans]
    let defaults = ["music": 2, "weather": 1, "pomodoro": 1, "device": 1, "calendar": 2,
                    "frontapp": 2]
    // 1 格是合法配置：内容超宽靠「按宽度换行」消化，不抬格数
    return min(max(spans[id] ?? defaults[id] ?? 2, 1), 4)
}

/// 依据顺序与宽度格数把卡片分行（4 格一行）——
/// 真实布局与「排版」编辑器预览共用，保证所见即所得。
@MainActor func dashboardGridRows() -> [[String]] {
    let savedOrder = Defaults[.dashboardCardOrder]
    let spans = Defaults[.dashboardCardSpans]
    let enabled: [String] = [
        // 音乐卡跟随「显示音乐」开关（原为无条件常驻——用户关掉媒体里的
        // 音乐显示后，展开看板仍出音乐卡，找不到任何关闭途径）
        Defaults[.musicLiveActivityEnabled] ? "music" : nil,
        Defaults[.enableWeather] ? "weather" : nil,
        Defaults[.enablePomodoro] ? "pomodoro" : nil,
        Defaults[.enableDeviceCard] ? "device" : nil,
        Defaults[.showCalendar] ? "calendar" : nil,
        Defaults[.showFrontAppCard] ? "frontapp" : nil,
    ].compactMap { $0 }

    var order = savedOrder.filter { enabled.contains($0) }
    // 已删卡片的残留键一次性清出存储（todo 独立卡已并入日历卡），
    // 否则排序/格数数组里的死键会永久占位
    let knownCards = ["music", "weather", "pomodoro", "device", "calendar", "frontapp"]
    let staleOrder = savedOrder.contains { !knownCards.contains($0) }
    let staleSpans = spans.contains { !knownCards.contains($0.key) }
    if staleOrder || staleSpans {
        Defaults[.dashboardCardOrder] = savedOrder.filter { knownCards.contains($0) }
        Defaults[.dashboardCardSpans] = spans.filter { knownCards.contains($0.key) }
    }
    for id in enabled where !order.contains(id) {
        order.append(id)
    }
    // 按格数预算打包：4 格一行。4×1格 必然一行；内容窄版由各卡自适应
    // （音乐 <190 紧凑行、日历 <250 单列切换）
    var rows: [[String]] = [[]]
    var used = 0
    for id in order {
        let span = min(max(spans[id] ?? 2, 1), 4)
        if used + span > 4, !(rows.last?.isEmpty ?? true) {
            rows.append([id])
            used = span
        } else if used + span > 4 {
            rows[rows.count - 1] = [id]
            used = span
        } else {
            rows[rows.count - 1].append(id)
            used += span
        }
    }
    return rows.filter { !$0.isEmpty }
}

/// 展开态面板的固有尺寸（兼容旧调用点）
@MainActor func dashboardContentSize() -> CGSize {
    dashboardLayout().size
}

/// 展开态实际尺寸（兼容旧调用点）
@MainActor func expandedSize() -> CGSize {
    // 镜子视图：固定 640×480（与前摄 4:3 同比例，零裁切）。
    // 必须在这里返回——vm.notchSize、窗口尺寸、SwiftUI 内容理想尺寸
    // 三者都以 expandedSize() 为源，只改窗口分支会被内容理想高度拽回。
    if BoringViewCoordinator.shared.currentView == .mirror {
        return CGSize(width: 640, height: mirrorExpandedHeight)
    }
    return dashboardContentSize()
}

/// 当前视图的内容尺寸（**窗口尺寸与 SwiftUI 内容尺寸的唯一来源**）。
///
/// 之前窗口用 `expandedSize()`（镜子 480）而 ContentView 的内容上限用
/// `dashboardContentSize()`（看板高度，约 168）——两者不一致：进镜子时
/// 内容被 168 裁掉下半截，而 NSHostingController 又按 168 的拟合高度把
/// 窗口（已按 480 顶边对齐）以「保持底边」的方式缩回 → 顶边下移 312pt，
/// 即「整体错位 + 显示不全」。两处都改用本函数后尺寸同源，不再打架。
@MainActor func currentViewContentSize() -> CGSize {
    var size = expandedSize()
    switch BoringViewCoordinator.shared.currentView {
    case .mirror: size.height = mirrorExpandedHeight
    // 启动台与主页/置物架同高（用户：快捷启动高度应和前面两个 tab 一样，
    // 不要比它们矮一截导致切过去时窗口要缩一下、闪一下）
    case .launcher, .home, .shelf: break
    }
    return size
}

/// 打开态窗口统一高度：所有 tab 里最高的那个（看板高度 vs 镜子 480）。
/// 窗口在「打开态」保持这个高度不变，切 tab（含镜子↔其它）时不再改窗口尺寸，
/// 只让 SwiftUI 内层内容在同一个窗口里切换——避免窗口缩放导致整体重渲染/闪一下。
@MainActor func openWindowHeight() -> CGFloat {
    max(dashboardContentSize().height, mirrorExpandedHeight)
}

/// 收起态窗口高度：**扣掉展开面板专属的「消息条」行**。
/// 该行（24pt）只在打开态渲染，但 `dashboardLayout()` 把它算进了高度——
/// 结果每来/清一个未读提醒，收起态窗口就跟着长/短 24pt，触发一次无谓的
/// 窗口 resize；若与 SwiftUI 侧的应然高度不同步，还会出现内容被居中、
/// 组件条整体下移的错位。收起态没有这一行，窗口高度就不该受未读数影响。
///
/// 另外有待答的**提问卡**时，窗口要长到能装下整张卡（卡浮在刘海下方），
/// 否则卡底部的提交/跳过按钮会被窗口下边缘裁掉。
/// 卡片高度常量与 `ApprovalBannerView` 里提问卡的排版保持一致。
@MainActor func collapsedWindowHeight() -> CGFloat {
    let noticeRow: CGFloat = (Defaults[.notificationsOnIsland] && NotificationHub.shared.hasUnread) ? 24 : 0
    var height = max(currentViewContentSize().height - noticeRow, 0)
    if ApprovalHub.shared.pending.contains(where: { $0.isQuestion }) {
        height = max(height, getClosedNotchSize().height + 8 + 208 + 8)
    }
    return height
}

// MARK: - 物理刘海几何

/// 物理刘海的中心 x 与宽度（屏幕坐标系，x 从屏幕左沿起算）。
///
/// 依据 `auxiliaryTopLeftArea` / `auxiliaryTopRightArea`：这两个辅助区是
/// 刘海两侧的可用区域，其宽度之和 + 刘海宽 = 屏宽。没有刘海的屏没有
/// 这两个区域（返回 nil）——无刘海屏不该按刘海对齐，也不该画刘海形状。
struct PhysicalNotchGeometry {
    let centerX: CGFloat
    let width: CGFloat
}

@MainActor func physicalNotchGeometry(for screen: NSScreen?) -> PhysicalNotchGeometry? {
    guard let screen else { return nil }
    guard screen.safeAreaInsets.top > 0,
          let left = screen.auxiliaryTopLeftArea?.width,
          let right = screen.auxiliaryTopRightArea?.width
    else { return nil }
    let width = screen.frame.width - left - right
    guard width > 0 else { return nil }
    return PhysicalNotchGeometry(centerX: screen.frame.origin.x + left + width / 2, width: width)
}

/// 该屏是否有物理刘海。
@MainActor func hasPhysicalNotch(_ screen: NSScreen?) -> Bool {
    physicalNotchGeometry(for: screen) != nil
}

/// 窗口总尺寸 = 当前视图内容尺寸 + 底部阴影缓冲（窗口始终全尺寸，收起态内容画小药丸，其余透明）
@MainActor func fullWindowSize() -> CGSize {
    let size = currentViewContentSize()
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
        // 刘海宽度用物理几何精确计算，不做补偿——补偿会让岛身比真刘海宽，
        // 视觉上就是「没对齐」。无刘海屏回落 185（占位宽度）。
        if let geometry = physicalNotchGeometry(for: screen) {
            notchWidth = geometry.width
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
