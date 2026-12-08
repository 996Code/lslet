//
//  DanmakuLyricsView.swift
//  Islet · 歌词模块
//
//  弹幕歌词（对标 Nook X 沉浸式流光歌词）：左下角锚定，
//  当前句大字 + 下一句小字，随时间轴淡入淡出。
//

import SwiftUI
import Defaults

struct DanmakuLyricsView: View {
    @ObservedObject var musicManager: MusicManager = .shared
    @ObservedObject var lyricsManager: LyricsManager = .shared

    /// 视图可用宽度
    var width: CGFloat
    /// 字号缩放（收起态弹幕比展开态小）
    var compact: Bool = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.4)) { timeline in
            let position = lyricsManager.adjustedPosition(for: currentPosition(at: timeline.date))

            danmaku(at: position)
                .opacity(musicManager.isPlaying ? 1 : 0)
                .animation(.easeInOut(duration: 0.3), value: musicManager.isPlaying)
        }
        .frame(width: width, alignment: .bottomLeading)
    }

    // MARK: - 播放进度（与 LyricsView 保持一致的推算逻辑）

    private func currentPosition(at date: Date) -> Double {
        guard musicManager.isPlaying else { return musicManager.elapsedTime }
        let delta = date.timeIntervalSince(musicManager.timestampDate)
        let progressed = musicManager.elapsedTime + (delta * musicManager.playbackRate)
        return min(max(progressed, 0), max(musicManager.songDuration, 0))
    }

    // MARK: - 弹幕布局

    private func danmaku(at position: Double) -> some View {
        let document = lyricsManager.document
        let currentIndex = document.lineIndex(at: position)
        let currentText = currentIndex.flatMap { document.lines[$0].displayText }
            ?? fallbackText
        let nextText = currentIndex.flatMap { index -> String? in
            let next = index + 1
            guard next < document.lines.count else { return nil }
            return document.lines[next].displayText
        }

        return VStack(alignment: .leading, spacing: 2) {
            Text(currentText)
                .font(compact ? .subheadline : .headline)
                .foregroundStyle(.white)
                .lineLimit(1)
                .truncationMode(.tail)
                .shadow(color: .black.opacity(0.8), radius: 3, y: 1)
                .id(currentIndex)
                .transition(.move(edge: .bottom).combined(with: .opacity))

            if let nextText {
                Text(nextText)
                    .font(.caption)
                    .foregroundStyle(.gray.opacity(0.85))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .shadow(color: .black.opacity(0.7), radius: 2, y: 1)
                    .id("next-\(currentIndex ?? 0)")
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .frame(width: width, alignment: .leading)
        .animation(.smooth(duration: 0.25), value: currentIndex)
    }

    private var fallbackText: String {
        if lyricsManager.isFetching {
            return String(localized: "Loading lyrics…")
        }
        let plain = lyricsManager.document.plainText
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !plain.isEmpty {
            return plain.replacingOccurrences(of: "\n", with: " ")
        }
        if let error = lyricsManager.lastError {
            return String(localized: "Couldn't load lyrics: \(error)")
        }
        return String(localized: "No lyrics found")
    }
}
