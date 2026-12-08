//
//  LyricsView.swift
//  Islet · 歌词模块
//
//  刘海内的歌词渲染：单行 / 滚动 / 卡拉OK 三种模式。
//

import SwiftUI
import Defaults

/// 刘海内歌词视图。
struct LyricsView: View {
    @ObservedObject var musicManager: MusicManager = .shared
    @ObservedObject var lyricsManager: LyricsManager = .shared
    @Default(.lyricsDisplayMode) private var displayMode

    /// 视图可用宽度
    var width: CGFloat

    var body: some View {
        // 逐字卡拉OK需要 10Hz 平滑；行级模式（单行/滚动）0.25s 足够——
        // 换行粒度是「行」，10Hz 纯浪费
        TimelineView(.animation(minimumInterval: displayMode == .karaoke ? 0.1 : 0.25)) { timeline in
            let position = lyricsManager.adjustedPosition(for: currentPosition(at: timeline.date))

            switch displayMode {
            case .singleLine:
                singleLine(at: position)
            case .scrolling:
                scrollingLines(at: position)
            case .karaoke:
                karaokeLine(at: position)
            case .danmaku:
                // 弹幕模式在展开态由音乐卡直接内嵌 DanmakuLyricsView，这里兜底单行
                singleLine(at: position)
            }
        }
    }

    // MARK: - 播放进度

    private func currentPosition(at date: Date) -> Double {
        guard musicManager.isPlaying else { return musicManager.elapsedTime }
        let delta = date.timeIntervalSince(musicManager.timestampDate)
        let progressed = musicManager.elapsedTime + (delta * musicManager.playbackRate)
        return min(max(progressed, 0), max(musicManager.songDuration, 0))
    }

    // MARK: - 单行

    private func singleLine(at position: Double) -> some View {
        let text = currentLineText(at: position)
        return MarqueeText(
            .constant(text),
            font: .subheadline,
            nsFont: .subheadline,
            textColor: lyricsManager.isFetching ? .gray.opacity(0.7) : .gray,
            frameWidth: width
        )
        .font(fontFor(text))
        .lineLimit(1)
        .opacity(musicManager.isPlaying ? 1 : 0)
        .transition(.opacity.combined(with: .move(edge: .top)))
    }

    // MARK: - 滚动多行

    private func scrollingLines(at position: Double) -> some View {
        let lines = lyricsManager.document.lines
        guard !lines.isEmpty else {
            return AnyView(emptyState)
        }

        let currentIndex = lyricsManager.document.lineIndex(at: position) ?? 0
        let visible = visibleRange(around: currentIndex, total: lines.count)

        return AnyView(
            VStack(alignment: .leading, spacing: 2) {
                ForEach(visible, id: \.self) { index in
                    let line = lines[index]
                    Text(line.displayText)
                        .font(index == currentIndex ? .subheadline : .caption)
                        .foregroundStyle(
                            index == currentIndex
                                ? Color.white
                                : Color.gray.opacity(0.55)
                        )
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .animation(.smooth(duration: 0.2), value: currentIndex)
                }
            }
            .opacity(musicManager.isPlaying ? 1 : 0)
            .frame(maxWidth: .infinity, alignment: .leading)
        )
    }

    /// 当前行及其上下文（前后各 2 行）。
    private func visibleRange(around index: Int, total: Int) -> [Int] {
        let context = 2
        let lower = max(0, index - context)
        let upper = min(total - 1, index + context)
        guard lower <= upper else { return [] }
        return Array(lower...upper)
    }

    // MARK: - 卡拉OK

    private func karaokeLine(at position: Double) -> some View {
        guard let line = lyricsManager.document.line(at: position) else {
            return AnyView(emptyState)
        }

        let highlighted = lyricsManager.document.highlightedPrefix(in: line, at: position)
        let full = line.displayText
        let progress = lyricsManager.document.wordProgress(in: line, at: position)

        return AnyView(
            ZStack(alignment: .leading) {
                // 底层：完整歌词
                Text(full)
                    .font(.subheadline)
                    .foregroundStyle(.gray)
                    .lineLimit(1)

                // 上层：已唱部分（按进度裁剪）
                Text(highlighted)
                    .font(.subheadline)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .mask(alignment: .leading) {
                        Rectangle()
                            .frame(width: max(0, progress * width), alignment: .leading)
                    }
            }
            .frame(width: width, alignment: .leading)
            .clipped()
            .opacity(musicManager.isPlaying ? 1 : 0)
        )
    }

    // MARK: - 状态

    private var emptyState: some View {
        Group {
            if lyricsManager.isFetching {
                Text("Loading lyrics…")
                    .font(.subheadline)
                    .foregroundStyle(.gray.opacity(0.7))
            } else if let error = lyricsManager.lastError {
                // 失败与「确实没有歌词」分开：网络/接口错误用户该能感知
                Text("Couldn't load lyrics: \(error)")
                    .font(.subheadline)
                    .foregroundStyle(.gray)
                    .lineLimit(2)
            } else {
                Text("No lyrics found")
                    .font(.subheadline)
                    .foregroundStyle(.gray)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(musicManager.isPlaying ? 1 : 0)
    }

    private func currentLineText(at position: Double) -> String {
        if lyricsManager.isFetching { return String(localized: "Loading lyrics…") }

        if let line = lyricsManager.document.line(at: position) {
            return line.displayText
        }

        let plain = lyricsManager.document.plainText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !plain.isEmpty {
            return plain.replacingOccurrences(of: "\n", with: " ")
        }
        return String(localized: "No lyrics found")
    }

    /// 波斯语等需要专用字体的文种。
    private func fontFor(_ text: String) -> Font {
        let isPersian = text.unicodeScalars.contains { scalar in
            let value = scalar.value
            return value >= 0x0600 && value <= 0x06FF
        }
        return isPersian
            ? .custom("Vazirmatn-Regular", size: NSFont.preferredFont(forTextStyle: .subheadline).pointSize)
            : .subheadline
    }
}
