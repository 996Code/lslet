//
//  CompactWidgetBarView.swift
//  Islet · 效率卡片
//
//  收起态组件条（对标 Nook X）：
//  组件分列在物理刘海两侧——左簇（音乐+时钟）右缘贴刘海左沿，
//  右簇（天气/番茄钟/待办）左缘贴刘海右沿，中间刘海区留空。
//  物理刘海会遮挡屏幕中央的像素，所以内容绝不能画在刘海正上方。
//  空闲时无内容 → 不渲染，回落经典小药丸。
//

import SwiftUI
import Defaults

/// 收起态组件条：刘海左右两簇。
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

    /// 组件条高度（收起态由外层约束，略高于刘海）
    var height: CGFloat
    /// 物理刘海宽度（用于把两簇推到刘海两侧）
    var notchWidth: CGFloat

    /// 刘海安全半宽：刘海半径 + 10pt 边距
    private var notchInset: CGFloat { notchWidth / 2 + 10 }

    private var musicActive: Bool {
        showMusic && (musicManager.isPlaying || !musicManager.isPlayerIdle)
    }
    private var hasLeftCluster: Bool {
        musicActive || showClock
    }
    private var hasRightCluster: Bool {
        (showWeather && enableWeather && weatherManager.snapshot != nil)
            || (showPomodoro && enablePomodoro && pomodoroManager.isRunning)
            || (showTodo && enableTodo && todoShowInNotch && todoManager.currentItem != nil)
    }

    var body: some View {
        GeometryReader { geo in
            // 刘海左右沿在窗口内的位置：刘海居中于屏幕，左右各留 10pt 呼吸边距。
            // 左簇右缘贴刘海左沿、右簇左缘贴刘海右沿——内容永远在刘海两侧的可见区域，
            // 绝不能画进刘海范围（硬件会遮挡该区域像素）。
            let notchLeftEdge = (geo.size.width - notchWidth) / 2 - 10
            let rightAreaWidth = geo.size.width - notchLeftEdge

            HStack(spacing: 0) {
                // 左簇区域（窗口左缘 → 刘海左沿），内容右对齐
                Group {
                    if hasLeftCluster {
                        HStack(spacing: 12) {
                            if musicActive { musicBlock }
                            if showClock { clockBlock }
                        }
                        .padding(.horizontal, 10)
                        .frame(height: height)
                        .background(backgroundpill)
                        .frame(width: notchLeftEdge, alignment: .trailing)
                    } else {
                        Color.clear.frame(width: notchLeftEdge)
                    }
                }

                // 右簇区域（刘海右沿 → 窗口右缘），内容左对齐
                Group {
                    if hasRightCluster {
                        HStack(spacing: 12) {
                            if showWeather, enableWeather, let snapshot = weatherManager.snapshot {
                                weatherBlock(snapshot)
                            }
                            if showPomodoro, enablePomodoro, pomodoroManager.isRunning {
                                pomodoroBlock
                            }
                            if showTodo, enableTodo, todoShowInNotch, let item = todoManager.currentItem {
                                todoBlock(item)
                            }
                        }
                        .padding(.horizontal, 10)
                        .frame(height: height)
                        .background(backgroundpill)
                        .frame(width: rightAreaWidth, alignment: .leading)
                    } else {
                        Color.clear.frame(width: rightAreaWidth)
                    }
                }
            }
        }
        .frame(height: height)
    }

    private var backgroundpill: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(Color.black.opacity(0.92))
    }

    // MARK: - 音乐块（封面 + 歌名/歌手）

    private var musicBlock: some View {
        HStack(spacing: 7) {
            Image(nsImage: musicManager.albumArt)
                .resizable()
                .aspectRatio(1, contentMode: .fit)
                .frame(width: 26, height: 26)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

            VStack(alignment: .leading, spacing: 1) {
                Text(musicManager.songTitle)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text(musicManager.artistName)
                    .font(.system(size: 8))
                    .foregroundStyle(.gray)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(maxWidth: 96, alignment: .leading)
        }
    }

    // MARK: - 时钟块（日期小字在上 + 时间大字在下）

    private var clockBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(Date().formatted(.dateTime.month().day().weekday()))
                .font(.system(size: 8))
                .foregroundStyle(.gray)
                .lineLimit(1)
            Text(Date().formatted(.dateTime.hour().minute()))
                .font(.system(size: 15, weight: .semibold).monospacedDigit())
                .foregroundStyle(.white)
                .lineLimit(1)
        }
    }

    // MARK: - 天气块（图标 + 地名小字 + 温度大字）

    private func weatherBlock(_ snapshot: WeatherSnapshot) -> some View {
        HStack(spacing: 5) {
            Image(systemName: snapshot.current.symbolName)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.white)
            VStack(alignment: .leading, spacing: 0) {
                Text(snapshot.locationName ?? "天气")
                    .font(.system(size: 8))
                    .foregroundStyle(.gray)
                    .lineLimit(1)
                Text("\(Int(snapshot.current.temperature.rounded()))°")
                    .font(.system(size: 15, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white)
            }
        }
    }

    // MARK: - 番茄钟块（阶段小字（着色）+ 倒计时大字）

    private var pomodoroBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(pomodoroManager.phase == .working ? "Focusing" : "On break")
                .font(.system(size: 8, weight: .medium))
                .foregroundStyle(pomodoroManager.phase == .working ? .orange : .green)
            Text(pomodoroManager.remaining.formattedTimer)
                .font(.system(size: 15, weight: .semibold).monospacedDigit())
                .foregroundStyle(.white)
        }
    }

    // MARK: - 待办块（标签小字 + 事项内容）

    private func todoBlock(_ item: TodoItem) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("To-do")
                .font(.system(size: 8))
                .foregroundStyle(.gray)
            Text(item.title)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.9))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: 96, alignment: .leading)
        }
    }
}
