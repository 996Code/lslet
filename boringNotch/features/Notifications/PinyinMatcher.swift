//
//  PinyinMatcher.swift
//  Islet · 拼音匹配
//
//  应用搜索的拼音支持：中文名能被全拼 / 首字母命中
//  （"飞书" 命中 feishu / fs），与 macOS 系统启动器的行为一致。
//
//  拼音转换结果按原字符串缓存——转换是 CFStringTransform，逐次调用不便宜，
//  而应用名列表会在每次输入变化时全量过滤。
//

import Foundation

enum Pinyin {
    /// 原名 → 带空格的拉丁转写（"飞书" → "fei shu"）。首字母串要从
    /// 词边界取——之前缓存的是去空格版本，导致 initials 退化成全拼（fs 搜不到飞书）。
    private static var cache: [String: String] = [:]

    /// 带空格的拉丁转写（小写）。非中文原样返回（小写）。
    static func latin(for name: String) -> String {
        if let cached = cache[name] { return cached }
        let mutable = NSMutableString(string: name) as CFMutableString
        CFStringTransform(mutable, nil, kCFStringTransformMandarinLatin, false)
        CFStringTransform(mutable, nil, kCFStringTransformStripCombiningMarks, false)
        let result = (mutable as String).lowercased()
        cache[name] = result
        return result
    }

    /// 全拼（无空格）。
    static func pinyin(for name: String) -> String {
        latin(for: name).replacingOccurrences(of: " ", with: "")
    }

    /// 首字母串（"fei shu" → "fs"）。
    static func initials(for name: String) -> String {
        latin(for: name)
            .split(separator: " ")
            .compactMap { $0.first }
            .map(String.init)
            .joined()
    }

    /// 搜索匹配：原文名、全拼、首字母 三路命中（大小写不敏感）。
    static func matches(name: String, query: String) -> Bool {
        let query = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !query.isEmpty else { return true }
        if name.localizedCaseInsensitiveContains(query) { return true }
        let latin = pinyin(for: name)
        if latin.contains(query) { return true }
        return initials(for: name).contains(query)
    }
}