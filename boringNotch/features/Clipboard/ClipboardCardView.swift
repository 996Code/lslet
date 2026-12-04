//
//  ClipboardCardView.swift
//  Islet · 剪贴板历史
//
//  剪贴板卡：最近文本列表，点击复制回剪贴板，可清空。
//

import SwiftUI
import Defaults

/// 剪贴板历史卡。
struct ClipboardCardView: View {
    @ObservedObject var manager: ClipboardManager = .shared

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("Clipboard")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                Spacer()
                if !manager.items.isEmpty {
                    Button("清空") {
                        manager.clearAll()
                    }
                    .buttonStyle(.borderless)
                    .font(.system(size: 9))
                    .foregroundStyle(.gray)
                }
            }

            if manager.items.isEmpty {
                Text("复制的文本会出现在这里")
                    .font(.system(size: 10))
                    .foregroundStyle(.gray)
            } else {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(Array(manager.items.prefix(4).enumerated()), id: \.offset) { _, item in
                        Button {
                            manager.copyBack(item)
                        } label: {
                            Text(item.replacingOccurrences(of: "\n", with: " "))
                                .font(.system(size: 10))
                                .foregroundStyle(.white.opacity(0.85))
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(Color.white.opacity(0.06))
                                )
                        }
                        .buttonStyle(.plain)
                        .help("点击复制")
                    }
                }
            }
        }
        .onAppear {
            if Defaults[.enableClipboardHistory] {
                manager.start()
            }
        }
    }
}
