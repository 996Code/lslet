//
//  MusicCardView.swift
//  Islet · 效率卡片
//
//  音乐卡片（对标 Nook X 的迷你播放器组件，紧凑宽度 200pt）：
//  小封面 + 歌曲信息 / 细进度条 / 紧凑控制按钮行。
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
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                albumArt
                VStack(alignment: .leading, spacing: 2) {
                    Text(musicManager.songTitle)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Text(musicManager.artistName)
                        .font(.system(size: 9))
                        .foregroundStyle(tint)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }

            // 歌词行：弹幕模式用弹幕层，其余模式复用 LyricsView（压缩到单行高度）
            if enableLyrics, musicManager.isPlaying {
                Group {
                    if lyricsDisplayMode == .danmaku {
                        DanmakuLyricsView(width: 168, compact: true)
                    } else {
                        LyricsView(musicManager: musicManager, width: 168)
                    }
                }
                .frame(height: 16, alignment: .topLeading)
                .clipped()
            }

            progressSlider
            controls
        }
    }

    /// 专辑封面（44pt，播放时轻微放大）
    private var albumArt: some View {
        ZStack(alignment: .bottomTrailing) {
            Image(nsImage: musicManager.albumArt)
                .resizable()
                .aspectRatio(1, contentMode: .fit)
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(Color.white.opacity(0.1), lineWidth: 1)
                )
            AppIcon(for: musicManager.bundleIdentifier ?? "com.apple.Music")
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 15, height: 15)
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                .offset(x: 3, y: 3)
        }
        .scaleEffect(musicManager.isPlaying ? 1 : 0.94)
        .animation(.smooth(duration: 0.3), value: musicManager.isPlaying)
    }

    /// 播放控制：上一首 / 播放暂停 / 下一首
    private var controls: some View {
        HStack(spacing: 16) {
            HoverButton(icon: "backward.fill", iconColor: .white, scale: .medium) {
                musicManager.previousTrack()
            }
            HoverButton(
                icon: musicManager.isPlaying ? "pause.fill" : "play.fill",
                iconColor: .white,
                scale: .medium
            ) {
                musicManager.playPause()
            }
            HoverButton(icon: "forward.fill", iconColor: .white, scale: .medium) {
                musicManager.nextTrack()
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// 细进度条 + 时间
    private var progressSlider: some View {
        TimelineView(.animation(minimumInterval: 0.5)) { _ in
            VStack(spacing: 2) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.18))
                        Capsule().fill(tint)
                            .frame(width: progressFraction * geo.size.width)
                    }
                }
                .frame(height: 4)
                HStack {
                    Text(formatTime(musicManager.elapsedTime))
                    Spacer()
                    Text(formatTime(musicManager.songDuration))
                }
                .font(.system(size: 9, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.55))
            }
        }
    }

    private var progressFraction: CGFloat {
        guard musicManager.songDuration > 0 else { return 0 }
        return CGFloat(min(musicManager.elapsedTime / musicManager.songDuration, 1))
    }

    private func formatTime(_ time: TimeInterval) -> String {
        let total = Int(time.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
