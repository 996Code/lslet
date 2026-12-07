//
//  LauncherCardView.swift
//  Islet · 快捷启动
//
//  启动卡：钉住的 App 图标一键打开（对标 Nook X 快捷启动组件）。
//

import SwiftUI
import Defaults

/// 快捷启动卡。
struct LauncherCardView: View {
    @ObservedObject var store: LauncherStore = .shared

    var body: some View {
        if store.apps.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text("Quick launch")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                Text("Pin apps in Settings → Efficiency panel")
                    .font(.system(size: 10))
                    .foregroundStyle(.gray)
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Text("Quick launch")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)

                // 两行网格，每行 4 个图标
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                    ForEach(store.apps, id: \.self) { bundleID in
                        Button {
                            store.launch(bundleID)
                        } label: {
                            ZStack(alignment: .bottomTrailing) {
                                if let icon = store.icon(for: bundleID) {
                                    Image(nsImage: icon)
                                        .resizable()
                                        .aspectRatio(1, contentMode: .fit)
                                        .frame(width: 30, height: 30)
                                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                } else {
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(Color.white.opacity(0.12))
                                        .frame(width: 30, height: 30)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .help(store.displayName(for: bundleID))
                    }
                }
            }
        }
    }
}

/// 快捷启动标签页：钉住的 App 居中坞式排布（图标 52pt + 名称）。
struct LauncherBoardView: View {
    @ObservedObject var store: LauncherStore = .shared

    var body: some View {
        Group {
            if store.apps.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "square.grid.2x2")
                        .font(.system(size: 22, weight: .light))
                        .foregroundStyle(.gray)
                    Text("在 设置 → 效率面板 → 快捷启动 里钉住应用")
                        .font(.system(size: 10))
                        .foregroundStyle(.gray)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                // macOS Dock 风格横条：磨砂圆角杆 + 一排图标（悬停看名称），多了横向滑
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(store.apps, id: \.self) { bundleID in
                            launcherItem(bundleID)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                }
                .frame(height: 64)
                .background(
                    // 融入岛身的暗色圆角杆，无描边
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.white.opacity(0.06))
                )
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 22)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            }
        }
    }

    /// 单个启动项：仅图标（Dock 风格，名称走悬停提示）。
    private func launcherItem(_ bundleID: String) -> some View {
        Button {
            store.launch(bundleID)
        } label: {
            Group {
                if let icon = store.icon(for: bundleID) {
                    Image(nsImage: icon)
                        .resizable()
                        .aspectRatio(1, contentMode: .fit)
                } else {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(Color.white.opacity(0.12))
                }
            }
            .frame(width: 46, height: 46)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
        }
        .buttonStyle(.plain)
        .help(store.displayName(for: bundleID))
    }
}
