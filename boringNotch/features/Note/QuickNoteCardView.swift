//
//  QuickNoteCardView.swift
//  Islet · 速记
//
//  速记卡：直接输入一句话，自动保存到本地（对标 Nook X 临时笔记）。
//

import SwiftUI
import Defaults

/// 速记卡。
struct QuickNoteCardView: View {
    @Default(.quickNoteText) private var text
    @State private var savedIndicator = false
    @State private var saveTask: Task<Void, Never>?

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("Quick note")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                Spacer()
                if savedIndicator {
                    Text("已保存")
                        .font(.system(size: 9))
                        .foregroundStyle(.green)
                        .transition(.opacity)
                }
            }

            TextEditor(text: $text)
                .font(.system(size: 11))
                .foregroundStyle(.white)
                .scrollContentBackground(.hidden)
                .frame(maxHeight: 56)
                .onChange(of: text) { _, _ in
                    scheduleSave()
                }

            if !text.isEmpty {
                Button("清空") {
                    text = ""
                }
                .buttonStyle(.borderless)
                .font(.system(size: 10))
                .foregroundStyle(.gray)
            }
        }
    }

    /// 输入停顿 0.6s 后自动保存
    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task {
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            QuickNoteStore.text = text
            withAnimation(.easeInOut(duration: 0.2)) { savedIndicator = true }
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.2)) { savedIndicator = false }
        }
    }
}
