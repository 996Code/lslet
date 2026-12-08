//
//  MusicCardView.swift
//  Islet · 效率卡片
//
//  音乐卡片（对标 Nook X 的迷你播放器组件，紧凑宽度 200pt）：
//  小封面 + 歌曲信息 / 歌词行 / 可拖动细进度条（悬停出现拇指）/
//  槽位控制按钮行（跟随媒体设置里的 musicControlSlots 配置）。
//

import SwiftUI
import Defaults

struct MusicCardView: View {
    @ObservedObject var musicManager: MusicManager = .shared
    @ObservedObject var lyricsManager: LyricsManager = .shared
    @Default(.enableLyrics) private var enableLyrics
    @Default(.lyricsDisplayMode) private var lyricsDisplayMode
    @Default(.playerColorTinting) private var playerColorTinting
    @Default(.musicControlSlots) private var controlSlots
    @Default(.musicControlSlotLimit) private var slotLimit

    // 进度条交互状态
    @State private var dragging = false
    @State private var dragFraction: CGFloat = 0
    @State private var hovering = false

    /// 歌词与渐变主题的底色
    private var tint: Color {
        playerColorTinting
            ? Color(nsColor: musicManager.avgColor).ensureMinimumBrightness(factor: 0.35)
            : .effectiveAccent
    }

    var body: some View {
        // 按分配宽度自适应：极窄（1 格）只留封面 logo + 播放键，宽卡才展开全部
        GeometryReader { geo in
            if musicManager.isPlayerIdle {
                // 空闲空态：无播放源时不再显示上游的假歌名彩蛋
                idleCard(narrow: geo.size.width < 190)
            } else if geo.size.width < 190 {
                // 极窄：logo + 进度条 + 播放键，一行放下
                VStack(spacing: 8) {
                    HStack(spacing: 10) {
                        albumArt
                        Spacer(minLength: 0)
                    }
                    HStack(spacing: 8) {
                        progressSlider
                        slotView(for: .playPause)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            } else {
                fullCard
            }
        }
    }

    /// 空闲空态：音符占位封面 + 引导文案，整卡点按打开音乐 App
    private func idleCard(narrow: Bool) -> some View {
        Button {
            musicManager.openMusicApp()
        } label: {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color.white.opacity(0.08))
                        .frame(width: 40, height: 40)
                    Image(systemName: "music.note")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.white.opacity(0.35))
                }
                if !narrow {
                    VStack(alignment: .leading, spacing: 2) {
                        if let error = musicManager.activeControllerError {
                            // 适配器启动失败/意外退出：把原因直接亮出来
                            Text(error)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.orange)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                        } else {
                            Text("Not playing")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.white.opacity(0.6))
                                .lineLimit(1)
                            Text("Tap to open your music app")
                                .font(.system(size: 9))
                                .foregroundStyle(.white.opacity(0.35))
                                .lineLimit(1)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
        .buttonStyle(.plain)
        .help("Open the music app")
        .accessibilityLabel("Not playing")
    }

    /// 完整横排迷你播放器：封面左、信息/歌词/进度/控制右
    private var fullCard: some View {
        HStack(spacing: 8) {
            albumArt

            VStack(alignment: .leading, spacing: 3) {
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

                // 歌词行：弹幕模式用弹幕层，其余模式复用 LyricsView（压缩到单行高度）
                if enableLyrics, musicManager.isPlaying {
                    Group {
                        if lyricsDisplayMode == .danmaku {
                            DanmakuLyricsView(width: 118, compact: true)
                        } else {
                            LyricsView(musicManager: musicManager, width: 118)
                        }
                    }
                    .frame(height: 13, alignment: .topLeading)
                    .clipped()
                }

                progressSlider
                controls
            }
        }
    }

    /// 专辑封面（40pt，点击跳转正在播放的音乐 App）。
    /// 用 Button 而非 onTapGesture：手势不产生无障碍激活动作，VoiceOver 无法点开
    private var albumArt: some View {
        Button {
            musicManager.openMusicApp()
        } label: {
            ZStack(alignment: .bottomTrailing) {
                Image(nsImage: musicManager.albumArt)
                    .resizable()
                    .aspectRatio(1, contentMode: .fit)
                    .frame(width: 40, height: 40)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .stroke(Color.white.opacity(0.1), lineWidth: 1)
                    )
                AppIcon(for: musicManager.bundleIdentifier ?? "com.apple.Music")
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 14, height: 14)
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .offset(x: 3, y: 3)
            }
            .scaleEffect(musicManager.isPlaying ? 1 : 0.94)
            .animation(.smooth(duration: 0.3), value: musicManager.isPlaying)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Open the music app")
        .accessibilityLabel("Open the music app")
    }

    /// 播放控制：跟随媒体设置里的槽位配置（musicControlSlots），
    /// 与上游 NotchHomeView 的 slotToolbar 同一套按钮语义；窄卡里音量简化为静音切换
    private var controls: some View {
        let limit = min(max(slotLimit, MusicControlButton.minSlotCount),
                        MusicControlButton.maxSlotCount)
        let slots = Array(controlSlots.padded(to: limit, filler: .none).prefix(limit))
        return HStack(spacing: 2) {
            ForEach(Array(slots.enumerated()), id: \.offset) { _, slot in
                slotView(for: slot)
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// 单个槽位按钮（语义与上游 slotView 一致；音量在窄卡中简化为静音切换）
    @ViewBuilder
    private func slotView(for slot: MusicControlButton) -> some View {
        switch slot {
        case .shuffle:
            HoverButton(icon: "shuffle", iconColor: musicManager.isShuffled ? tint : .white, scale: .medium) {
                musicManager.toggleShuffle()
            }
        case .previous:
            HoverButton(icon: "backward.fill", iconColor: .white, scale: .medium) {
                musicManager.previousTrack()
            }
        case .playPause:
            HoverButton(
                icon: musicManager.isPlaying ? "pause.fill" : "play.fill",
                iconColor: .white,
                scale: .medium
            ) {
                musicManager.playPause()
            }
        case .next:
            HoverButton(icon: "forward.fill", iconColor: .white, scale: .medium) {
                musicManager.nextTrack()
            }
        case .repeatMode:
            HoverButton(icon: repeatIcon, iconColor: repeatActive ? tint : .white, scale: .medium) {
                musicManager.toggleRepeat()
            }
        case .favorite:
            FavoriteControlButton()
        case .volume:
            HoverButton(
                icon: musicManager.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill",
                iconColor: .white,
                scale: .medium
            ) {
                musicManager.setVolume(to: musicManager.volume == 0 ? 0.5 : 0)
            }
        case .goBackward:
            HoverButton(icon: "gobackward.15", iconColor: .white, scale: .medium) {
                musicManager.skip(seconds: -15)
            }
        case .goForward:
            HoverButton(icon: "goforward.15", iconColor: .white, scale: .medium) {
                musicManager.skip(seconds: 15)
            }
        case .none:
            Color.clear.frame(width: 24, height: 24)
        }
    }

    private var repeatIcon: String {
        musicManager.repeatMode == .one ? "repeat.1" : "repeat"
    }

    private var repeatActive: Bool {
        musicManager.repeatMode != .off
    }

    /// 进度条：悬停/拖动时加高并显示拇指圆点，松手跳转。
    /// 手势挂在 GeometryReader 内部（geo 可用），命中区为整块区域。
    private var progressSlider: some View {
        GeometryReader { geo in
            TimelineView(.animation(minimumInterval: 0.5)) { timeline in
                let shown = dragging ? dragFraction : progressFraction(currentPosition(at: timeline.date))
                VStack(spacing: 2) {
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.18))
                            .frame(height: (dragging || hovering) ? 8 : 4)
                        Capsule().fill(tint)
                            .frame(width: shown * geo.size.width,
                                   height: (dragging || hovering) ? 8 : 4)
                        if dragging || hovering {
                            Circle()
                                .fill(Color.white)
                                .frame(width: 11, height: 11)
                                .shadow(color: .black.opacity(0.35), radius: 2)
                                .offset(x: shown * geo.size.width - 5.5)
                        }
                    }
                    HStack {
                        Text(formatTime(Double(shown) * musicManager.songDuration))
                        Spacer()
                        Text(formatTime(musicManager.songDuration))
                    }
                    .font(.system(size: 9, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.55))
                }
                .contentShape(Rectangle())
                .onHover { h in
                    withAnimation(.easeOut(duration: 0.15)) { hovering = h }
                }
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            dragging = true
                            dragFraction = min(max(value.location.x / max(geo.size.width, 1), 0), 1)
                        }
                        .onEnded { value in
                            let f = min(max(value.location.x / max(geo.size.width, 1), 0), 1)
                            musicManager.seek(to: Double(f) * musicManager.songDuration)
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                                dragging = false
                            }
                        }
                )
            }
        }
    }

    /// 与 LyricsView 一致的进度插值
    private func currentPosition(at date: Date) -> Double {
        guard musicManager.isPlaying else { return musicManager.elapsedTime }
        let delta = date.timeIntervalSince(musicManager.timestampDate)
        let progressed = musicManager.elapsedTime + (delta * musicManager.playbackRate)
        return min(max(progressed, 0), max(musicManager.songDuration, 0))
    }

    private func progressFraction(_ position: Double) -> CGFloat {
        guard musicManager.songDuration > 0 else { return 0 }
        return CGFloat(min(position / musicManager.songDuration, 1))
    }

    private func formatTime(_ time: TimeInterval) -> String {
        // 外部媒体状态可能注入 NaN，Int(NaN) 直接 trap
        let total = Int(time.isFinite ? time.rounded() : 0)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

// MARK: - 收藏按钮（自上游 NotchHomeView 迁入，本卡唯一使用方）

struct FavoriteControlButton: View {
    @ObservedObject var musicManager = MusicManager.shared

    var body: some View {
        HoverButton(icon: iconName, iconColor: iconColor, scale: .medium) {
            MusicManager.shared.toggleFavoriteTrack()
        }
        .disabled(!musicManager.canFavoriteTrack)
        .opacity(musicManager.canFavoriteTrack ? 1 : 0.35)
    }

    private var iconName: String {
        musicManager.isFavoriteTrack ? "heart.fill" : "heart"
    }

    private var iconColor: Color {
        musicManager.isFavoriteTrack ? .red : .primary
    }
}

extension Array where Element == MusicControlButton {
    /// 槽位不足时补空位填充（自上游 NotchHomeView 迁入）。
    func padded(to length: Int, filler: MusicControlButton) -> [MusicControlButton] {
        if count >= length { return self }
        return self + Array(repeating: filler, count: length - count)
    }
}
