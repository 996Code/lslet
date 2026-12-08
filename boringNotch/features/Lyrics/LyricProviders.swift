//
//  LyricProviders.swift
//  Islet · 歌词模块
//
//  歌词数据源：网易云音乐公开接口（主源）+ LRCLIB（国际曲库兜底）。
//

import Foundation

/// 网易云音乐返回的单条搜索结果。
struct NetEaseSong: Decodable {
    let id: Int
    // 全部可选：任一歌曲缺字段不再让整页搜索结果解码失败
    let name: String?
    let artists: [NetEaseArtist]?
    let album: NetEaseAlbum?
    let duration: Int?

    struct NetEaseArtist: Decodable {
        let id: Int?
        let name: String?
    }

    struct NetEaseAlbum: Decodable {
        let id: Int?
        let name: String
    }

    var artistNames: String {
        (artists ?? []).compactMap(\.name).joined(separator: "/")
    }
}

/// 网易云搜索接口响应。
private struct NetEaseSearchResponse: Decodable {
    struct Result: Decodable {
        let songs: [NetEaseSong]?
        let songCount: Int?
    }
    let result: Result?
    let code: Int?
}

/// 网易云歌词接口响应。
private struct NetEaseLyricResponse: Decodable {
    struct Lyric: Decodable {
        let version: Int?
        let lyric: String?
        let translate: String?
    }
    let lrc: Lyric?
    let klyric: Lyric?
    let yrc: Lyric?
    let tlyric: Lyric?
    let code: Int?
}

/// 网易云音乐歌词提供方。
///
/// 使用公开的 Web 接口：
/// - 搜索：`https://music.163.com/api/search/get/web?s={keyword}&type=1`
/// - 歌词：`https://music.163.com/api/song/lyric?id={id}&lv=1&kv=1&tv=-1`
///
/// 接口域名可通过设置页替换（预留换源能力）。
struct NetEaseLyricProvider {

    let searchEndpoint: String
    let lyricEndpoint: String
    let session: URLSession

    init(
        searchEndpoint: String = "https://music.163.com/api/search/get/web",
        lyricEndpoint: String = "https://music.163.com/api/song/lyric",
        session: URLSession = .shared
    ) {
        self.searchEndpoint = searchEndpoint
        self.lyricEndpoint = lyricEndpoint
        self.session = session
    }

    // MARK: - 搜索

    /// 按歌名 + 歌手搜索歌曲。
    ///
    /// - Parameters:
    ///   - title: 歌名
    ///   - artist: 歌手
    ///   - limit: 返回条数
    func search(title: String, artist: String, limit: Int = 10) async throws -> [NetEaseSong] {
        let keyword = [title, artist]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")

        guard !keyword.isEmpty,
              var components = URLComponents(string: searchEndpoint) else {
            return []
        }

        components.queryItems = (components.queryItems ?? []) + [
            URLQueryItem(name: "s", value: keyword),
            URLQueryItem(name: "type", value: "1"),
            URLQueryItem(name: "limit", value: String(limit))
        ]

        guard let url = components.url else { return [] }

        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        request.setValue(
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0 Safari/537.36",
            forHTTPHeaderField: "User-Agent"
        )
        request.setValue("https://music.163.com", forHTTPHeaderField: "Referer")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw LyricProviderError.badStatus
        }

        let decoded = try JSONDecoder().decode(NetEaseSearchResponse.self, from: data)
        return decoded.result?.songs ?? []
    }

    // MARK: - 歌词

    /// 按歌曲 id 拉取歌词，返回解析后的文档。
    func lyrics(songID: Int) async throws -> LyricDocument {
        guard var components = URLComponents(string: lyricEndpoint) else {
            throw LyricProviderError.invalidURL
        }

        components.queryItems = (components.queryItems ?? []) + [
            URLQueryItem(name: "id", value: String(songID)),
            URLQueryItem(name: "lv", value: "1"),
            URLQueryItem(name: "kv", value: "1"),
            URLQueryItem(name: "tv", value: "-1"),
            URLQueryItem(name: "yv", value: "1")
        ]

        guard let url = components.url else { throw LyricProviderError.invalidURL }

        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        request.setValue(
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0 Safari/537.36",
            forHTTPHeaderField: "User-Agent"
        )
        request.setValue("https://music.163.com", forHTTPHeaderField: "Referer")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw LyricProviderError.badStatus
        }

        let decoded = try JSONDecoder().decode(NetEaseLyricResponse.self, from: data)

        // 优先逐字（yrc），其次逐行（lrc）
        if let yrc = decoded.yrc?.lyric, !yrc.isEmpty {
            let lines = LyricParser.parseYRC(yrc)
            if !lines.isEmpty {
                return LyricDocument(
                    lines: lines,
                    plainText: lines.map(\.displayText).joined(separator: "\n"),
                    source: .netEase,
                    format: .wordLevel
                )
            }
        }

        // klyric（逐行，部分歌曲仅有此格式）
        if let klyric = decoded.klyric?.lyric, !klyric.isEmpty {
            let lines = LyricParser.parseKRC(klyric)
            if !lines.isEmpty {
                return LyricDocument(
                    lines: lines,
                    plainText: lines.map(\.text).joined(separator: "\n"),
                    source: .netEase,
                    format: .lineLevel
                )
            }
        }

        if let lrc = decoded.lrc?.lyric, !lrc.isEmpty {
            let lines = LyricParser.parseLRC(lrc)
            if !lines.isEmpty {
                return LyricDocument(
                    lines: lines,
                    plainText: lines.map(\.text).joined(separator: "\n"),
                    source: .netEase,
                    format: .lineLevel
                )
            }
        }

        // 纯文本（部分歌曲只有 tlyric 或无时间轴）
        if let tlyric = decoded.tlyric?.lyric, !tlyric.isEmpty {
            let plain = tlyric.trimmingCharacters(in: .whitespacesAndNewlines)
            return LyricDocument(
                lines: [],
                plainText: plain,
                source: .netEase,
                format: .plainText
            )
        }

        return .empty
    }
}

/// LRCLIB 国际曲库兜底（无鉴权）。
struct LRCLibProvider {

    let endpoint: String
    let session: URLSession

    init(endpoint: String = "https://lrclib.net/api/get", session: URLSession = .shared) {
        self.endpoint = endpoint
        self.session = session
    }

    struct Response: Decodable {
        let trackName: String?
        let artistName: String?
        let plainLyrics: String?
        let syncedLyrics: String?
    }

    /// 查询歌词。
    func lyrics(title: String, artist: String, duration: Int?) async throws -> LyricDocument {
        guard var components = URLComponents(string: endpoint) else {
            throw LyricProviderError.invalidURL
        }

        var items = [
            URLQueryItem(name: "track_name", value: title),
            URLQueryItem(name: "artist_name", value: artist)
        ]
        if let duration, duration > 0 {
            items.append(URLQueryItem(name: "duration", value: String(duration)))
        }
        components.queryItems = (components.queryItems ?? []) + items

        guard let url = components.url else { throw LyricProviderError.invalidURL }

        var request = URLRequest(url: url)
        request.timeoutInterval = 8

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw LyricProviderError.badStatus
        }

        let decoded = try JSONDecoder().decode(Response.self, from: data)

        if let synced = decoded.syncedLyrics, !synced.isEmpty {
            let lines = LyricParser.parseLRC(synced)
            if !lines.isEmpty {
                return LyricDocument(
                    lines: lines,
                    plainText: lines.map(\.text).joined(separator: "\n"),
                    source: .lrclib,
                    format: .lineLevel
                )
            }
        }

        if let plain = decoded.plainLyrics, !plain.isEmpty {
            return LyricDocument(
                lines: [],
                plainText: plain.trimmingCharacters(in: .whitespacesAndNewlines),
                source: .lrclib,
                format: .plainText
            )
        }

        return .empty
    }
}

/// 歌词数据源错误。
enum LyricProviderError: LocalizedError {
    case invalidURL
    case badStatus
    case noMatch

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "歌词接口地址无效"
        case .badStatus: return "歌词接口返回异常"
        case .noMatch: return "未匹配到歌曲"
        }
    }
}
