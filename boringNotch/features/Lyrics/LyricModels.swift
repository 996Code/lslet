//
//  LyricModels.swift
//  Islet · 歌词模块
//
//  歌词数据模型：逐字时间轴（卡拉OK）与逐行时间轴的统一表示。
//

import Foundation

/// 单个词（逐字）的时间信息。
struct LyricWord: Equatable, Identifiable {
    /// 词的文本（可能为空，代表纯伴奏间隔）
    let text: String
    /// 起始时间（秒）
    let start: Double
    /// 持续时长（秒）
    let duration: Double

    var id: Int { Int(start * 1000) &+ text.hashValue }

    var end: Double { start + duration }
}

/// 一行歌词。
struct LyricLine: Equatable, Identifiable {
    /// 行序号（从 0 开始）
    let index: Int
    /// 行文本
    let text: String
    /// 行起始时间（秒）
    let start: Double
    /// 行持续时长（秒）
    let duration: Double
    /// 逐字时间轴；逐行歌词（lrc）时为空
    let words: [LyricWord]

    var id: Int { index }

    var end: Double { start + duration }

    /// 整行文本的展示形式：逐字歌词拼接所有词，纯文本直接用 text。
    var displayText: String {
        words.isEmpty ? text : words.map(\.text).joined()
    }
}

/// 歌词来源，用于在设置/关于页展示，也方便排查「为什么没匹配上」。
enum LyricSource: String, Equatable {
    /// 网易云音乐公开接口（主源，支持逐字）
    case netEase
    /// Apple Music 客户端内嵌歌词（AppleScript 读取）
    case appleMusic
    /// 本地音频文件的 ID3 内嵌歌词
    case localID3
    /// 本地音频同目录的 .lrc 文件
    case localLRCFile
    /// LRCLIB 公共接口（国际曲库兜底）
    case lrclib
    /// 未找到任何歌词
    case none

    var displayName: String {
        switch self {
        case .netEase: return "网易云音乐"
        case .appleMusic: return "Apple Music"
        case .localID3: return "本地文件（ID3）"
        case .localLRCFile: return "本地文件（LRC）"
        case .lrclib: return "LRCLIB"
        case .none: return "未找到歌词"
        }
    }
}

/// 歌词时间轴格式。
enum LyricFormat: String, Equatable {
    /// 逐字时间轴（网易云 yrc）
    case wordLevel
    /// 逐字时间轴（酷狗 krc）
    case wordLevelKRC
    /// 逐行时间轴
    case lineLevel
    /// 无时间轴的纯文本
    case plainText
}

/// 一份完整的歌词文档。
struct LyricDocument: Equatable {
    let lines: [LyricLine]
    /// 无时间轴的整段纯文本（用于兜底展示）
    let plainText: String
    let source: LyricSource
    let format: LyricFormat

    static let empty = LyricDocument(
        lines: [],
        plainText: "",
        source: .none,
        format: .plainText
    )

    var isEmpty: Bool { lines.isEmpty && plainText.isEmpty }

    /// 是否有逐字时间轴（可做卡拉OK效果）
    var hasWordLevelTiming: Bool {
        format == .wordLevel || format == .wordLevelKRC
    }

    // MARK: - 查询

    /// 当前时间对应的行索引（二分查找）。没有歌词时返回 nil。
    func lineIndex(at time: Double) -> Int? {
        guard !lines.isEmpty else { return nil }
        var low = 0
        var high = lines.count - 1
        var result = -1
        while low <= high {
            let mid = (low + high) / 2
            if lines[mid].start <= time {
                result = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        return result >= 0 ? result : nil
    }

    /// 当前时间对应的行。
    func line(at time: Double) -> LyricLine? {
        guard let index = lineIndex(at: time) else { return nil }
        return lines[index]
    }

    /// 逐字高亮进度：返回当前行内已经唱到的时间比例（0...1）。
    ///
    /// - Parameters:
    ///   - line: 当前行
    ///   - time: 播放进度（秒）
    ///   - offset: 偏移校准（秒，正值表示歌词整体提前）
    func wordProgress(in line: LyricLine, at time: Double) -> Double {
        guard !line.words.isEmpty else {
            let span = line.duration
            guard span > 0 else { return 0 }
            return min(max((time - line.start) / span, 0), 1)
        }
        // 找到当前应该高亮的词
        for (index, word) in line.words.enumerated() {
            if time >= word.start && time < word.end {
                let nextStart = index + 1 < line.words.count ? line.words[index + 1].start : word.end
                let span = nextStart - word.start
                guard span > 0 else { return 1 }
                return min(max((time - word.start) / span, 0), 1)
            }
        }
        // 已经唱过整行
        if time >= line.end { return 1 }
        return 0
    }

    /// 当前行内已唱过的词的前缀文本（卡拉OK高亮部分）。
    func highlightedPrefix(in line: LyricLine, at time: Double) -> String {
        guard !line.words.isEmpty else { return "" }
        var result = ""
        for word in line.words {
            if time >= word.end {
                result += word.text
            } else if time >= word.start {
                result += word.text
                break
            } else {
                break
            }
        }
        return result
    }
}
