//
//  LyricMatcher.swift
//  Islet · 歌词模块
//
//  歌名/歌手相似度匹配，避免搜到同名歌曲导致「错词」。
//

import Foundation

enum LyricMatcher {

    /// 归一化：去掉括号内容、标点、空白、大小写差异。
    static func normalize(_ text: String) -> String {
        var result = text
        // 去掉中英文括号里的补充说明（如「屋顶 (Live)」→「屋顶」）
        for pair in [("(", ")"), ("（", "）"), ("[", "]"), ("【", "】")] {
            while let open = result.range(of: pair.0),
                  let close = result.range(of: pair.1, range: open.upperBound..<result.endIndex) {
                result.removeSubrange(open.lowerBound..<close.upperBound)
            }
        }
        // 去掉常见 feat./live 等后缀标记
        let noiseWords = ["live", "remaster", "remastered", "explicit", "伴奏", "纯音乐"]
        for word in noiseWords {
            result = result.replacingOccurrences(of: word, with: " ", options: .caseInsensitive)
        }
        // 只保留字母、数字与中日韩字符
        result = result.unicodeScalars.filter { scalar in
            CharacterSet.alphanumerics.contains(scalar)
                || CharacterSet(charactersIn: "·").contains(scalar)
                || (0x4E00...0x9FFF).contains(scalar.value)
                || (0x3040...0x30FF).contains(scalar.value)
                || (0xAC00...0xD7AF).contains(scalar.value)
        }.reduce(into: "") { $0.unicodeScalars.append($1) }

        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 相似度评分（0...1）。使用「最长公共子序列长度 / 较长串长度」的组合。
    static func similarity(_ lhs: String, _ rhs: String) -> Double {
        let a = Array(normalize(lhs))
        let b = Array(normalize(rhs))
        guard !a.isEmpty, !b.isEmpty else { return 0 }

        if a == b { return 1.0 }

        let lcs = longestCommonSubsequenceLength(a, b)
        let longest = max(a.count, b.count)
        let lcsRatio = Double(lcs) / Double(longest)

        // 包含关系加权（"屋顶" vs "屋顶 (Live)" 归一化后已相同）
        let shorter = min(a.count, b.count)
        let longer = max(a.count, b.count)
        let containsBonus = shorter > 0 && longer > 0 ? Double(shorter) / Double(longer) : 0

        return min(1.0, lcsRatio * 0.85 + containsBonus * 0.15)
    }

    private static func longestCommonSubsequenceLength(_ a: [Character], _ b: [Character]) -> Int {
        if a.isEmpty || b.isEmpty { return 0 }
        var previous = Array(repeating: 0, count: b.count + 1)
        var current = Array(repeating: 0, count: b.count + 1)

        for i in 1...a.count {
            for j in 1...b.count {
                if a[i - 1] == b[j - 1] {
                    current[j] = previous[j - 1] + 1
                } else {
                    current[j] = max(previous[j], current[j - 1])
                }
            }
            swap(&previous, &current)
        }

        return previous[b.count]
    }

    /// 从候选列表中挑出最匹配的一首。
    ///
    /// - Parameters:
    ///   - candidates: 搜索结果
    ///   - title: 目标歌名
    ///   - artist: 目标歌手
    ///   - durationTolerance: 时长容差（秒）；候选与目标时长差超过该值直接淘汰
    /// - Returns: 最佳匹配；没有达到阈值的候选时返回 nil
    static func bestMatch(
        in candidates: [NetEaseSong],
        title: String,
        artist: String,
        duration: Double? = nil,
        minimumScore: Double = 0.62
    ) -> NetEaseSong? {
        guard !candidates.isEmpty else { return nil }

        var scored: [(song: NetEaseSong, score: Double)] = []

        for song in candidates {
            let titleScore = similarity(song.name ?? "", title)
            let artistScore = similarity(song.artistNames, artist)
            // 歌手匹配占 45%，歌名占 55%
            var score = titleScore * 0.55 + artistScore * 0.45

            // 时长加权
            if let duration, duration > 0, let candidateDuration = song.duration {
                let candidateSeconds = Double(candidateDuration) / 1000.0
                let diff = abs(candidateSeconds - duration)
                if diff > 12 {
                    // 时长差距过大，大幅降权
                    score *= 0.35
                } else if diff > 5 {
                    score *= 0.75
                } else {
                    score = min(1.0, score + 0.08)
                }
            }

            scored.append((song, score))
        }

        scored.sort { $0.score > $1.score }
        guard let best = scored.first, best.score >= minimumScore else { return nil }
        return best.song
    }
}
