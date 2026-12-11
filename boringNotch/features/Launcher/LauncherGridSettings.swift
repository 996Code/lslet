//
//  LauncherGridSettings.swift
//  Islet · 快捷启动
//
//  设置页的快捷启动：已钉住横条（拖拽排序、×移除）+ 搜索 + 紧凑应用列表。
//  不再用「全量应用大网格」——900×620 的设置窗装不下全盘应用，
//  网格版会把图标挤淡、把已选横条顶出窗口（旧交互的两个死穴）。
//
//  列表行点击即钉/移；岛身上的启动板是横向滑动的 Dock，钉多少都放得下，
//  所以这里不设数量上限。
//

import SwiftUI
import Defaults

/// 快捷启动应用选择器。
struct LauncherGridSettings: View {
    @ObservedObject private var store = LauncherStore.shared
    @State private var query = ""
    /// 拖拽中的 app（bundle ID）。
    @State private var dragging: String?

    private var candidates: [(name: String, bundleID: String)] {
        store.availableApps(matching: query)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: IsletSpacing.xl) {
            pinnedSection
            searchBar
            appList
        }
        .onAppear { store.invalidateAppCache() }
    }

    // MARK: - 已钉住

    private var pinnedSection: some View {
        VStack(alignment: .leading, spacing: IsletSpacing.m) {
            IsletSectionHeader(title: "Pinned", note: "Drag to reorder")

            if store.apps.isEmpty {
                Text("No apps yet")
                    .font(.system(size: IsletFont.footnote))
                    .foregroundStyle(Color.isletLabelTertiary)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: IsletRadius.control, style: .continuous)
                            .fill(Color.isletCard)
                    )
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: IsletSpacing.m) {
                        ForEach(Array(store.apps.enumerated()), id: \.element) { index, bundleID in
                            pinnedChip(bundleID, index: index)
                        }
                    }
                    .padding(.vertical, IsletSpacing.xs)
                    .padding(.horizontal, IsletSpacing.xs)
                }
                .background(
                    RoundedRectangle(cornerRadius: IsletRadius.card, style: .continuous)
                        .fill(Color.isletCard)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: IsletRadius.card, style: .continuous)
                        .strokeBorder(Color.isletSeparator, lineWidth: 0.5)
                )
            }
        }
    }

    private func pinnedChip(_ bundleID: String, index: Int) -> some View {
        HStack(spacing: IsletSpacing.s) {
            icon(for: bundleID)
                .frame(width: 26, height: 26)

            Text(store.displayName(for: bundleID))
                .font(.system(size: IsletFont.footnote, weight: .medium))
                .foregroundStyle(Color.isletLabel)
                .lineLimit(1)

            Button {
                store.remove(bundleID)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.isletLabelTertiary)
            }
            .buttonStyle(.plain)
            .help("Remove app")
        }
        .padding(.horizontal, IsletSpacing.s)
        .padding(.vertical, IsletSpacing.xs)
        .background(
            RoundedRectangle(cornerRadius: IsletRadius.control, style: .continuous)
                .fill(Color.isletFill)
        )
        .onDrag {
            dragging = bundleID
            return NSItemProvider(object: bundleID as NSString)
        }
        .onDrop(of: [.text], delegate: PinnedDropDelegate(
            store: store,
            dragging: $dragging,
            targetIndex: index
        ))
    }

    // MARK: - 搜索

    private var searchBar: some View {
        HStack(spacing: IsletSpacing.m) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color.isletLabelTertiary)

            TextField("Search apps", text: $query)
                .textFieldStyle(.plain)
                .font(.system(size: IsletFont.footnote))
                .foregroundStyle(Color.isletLabel)

            Text("\(store.apps.count) pinned")
                .font(.system(size: IsletFont.caption))
                .monospacedDigit()
                .foregroundStyle(Color.isletLabelTertiary)
        }
        .padding(.horizontal, IsletSpacing.l)
        .frame(height: 32)
        .background(
            RoundedRectangle(cornerRadius: IsletRadius.control, style: .continuous)
                .fill(Color.isletCard)
        )
    }

    // MARK: - 应用列表

    /// 紧凑列表：一行一个应用，点击即钉/移。比 6 列大网格省 3 倍纵向空间，
    /// 全盘应用也只占一个固定高度的滚动区。
    private var appList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(Array(candidates.enumerated()), id: \.element.bundleID) { index, app in
                    appRow(app)
                    if index < candidates.count - 1 {
                        IsletDivider(inset: 46)
                    }
                }
            }
            .padding(.vertical, IsletSpacing.xs)
        }
        .frame(maxHeight: 320)
        .background(
            RoundedRectangle(cornerRadius: IsletRadius.card, style: .continuous)
                .fill(Color.isletCard)
        )
        .overlay(
            RoundedRectangle(cornerRadius: IsletRadius.card, style: .continuous)
                .strokeBorder(Color.isletSeparator, lineWidth: 0.5)
        )
    }

    private func appRow(_ app: (name: String, bundleID: String)) -> some View {
        let isPinned = store.apps.contains(app.bundleID)

        return Button {
            if isPinned {
                store.remove(app.bundleID)
            } else {
                store.add(app.bundleID)
            }
        } label: {
            HStack(spacing: IsletSpacing.l) {
                icon(for: app.bundleID)
                    .frame(width: 28, height: 28)

                Text(app.name)
                    .font(.system(size: IsletFont.footnote))
                    .foregroundStyle(isPinned ? Color.isletLabel : Color.isletLabelSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 0)

                if isPinned {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Color.effectiveAccent)
                }
            }
            .padding(.horizontal, IsletSpacing.l)
            .frame(minHeight: 40)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(isPinned ? "Remove app" : "Pin app")
    }

    private func icon(for bundleID: String) -> some View {
        Group {
            if let image = store.icon(for: bundleID) {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(1, contentMode: .fit)
            } else {
                RoundedRectangle(cornerRadius: IsletRadius.small, style: .continuous)
                    .fill(Color.isletFill)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: IsletRadius.small, style: .continuous))
    }
}

/// 拖拽排序的落点代理。
private struct PinnedDropDelegate: DropDelegate {
    let store: LauncherStore
    @Binding var dragging: String?
    let targetIndex: Int

    func dropEntered(info: DropInfo) {
        guard let dragging, dragging != currentTarget else { return }
        store.move(dragging, to: targetIndex)
    }

    func performDrop(info: DropInfo) -> Bool {
        dragging = nil
        return true
    }

    /// 落点位置当前占着的 app（拖到自己身上时不动）。
    private var currentTarget: String? {
        guard store.apps.indices.contains(targetIndex) else { return nil }
        return store.apps[targetIndex]
    }
}
