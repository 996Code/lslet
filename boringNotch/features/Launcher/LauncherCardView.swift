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
    @State private var page = 0

    /// 分页后的应用（每页 8 个）。
    private var pages: [[String]] {
        stride(from: 0, to: store.apps.count, by: 8).map {
            Array(store.apps[$0..<min($0 + 8, store.apps.count)])
        }
    }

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
            } else if store.apps.count <= 8 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 20) {
                        ForEach(store.apps, id: \.self) { bundleID in
                            launcherItem(bundleID)
                        }
                    }
                    .padding(.horizontal, 24)
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            } else {
                // 应用较多：分页展示（每页 8 个），对标 Nook X 启动台
                VStack(spacing: 8) {
                    HStack(spacing: 10) {
                        if pages.count > 1 {
                            Button {
                                page = max(page - 1, 0)
                            } label: {
                                Image(systemName: "chevron.left")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(page == 0 ? Color.white.opacity(0.3) : .white)
                                    .frame(width: 20)
                            }
                            .buttonStyle(.plain)
                        }

                        HStack(spacing: 20) {
                            ForEach(pages[min(page, pages.count - 1)], id: \.self) { bundleID in
                                launcherItem(bundleID)
                            }
                        }
                        .frame(maxWidth: .infinity)

                        if pages.count > 1 {
                            Button {
                                page = min(page + 1, pages.count - 1)
                            } label: {
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(page >= pages.count - 1 ? Color.white.opacity(0.3) : .white)
                                    .frame(width: 20)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .frame(maxWidth: .infinity)

                    if pages.count > 1 {
                        HStack(spacing: 5) {
                            ForEach(pages.indices, id: \.self) { index in
                                Circle()
                                    .fill(index == page ? Color.white : Color.white.opacity(0.3))
                                    .frame(width: 5, height: 5)
                            }
                        }
                        .padding(.bottom, 4)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            }
        }
    }

    /// 单个启动项：图标 + 名称。
    private func launcherItem(_ bundleID: String) -> some View {
        Button {
            store.launch(bundleID)
        } label: {
            VStack(spacing: 5) {
                if let icon = store.icon(for: bundleID) {
                    Image(nsImage: icon)
                        .resizable()
                        .aspectRatio(1, contentMode: .fit)
                        .frame(width: 52, height: 52)
                        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                        .shadow(color: .black.opacity(0.4), radius: 3, y: 1)
                } else {
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(Color.white.opacity(0.12))
                        .frame(width: 52, height: 52)
                }
                Text(store.displayName(for: bundleID))
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.85))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
        .buttonStyle(.plain)
        .help(bundleID)
    }
}
