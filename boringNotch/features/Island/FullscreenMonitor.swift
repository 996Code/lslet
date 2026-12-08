//
//  FullscreenMonitor.swift
//  Islet · 全屏自动隐藏
//
//  检测前台应用是否处于全屏（窗口边界铺满屏幕且属于其他进程），
//  全屏时让小岛自动隐藏，避免遮挡播放器/演示内容。
//

import AppKit
import Defaults
import os
import Foundation

@MainActor
final class FullscreenMonitor: ObservableObject {

    static let shared = FullscreenMonitor()

    /// 有前台全屏应用的屏幕 UUID 集合（多显示器下每屏独立判断）。
    @Published private(set) var fullscreenScreens: Set<String> = []

    /// 某屏上是否有全屏应用（UUID 为空时按"任意屏"判断）。
    func isFullscreen(on screenUUID: String?) -> Bool {
        if let screenUUID {
            return fullscreenScreens.contains(screenUUID)
        }
        return !fullscreenScreens.isEmpty
    }

    private var timer: Timer?
    /// 检测代数：旧结果晚到不得覆盖新状态
    private var detectGeneration = 0
    private var spaceObserver: (any NSObjectProtocol)?
    private var observation: Defaults.Observation?

    private init() {
        restartIfNeeded()
        observation = Defaults.observe(.hideInFullscreen, options: []) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.restartIfNeeded()
            }
        }
        // 空间切换即时探测，避免等下一次轮询
        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.check()
            }
        }
    }

    deinit {
        if let spaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(spaceObserver)
        }
    }

    func restartIfNeeded() {
        if Defaults[.hideInFullscreen] {
            start()
        } else {
            stop()
            fullscreenScreens = []
        }
    }

    func start() {
        guard timer == nil else { return }
        check()
        // .common：菜单跟踪/拖拽期间轮询不暂停
        let t = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.check()
            }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// 检测并更新状态（收起动作由持有 vm 的视图层响应）。
    /// 窗口枚举移后台执行，状态回主线程发布（主线程每 2s 枚举会有 hitch 风险）。
    func check() {
        detectGeneration += 1
        let generation = detectGeneration
        Task.detached(priority: .utility) { [weak self] in
            let detected = Self.detectFullscreen()
            await MainActor.run { [weak self] in
                // 旧的检测结果晚到不得覆盖新状态（并发枚举窗口 ≤2s 自愈）
                guard let self, generation == self.detectGeneration,
                      detected != self.fullscreenScreens else { return }
                Logger(subsystem: "com.islet.app", category: "debug").notice("fullscreen screens -> \(detected)")
                self.fullscreenScreens = detected
            }
        }
    }

    /// 逐屏检测：该屏上是否有铺满整屏的其他进程零层窗口（= 全屏应用）。
    /// 只读窗口边界与 PID，不读窗口标题，无需屏幕录制权限。
    nonisolated private static func detectFullscreen() -> Set<String> {
        guard let list = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements],
            kCGNullWindowID
        ) as? [[String: Any]] else {
            return []
        }

        // 收集其他进程的零层窗口边界
        var foreignBounds: [CGRect] = []
        for info in list {
            guard let layer = info[kCGWindowLayer as String] as? Int, layer == 0,
                  let pid = info[kCGWindowOwnerPID as String] as? Int32,
                  pid != ProcessInfo.processInfo.processIdentifier,
                  let boundsDict = info[kCGWindowBounds as String] as? [String: CGFloat] else {
                continue
            }
            foreignBounds.append(CGRect(
                x: boundsDict["X"] ?? 0,
                y: boundsDict["Y"] ?? 0,
                width: boundsDict["Width"] ?? 0,
                height: boundsDict["Height"] ?? 0
            ))
        }

        var result: Set<String> = []
        for screen in NSScreen.screens {
            guard let uuid = screen.displayUUID else { continue }
            let frame = screen.frame
            for bounds in foreignBounds {
                // 尺寸与中心都对上才认定铺满该屏（同尺寸双屏不能只看宽高）
                if abs(bounds.width - frame.width) < 8,
                   abs(bounds.height - frame.height) < 8,
                   abs(bounds.midX - frame.midX) < 8,
                   abs(bounds.midY - frame.midY) < 8 {
                    result.insert(uuid)
                    break
                }
            }
        }
        return result
    }
}
