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

    /// 当前是否有应用处于全屏。
    @Published private(set) var isFullscreenAppActive = false

    private var timer: Timer?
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
            isFullscreenAppActive = false
        }
    }

    func start() {
        guard timer == nil else { return }
        check()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.check()
            }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// 检测并更新状态（收起动作由持有 vm 的视图层响应）。
    func check() {
        let detected = Self.detectFullscreen()
        if detected != isFullscreenAppActive {
            Logger(subsystem: "com.islet.app", category: "debug").notice("fullscreen state -> \(detected)")
            isFullscreenAppActive = detected
        }
    }

    /// 屏幕上是否有铺满屏幕的其他进程零层窗口（= 全屏应用）。
    /// 只读窗口边界与 PID，不读窗口标题，无需屏幕录制权限。
    private static func detectFullscreen() -> Bool {
        guard let screen = NSScreen.main else { return false }
        let frame = screen.frame
        guard let list = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements],
            kCGNullWindowID
        ) as? [[String: Any]] else {
            return false
        }
        for info in list {
            guard let layer = info[kCGWindowLayer as String] as? Int, layer == 0,
                  let boundsDict = info[kCGWindowBounds as String] as? [String: CGFloat] else {
                continue
            }
            let bounds = CGRect(
                x: boundsDict["X"] ?? 0,
                y: boundsDict["Y"] ?? 0,
                width: boundsDict["Width"] ?? 0,
                height: boundsDict["Height"] ?? 0
            )
            if abs(bounds.width - frame.width) < 8, abs(bounds.height - frame.height) < 8,
               let pid = info[kCGWindowOwnerPID as String] as? Int32,
               pid != ProcessInfo.processInfo.processIdentifier {
                return true
            }
        }
        return false
    }
}
