//
//  ClipboardManager.swift
//  Islet · 剪贴板历史
//
//  监听系统剪贴板变化（1s 轮询 changeCount），保留最近 8 条文本。
//  仅在设置开启后启动；默认关闭以尊重隐私。
//

import AppKit
import Combine
import Defaults
import Foundation

/// 剪贴板历史管理器。
@MainActor
final class ClipboardManager: ObservableObject {
    static let shared = ClipboardManager()

    /// 最近文本（新在前，去重）
    @Published private(set) var items: [String] = []
    @Published private(set) var isRunning = false

    private var timer: Timer?
    private var lastChangeCount = NSPasteboard.general.changeCount

    func start() {
        guard timer == nil else { return }
        items = Defaults[.clipboardHistory]
        lastChangeCount = NSPasteboard.general.changeCount
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.poll()
            }
        }
        isRunning = true
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        isRunning = false
    }

    private func poll() {
        let pb = NSPasteboard.general
        guard pb.changeCount != lastChangeCount else { return }
        lastChangeCount = pb.changeCount

        guard let text = pb.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else { return }

        // 去重（与最新一条相同则忽略）
        if items.first == text { return }
        items.insert(text, at: 0)
        if items.count > 8 { items = Array(items.prefix(8)) }
        Defaults[.clipboardHistory] = items
    }

    /// 把条目复制回剪贴板
    func copyBack(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    func clearAll() {
        items.removeAll()
        Defaults[.clipboardHistory] = []
    }
}
