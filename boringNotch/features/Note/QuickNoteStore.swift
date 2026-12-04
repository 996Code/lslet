//
//  QuickNoteStore.swift
//  Islet · 速记
//
//  速记：一句话文本，本地存储（Defaults），自动保存。
//

import Defaults
import Foundation

/// 速记数据（纯 Defaults 存取，无需单例）。
enum QuickNoteStore {
    static var text: String {
        get { Defaults[.quickNoteText] }
        set { Defaults[.quickNoteText] = newValue }
    }
}
