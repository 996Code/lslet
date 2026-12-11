//
//  WeatherView.swift
//  Islet · 天气模块
//
//  刘海内的天气展示：收起时显示当前温度，展开时显示今日概览 + 未来几天。
//

import SwiftUI
import AppKit
import Defaults

/// 刘海内的紧凑天气视图（收起状态）。
struct WeatherCompactView: View {
    @ObservedObject var weatherManager: WeatherManager = .shared

    var body: some View {
        HStack(spacing: 4) {
            if let snapshot = weatherManager.snapshot {
                Image(systemName: snapshot.current.symbolName)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white)
                Text("\(Int(snapshot.current.temperature.rounded()))°")
                    .font(.system(size: 12, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.white)
            } else if weatherManager.isLoading {
                ProgressView()
                    .controlSize(.mini)
            } else {
                // 失败态灰云图标：不再从收起态静默消失，悬停可见失败原因
                Image(systemName: "cloud.sun.fill")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.gray)
                    .help(weatherManager.lastError ?? String(localized: "Weather unavailable"))
            }
        }
    }
}

/// 展开状态的天气视图：今日概览 + 未来几天。