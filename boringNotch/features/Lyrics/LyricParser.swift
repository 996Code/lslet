//
//  LyricParser.swift
//  Islet · 歌词模块
//
//  解析网易云 yrc / 酷狗 krc / 标准 lrc 三种时间轴格式。
//

import Foundation

enum LyricParser {

    // MARK: - 网易云 yrc（逐字）

    /// 解析网易云 yrc 格式：
    /// `[行起始毫秒,行时长毫秒](词起始毫秒,词时长毫秒,0)词1(词起始毫秒,词时长毫秒,0)词2...`
    ///
    /// 词的时间戳是**绝对时间**（相对歌曲开头），不是相对行起始。
    static func parseYRC(_ content: String) -> [LyricLine] {
        var lines: [LyricLine] = []

        for rawLine in content.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }

            // 提取行头 [start,duration]
            guard let headerRange = line.range(of: "]"),
                  line.hasPrefix("["),
                  let header = parseYRCHeader(String(line[line.startIndex..<headerRange.lowerBound])) else {
                continue
            }
            let body = String(line[headerRange.upperBound...])
            guard !body.isEmpty else { continue }

            // 逐个解析 (start,duration,0)word
            var words: [LyricWord] = []
            var text = ""
            var index = body.startIndex

            while index < body.endIndex {
                if body[index] == "(" {
                    guard let closeRange = body[index...].firstIndex(of: ")") else { break }
                    let timing = String(body[body.index(after: index)..<closeRange])
                    let timingParts = timing.split(separator: ",")
                    let startMs = Double(timingParts.first ?? "") ?? 0
                    let durationMs = timingParts.count > 1 ? (Double(timingParts[1]) ?? 0) : 0

                    // 词文本从 ")" 到下一个 "(" 之前
                    let wordStart = body.index(after: closeRange)
                    var wordEnd = wordStart
                    while wordEnd < body.endIndex && body[wordEnd] != "(" {
                        wordEnd = body.index(after: wordEnd)
                    }
                    let wordText = String(body[wordStart..<wordEnd])

                    if !wordText.isEmpty {
                        words.append(
                            LyricWord(
                                text: wordText,
                                start: startMs / 1000.0,
                                duration: durationMs / 1000.0
                            )
                        )
                        text += wordText
                    }
                    index = wordEnd
                } else {
                    index = body.index(after: index)
                }
            }

            let lineStart = header.start
            let lineDuration = header.duration
            guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { continue }

            lines.append(
                LyricLine(
                    index: lines.count,
                    text: text.trimmingCharacters(in: .whitespaces),
                    start: lineStart,
                    duration: lineDuration,
                    words: words
                )
            )
        }

        return lines.sorted { $0.start < $1.start }.enumerated().map { offset, line in
            LyricLine(
                index: offset,
                text: line.text,
                start: line.start,
                duration: line.duration,
                words: line.words
            )
        }
    }

    private static func parseYRCHeader(_ header: String) -> (start: Double, duration: Double)? {
        let trimmed = header.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        let parts = trimmed.split(separator: ",")
        guard parts.count >= 2,
              let start = Double(parts[0]),
              let duration = Double(parts[1]) else { return nil }
        return (start / 1000.0, duration / 1000.0)
    }

    // MARK: - 酷狗 krc（逐字）

    /// 解析酷狗 krc 格式：
    /// `[start,duration]<offset,duration,0>word<offset,duration,0>word`
    ///
    /// 与 yrc 不同：词的时间戳是**相对行起始**的偏移量。
    static func parseKRC(_ content: String) -> [LyricLine] {
        var lines: [LyricLine] = []

        for rawLine in content.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty, line.hasPrefix("[") else { continue }

            guard let headerEnd = line.firstIndex(of: "]") else { continue }
            let header = parseKRCHeader(String(line[line.startIndex..<headerEnd]))
            guard let header else { continue }

            let body = String(line[line.index(after: headerEnd)...])
            var words: [LyricWord] = []
            var text = ""

            // 逐个解析 <offset,duration,0>word
            var scanner = body[...]
            while let openRange = scanner.firstRange(of: "<") {
                let afterOpen = scanner.index(after: openRange.lowerBound)
                guard let closeRange = scanner[afterOpen...].firstRange(of: ">") else { break }

                let timing = String(scanner[afterOpen..<closeRange.lowerBound])
                let timingParts = timing.split(separator: ",")
                let offsetMs = Double(timingParts.first ?? "") ?? 0
                let durationMs = timingParts.count > 1 ? (Double(timingParts[1]) ?? 0) : 0

                var wordEnd = closeRange.upperBound
                while wordEnd < scanner.endIndex && scanner[wordEnd] != "<" {
                    wordEnd = scanner.index(after: wordEnd)
                }
                let wordText = String(scanner[closeRange.upperBound..<wordEnd])

                if !wordText.isEmpty {
                    words.append(
                        LyricWord(
                            text: wordText,
                            start: header.start + offsetMs / 1000.0,
                            duration: durationMs / 1000.0
                        )
                    )
                    text += wordText
                }
                scanner = scanner[wordEnd...]
            }

            let trimmed = text.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty {
                // 行级回退：klyric 也有纯 [t,d]文本 形态（行内无 <> 词级段）。
                // 直接跳行会让整份 klyric 解析为空、退化到纯文本时间轴全丢
                let bodyText = body.trimmingCharacters(in: .whitespaces)
                guard !bodyText.isEmpty else { continue }
                lines.append(
                    LyricLine(
                        index: lines.count,
                        text: bodyText,
                        start: header.start,
                        duration: header.duration,
                        words: []
                    )
                )
                continue
            }

            lines.append(
                LyricLine(
                    index: lines.count,
                    text: trimmed,
                    start: header.start,
                    duration: header.duration,
                    words: words
                )
            )
        }

        return lines.sorted { $0.start < $1.start }.enumerated().map { offset, line in
            LyricLine(
                index: offset,
                text: line.text,
                start: line.start,
                duration: line.duration,
                words: line.words
            )
        }
    }

    private static func parseKRCHeader(_ header: String) -> (start: Double, duration: Double)? {
        let trimmed = header.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        let parts = trimmed.split(separator: ",")
        guard parts.count >= 2,
              let start = Double(parts[0]),
              let duration = Double(parts[1]) else { return nil }
        return (start / 1000.0, duration / 1000.0)
    }

    // MARK: - 标准 lrc（逐行）

    /// 解析标准 LRC 格式：`[mm:ss.xx]歌词`，支持一行多个时间戳。
    static func parseLRC(_ content: String) -> [LyricLine] {
        var entries: [(time: Double, text: String)] = []
        // [offset:±毫秒]：正值=歌词提前（时间轴整体前移）
        var offsetMillis: Double = 0
        // 元信息标签（[ti:]、[ar:] 等）
        let metadataKeys = Set([
            "ti", "ar", "al", "by", "offset", "length", "re", "ve", "au", "la", "sign", "id"
        ])

        for rawLine in content.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }

            var times: [Double] = []
            var index = line.startIndex

            while index < line.endIndex && line[index] == "[" {
                guard let closeRange = line[index...].firstIndex(of: "]") else { break }
                let tag = String(line[line.index(after: index)..<closeRange])
                index = line.index(after: closeRange)

                if tag.contains(":") && !tag.contains(" ") {
                    let parts = tag.split(separator: ":", maxSplits: 1)
                    if parts.count == 2, metadataKeys.contains(String(parts[0])) {
                        if parts[0] == "offset", let value = Double(parts[1]) {
                            offsetMillis = value
                        }
                        // 元信息，跳过这一行
                        times = []
                        index = line.endIndex
                        break
                    }
                }

                if let time = parseLRCTime(tag) {
                    times.append(time)
                } else {
                    times = []
                    break
                }
            }

            guard !times.isEmpty else { continue }

            let text = String(line[index...]).trimmingCharacters(in: .whitespaces)
            for time in times {
                entries.append((time, text))
            }
        }

        let shift = offsetMillis / 1000
        let sorted = entries.sorted { $0.time < $1.time }
        return sorted.enumerated().map { offset, entry in
            let startTime = entry.time - shift
            let nextTime = offset + 1 < sorted.count ? sorted[offset + 1].time - shift : startTime + 5
            return LyricLine(
                index: offset,
                text: entry.text,
                start: max(0, startTime),
                duration: max(0, nextTime - startTime),
                words: []
            )
        }
    }

    /// 解析 `[mm:ss.xx]` / `[mm:ss:xx]` / `[mm:ss]` 时间戳。
    static func parseLRCTime(_ tag: String) -> Double? {
        let parts = tag.split(separator: ":")
        guard parts.count >= 2 else { return nil }

        guard let minutes = Double(parts[0]) else { return nil }

        var fraction = 0.0
        var seconds: Double = 0

        if parts.count >= 3 {
            // [mm:ss:xx] —— 百分秒
            guard let wholeSeconds = Double(parts[1]) else { return nil }
            seconds = wholeSeconds
            fraction = (Double(parts[2]) ?? 0) / 100.0
        } else {
            // [mm:ss] 或 [mm:ss.xxx] —— 小数部分自行拆分
            let secondsString = String(parts[1])
            if let dotIndex = secondsString.firstIndex(of: ".") {
                let whole = String(secondsString[secondsString.startIndex..<dotIndex])
                let fractionString = String(secondsString[secondsString.index(after: dotIndex)...])
                guard let wholeValue = Double(whole) else { return nil }
                seconds = wholeValue
                let digits = fractionString.count
                if let value = Double(fractionString), digits > 0 {
                    fraction = value / pow(10.0, Double(digits))
                }
            } else {
                guard let wholeValue = Double(secondsString) else { return nil }
                seconds = wholeValue
            }
        }

        return minutes * 60.0 + seconds + fraction
    }

    // MARK: - 纯文本

    /// 把无时间轴的纯文本按行拆分，并按整首歌时长均分时间轴。
    static func distributePlainText(_ text: String, duration: Double) -> [LyricLine] {
        let rawLines = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        guard !rawLines.isEmpty else { return [] }

        let perLine = duration > 0 ? duration / Double(rawLines.count) : 4.0
        return rawLines.enumerated().map { offset, line in
            LyricLine(
                index: offset,
                text: line,
                start: Double(offset) * perLine,
                duration: perLine,
                words: []
            )
        }
    }
}
