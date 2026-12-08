//
//  LyricsManager.swift
//  Islet · 歌词模块
//
//  歌词获取的编排者：按「网易云 → Apple Music → 本地文件 → LRCLIB」的顺序
//  逐级降级，任一环节失败都静默跳过，不阻塞 UI。
//

import Foundation
import Combine
import Defaults

@MainActor
final class LyricsManager: ObservableObject {

    static let shared = LyricsManager()

    // MARK: - 状态

    @Published private(set) var document: LyricDocument = .empty
    @Published private(set) var isFetching: Bool = false
    /// 当前匹配到的来源，便于在设置页展示与排查
    @Published private(set) var source: LyricSource = .none
    /// 最近一次失败原因（不弹窗，仅用于调试）
    @Published private(set) var lastError: String?

    /// 当前歌曲标识，用于去重（避免同一首歌重复请求）
    private var currentTrackKey: String?
    private var fetchTask: Task<Void, Never>?

    private init() {}

    // MARK: - 偏移校准

    /// 歌词偏移（秒）。正值表示歌词整体延后显示。
    var offset: Double {
        get { Defaults[.lyricsOffset] }
        set { Defaults[.lyricsOffset] = newValue }
    }

    /// 校准后的播放进度（用于歌词定位）。
    func adjustedPosition(for position: Double) -> Double {
        position - offset
    }

    // MARK: - 拉取

    /// 请求歌词。换歌时调用。
    ///
    /// - Parameters:
    ///   - title: 歌名
    ///   - artist: 歌手
    ///   - album: 专辑（可选，用于本地文件匹配）
    ///   - bundleIdentifier: 播放来源 App 的 bundle id
    ///   - duration: 歌曲时长（秒）
    ///   - localFileURL: 本地文件地址（可选）
    func fetchLyrics(
        title: String,
        artist: String,
        album: String? = nil,
        bundleIdentifier: String? = nil,
        duration: Double = 0,
        localFileURL: URL? = nil
    ) {
        let trackKey = "\(title)|\(artist)|\(bundleIdentifier ?? "")"

        // 同一首歌不重复请求
        if trackKey == currentTrackKey, !document.isEmpty {
            return
        }

        currentTrackKey = trackKey
        fetchTask?.cancel()

        guard Defaults[.enableLyrics] else {
            clear()
            return
        }

        isFetching = true
        lastError = nil

        fetchTask = Task { [weak self] in
            guard let self else { return }
            let document = await self.resolveLyrics(
                title: title,
                artist: artist,
                album: album,
                bundleIdentifier: bundleIdentifier,
                duration: duration,
                localFileURL: localFileURL
            )

            guard !Task.isCancelled else { return }

            self.document = document
            self.source = document.source
            // 降级链中途的失败原因不留到成功之后（空态会展示 lastError）
            if !document.isEmpty {
                self.lastError = nil
            }
            self.isFetching = false
        }
    }

    /// 降级链：网易云 → Apple Music → 本地文件 → LRCLIB。
    private func resolveLyrics(
        title: String,
        artist: String,
        album: String?,
        bundleIdentifier: String?,
        duration: Double,
        localFileURL: URL?
    ) async -> LyricDocument {
        guard !title.isEmpty else { return .empty }

        // 查询变体：原样 → 去括号注音 → 纯歌名（QQ 音乐元数据常带 "(おおぐろ まき)" 格式）
        let variants = Self.queryVariants(title: title, artist: artist)

        // 1. 网易云音乐（主源，支持逐字）——逐变体尝试
        if Defaults[.lyricsUseNetEase] {
            for v in variants {
                if let document = await fetchFromNetEase(
                    title: v.title,
                    artist: v.artist,
                    duration: duration
                ) {
                    return document
                }
            }
        }

        // 2. Apple Music 原生歌词
        if Defaults[.lyricsUseAppleMusic], let bundleIdentifier,
           bundleIdentifier.contains("com.apple.Music"),
           let document = await fetchFromAppleMusic() {
            return document
        }

        // 3. 本地音乐文件
        if Defaults[.lyricsUseLocalFiles] {
            var fileURL = localFileURL
            if fileURL == nil {
                fileURL = await LyricLocalProvider.currentLocalTrackURL()
            }
            if let fileURL {
                let document = await LyricLocalProvider.lyrics(forAudioFile: fileURL, duration: duration)
                if !document.isEmpty { return document }
            }
        }

        // 4. LRCLIB（国际曲库兜底）——逐变体尝试
        if Defaults[.lyricsUseLRCLib] {
            for v in variants {
                if let document = await fetchFromLRCLib(
                    title: v.title,
                    artist: v.artist,
                    duration: duration
                ) {
                    return document
                }
            }
        }

        return .empty
    }

    /// 搜索串归一化：生成 (标题, 歌手) 查询变体。
    /// QQ 音乐等客户端的元数据常带括号注音（如 "大黑摩季 (おおぐろ まき)"），
    /// 直接整串搜索常常匹配失败；依次尝试：原样 → 去括号 → 纯歌名。
    static func queryVariants(title: String, artist: String) -> [(title: String, artist: String)] {
        func strip(_ s: String) -> String {
            var out = s
            out = out.replacingOccurrences(
                of: "\\s*[（（][^））]*[））]",
                with: "",
                options: .regularExpression
            )
            out = out.replacingOccurrences(
                of: "\\s*\\([^)]*\\)",
                with: "",
                options: .regularExpression
            )
            return out.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        var variants = [(title: title, artist: artist)]
        let strippedTitle = strip(title)
        let strippedArtist = strip(artist)
        if strippedTitle != title || strippedArtist != artist {
            variants.append((title: strippedTitle, artist: strippedArtist))
        }
        if !strippedArtist.isEmpty, strippedArtist != strippedTitle {
            variants.append((title: strippedTitle, artist: ""))
        }
        // 去重相邻相同项
        var deduped: [(title: String, artist: String)] = []
        for v in variants where deduped.last?.title != v.title || deduped.last?.artist != v.artist {
            deduped.append(v)
        }
        return deduped
    }

    // MARK: - 各数据源

    private func fetchFromNetEase(title: String, artist: String, duration: Double) async -> LyricDocument? {
        let provider = NetEaseLyricProvider(
            searchEndpoint: Defaults[.lyricsNetEaseSearchEndpoint],
            lyricEndpoint: Defaults[.lyricsNetEaseLyricEndpoint]
        )

        do {
            let candidates = try await provider.search(title: title, artist: artist)
            guard !candidates.isEmpty else {
                lastError = "网易云搜索无结果"
                return nil
            }

            guard let match = LyricMatcher.bestMatch(
                in: candidates,
                title: title,
                artist: artist,
                duration: duration > 0 ? duration : nil
            ) else {
                lastError = "网易云匹配度不足"
                return nil
            }

            let document = try await provider.lyrics(songID: match.id)
            return document.isEmpty ? nil : document
        } catch {
            lastError = "网易云请求失败：\(error.localizedDescription)"
            return nil
        }
    }

    private func fetchFromAppleMusic() async -> LyricDocument? {
        let script = """
        tell application "Music"
            if it is running then
                if player state is playing or player state is paused then
                    try
                        set l to lyrics of current track
                        if l is missing value then
                            return ""
                        else
                            return l
                        end if
                    on error
                        return ""
                    end try
                else
                    return ""
                end if
            else
                return ""
            end if
        end tell
        """

        guard let result = try? await AppleScriptHelper.execute(script),
              let text = result.stringValue else {
            return nil
        }

        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // Apple Music 的歌词有时带时间戳
        let lines = LyricParser.parseLRC(trimmed)
        if !lines.isEmpty {
            return LyricDocument(
                lines: lines,
                plainText: lines.map(\.text).joined(separator: "\n"),
                source: .appleMusic,
                format: .lineLevel
            )
        }

        return LyricDocument(
            lines: [],
            plainText: trimmed,
            source: .appleMusic,
            format: .plainText
        )
    }

    private func fetchFromLRCLib(title: String, artist: String, duration: Double) async -> LyricDocument? {
        let provider = LRCLibProvider(endpoint: Defaults[.lyricsLRCLibEndpoint])
        do {
            let document = try await provider.lyrics(
                title: title,
                artist: artist,
                duration: duration > 0 ? Int(duration) : nil
            )
            return document.isEmpty ? nil : document
        } catch {
            lastError = "LRCLIB 请求失败：\(error.localizedDescription)"
            return nil
        }
    }

    // MARK: - 清理

    func clear() {
        // 换歌/关歌词时取消在途请求，防止旧歌词在完成后回写覆盖
        fetchTask?.cancel()
        currentTrackKey = nil
        document = .empty
        source = .none
        isFetching = false
    }

    /// 强制重新拉取（设置页「重新获取」用）。
    func refresh(
        title: String,
        artist: String,
        album: String? = nil,
        bundleIdentifier: String? = nil,
        duration: Double = 0,
        localFileURL: URL? = nil
    ) {
        currentTrackKey = nil
        fetchLyrics(
            title: title,
            artist: artist,
            album: album,
            bundleIdentifier: bundleIdentifier,
            duration: duration,
            localFileURL: localFileURL
        )
    }
}
