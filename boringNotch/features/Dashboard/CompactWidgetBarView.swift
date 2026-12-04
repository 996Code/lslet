//
//  CompactWidgetBarView.swift
//  Islet · 效率卡片
//
//  收起态组件条（对标 Nook X）：
//  只在有内容时出现（播放音乐/天气有数据/番茄钟计时中/有待办），
//  排版学习 Nook X 的层级——小标签在上 + 大数值在下，颜色克制。
//  空闲时不显示，回落到原来的小药丸形态。
//

import SwiftUI
import Defaults

/// 收起态组件条的内容块排版：标签在上（小、灰），数值在下（大、白）。
struct CompactWidgetBarView: View {
    @ObservedObject var musicManager: MusicManager = .shared
    @ObservedObject var weatherManager: WeatherManager = .shared
    @ObservedObject var pomodoroManager: PomodoroManager = .shared
    @ObservedObject var todoManager: TodoManager = .shared

    @Default(.enableWeather) private var enableWeather
    @Default(.enablePomodoro) private var enablePomodoro
    @Default(.enableTodo) private var enableTodo
    @Default(.todoShowInNotch) private var todoShowInNotch
    @Default(.widgetBarShowClock) private var showClock
    @Default(.widgetBarShowMusic) private var showMusic
    @Default(.widgetBarShowWeather) private var showWeather
    @Default(.widgetBarShowPomodoro) private var showPomodoro
    @Default(.widgetBarShowTodo) private var showTodo

    /// 组件条可用高度（收起态由外层约束）
    var height: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            // 音乐块（播放中且未隐藏）
            if showMusic, musicManager.isPlaying || !musicManager.isPlayerIdle {
                musicBlock
                divider
            }

            // 时钟（默认常驻，可在排版设置中隐藏）
            if showClock {
                clockBlock
            }

            if showWeather, enableWeather, let snapshot = weatherManager.snapshot {
                divider
                weatherBlock(snapshot)
            }

            if showPomodoro, enablePomodoro, pomodoroManager.isRunning {
                divider
                pomodoroBlock
            }

            if showTodo, enableTodo, todoShowInNotch, let item = todoManager.currentItem {
                divider
                todoBlock(item)
            }
        }
        .padding(.horizontal, 16)
        .frame(height: height, alignment: .center)
        // 内容自适应宽度：只占实际组件所需宽度，外层用 maxWidth 封顶
        .fixedSize(horizontal: true, vertical: false)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    /// 细竖分隔线
    private var divider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.14))
            .frame(width: 1, height: height * 0.44)
            .padding(.horizontal, 12)
    }

    // MARK: - 音乐块（封面 + 歌名/歌手）

    private var musicBlock: some View {
        HStack(spacing: 8) {
            Image(nsImage: musicManager.albumArt)
                .resizable()
                .aspectRatio(1, contentMode: .fit)
                .frame(width: 28, height: 28)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))

            VStack(alignment: .leading, spacing: 1) {
                Text(musicManager.songTitle)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text(musicManager.artistName)
                    .font(.system(size: 9))
                    .foregroundStyle(.gray)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(maxWidth: 120, alignment: .leading)
        }
    }

    // MARK: - 时钟块（日期小字在上 + 时间大字在下）

    private var clockBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(Date().formatted(.dateTime.month().day().weekday()))
                .font(.system(size: 9))
                .foregroundStyle(.gray)
                .lineLimit(1)
            Text(Date().formatted(.dateTime.hour().minute()))
                .font(.system(size: 17, weight: .semibold).monospacedDigit())
                .foregroundStyle(.white)
                .lineLimit(1)
        }
    }

    // MARK: - 天气块（图标 + 地名/天气 小字 + 温度大字）

    private func weatherBlock(_ snapshot: WeatherSnapshot) -> some View {
        HStack(spacing: 6) {
            Image(systemName: snapshot.current.symbolName)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(.white)
            VStack(alignment: .leading, spacing: 0) {
                Text(snapshot.locationName ?? "天气")
                    .font(.system(size: 9))
                    .foregroundStyle(.gray)
                    .lineLimit(1)
                Text("\(Int(snapshot.current.temperature.rounded()))°")
                    .font(.system(size: 17, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white)
            }
        }
    }

    // MARK: - 番茄钟块（阶段小字（着色）+ 倒计时大字）

    private var pomodoroBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(pomodoroManager.phase == .working ? "Focusing" : "On break")
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(pomodoroManager.phase == .working ? .orange : .green)
            Text(pomodoroManager.remaining.formattedTimer)
                .font(.system(size: 17, weight: .semibold).monospacedDigit())
                .foregroundStyle(.white)
        }
    }

    // MARK: - 待办块（标签小字 + 事项内容）

    private func todoBlock(_ item: TodoItem) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("To-do")
                .font(.system(size: 9))
                .foregroundStyle(.gray)
            Text(item.title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.9))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: 110, alignment: .leading)
        }
    }
}
