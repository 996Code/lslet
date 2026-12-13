//
//  boringNotchApp.swift
//  boringNotchApp
//
//  Created by Harsh Vardhan  Goswami  on 02/08/24.
//

import AVFoundation
import Combine
import Defaults
import KeyboardShortcuts
import Sparkle
import SwiftUI

@main
struct DynamicNotchApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @Default(.menubarIcon) var showMenuBarIcon
    @Environment(\.openWindow) var openWindow

    let updaterController: SPUStandardUpdaterController

    init() {
        updaterController = SPUStandardUpdaterController(
            startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)

        // Initialize the settings window controller with the updater controller
        SettingsWindowController.shared.setUpdaterController(updaterController)
    }

    var body: some Scene {
        MenuBarExtra(isInserted: $showMenuBarIcon) {
            Button("Settings") {
                DispatchQueue.main.async {
                    SettingsWindowController.shared.showWindow()
                }
            }
            .keyboardShortcut(KeyEquivalent(","), modifiers: .command)
            CheckForUpdatesView(updater: updaterController.updater)
            Divider()
            Button("Restart Islet") {
                ApplicationRelauncher.restart()
            }
            Button("Quit", role: .destructive) {
                NSApplication.shared.terminate(self)
            }
            .keyboardShortcut(KeyEquivalent("Q"), modifiers: .command)
        } label: {
            Image("MenuBarIcon")
                .resizable()
                .scaledToFit()
                .frame(width: 18, height: 18)
                .accessibilityLabel(Text("Islet"))
        }
    }
}

extension String {
    fileprivate func appending(toFile path: String) throws {
        if let handle = FileHandle(forWritingAtPath: path) {
            defer { try? handle.close() }
            handle.seekToEndOfFile()
            handle.write((self + "\n").data(using: .utf8) ?? Data())
        } else {
            try write(toFile: path, atomically: false, encoding: .utf8)
        }
    }
}

class AppDelegate: NSObject, NSApplicationDelegate {

    /// 临时观测：窗口尺寸变化的调用栈（定位谁把镜子页拽回 168）

    var windows: [String: NSWindow] = [:] // UUID -> NSWindow
    var viewModels: [String: BoringViewModel] = [:] // UUID -> BoringViewModel
    var window: NSWindow?
    let vm: BoringViewModel = .init()
    @ObservedObject var coordinator = BoringViewCoordinator.shared
    var quickShareService = QuickShareService.shared
    var closeNotchTask: Task<Void, Never>?
    private var previousScreens: [NSScreen]?
    private var onboardingWindowController: NSWindowController?
    private var screenLockedObserver: Any?
    private var screenUnlockedObserver: Any?
    private var isScreenLocked: Bool = false
    /// 每个刘海窗口一个 didChangeScreen 观察者 token（多屏模式每屏建窗，
    /// 单槽覆盖会让旧 token 永远无法移除、随屏幕插拔累积）
    private var windowScreenDidChangeObservers: [ObjectIdentifier: Any] = [:]
    /// 每个刘海窗口一个 didResize 观察者 token：窗口宽度被内容改写后重新对锚
    private var windowResizeObservers: [ObjectIdentifier: Any] = [:]

    /// 移除某窗口的屏幕变化观察者（关闭窗口的各路径都要调用）。
    private func removeScreenChangeObserver(for window: NSWindow) {
        let key = ObjectIdentifier(window)
        if let token = windowScreenDidChangeObservers.removeValue(forKey: key) {
            NotificationCenter.default.removeObserver(token)
        }
        if let token = windowResizeObservers.removeValue(forKey: key) {
            NotificationCenter.default.removeObserver(token)
        }
    }
    private var dragDetectors: [String: DragDetector] = [:] // UUID -> DragDetector

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        NotificationCenter.default.removeObserver(self)
        if let observer = screenLockedObserver {
            DistributedNotificationCenter.default().removeObserver(observer)
            screenLockedObserver = nil
        }
        if let observer = screenUnlockedObserver {
            DistributedNotificationCenter.default().removeObserver(observer)
            screenUnlockedObserver = nil
        }
        MusicManager.shared.destroy()
        cleanupDragDetectors()
        cleanupWindows()
        XPCHelperClient.shared.stopMonitoringAccessibilityAuthorization()
    }

    @MainActor
    func onScreenLocked(_ notification: Notification) {
        isScreenLocked = true
        if !Defaults[.showOnLockScreen] {
            cleanupWindows()
        } else {
            enableSkyLightOnAllWindows()
        }
    }

    @MainActor
    func onScreenUnlocked(_ notification: Notification) {
        isScreenLocked = false
        if !Defaults[.showOnLockScreen] {
            adjustWindowPosition(changeAlpha: true)
        } else {
            // 锁屏期间显示器可能变动（未触发参数通知），解锁时重算窗口位置
            adjustWindowPosition(changeAlpha: false)
            disableSkyLightOnAllWindows()
        }
    }
    
    @MainActor
    private func enableSkyLightOnAllWindows() {
        if Defaults[.showOnAllDisplays] {
            windows.values.forEach { window in
                if let skyWindow = window as? BoringNotchSkyLightWindow {
                    skyWindow.enableSkyLight()
                }
            }
        } else {
            if let skyWindow = window as? BoringNotchSkyLightWindow {
                skyWindow.enableSkyLight()
            }
        }
    }
    
    @MainActor
    private func disableSkyLightOnAllWindows() {
        // Delay disabling SkyLight to avoid flicker during unlock transition
        Task {
            try? await Task.sleep(for: .milliseconds(150))
            await MainActor.run {
                if Defaults[.showOnAllDisplays] {
                    self.windows.values.forEach { window in
                        if let skyWindow = window as? BoringNotchSkyLightWindow {
                            skyWindow.disableSkyLight()
                        }
                    }
                } else {
                    if let skyWindow = self.window as? BoringNotchSkyLightWindow {
                        skyWindow.disableSkyLight()
                    }
                }
            }
        }
    }

    private func cleanupWindows(shouldInvert: Bool = false) {
        let shouldCleanupMulti = shouldInvert ? !Defaults[.showOnAllDisplays] : Defaults[.showOnAllDisplays]
        
        if shouldCleanupMulti {
            windows.values.forEach { window in
                window.close()
                removeScreenChangeObserver(for: window)
                NotchSpaceManager.shared.notchSpace.windows.remove(window)
            }
            windows.removeAll()
            viewModels.removeAll()
        } else if let window = window {
            window.close()
            NotchSpaceManager.shared.notchSpace.windows.remove(window)
            removeScreenChangeObserver(for: window)
            self.window = nil
        }
    }

    private func cleanupDragDetectors() {
        dragDetectors.values.forEach { detector in
            detector.stopMonitoring()
        }
        dragDetectors.removeAll()
    }

    private func setupDragDetectors() {
        cleanupDragDetectors()

        guard Defaults[.expandedDragDetection] else { return }

        if Defaults[.showOnAllDisplays] {
            for screen in NSScreen.screens {
                setupDragDetectorForScreen(screen)
            }
        } else {
            let preferredScreen: NSScreen? = window?.screen
                ?? NSScreen.screen(withUUID: coordinator.selectedScreenUUID)
                ?? NSScreen.main

            if let screen = preferredScreen {
                setupDragDetectorForScreen(screen)
            }
        }
    }

    private func setupDragDetectorForScreen(_ screen: NSScreen) {
        guard let uuid = screen.displayUUID else { return }
        
        let screenFrame = screen.frame
        let notchHeight = openNotchSize.height
        let notchWidth = openNotchSize.width
        
        // Create notch region at the top-center of the screen where an open notch would occupy
        let notchRegion = CGRect(
            x: screenFrame.midX - notchWidth / 2,
            y: screenFrame.maxY - notchHeight,
            width: notchWidth,
            height: notchHeight
        )
        
        let detector = DragDetector(notchRegion: notchRegion)
        
        detector.onDragEntersNotchRegion = { [weak self] in
            Task { @MainActor in
                self?.handleDragEntersNotchRegion(onScreen: screen)
            }
        }
        
        dragDetectors[uuid] = detector
        detector.startMonitoring()
    }

    private func handleDragEntersNotchRegion(onScreen screen: NSScreen) {
        // 引导未完成时不开岛：hover/tap 已被门禁，这里打开会因收起逻辑同样被
        // 门禁挡住而卡在展开态
        guard !coordinator.firstLaunch else { return }
        guard let uuid = screen.displayUUID else { return }
        
        if Defaults[.showOnAllDisplays], let viewModel = viewModels[uuid] {
            viewModel.open()
            coordinator.currentView = .shelf
        } else if !Defaults[.showOnAllDisplays], let windowScreen = window?.screen, screen == windowScreen {
            vm.open()
            coordinator.currentView = .shelf
        }
    }

    private func createBoringNotchWindow(for screen: NSScreen, with viewModel: BoringViewModel) -> NSWindow {
        let fullSize = fullWindowSize()
        let rect = NSRect(x: 0, y: 0, width: fullSize.width, height: fullSize.height)
        let styleMask: NSWindow.StyleMask = [.borderless, .nonactivatingPanel, .utilityWindow, .hudWindow]
        
        let window = BoringNotchSkyLightWindow(contentRect: rect, styleMask: styleMask, backing: .buffered, defer: false)
        
        // Enable SkyLight only when screen is locked
        if isScreenLocked {
            window.enableSkyLight()
        } else {
            window.disableSkyLight()
        }

        let hostingView = NSHostingView(
            rootView: ContentView()
                .environmentObject(viewModel)
        )
        // 窗口只跟随内容理想尺寸（镜子页 480）：默认的 min/max 极值维护
        // 会用启动时的 contentRect 高度把窗口拽回去（镜子页被截断成 168）
        hostingView.sizingOptions = [.intrinsicContentSize]
        window.contentView = hostingView

        window.orderFrontRegardless()
        NotchSpaceManager.shared.notchSpace.windows.insert(window)

        // Observe when the window's screen changes so we can update drag detectors
        windowScreenDidChangeObservers[ObjectIdentifier(window)] = NotificationCenter.default.addObserver(
            forName: NSWindow.didChangeScreenNotification,
            object: window,
            queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.setupDragDetectors()
                }
        }

        // 窗口尺寸一变就重新按刘海中心对锚。岛身黑带以窗口中心为轴画，
        // 而 NSHostingView 会按内容声明尺寸改写窗口宽（收起宽度随看板卡片
        // 增减变化）——只缩宽不挪位的话，窗口中心就漂离刘海，整条带跟着偏。
        // setFrameOrigin 不改尺寸，不会触发本通知，无回环。
        windowResizeObservers[ObjectIdentifier(window)] = NotificationCenter.default.addObserver(
            forName: NSWindow.didResizeNotification,
            object: window,
            queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.reanchorWindow(window)
                }
        }
        return window
    }

    /// 把窗口水平方向重新锚回物理刘海中心（有刘海屏）；无刘海屏锚屏幕正中。
    @MainActor
    func reanchorWindow(_ window: NSWindow) {
        guard let screen = window.screen ?? NSScreen.main else { return }
        let anchorX = physicalNotchGeometry(for: screen)?.centerX ?? screen.frame.midX
        let targetX = anchorX - window.frame.width / 2
        // 半像素内不折腾，避免与布局系统互相拉扯
        if abs(window.frame.origin.x - targetX) > 0.5 {
            var frame = window.frame
            frame.origin.x = targetX
            window.setFrameOrigin(frame.origin)
        }
    }

    @MainActor
    private func positionWindow(_ window: NSWindow, on screen: NSScreen, changeAlpha: Bool = false) {
        if changeAlpha {
            window.alphaValue = 0
        }

        let screenFrame = screen.frame
        // 锚点用物理刘海的几何中心：屏幕正中与刘海中心在有些屏上差半像素，
        // 岛身的黑带是以窗口中心为轴画的，锚错半像素就能看出「没对齐」。
        let anchorX = physicalNotchGeometry(for: screen)?.centerX ?? screenFrame.midX
        window.setFrameOrigin(
            NSPoint(
                x: anchorX - window.frame.width / 2,
                y: screenFrame.origin.y + screenFrame.height - window.frame.height
            ))
        window.alphaValue = 1
    }

    /// 展开尺寸或效率模块开关变化后，同步窗口大小与打开态的内容尺寸。
    /// 窗口保持顶边居中位置不变，只调整宽高。
    @MainActor func updateWindowSize() {
        var targets: [NSWindow] = []
        if Defaults[.showOnAllDisplays] {
            targets = Array(windows.values)
        } else if let window {
            targets = [window]
        }

        for window in targets {
            // 该窗口自己的 viewmodel 决定开合状态——多屏架构每屏一个实例，
            // 用 AppDelegate 的单一实例判断会让真实窗口的高度分支被跳过
            // （镜子页卡在 168 的根因）
            let windowVM = viewModels.first(where: { $0.value === window })?.value ?? vm
            var fullSize = fullWindowSize()
            if windowVM.notchState == .open {
                switch BoringViewCoordinator.shared.currentView {
                case .launcher: fullSize.height = launcherExpandedHeight + shadowPadding
                case .mirror: fullSize.height = mirrorExpandedHeight + shadowPadding
                default: break
                }
            }
            window.setContentSize(NSSize(width: fullSize.width, height: fullSize.height))
            // NSHostingView 的固有尺寸维护以「保持底边」方式缩放窗口，会把
            // 顶边拉离菜单栏（镜子页 480 掉下去的错位）；0.15s 后把尺寸与
            // 顶边一起钉回（刘海窗口永远顶边贴菜单栏、水平对齐刘海中心）
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                let screenFrame = (window.screen ?? NSScreen.main)?.frame ?? NSScreen.main?.frame
                let anchorX = physicalNotchGeometry(for: window.screen)?.centerX
                    ?? screenFrame?.midX ?? window.frame.midX
                var f = window.frame
                f.size = NSSize(width: fullSize.width, height: fullSize.height)
                if let screenFrame {
                    f.origin.y = screenFrame.origin.y + screenFrame.height - fullSize.height
                    f.origin.x = anchorX - fullSize.width / 2
                }
                if window.frame != f {
                    window.setFrame(f, display: true)
                }
            }
            if let screen = window.screen ?? NSScreen.main {
                positionWindow(window, on: screen)
            }
        }

        // 打开状态下的视图立即使用新尺寸（启动台标签保持 Dock 横条高度）
        if vm.notchState == .open {
            vm.notchSize = expandedSize()
            switch BoringViewCoordinator.shared.currentView {
            case .launcher: vm.notchSize.height = launcherExpandedHeight
            case .mirror: vm.notchSize.height = mirrorExpandedHeight
            default: break
            }
        }
        for viewModel in viewModels.values where viewModel.notchState == .open {
            viewModel.notchSize = expandedSize()
            switch BoringViewCoordinator.shared.currentView {
            case .launcher: viewModel.notchSize.height = launcherExpandedHeight
            case .mirror: viewModel.notchSize.height = mirrorExpandedHeight
            default: break
            }
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenConfigurationDidChange),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(expandedSizeDidChange),
            name: Notification.Name.expandedSizeChanged,
            object: nil
        )

        NotificationCenter.default.addObserver(
            forName: Notification.Name.selectedScreenChanged, object: nil, queue: nil
        ) { [weak self] _ in
            Task { @MainActor in
                self?.adjustWindowPosition(changeAlpha: true)
                self?.setupDragDetectors()
            }
        }

        NotificationCenter.default.addObserver(
            forName: Notification.Name.notchHeightChanged, object: nil, queue: nil
        ) { [weak self] _ in
            Task { @MainActor in
                self?.adjustWindowPosition()
                self?.setupDragDetectors()
            }
        }

        NotificationCenter.default.addObserver(
            forName: Notification.Name.automaticallySwitchDisplayChanged, object: nil, queue: nil
        ) { [weak self] _ in
            guard let self = self, let window = self.window else { return }
            Task { @MainActor in
                window.alphaValue = self.coordinator.selectedScreenUUID == self.coordinator.preferredScreenUUID ? 1 : 0
            }
        }

        NotificationCenter.default.addObserver(
            forName: Notification.Name.showOnAllDisplaysChanged, object: nil, queue: nil
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self = self else { return }
                self.cleanupWindows(shouldInvert: true)
                self.adjustWindowPosition(changeAlpha: true)
                self.setupDragDetectors()
            }
        }

        NotificationCenter.default.addObserver(
            forName: Notification.Name.expandedDragDetectionChanged, object: nil, queue: nil
        ) { [weak self] _ in
            Task { @MainActor in
                self?.setupDragDetectors()
            }
        }

        // Use closure-based observers for DistributedNotificationCenter and keep tokens for removal
        screenLockedObserver = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name(rawValue: "com.apple.screenIsLocked"),
            object: nil, queue: .main) { [weak self] notification in
                Task { @MainActor in
                    self?.onScreenLocked(notification)
                }
        }

        screenUnlockedObserver = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name(rawValue: "com.apple.screenIsUnlocked"),
            object: nil, queue: .main) { [weak self] notification in
                Task { @MainActor in
                    self?.onScreenUnlocked(notification)
                }
        }

        KeyboardShortcuts.onKeyDown(for: .toggleSneakPeek) { [weak self] in
            guard let self = self else { return }
            if Defaults[.sneakPeekStyles] == .inline {
                let newStatus = !self.coordinator.expandingView.show
                self.coordinator.toggleExpandingView(status: newStatus, type: .music)
            } else {
                self.coordinator.toggleSneakPeek(
                    status: !self.coordinator.sneakPeek.show,
                    type: .music,
                    duration: 3.0
                )
            }
        }

        KeyboardShortcuts.onKeyDown(for: .toggleNotchOpen) { [weak self] in
            // Task 不继承调用方线程——显式钉到主 actor（body 里读 NSEvent/NSScreen）
            Task { @MainActor [weak self] in
                guard let self = self else { return }

                let mouseLocation = NSEvent.mouseLocation

                var viewModel = self.vm

                if Defaults[.showOnAllDisplays] {
                    for screen in NSScreen.screens {
                        if screen.frame.contains(mouseLocation) {
                            if let uuid = screen.displayUUID, let screenViewModel = self.viewModels[uuid] {
                                viewModel = screenViewModel
                                break
                            }
                        }
                    }
                }

                self.closeNotchTask?.cancel()
                self.closeNotchTask = nil

                switch viewModel.notchState {
                case .closed:
                    await MainActor.run {
                        viewModel.open()
                    }
                    // open() 可能被全屏隐藏门禁拦下（notchState 不变）——
                    // 此时不能再排自动收起任务，3 秒后会误杀 sneakPeek HUD
                    guard viewModel.notchState == .open else { break }
                    let task = Task { [weak viewModel] in
                        do {
                            try await Task.sleep(for: .seconds(3))
                            await MainActor.run {
                                // 鼠标仍悬停时别抢收（hover-out 自有收起逻辑）
                                guard let viewModel, viewModel.notchState == .open,
                                      !viewModel.isMouseHovering() else { return }
                                viewModel.close()
                            }
                        } catch { }
                    }
                    self.closeNotchTask = task
                case .open:
                    await MainActor.run {
                        viewModel.close()
                    }
                }
            }
        }

        if !Defaults[.showOnAllDisplays] {
            // headless/VNC 瞬断时 screens 可能为空——强解会启动崩溃
            guard let screen = NSScreen.main ?? NSScreen.screens.first else {
                NSLog("Islet: no screen available, skip notch window creation")
                return
            }
            let viewModel = self.vm
            let window = createBoringNotchWindow(
                for: screen, with: viewModel)
            self.window = window
            adjustWindowPosition(changeAlpha: true)
        } else {
            adjustWindowPosition(changeAlpha: true)
        }

        setupDragDetectors()

        // 通知权限改为懒申请（番茄钟开始计时/健康提醒开关打开时才请求）；
        // 启动时只做静默检查与天气加载（定位为隐式授权，无需弹窗）
        Task { @MainActor in
            PomodoroManager.shared.checkNotificationAuthorizationOnLaunch()
            HealthReminderManager.shared.checkNotificationAuthorizationOnLaunch()
            // 关掉天气模块的用户不做启动定位+请求（开/关切换由 manager 内观察补齐）
            if Defaults[.enableWeather] {
                await WeatherManager.shared.refresh()
            }
        }

        // 调试：启动即请求辅助功能授权（一次性调试用）
        if ProcessInfo.processInfo.arguments.contains("-requestAX") {
            XPCHelperClient.shared.requestAccessibilityAuthorization()
        }

        // 调试：记录本进程收到的所有点击（排查岛身点击不生效）
        if ProcessInfo.processInfo.arguments.contains("-dumpDockBadges") {
            NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp]) { event in
                let loc = event.locationInWindow
                let win = event.window.map { "panel(level=\($0.level))" } ?? "nil"
                let line = "\(event.type.rawValue) x=\(loc.x) y=\(loc.y) window=\(win)\n"
                let handle = FileHandle(forWritingAtPath: "/tmp/islet-clicks.txt")
                handle?.seekToEndOfFile()
                handle?.write(line.data(using: .utf8) ?? Data())
                handle?.closeFile()
                return event
            }
        }

        // 调试：导出 Dock 未读角标（验证 AX 结构与授权状态）
        if ProcessInfo.processInfo.arguments.contains("-dumpDockBadges") {
            Task { @MainActor in
                let trusted = DockBadgeReader.isTrusted
                let badges = DockBadgeReader.all()
                let lines = badges.map { "\($0.name.isEmpty ? "?" : $0.name) | \($0.bundleID) | \($0.count)" }
                var report = "trusted=\(trusted) count=\(badges.count)\n" + lines.joined(separator: "\n")
                report += "\n--- status items ---\n" + DockBadgeReader.debugStatusItems()
                try? report.write(toFile: "/tmp/islet-ax.json", atomically: true, encoding: .utf8)
            }
        }

        if coordinator.firstLaunch {
            DispatchQueue.main.async {
                self.showOnboardingWindow()
            }
            playWelcomeSound()
            // 单独传 -mirrorView 时外层条件不成立、整段不执行）
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                BoringViewCoordinator.shared.currentView = .mirror
                self.vm.open()
                NotificationCenter.default.post(
                    name: Notification.Name.expandedSizeChanged, object: nil)
            }
        } else if ProcessInfo.processInfo.arguments.contains("-showSettings")
                    || ProcessInfo.processInfo.arguments.contains("-openNotch") {
            // 临时调试入口：用于截图检查设置界面 / 展开态岛身
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                if ProcessInfo.processInfo.arguments.contains("-openNotch") {
                    self.vm.open()
                }
                if ProcessInfo.processInfo.arguments.contains("-switchMirror") {
                    // 模拟用户点击 tab：展开后 2s 切镜子视图（带 TabButton 同款动画）
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                        withAnimation(.smooth) {
                            BoringViewCoordinator.shared.currentView = .mirror
                        }
                    }
                }
                if ProcessInfo.processInfo.arguments.contains("-mirrorView") {
                    BoringViewCoordinator.shared.currentView = .mirror
                    self.vm.open()
                    NotificationCenter.default.post(name: Notification.Name.expandedSizeChanged, object: nil)
                }
                if ProcessInfo.processInfo.arguments.contains("-showSettings") {
                    SettingsWindowController.shared.showWindow()
                }
            }
        } else if MusicManager.shared.isNowPlayingDeprecated
            && Defaults[.mediaController] == .nowPlaying
        {
            DispatchQueue.main.async {
                self.showOnboardingWindow(step: .musicPermission)
            }
        }

        previousScreens = NSScreen.screens
    }

    func playWelcomeSound() {
        let audioPlayer = AudioPlayer()
        audioPlayer.play(fileName: "boring", fileExtension: "m4a")
    }

    func deviceHasNotch() -> Bool {
        if #available(macOS 12.0, *) {
            for screen in NSScreen.screens {
                if screen.safeAreaInsets.top > 0 {
                    return true
                }
            }
        }
        return false
    }

    @objc func expandedSizeDidChange() {
        updateWindowSize()
    }

    @objc func screenConfigurationDidChange() {
        let currentScreens = NSScreen.screens

        let screensChanged =
            currentScreens.count != previousScreens?.count
            || Set(currentScreens.compactMap { $0.displayUUID })
                != Set(previousScreens?.compactMap { $0.displayUUID } ?? [])
            || Set(currentScreens.map { $0.frame }) != Set(previousScreens?.map { $0.frame } ?? [])

        previousScreens = currentScreens

        if screensChanged {
            DispatchQueue.main.async { [weak self] in
                self?.cleanupWindows()
                self?.adjustWindowPosition()
                self?.setupDragDetectors()
            }
        }
    }

    @objc func adjustWindowPosition(changeAlpha: Bool = false) {
        if Defaults[.showOnAllDisplays] {
            let currentScreenUUIDs = Set(NSScreen.screens.compactMap { $0.displayUUID })

            // Remove windows for screens that no longer exist
            for uuid in windows.keys where !currentScreenUUIDs.contains(uuid) {
                if let window = windows[uuid] {
                    window.close()
                    removeScreenChangeObserver(for: window)
                    NotchSpaceManager.shared.notchSpace.windows.remove(window)
                    windows.removeValue(forKey: uuid)
                    viewModels.removeValue(forKey: uuid)
                }
            }

            // Create or update windows for all screens
            for screen in NSScreen.screens {
                guard let uuid = screen.displayUUID else { continue }
                
                if windows[uuid] == nil {
                    let viewModel = BoringViewModel(screenUUID: uuid)
                    let window = createBoringNotchWindow(for: screen, with: viewModel)

                    windows[uuid] = window
                    viewModels[uuid] = viewModel
                }

                if let window = windows[uuid], let viewModel = viewModels[uuid] {
                    positionWindow(window, on: screen, changeAlpha: changeAlpha)

                    // 只刷新收起尺寸：close() 会顺手清掉 sneakPeek HUD
                    viewModel.refreshClosedSize()
                }
            }
        } else {
            let selectedScreen: NSScreen

            if let preferredScreen = NSScreen.screen(withUUID: coordinator.preferredScreenUUID ?? "") {
                coordinator.selectedScreenUUID = coordinator.preferredScreenUUID ?? ""
                selectedScreen = preferredScreen
            } else if Defaults[.automaticallySwitchDisplay], let mainScreen = NSScreen.main,
                      let mainUUID = mainScreen.displayUUID {
                coordinator.selectedScreenUUID = mainUUID
                selectedScreen = mainScreen
            } else {
                if let window = window {
                    window.alphaValue = 0
                }
                return
            }

            vm.screenUUID = selectedScreen.displayUUID
            // 展开中不能覆写为收起尺寸——否则展开态内容瞬间塌缩成细缝（收起时
            // 下方 vm.close() 已会刷新 closedNotchSize）
            if vm.notchState == .closed {
                vm.notchSize = getClosedNotchSize(screenUUID: selectedScreen.displayUUID)
            }

            if window == nil {
                window = createBoringNotchWindow(for: selectedScreen, with: vm)
            }

            if let window = window {
                positionWindow(window, on: selectedScreen, changeAlpha: changeAlpha)

                // 只刷新收起尺寸：close() 会顺手清掉 sneakPeek HUD
                vm.refreshClosedSize()
            }
        }
    }

    private func showOnboardingWindow(step: OnboardingStep = .welcome) {
        if onboardingWindowController == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 400, height: 600),
                styleMask: [.titled, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            window.center()
            window.title = String(localized: "Onboarding")
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.contentView = NSHostingView(
                rootView: OnboardingView(
                    step: step,
                    onFinish: {
                        window.orderOut(nil)
                        window.close()
                        // 释放 controller，下次（如权限引导）按新 step 重建，避免复用旧窗口
                        self.onboardingWindowController = nil
                        // 引导页期间以临时 .regular 模式展示（见下方），结束后恢复常驻菜单栏应用
                        NSApp.setActivationPolicy(.accessory)
                        NSApp.deactivate()
                        // 引导期间刘海可能被点开且无法自动收起（handleHover 在 firstLaunch 时被忽略），
                        // 这里兜底收拢（无视图钉，程序性兜底）
                        Task { @MainActor in
                            self.vm.forceClose()
                        }
                    },
                    onOpenSettings: {
                        window.close()
                        self.onboardingWindowController = nil
                        SettingsWindowController.shared.showWindow()
                    }
                ))
            window.isRestorable = false
            // NSWindowController 强持 window，close() 不得触发释放（过释放风险）
            window.isReleasedWhenClosed = false
            // 红灯/Cmd+W 关窗会让 firstLaunch 永久卡 true（小岛交互被门禁），直接禁掉
            window.standardWindowButton(.closeButton)?.isHidden = true
            window.identifier = NSUserInterfaceItemIdentifier("OnboardingWindow")

            onboardingWindowController = NSWindowController(window: window)
        }

        // 本应用是 LSUIElement（.accessory），其窗口拿不到 key 状态，
        // SwiftUI 按钮收不到点击（首次点击只会尝试激活窗口）。引导页临时切换为
        // .regular，让窗口可以正常成为 key 并响应点击，结束后恢复。
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        onboardingWindowController?.window?.makeKeyAndOrderFront(nil)
        onboardingWindowController?.window?.orderFrontRegardless()
    }
}

extension Notification.Name {
    static let selectedScreenChanged = Notification.Name("SelectedScreenChanged")
    static let notchHeightChanged = Notification.Name("NotchHeightChanged")
    static let showOnAllDisplaysChanged = Notification.Name("showOnAllDisplaysChanged")
    static let automaticallySwitchDisplayChanged = Notification.Name("automaticallySwitchDisplayChanged")
    static let expandedDragDetectionChanged = Notification.Name("expandedDragDetectionChanged")
    /// 效率面板宽度/高度/模块开关变化，触发窗口尺寸同步
    static let expandedSizeChanged = Notification.Name("ExpandedSizeChanged")
}

extension CGRect: @retroactive Hashable {
    public func hash(into hasher: inout Hasher) {
        hasher.combine(origin.x)
        hasher.combine(origin.y)
        hasher.combine(size.width)
        hasher.combine(size.height)
    }

    public static func == (lhs: CGRect, rhs: CGRect) -> Bool {
        return lhs.origin == rhs.origin && lhs.size == rhs.size
    }
}
