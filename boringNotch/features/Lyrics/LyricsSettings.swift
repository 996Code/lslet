//
//  LyricsSettings.swift
//  Islet · 歌词模块
//
//  设置页的歌词分区。
//

import SwiftUI
import Defaults

struct LyricsSettings: View {
    @Default(.enableLyrics) private var enableLyrics
    @Default(.lyricsDisplayMode) private var displayMode
    @Default(.lyricsOffset) private var lyricsOffset
    @Default(.lyricsUseNetEase) private var useNetEase
    @Default(.lyricsUseAppleMusic) private var useAppleMusic
    @Default(.lyricsUseLocalFiles) private var useLocalFiles
    @Default(.lyricsUseLRCLib) private var useLRCLib
    @Default(.lyricsNetEaseSearchEndpoint) private var netEaseSearchEndpoint
    @Default(.lyricsNetEaseLyricEndpoint) private var netEaseLyricEndpoint
    @Default(.lyricsLRCLibEndpoint) private var lrclibEndpoint

    @ObservedObject private var lyricsManager = LyricsManager.shared
    @ObservedObject private var musicManager = MusicManager.shared
    @State private var showEndpoints = false

    var body: some View {
        Group {
            Section {
                Defaults.Toggle(key: .enableLyrics) {
                    Text("Show lyrics below artist name")
                }
            } header: {
                Text("Lyrics")
            } footer: {
                Text("When enabled, Islet fetches lyrics for the currently playing track and scrolls them along with playback progress.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Picker("Display mode", selection: $displayMode) {
                    ForEach(LyricsDisplayMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .disabled(!enableLyrics)

                HStack {
                    Text("Lyrics offset")
                    Spacer()
                    Text(offetLabel)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

                HStack(spacing: 8) {
                    Button {
                        lyricsOffset = max(-10, lyricsOffset - 0.5)
                    } label: {
                        Image(systemName: "minus")
                    }
                    .disabled(lyricsOffset <= -10)

                    Slider(
                        value: $lyricsOffset,
                        in: -10...10,
                        step: 0.5
                    )

                    Button {
                        lyricsOffset = min(10, lyricsOffset + 0.5)
                    } label: {
                        Image(systemName: "plus")
                    }
                    .disabled(lyricsOffset >= 10)
                }
                .disabled(!enableLyrics)

                Button("Reset offset") {
                    lyricsOffset = 0
                }
                .disabled(!enableLyrics)
            } header: {
                Text("Timing")
            } footer: {
                Text("Adjust the offset if the lyrics appear ahead of or behind the music. Positive values delay the lyrics.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Defaults.Toggle(key: .lyricsUseNetEase) {
                    Text("NetEase Cloud Music")
                }
                Defaults.Toggle(key: .lyricsUseAppleMusic) {
                    Text("Apple Music")
                }
                Defaults.Toggle(key: .lyricsUseLocalFiles) {
                    Text("Local music files")
                }
                Defaults.Toggle(key: .lyricsUseLRCLib) {
                    Text("LRCLIB")
                }
            } header: {
                Text("Sources")
            } footer: {
                Text("Sources are tried in order and the first one that returns lyrics wins. Failing sources are skipped silently.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                if showEndpoints {
                    LabeledContent("NetEase search") {
                        TextField("", text: $netEaseSearchEndpoint)
                            .textFieldStyle(.roundedBorder)
                    }
                    LabeledContent("NetEase lyrics") {
                        TextField("", text: $netEaseLyricEndpoint)
                            .textFieldStyle(.roundedBorder)
                    }
                    LabeledContent("LRCLIB") {
                        TextField("", text: $lrclibEndpoint)
                            .textFieldStyle(.roundedBorder)
                    }
                }
                Button(showEndpoints ? "Hide endpoints" : "Show endpoints") {
                    withAnimation { showEndpoints.toggle() }
                }
                .buttonStyle(.borderless)
            } header: {
                Text("Advanced")
            } footer: {
                Text("Change these endpoints to use a mirror or a different provider.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                LabeledContent("Current track") {
                    Text(musicManager.songTitle)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                LabeledContent("Matched source") {
                    Text(lyricsManager.source.displayName)
                        .foregroundStyle(.secondary)
                }
                Button("Refetch lyrics") {
                    lyricsManager.refresh(
                        title: musicManager.songTitle,
                        artist: musicManager.artistName,
                        album: musicManager.album,
                        bundleIdentifier: musicManager.bundleIdentifier,
                        duration: musicManager.songDuration,
                        localFileURL: musicManager.localAudioFileURL
                    )
                }
                .disabled(musicManager.songTitle.isEmpty)
            } header: {
                Text("Status")
            }
        }
    }

    private var offetLabel: String {
        let sign = lyricsOffset >= 0 ? "+" : "-"
        return String(format: "%@%.1fs", sign, abs(lyricsOffset))
    }
}
