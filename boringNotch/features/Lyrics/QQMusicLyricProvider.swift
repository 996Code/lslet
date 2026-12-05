//
//  QQMusicLyricProvider.swift
//  Islet · 歌词
//
//  QQ 音乐公开 Web 接口（搜索 + 歌词），补足 QQ 曲库独占歌曲的匹配。
//  接口无需鉴权，但需携带 y.qq.com Referer。
//

import Defaults
import Foundation

struct QQMusicSong {
    let songmid: String
    let name: String
    let artist: String
}

/// QQ 音乐公开 Web 接口客户端。
enum QQMusicLyricProvider {

    static func searchEndpoint() -> String {
        Defaults[.lyricsQQSearchEndpoint]
    }

    static func lyricEndpoint() -> String {
        Defaults[.lyricsQQLyricEndpoint]
    }

    /// 搜索歌曲，返回候选列表（按相关度排序）。
    static func search(title: String, artist: String) async throws -> [QQMusicSong] {
        let query = artist.isEmpty ? title : "\(title) \(artist)"
        guard var components = URLComponents(string: searchEndpoint()) else {
            throw LyricProviderError.invalidURL
        }
        let payload: [String: Any] = [
            "music.search.SearchCgiService": [
                "method": "DoSearchForQQMusicDesktop",
                "module": "music.search.SearchCgiService",
                "param": [
                    "search_type": 0,
                    "query": query,
                    "page_num": 1,
                    "num_per_page": 20,
                ],
            ]
        ]
        if let data = try? JSONSerialization.data(withJSONObject: payload),
           let q = String(data: data, encoding: .utf8) {
            components.queryItems = [URLQueryItem(name: "data", value: q)]
        } else {
            throw LyricProviderError.invalidURL
        }

        guard let url = components.url else { throw LyricProviderError.invalidURL }
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        request.setValue("https://y.qq.com/", forHTTPHeaderField: "Referer")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw LyricProviderError.badStatus
        }

        struct SearchResponse: Decodable {
            let data: ServiceEnvelope
            struct ServiceEnvelope: Decodable {
                let musicSearchSearchCgiService: ServiceResult
                enum CodingKeys: String, CodingKey {
                    case musicSearchSearchCgiService = "music.search.SearchCgiService"
                }
            }
            struct ServiceResult: Decodable { let data: Body? }
            struct Body: Decodable { let song: SongContainer? }
            struct SongContainer: Decodable { let list: [SongEntry]? }
            struct SongEntry: Decodable {
                let songmid: String
                let name: String
                let singer: [Singer]?
            }
            struct Singer: Decodable { let name: String }
        }
        let decoded = try JSONDecoder().decode(SearchResponse.self, from: data)
        let list = decoded.data.musicSearchSearchCgiService.data?.song?.list ?? []
        return list.map { entry in
            QQMusicSong(
                songmid: entry.songmid,
                name: entry.name,
                artist: (entry.singer ?? []).map(\.name).joined(separator: "/")
            )
        }
    }

    /// 拉取歌词（Base64 编码的 LRC），解码为纯文本。
    static func lyric(songmid: String) async throws -> String {
        guard var components = URLComponents(string: lyricEndpoint()) else {
            throw LyricProviderError.invalidURL
        }
        components.queryItems = [
            URLQueryItem(name: "songmid", value: songmid),
            URLQueryItem(name: "g_tk", value: "5381"),
            URLQueryItem(name: "format", value: "json"),
        ]
        guard let url = components.url else { throw LyricProviderError.invalidURL }
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        request.setValue("https://y.qq.com/", forHTTPHeaderField: "Referer")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw LyricProviderError.badStatus
        }

        struct LyricResponse: Decodable { let lyric: String? }
        let decoded = try JSONDecoder().decode(LyricResponse.self, from: data)
        guard let base64 = decoded.lyric, let decodedData = Data(base64Encoded: base64),
              let lrc = String(data: decodedData, encoding: .utf8), !lrc.isEmpty else {
            throw LyricProviderError.noMatch
        }
        return lrc
    }

    private static let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 10
        return URLSession(configuration: config)
    }()
}
