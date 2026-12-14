//
//  MenuBarAvoidMonitor.swift
//  Islet · 菜单栏让位（鼠标靠近）
//
//  收起态组件条两翼画在菜单栏条带内（岛窗口层级 mainMenu+3）。产品定稿
//  （2026-12-11）：光标伸到翼矩形附近时该侧翼让位，移开约 2s 还原；
//  不做任何自动避让（翼自己消失让用户不安）。
//  例外：右翼有未读角标时不让位——角标本身就是要点的内容（真机反馈
//  踩过：伸向角标时翼先躲了）。
//
//  「检测到压住菜单栏内容即自动收翼」的完整实现（CGWindowList 状态项
//  枚举 + AX 前台菜单项 + 左上原点坐标换算 + 鼠标加速器）已移除，
//  完整代码随 git 历史 bfc3dcf 留档。若恢复自动形态，坐标系备忘：
//  CGWindowList 的 kCGWindowBounds 与 AX 的 kAXPositionAttribute 都是
//  **左上原点**全局坐标，与 Cocoa 左下原点的翼矩形比较前必须换算
//  （实测 AX 菜单项 y=0 贴顶；判别式：菜单项必贴顶，y 过半屏视为已
//  是左下原点）。
//

import AppKit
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

    // MARK: - 状态机

    private struct SideState {
        var collapsed = false
        var clearStreak = 0     // 连续「鼠标不在让位区」的 tick 数
    }

    private struct ScreenState {
        var left = SideState()
        var right = SideState()
    }

    /// 恢复比收起迟钝（0.5s 一 tick × 4 ≈ 2s），光标在边界抖动时翼不闪。
    private static let restoreDebounceTicks = 4
    /// 鼠标命中的横向余量：翼矩形外扩这么多 pt 才算「伸向翼本体」。
    /// 初版按「整条菜单栏半区」触发，光标在顶角路过就收翼，用户反馈太敏感。
    private static let mouseProximityMargin: CGFloat = 50

    private var state: [String: ScreenState] = [:]
    private var timer: Timer?

    private init() {
        // 固定行为（对齐项目偏好：不加开关），随组件条总开关 compactWidgetBar 生效
        start()
    }

    func start() {
        guard timer == nil else { return }
        check()
        // 0.5s 节奏；.common：菜单跟踪/拖拽期间轮询不暂停
        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.check()
            }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    /// 每 tick：按当前几何与组件条活动算各屏的让位触发区，跑状态机。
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

        var next: [String: CollapsedSides] = [:]
        for screen in NSScreen.screens {
            guard let uuid = screen.displayUUID else { continue }
            let hit = makeInput(for: screen, activity: activity, mouse: mouse)
            var screenState = state[uuid] ?? ScreenState()
            screenState.left = step(screenState.left, mouseHit: hit.left)
            screenState.right = step(screenState.right, mouseHit: hit.right)
            state[uuid] = screenState
            next[uuid] = CollapsedSides(left: screenState.left.collapsed,
                                        right: screenState.right.collapsed)
        }
        // 屏幕消失时清掉旧键，避免死状态
        state = state.filter { next.keys.contains($0.key) }

        if next != collapsed {
            Logger(subsystem: "com.islet.app", category: "debug")
                .notice("menu bar avoid -> \(String(describing: next), privacy: .public)")
            withAnimation(.smooth) {
                collapsed = next
            }
        }
    }

    /// 计算某屏的鼠标命中。铆钉中心取法与渲染一致：有刘海按物理几何，
    /// 无刘海回落屏幕中心。命中区 = 菜单栏条带内、翼矩形（按潜在全宽算，
    /// 不看当前收起态——否则还原后被盖内容会闪烁）外扩 50pt。
    private func makeInput(for screen: NSScreen, activity: WidgetBarActivity, mouse: CGPoint) -> (left: Bool, right: Bool) {
        let closedSize = getClosedNotchSize(screenUUID: screen.displayUUID)
        let geometry = physicalNotchGeometry(for: screen)
        let centerX = geometry?.centerX ?? screen.frame.midX
        let notchWidth = closedSize.width
        let top = screen.frame.maxY
        let barHeight = closedSize.height
        let margin = Self.mouseProximityMargin

        // 刘海占位区不参与：指针进刘海本体是「开岛」意图，别抢成收翼
        let menuBarHeight = max(barHeight, top - screen.visibleFrame.maxY)
        // 必须带上沿钳制：多屏**上下排列**时，邻屏（本屏正上/正下）的鼠标
        // y 会越过本屏顶沿，只查下沿的话整个邻屏都落进本屏的让位带
        // （真机踩过：鼠标在上屏中部横移，下屏主岛的两翼跟着收起）。
        // 钳进 [top - menuBarHeight, top] 后，让位带严格落在本屏帧内，
        // 屏与屏的帧不重叠，跨屏误触发即消失。
        let inBand = mouse.y >= top - menuBarHeight && mouse.y <= top

        let inLeftZone = inBand
            && mouse.x >= centerX - notchWidth / 2 - activity.leftWidth - margin
            && mouse.x <= centerX - notchWidth / 2 + margin
        // 右翼守卫：未读角标显示期间不响应鼠标——角标本身就是用户要点
        // 的内容，翼在指尖躲开等于没收（真机反馈踩过）。没有角标时
        // 右翼只剩天气/网速等被动信息，正常让位。
        let inRightZone = inBand
            && mouse.x >= centerX + notchWidth / 2 - margin
            && mouse.x <= centerX + notchWidth / 2 + activity.rightWidth + margin
            && !activity.noticeOn
        return (inLeftZone, inRightZone)
    }

    /// 单侧状态机一步：命中即让位；移开连续 4 tick（≈2s）还原。
    private func step(_ side: SideState, mouseHit: Bool) -> SideState {
        var side = side
        if mouseHit {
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
