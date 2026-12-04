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
    static func lyrics(forAudioFile url: URL, duration: Double) async -> LyricDocument {
        // 1. ID3 内嵌歌词
        if let embedded = await embeddedLyrics(from: url) {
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

    /// 读取音频文件内嵌歌词（mp3 的 ID3 USLT 帧、m4a 的 iTunes ©lyr 原子）。
    private static func embeddedLyrics(from url: URL) async -> String? {
        let asset = AVURLAsset(url: url)

        // 遍历所有元数据格式，按 key 识别歌词项
        let formats = (try? await asset.load(.availableMetadataFormats)) ?? []
        for format in formats {
            let items = (try? await asset.loadMetadata(for: format)) ?? []
            for item in items {
                guard isLyricsKey(item.key) else { continue }
                if let value = try? await item.load(.stringValue), !value.isEmpty {
                    return value
                }
            }
        }

        return nil
    }

    /// 歌词元数据的 key：ID3 的 USLT/ULT、iTunes 的 ©lyr，都按小写子串识别。
    private static func isLyricsKey(_ key: Any?) -> Bool {
        guard let key = key as? String else { return false }
        let lowered = key.lowercased()
        return lowered == "uslt" || lowered == "ult" || lowered.contains("lyr")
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
