//
//  LyricLocalProvider.swift
//  Islet · 歌词模块
//
//  本地音乐兜底：读取音频文件 ID3 内嵌歌词，或同目录同名 .lrc 文件。
//

import Foundation
import AVFoundation

enum LyricLocalProvider {

    /// 通过 AppleScript 查询播放器的当前曲目文件路径（仅本地文件型曲目有效）。
    ///
    /// 优先问 Apple Music，再问常见本地播放器。失败时返回 nil（静默）。
    static func currentLocalTrackURL() async -> URL? {
        let scripts = [
            // Apple Music
            """
            tell application "Music"
                if it is running then
                    try
                        set p to POSIX path of (location of current track)
                        return p
                    on error
                        return ""
                    end try
                else
                    return ""
                end if
            end tell
            """,
            // Music.app 的旧版脚本字典路径写法
            """
            tell application "Music"
                try
                    set p to POSIX path of (location of current track)
                on error
                    set p to ""
                end try
                return p
            end tell
            """
        ]

        for script in scripts {
            guard let result = try? await AppleScriptHelper.execute(script),
                  let path = result.stringValue,
                  !path.isEmpty else { continue }

            let url = URL(fileURLWithPath: path)
            if FileManager.default.fileExists(atPath: url.path) {
                return url
            }
        }

        return nil
    }

    /// 从本地音频文件读取歌词。
    ///
    /// 优先级：
    /// 1. ID3/USLT 内嵌歌词
    /// 2. 同目录同名 .lrc 文件
    ///
    /// - Parameters:
    ///   - url: 音频文件地址
    ///   - duration: 歌曲时长（用于给纯文本分配时间轴）
    static func lyrics(forAudioFile url: URL, duration: Double) -> LyricDocument {
        // 1. ID3 内嵌歌词
        if let embedded = embeddedLyrics(from: url) {
            let trimmed = embedded.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                // 带时间戳就按 LRC 解析，否则当纯文本
                let lines = LyricParser.parseLRC(trimmed)
                if !lines.isEmpty {
                    return LyricDocument(
                        lines: lines,
                        plainText: lines.map(\.text).joined(separator: "\n"),
                        source: .localID3,
                        format: .lineLevel
                    )
                }
                return LyricDocument(
                    lines: LyricParser.distributePlainText(trimmed, duration: duration),
                    plainText: trimmed,
                    source: .localID3,
                    format: .plainText
                )
            }
        }

        // 2. 同目录同名 .lrc
        if let lrcDocument = lrcFileBeside(url: url, duration: duration) {
            return lrcDocument
        }

        return .empty
    }

    /// 读取 ID3 中的歌词帧。
    private static func embeddedLyrics(from url: URL) -> String? {
        guard let asset = AVURLAsset(url: url) else { return nil }

        // AVFoundation 的通用元数据接口，对 mp3/m4a 都能拿到 unsynced lyrics
        if let commonMetadata = asset.commonMetadata {
            for item in commonMetadata {
                guard item.commonKey == .commonKeyUnsyncedLyrics
                        || item.commonKey == .commonKeyLyrics else { continue }
                if let value = item.stringValue, !value.isEmpty {
                    return value
                }
            }
        }

        // iTunes 风格的 ©lyrics 原子
        for format in asset.availableMetadataFormats {
            guard let metadata = asset.metadata(forFormat: format) else { continue }
            for item in metadata {
                guard let key = item.key as String?,
                      key.lowercased().contains("lyric") else { continue }
                if let value = item.stringValue, !value.isEmpty {
                    return value
                }
            }
        }

        return nil
    }

    /// 查找音频同目录下的同名 .lrc 文件。
    private static func lrcFileBeside(url: URL, duration: Double) -> LyricDocument? {
        let directory = url.deletingLastPathComponent()
        let baseName = url.deletingPathExtension().lastPathComponent

        let candidates = [baseName + ".lrc", baseName + ".LRC"]
        for name in candidates {
            let candidate = directory.appendingPathComponent(name)
            guard let contents = try? String(contentsOf: candidate, encoding: .utf8) else { continue }

            let lines = LyricParser.parseLRC(contents)
            if !lines.isEmpty {
                return LyricDocument(
                    lines: lines,
                    plainText: lines.map(\.text).joined(separator: "\n"),
                    source: .localLRCFile,
                    format: .lineLevel
                )
            }

            let trimmed = contents.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                return LyricDocument(
                    lines: LyricParser.distributePlainText(trimmed, duration: duration),
                    plainText: trimmed,
                    source: .localLRCFile,
                    format: .plainText
                )
            }
        }

        return nil
    }
}
