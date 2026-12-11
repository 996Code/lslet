//
//  MenuBarAvoidMonitor.swift
//  Islet · 菜单栏让位（鼠标靠近）
//
//  收起态组件条两翼画在菜单栏条带内（岛窗口层级 mainMenu+3）。产品定稿
//  （2026-12-11）：**不做自动避让**——检测到压住菜单栏也不收（自动消失
//  让用户不安）；只有光标伸到翼矩形附近时该侧翼才让位，移开后还原。
//  例外：右翼有未读角标时不让位——角标本身就是要点的内容（真机反馈
//  踩过：伸向角标时翼先躲开了）。
//
//  「检测到压住菜单栏内容即自动收翼」的完整实现（CGWindowList 状态项 +
//  AX 前台菜单 + 鼠标加速器）保留在文件里，由 `automaticAvoidEnabled`
//  总闸控制，想改回自动形态改一行即可。
//
//  坐标系要点（真机踩过的坑）：
//  - CGWindowList 的 kCGWindowBounds 与 AX 的 kAXPositionAttribute 都是
//    **左上原点**全局坐标，翼矩形是 Cocoa 左下原点——都要换算；
//  - AX 菜单项的换算判别式：菜单栏项必然贴顶，y 过半屏视为已是左下原点。
//
//  模式仿 FullscreenMonitor：0.5s `.common` Timer 轮询 + 主线程收集输入，
//  自动避让开启时窗口枚举与 AX 读取放后台线程（同 DockBadgeReader 的
//  约束：主进程授权、不阻塞主线程）。
//

import AppKit
import ApplicationServices
import Defaults
import os
import SwiftUI

@MainActor
final class MenuBarAvoidMonitor: ObservableObject {

    static let shared = MenuBarAvoidMonitor()

    /// 某屏上两翼的收起状态。
    struct CollapsedSides: Equatable, Sendable {
        var left = false
        var right = false
    }

    /// 按屏幕 UUID 索引的两翼收起状态（多显示器各自判断）。
    @Published private(set) var collapsed: [String: CollapsedSides] = [:]

    /// 便捷查询（screenUUID 为 nil 时按主屏语义，设置页预览走这条）。
    func collapsedSides(on screenUUID: String?) -> CollapsedSides {
        let key = screenUUID ?? NSScreen.main?.displayUUID
        guard let key else { return CollapsedSides() }
        return collapsed[key] ?? CollapsedSides()
    }

    // MARK: - 单侧防抖状态机

    private struct SideState {
        var collapsed = false
        var overlapStreak = 0   // 连续检测到遮挡的 tick 数
        var clearStreak = 0     // 连续无目标（无遮挡且无鼠标）的 tick 数
    }

    private struct ScreenState {
        var left = SideState()
        var right = SideState()
    }

    /// 自动避让总闸：检测到「翼真的压住菜单栏内容」即收翼（鼠标作加速器）。
    /// 产品定稿为关闭——自动消失让用户不安，只保留鼠标靠近让位。
    /// 留 true 即可整体回到自动形态（检测代码完整保留）。
    private static let automaticAvoidEnabled = false
    /// 自动形态下遮挡需连续命中才收起（0.5s 一 tick → ≈1s），防菜单增减闪抖。
    private static let collapseDebounceTicks = 2
    /// 恢复比收起迟钝（≈2s），避免图标区刚空出一瞬又弹回。
    private static let restoreDebounceTicks = 4
    /// 鼠标命中的横向余量：翼矩形外扩这么多 pt 才算「伸向翼本体」。
    /// 初版按「整条菜单栏半区」触发，光标在顶角路过就收翼，用户反馈太敏感。
    private static let mouseProximityMargin: CGFloat = 50

    private var state: [String: ScreenState] = [:]
    private var timer: Timer?
    /// 检测代数：旧结果晚到不得覆盖新状态（自动避让路径用）
    private var detectGeneration = 0

    private init() {
        // 固定行为（对齐项目偏好：不加开关），随组件条总开关 compactWidgetBar 生效
        start()
    }

    func start() {
        guard timer == nil else { return }
        check()
        // 0.5s 节奏：避让是 UI 级反馈，比全屏检测（2s）更勤；
        // .common：菜单跟踪/拖拽期间轮询不暂停
        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.check()
            }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    // MARK: - 检测

    /// 每屏每 tick 的检测输入（主线程算好，值类型可安全跨线程）。
    private struct ScreenInput: Sendable {
        let leftWing: CGRect        // Cocoa 左下原点坐标（潜在全宽）
        let rightWing: CGRect
        let mouseInLeftZone: Bool   // 光标伸到左翼矩形附近（加速器信号）
        let mouseInRightZone: Bool
    }

    /// 每 tick：主线程收集输入（几何/活动快照/鼠标）→ 后台检测（窗口枚举
    /// + AX 菜单）→ 主线程带代数校验跑状态机。
    func check() {
        // 组件条总开关关：条不渲染，收起状态一并清空
        guard Defaults[.compactWidgetBar] else {
            if !collapsed.isEmpty || !state.isEmpty {
                collapsed = [:]
                state = [:]
            }
            return
        }

        // 活动快照决定两翼实宽（与渲染共用单一事实源 WidgetBarActivity）
        let activity = WidgetBarActivity.current()
        let mouse = NSEvent.mouseLocation

        var inputs: [String: ScreenInput] = [:]
        for screen in NSScreen.screens {
            guard let uuid = screen.displayUUID,
                  let input = makeInput(for: screen, activity: activity, mouse: mouse)
            else { continue }
            inputs[uuid] = input
        }

        if Self.automaticAvoidEnabled {
            // 自动形态：后台检测真实遮挡（窗口枚举 + AX 菜单），鼠标作加速器
            let frontPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
            let primaryMaxY = NSScreen.screens.first?.frame.maxY ?? 0
            detectGeneration += 1
            let generation = detectGeneration
            Task.detached(priority: .utility) { [weak self] in
                let overlaps = Self.detectOverlaps(
                    inputs: inputs, frontPID: frontPID, primaryMaxY: primaryMaxY)
                await MainActor.run { [weak self] in
                    // 旧的检测结果晚到不得覆盖新状态
                    guard let self, generation == self.detectGeneration else { return }
                    self.apply(inputs: inputs, overlaps: overlaps)
                }
            }
        } else {
            // 当前定稿：纯鼠标靠近让位，主线程直接跑状态机（零后台开销）
            apply(inputs: inputs, overlaps: [:])
        }
    }

    /// 计算某屏的两翼矩形（收起条高）与鼠标命中。铆钉中心的取法与渲染一致：
    /// 有刘海按物理几何，无刘海回落屏幕中心。
    private func makeInput(for screen: NSScreen, activity: WidgetBarActivity, mouse: CGPoint) -> ScreenInput? {
        let closedSize = getClosedNotchSize(screenUUID: screen.displayUUID)
        let geometry = physicalNotchGeometry(for: screen)
        let centerX = geometry?.centerX ?? screen.frame.midX
        let notchWidth = closedSize.width
        let top = screen.frame.maxY
        let barHeight = closedSize.height

        let leftWing = CGRect(
            x: centerX - notchWidth / 2 - activity.leftWidth,
            y: top - barHeight,
            width: activity.leftWidth,
            height: barHeight)
        let rightWing = CGRect(
            x: centerX + notchWidth / 2,
            y: top - barHeight,
            width: activity.rightWidth,
            height: barHeight)

        // 鼠标通道：只认「伸向翼本体」的意图——横向落在翼矩形（按潜在全宽算，
        // 收起时翼 zone 仍在，防止还原后被盖内容闪烁）外扩 50pt 内才算命中。
        // 刘海占位区不参与：指针进刘海本体是「开岛」意图，别抢成收翼。
        let menuBarHeight = max(barHeight, top - screen.visibleFrame.maxY)
        let inBand = mouse.y >= top - menuBarHeight
        let margin = Self.mouseProximityMargin
        let inLeftZone = inBand
            && mouse.x >= leftWing.minX - margin && mouse.x <= leftWing.maxX + margin
        // 右翼守卫：未读角标显示期间不响应鼠标——角标本身就是用户要点
        // 的内容，翼在指尖躲开等于没收（真机反馈踩过）。没有角标时
        // 右翼只剩天气/网速等被动信息，正常让位。
        let inRightZone = inBand
            && mouse.x >= rightWing.minX - margin && mouse.x <= rightWing.maxX + margin
            && !activity.noticeOn
        return ScreenInput(
            leftWing: leftWing, rightWing: rightWing,
            mouseInLeftZone: inLeftZone,
            mouseInRightZone: inRightZone)
    }

    /// 右翼状态项与左翼前台菜单的遮挡检测（后台线程）。
    nonisolated private static func detectOverlaps(
        inputs: [String: ScreenInput], frontPID: Int32?, primaryMaxY: CGFloat
    ) -> [String: CollapsedSides] {
        let statusRects = statusItemRects(primaryMaxY: primaryMaxY)
        let menuRects = frontPID.map { frontmostMenuRects(pid: $0, primaryMaxY: primaryMaxY) } ?? []

        var result: [String: CollapsedSides] = [:]
        for (uuid, input) in inputs {
            var sides = CollapsedSides()
            if input.leftWing.width > 0,
               menuRects.contains(where: { $0.intersects(input.leftWing) }) {
                sides.left = true
            }
            if input.rightWing.width > 0,
               statusRects.contains(where: { $0.intersects(input.rightWing) }) {
                sides.right = true
            }
            result[uuid] = sides
        }
        return result
    }

    /// statusBar 层（25）的状态项窗口矩形（后台线程）。
    /// **kCGWindowBounds 是左上原点全局坐标**，换算到 Cocoa 左下原点：
    /// y = primaryMaxY − cgY − h。（FullscreenMonitor 没踩这坑只因全屏
    /// 窗口居中时两坐标系中点恰好相等，这里必须显式换算。）
    nonisolated private static func statusItemRects(primaryMaxY: CGFloat) -> [CGRect] {
        guard let list = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID
        ) as? [[String: Any]] else { return [] }

        var rects: [CGRect] = []
        for info in list {
            guard let layer = info[kCGWindowLayer as String] as? Int, layer == 25,
                  let pid = info[kCGWindowOwnerPID as String] as? Int32,
                  pid != ProcessInfo.processInfo.processIdentifier,
                  let bounds = info[kCGWindowBounds as String] as? [String: CGFloat],
                  (info[kCGWindowAlpha as String] as? CGFloat ?? 1) > 0.01
            else { continue }
            let x = bounds["X"] ?? 0
            let y = bounds["Y"] ?? 0
            let w = bounds["Width"] ?? 0
            let h = bounds["Height"] ?? 0
            // 状态项是小窗口；过滤异常尺寸（个别 App 会造超宽 layer-25 窗口）
            guard w > 0, h > 0, w <= 200, h <= 60 else { continue }
            rects.append(CGRect(x: x, y: primaryMaxY - y - h, width: w, height: h))
        }
        return rects
    }

    /// 前台 App 的菜单项矩形（AX，后台线程）。
    /// **AX 的位置是左上原点全局坐标**（实测菜单项 y=0 贴顶，与
    /// CGWindowList 同源）——不是 Cocoa 左下原点，必须换算（真机踩过：
    /// 不换算则 y 轴永不相交，左翼永不收起）。
    /// AX 失明（Electron 未开辅助功能树等）返回空 → 按无重叠处理。
    nonisolated private static func frontmostMenuRects(pid: Int32, primaryMaxY: CGFloat) -> [CGRect] {
        let diag = Logger(subsystem: "com.islet.app", category: "avoidDiag")
        guard DockBadgeReader.isTrusted else {
            diag.notice("diag AX not trusted")
            return []
        }
        let app = AXUIElementCreateApplication(pid)
        guard let barValue = app.copyAttribute(kAXMenuBarAttribute) else {
            diag.notice("diag AXMenuBar nil pid=\(pid)")
            return []
        }
        guard let items = (barValue as! AXUIElement).copyAttribute(kAXChildrenAttribute) as? [AXUIElement] else {
            diag.notice("diag AXMenuBar children nil pid=\(pid)")
            return []
        }
        let rects = items.compactMap { axRect($0) }.map { normalizeToCocoa($0, primaryMaxY: primaryMaxY) }
        return rects
    }

    /// 左上原点 → Cocoa 左下原点。判别式：菜单栏项必然贴住屏幕顶，
    /// 左下原点系里 y 应接近 primaryMaxY——读到 y 过小就是左上原点。
    /// （防将来 macOS 换约定：已是左下原点时原样返回。）
    nonisolated private static func normalizeToCocoa(_ rect: CGRect, primaryMaxY: CGFloat) -> CGRect {
        guard rect.minY < primaryMaxY / 2 else { return rect }
        return CGRect(x: rect.minX, y: primaryMaxY - rect.maxY, width: rect.width, height: rect.height)
    }

    /// 单个 AX 元素的 frame（AXPosition/AXSize）。
    nonisolated private static func axRect(_ element: AXUIElement) -> CGRect? {
        guard let posValue = element.copyAttribute(kAXPositionAttribute),
              let sizeValue = element.copyAttribute(kAXSizeAttribute)
        else { return nil }
        // CF 类型向下转型恒成立（编译器禁 as?），类型不对时 AXValueGetType 拦下
        let pos = posValue as! AXValue
        let axSize = sizeValue as! AXValue
        guard AXValueGetType(pos) == .cgPoint, AXValueGetType(axSize) == .cgSize else { return nil }
        var origin = CGPoint.zero
        AXValueGetValue(pos, .cgPoint, &origin)
        var boundsSize = CGSize.zero
        AXValueGetValue(axSize, .cgSize, &boundsSize)
        return CGRect(origin: origin, size: boundsSize)
    }

    // MARK: - 状态机

    /// 合成目标态并发布（鼠标命中立即收起；遮挡防抖收起；恢复更迟钝）。
    private func apply(inputs: [String: ScreenInput], overlaps: [String: CollapsedSides]) {
        // 屏幕消失时清掉旧键，避免死状态
        state = state.filter { inputs.keys.contains($0.key) }

        var next: [String: CollapsedSides] = [:]
        for (uuid, input) in inputs {
            var screenState = state[uuid] ?? ScreenState()
            let overlap = overlaps[uuid] ?? CollapsedSides()

            screenState.left = step(screenState.left,
                                    overlap: overlap.left, mouseHit: input.mouseInLeftZone)
            screenState.right = step(screenState.right,
                                     overlap: overlap.right, mouseHit: input.mouseInRightZone)

            state[uuid] = screenState
            next[uuid] = CollapsedSides(left: screenState.left.collapsed,
                                        right: screenState.right.collapsed)
        }

        if next != collapsed {
            Logger(subsystem: "com.islet.app", category: "debug")
                .notice("menu bar avoid -> \(String(describing: next), privacy: .public)")
            withAnimation(.smooth) {
                collapsed = next
            }
        }
    }

    /// 单侧状态机一步。
    /// - 当前定稿（自动避让关）：鼠标命中即收起；移开连续 4 tick 还原。
    /// - 自动形态（总闸开）：遮挡连续 2 tick 收起，鼠标命中提速到当 tick
    ///   立即（加速器，不单独触发）；目标全空连续 4 tick 还原。
    private func step(_ side: SideState, overlap: Bool, mouseHit: Bool) -> SideState {
        var side = side
        side.overlapStreak = overlap ? side.overlapStreak + 1 : 0

        let due: Bool
        if Self.automaticAvoidEnabled {
            // 自动形态：鼠标只加速真遮挡，不单独收翼
            due = mouseHit
                ? side.overlapStreak >= 1
                : side.overlapStreak >= Self.collapseDebounceTicks
        } else {
            // 鼠标靠近形态：命中即让位
            due = mouseHit
        }
        if due {
            side.clearStreak = 0
            side.collapsed = true
            return side
        }

        side.clearStreak += 1
        if side.clearStreak >= Self.restoreDebounceTicks {
            side.collapsed = false
        }
        return side
    }
}
