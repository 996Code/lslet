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


/// 刘海头部快捷入口：钉住的 App 小图标，点击即启动（对标 Nook X 顶栏图标）。
struct QuickLaunchHeaderIcons: View {
    @ObservedObject var store: LauncherStore = .shared

    var body: some View {
        HStack(spacing: 6) {
            ForEach(store.apps, id: \.self) { bundleID in
                Button {
                    store.launch(bundleID)
                } label: {
                    if let icon = store.icon(for: bundleID) {
                        Image(nsImage: icon)
                            .resizable()
                            .aspectRatio(1, contentMode: .fit)
                            .frame(width: 22, height: 22)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .opacity(0.85)
                    } else {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.white.opacity(0.15))
                            .frame(width: 22, height: 22)
                    }
                }
                .buttonStyle(.plain)
                .help(store.displayName(for: bundleID))
            }
        }
    }

}
