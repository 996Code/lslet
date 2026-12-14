//
//  BoringViewModel.swift
//  boringNotch
//
//  Created by Harsh Vardhan  Goswami  on 04/08/24.
//

import Combine
import Defaults
import os
import SwiftUI

class BoringViewModel: NSObject, ObservableObject {
    @ObservedObject var coordinator = BoringViewCoordinator.shared
    @ObservedObject var detector = FullscreenMediaDetector.shared

    let animationLibrary: BoringAnimations = .init()
    let animation: Animation?

    @Published private(set) var notchState: NotchState = .closed

    @Published var dragDetectorTargeting: Bool = false
    @Published var generalDropTargeting: Bool = false
    @Published var dropZoneTargeting: Bool = false
    @Published var dropEvent: Bool = false
    @Published var anyDropZoneTargeting: Bool = false
    var cancellables: Set<AnyCancellable> = []
    
    @Published var hideOnClosed: Bool = true

    @Published var edgeAutoOpenActive: Bool = false
    @Published var isHoveringCalendar: Bool = false
    @Published var isBatteryPopoverActive: Bool = false

    @Published var screenUUID: String?

    @Published var notchSize: CGSize = getClosedNotchSize()
    @Published var closedNotchSize: CGSize = getClosedNotchSize()
    
    deinit {
        destroy()
    }

    func destroy() {
        cancellables.forEach { $0.cancel() }
        cancellables.removeAll()
    }

    init(screenUUID: String? = nil) {
        animation = animationLibrary.animation

        super.init()
        
        self.screenUUID = screenUUID
        notchSize = getClosedNotchSize(screenUUID: screenUUID)
        closedNotchSize = notchSize

        Publishers.CombineLatest3($dropZoneTargeting, $dragDetectorTargeting, $generalDropTargeting)
            .map { shelf, drag, general in
                shelf || drag || general
            }
            .assign(to: \.anyDropZoneTargeting, on: self)
            .store(in: &cancellables)
        
        setupDetectorObserver()
    }
    
    private func setupDetectorObserver() {
        // Publisher for the user’s fullscreen detection setting
        let enabledPublisher = Defaults
            .publisher(.hideNotchOption)
            .map(\.newValue)
            .map { $0 != .never }
            .removeDuplicates()

        // Publisher for the current screen UUID (non-nil, distinct)
        let screenPublisher = $screenUUID
            .compactMap { $0 }
            .removeDuplicates()

        // Publisher for fullscreen status dictionary
        let fullscreenStatusPublisher = detector.$fullscreenStatus
            .removeDuplicates()

        // 前台应用全屏（FullscreenMonitor，固定行为）：非刘海屏也要藏起收起药丸
        let appFullscreenPublisher = FullscreenMonitor.shared.$fullscreenScreens
            .removeDuplicates()

        // Combine all: screen UUID, fullscreen status, enabled setting, app fullscreen
        Publishers.CombineLatest4(screenPublisher, fullscreenStatusPublisher, enabledPublisher, appFullscreenPublisher)
            .map { screenUUID, fullscreenStatus, enabled, appFullscreenScreens in
                let isFullscreen = fullscreenStatus[screenUUID] ?? false
                let hideByAppFullscreen = appFullscreenScreens.contains(screenUUID)
                return (enabled && isFullscreen) || hideByAppFullscreen
            }
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] shouldHide in
                withAnimation(.smooth) {
                    self?.hideOnClosed = shouldHide
                }
            }
            .store(in: &cancellables)
    }

    // Computed property for effective notch height
    var effectiveClosedNotchHeight: CGFloat {
        let currentScreen = screenUUID.flatMap { NSScreen.screen(withUUID: $0) }
        let noNotchAndFullscreen = hideOnClosed && (currentScreen?.safeAreaInsets.top ?? 0 <= 0 || currentScreen == nil)
        return noNotchAndFullscreen ? 0 : closedNotchSize.height
    }

    var chinHeight: CGFloat {
        if !Defaults[.hideTitleBar] {
            return 0
        }

        guard let currentScreen = screenUUID.flatMap({ NSScreen.screen(withUUID: $0) }) else {
            return 0
        }

        if notchState == .open { return 0 }

        let menuBarHeight = currentScreen.frame.maxY - currentScreen.visibleFrame.maxY
        let currentHeight = effectiveClosedNotchHeight

        if currentHeight == 0 { return 0 }

        return max(0, menuBarHeight - currentHeight)
    }
    
    func isMouseHovering(position: NSPoint = NSEvent.mouseLocation) -> Bool {
        let screenFrame = getScreenFrame(screenUUID)
        if let frame = screenFrame {
            // 悬停判定以物理刘海中心为锚（窗口也是按它定位的），与岛身实位置一致
            let currentScreen = screenUUID.flatMap { NSScreen.screen(withUUID: $0) }
            let centerX = physicalNotchGeometry(for: currentScreen)?.centerX ?? frame.midX
            let baseY = frame.maxY - notchSize.height
            let baseX = centerX - notchSize.width / 2

            return position.y >= baseY && position.x >= baseX && position.x <= baseX + notchSize.width
        }

        return false
    }

    func open() {
        // 前台应用全屏时小岛自动隐藏（对标 Nook X；按本窗口所在屏判断，固定行为）
        if FullscreenMonitor.shared.isFullscreen(on: screenUUID) {
            return
        }
        // 效率卡片面板启用时用用户设置的可调尺寸，否则保持基线的 640x190
        self.notchSize = expandedSize()
        // 只有镜子是更高的独立尺寸；启动台与主页/置物架同高
        if BoringViewCoordinator.shared.currentView == .mirror {
            self.notchSize.height = mirrorExpandedHeight
        }
        self.notchState = .open

        // Force music information update when notch is opened
        MusicManager.shared.forceUpdate()
    }

    func close() {
        // Do not close while a share picker or sharing service is active
        if SharingStateManager.shared.preventNotchClose {
            return
        }
        // 锁定展开（图钉）：开启后忽略自动收起，只能在设置里关闭
        if Defaults[.keepNotchExpanded] {
            return
        }
        let wasLauncher = coordinator.currentView == .launcher
        let wasMirror = coordinator.currentView == .mirror
        self.notchSize = getClosedNotchSize(screenUUID: self.screenUUID)
        self.closedNotchSize = self.notchSize
        self.notchState = .closed
        self.isBatteryPopoverActive = false
        self.coordinator.sneakPeek.show = false
        self.edgeAutoOpenActive = false

        // Set the current view to shelf if it contains files and the user enables openShelfByDefault
        // Otherwise, if the user has not enabled openLastShelfByDefault, set the view to home
        // 镜子/启动台是临时页，收起后一律回主页：否则窗口尺寸仍按 480 计算
        // （currentView 仍是 .mirror），收起态会挂着一个 480 高的透明窗口。
        if wasMirror || wasLauncher {
            coordinator.currentView = .home
        } else if !ShelfStateViewModel.shared.isEmpty && Defaults[.openShelfByDefault] {
            coordinator.currentView = .shelf
        } else if !coordinator.openLastTabByDefault {
            coordinator.currentView = .home
        }

        // 启动台/镜子收窄过的窗口要在收起时恢复看板高度，否则下次展开内容被旧窗口高度裁切
        if wasLauncher || wasMirror {
            NotificationCenter.default.post(name: .expandedSizeChanged, object: nil)
        }
    }

    /// 无视图钉强制收起（引导结束等程序性兜底场景专用；用户交互仍走 close()）。
    func forceClose() {
        let pinned = Defaults[.keepNotchExpanded]
        if pinned { Defaults[.keepNotchExpanded] = false }
        close()
        if pinned { Defaults[.keepNotchExpanded] = true }
    }

    /// 仅刷新收起尺寸（屏幕/刘海高度变化时）。
    /// 不带 close() 清 sneakPeek HUD 的副作用——位置刷新路径用它。
    func refreshClosedSize() {
        guard notchState == .closed else { return }
        notchSize = getClosedNotchSize(screenUUID: screenUUID)
        closedNotchSize = notchSize
    }

    func closeHello() {
        Task { @MainActor in
            withAnimation(animationLibrary.animation) {
                coordinator.helloAnimationRunning = false
                close()
            }
        }
    }
}
