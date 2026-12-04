//
//  CompactWidgetBarView.swift
//  Islet · 效率卡片
//
//  收起态宽组件条（对标 Nook X 的标志性形态）：
//  一条横跨刘海的黑色圆角条，横排实时小组件——
//  音乐（播放时）/ 时钟日期 / 天气 / 番茄钟倒计时 / 待办。
//  各组件按设置开关显示，取代原来的 185pt 小药丸。
//

import SwiftUI
import Defaults

/// 收起态组件条。
struct CompactWidgetBarView: View {
    @ObservedObject var musicManager: MusicManager = .shared
    @ObservedObject var weatherManager: WeatherManager = .shared
    @ObservedObject var pomodoroManager: PomodoroManager = .shared
    @ObservedObject var todoManager: TodoManager = .shared

    @Default(.enableWeather) private var enableWeather
    @Default(.enablePomodoro) private var enablePomodoro
    @Default(.enableTodo) private var enableTodo
    @Default(.todoShowInNotch) private var todoShowInNotch

    /// 组件条可用高度（收起态由外层约束）
    var height: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            // 音乐块：播放时显示封面+歌曲信息，空闲时显示时钟
            if musicManager.isPlaying || !musicManager.isPlayerIdle {
                musicBlock
                divider
                clockBlock
            } else {
                clockBlock
                divider
                hintBlock
            }

            if enableWeather, let snapshot = weatherManager.snapshot {
                divider
                weatherBlock(snapshot: snapshot)
            }

            if enablePomodoro, pomodoroManager.isRunning {
                divider
                pomodoroBlock
            }

            if enableTodo, todoShowInNotch, let item = todoManager.currentItem {
                divider
                todoBlock(item)
            }
        }
        .padding(.horizontal, 14)
        .frame(height: height, alignment: .center)
        // 内容自适应宽度：HStack 只占实际组件所需宽度，外层用 maxWidth 封顶
        .fixedSize(horizontal: true, vertical: false)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var divider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.12))
            .frame(width: 1, height: height * 0.5)
            .padding(.horizontal, 12)
    }

    // MARK: - 音乐块

    private var musicBlock: some View {
        HStack(spacing: 8) {
            Image(nsImage: musicManager.albumArt)
                .resizable()
                .aspectRatio(1, contentMode: .fit)
                .frame(width: 30, height: 30)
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
            .frame(maxWidth: 130, alignment: .leading)
        }
    }

    // MARK: - 时钟块

    private var clockBlock: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(Date().formatted(.dateTime.hour().minute()))
                .font(.system(size: 15, weight: .semibold).monospacedDigit())
                .foregroundStyle(.white)
                .lineLimit(1)
            Text(Date().formatted(.dateTime.month(.abbreviated).day()))
                .font(.system(size: 9))
                .foregroundStyle(.gray)
                .lineLimit(1)
        }
        .frame(minWidth: 52, alignment: .leading)
    }

    /// 空闲时的提示块（替代音乐块的位置）
    private var hintBlock: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("Islet")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.gray)
            Text("Hover to expand")
                .font(.system(size: 9))
                .foregroundStyle(.gray.opacity(0.6))
        }
        .frame(minWidth: 70, alignment: .leading)
    }

    // MARK: - 天气块

    private func weatherBlock(snapshot: WeatherSnapshot) -> some View {
        HStack(spacing: 6) {
            Image(systemName: snapshot.current.symbolName)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.white)
            Text("\(Int(snapshot.current.temperature.rounded()))°")
                .font(.system(size: 15, weight: .semibold).monospacedDigit())
                .foregroundStyle(.white)
        }
    }

    // MARK: - 番茄钟块

    private var pomodoroBlock: some View {
        HStack(spacing: 5) {
            Image(systemName: pomodoroManager.phase.symbolName)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(pomodoroManager.phase == .working ? Color.orange : Color.green)
            Text(pomodoroManager.remaining.formattedTimer)
                .font(.system(size: 15, weight: .semibold).monospacedDigit())
                .foregroundStyle(.white)
        }
    }

    // MARK: - 待办块

    private func todoBlock(_ item: TodoItem) -> some View {
        HStack(spacing: 5) {
            Image(systemName: "checklist")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.gray)
            Text(item.title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: 110, alignment: .leading)
        }
    }
}
