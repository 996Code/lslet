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

/// 快捷启动标签页：钉住的 App 全区域网格（图标 + 名称）。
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
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 4), spacing: 14) {
                        ForEach(store.apps, id: \.self) { bundleID in
                            Button {
                                store.launch(bundleID)
                            } label: {
                                VStack(spacing: 4) {
                                    if let icon = store.icon(for: bundleID) {
                                        Image(nsImage: icon)
                                            .resizable()
                                            .aspectRatio(1, contentMode: .fit)
                                            .frame(width: 44, height: 44)
                                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    } else {
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(Color.white.opacity(0.12))
                                            .frame(width: 44, height: 44)
                                    }
                                    Text(store.displayName(for: bundleID))
                                        .font(.system(size: 9))
                                        .foregroundStyle(.white.opacity(0.8))
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.plain)
                            .help(bundleID)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(.horizontal, 10)
    }
}
