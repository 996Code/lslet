//
//  MusicCardView.swift
//  Islet · 效率卡片
//
//  音乐卡片：封面 + 歌曲信息 + 进度条 + 播放控制。
//  效率面板启用后，音乐不再是唯一的主视图，而是卡片看板中的常驻卡片，
//  对标 Nook X 的音乐组件（可控制、可看歌词）。
//

import SwiftUI
import Defaults

struct MusicCardView: View {
    @ObservedObject var musicManager: MusicManager = .shared
    @ObservedObject var lyricsManager: LyricsManager = .shared
    @Default(.enableLyrics) private var enableLyrics
    @Default(.lyricsDisplayMode) private var lyricsDisplayMode
    @Default(.playerColorTinting) private var playerColorTinting

    /// 歌词与渐变主题的底色
    private var tint: Color {
        playerColorTinting
            ? Color(nsColor: musicManager.avgColor).ensureMinimumBrightness(factor: 0.35)
            : .accentColor
    }

    var body: some View {
        HStack(spacing: 12) {
            albumArt

            VStack(alignment: .leading, spacing: 6) {
                songInfo
                if enableLyrics, musicManager.isPlaying {
                    if lyricsDisplayMode == .danmaku {
                        DanmakuLyricsView(width: cardTextWidth)
                            .frame(height: 34)
                    } else {
                        LyricsView(musicManager: musicManager, width: cardTextWidth)
                            .frame(height: 34)
                    }
                }
                progressSlider
                controls
            }
        }
    }

    /// 专辑封面（1:1，带播放状态缩放）
    private var albumArt: some View {
        ZStack(alignment: .bottomTrailing) {
            Image(nsImage: musicManager.albumArt)
                .resizable()
                .aspectRatio(1, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Color.white.opacity(0.1), lineWidth: 1)
                )
            AppIcon(for: musicManager.bundleIdentifier ?? "com.apple.Music")
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 20, height: 20)
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                .offset(x: 4, y: 4)
        }
        .scaleEffect(musicManager.isPlaying ? 1 : 0.92)
        .frame(maxHeight: 130)
        .animation(.smooth(duration: 0.3), value: musicManager.isPlaying)
    }

    private var songInfo: some View {
        VStack(alignment: .leading, spacing: 2) {
            MarqueeText(.constant(musicManager.songTitle), font: .headline, textColor: .white, frameWidth: cardTextWidth)
            MarqueeText(.constant(musicManager.artistName), font: .subheadline, textColor: tint, frameWidth: cardTextWidth)
        }
    }

    /// 进度条 + 时间
    private var progressSlider: some View {
        TimelineView(.animation(minimumInterval: 0.5)) { _ in
            VStack(spacing: 2) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.2))
                        Capsule().fill(tint)
                            .frame(width: progressFraction * geo.size.width)
                    }
                }
                .frame(height: 5)
                HStack {
                    Text(formatTime(musicManager.elapsedTime))
                    Spacer()
                    Text(formatTime(musicManager.songDuration))
                }
                .font(.system(size: 9, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.6))
            }
        }
    }

    /// 播放控制按钮行
    private var controls: some View {
        HStack(spacing: 18) {
            HoverButton(icon: "backward.fill", iconColor: .white, scale: .medium) {
                musicManager.previousTrack()
            }
            HoverButton(
                icon: musicManager.isPlaying ? "pause.fill" : "play.fill",
                iconColor: .white,
                scale: .large
            ) {
                musicManager.playPause()
            }
            HoverButton(icon: "forward.fill", iconColor: .white, scale: .medium) {
                musicManager.nextTrack()
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var progressFraction: CGFloat {
        guard musicManager.songDuration > 0 else { return 0 }
        return CGFloat(min(musicManager.elapsedTime / musicManager.songDuration, 1))
    }

    /// 文本区可用宽度：卡片内减去封面与间距
    private var cardTextWidth: CGFloat {
        let cardWidth = expandedSize(showPanel: isDashboardEnabled).width
        let headerAndPadding: CGFloat = 24 * 2 + 12 + 72
        return max(120, cardWidth / 2 - headerAndPadding)
    }

    private func formatTime(_ time: TimeInterval) -> String {
        let total = Int(time.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
