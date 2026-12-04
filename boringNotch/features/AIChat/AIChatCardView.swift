//
//  AIChatCardView.swift
//  Islet · AI 对话
//
//  AI 对话卡：输入问题，流式面板显示回复（OpenAI 兼容接口）。
//

import SwiftUI
import Defaults

/// AI 对话卡。
struct AIChatCardView: View {
    @Default(.aiAPIKey) private var apiKey

    @State private var messages: [AIChatMessage] = []
    @State private var input = ""
    @State private var inFlight = false
    @FocusState private var inputFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("AI")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                Spacer()
                if inFlight {
                    ProgressView()
                        .controlSize(.mini)
                }
            }

            // 消息区（最近内容滚动到底部）
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        if messages.isEmpty && !inFlight {
                            Text("输入问题，AI 回复显示在这里")
                                .font(.system(size: 10))
                                .foregroundStyle(.gray)
                        }
                        ForEach(messages) { m in
                            Text(m.text)
                                .font(.system(size: 10))
                                .foregroundStyle(m.isUser ? .white : tint)
                                .frame(maxWidth: .infinity, alignment: m.isUser ? .trailing : .leading)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(Color.white.opacity(m.isUser ? 0.12 : 0.05))
                                )
                                .id(m.id)
                        }
                    }
                }
                .frame(maxHeight: 44)
                .onChange(of: messages.count) { _, _ in
                    if let last = messages.last {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                }
            }

            HStack(spacing: 5) {
                TextField("问点什么…", text: $input)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 10))
                    .focused($inputFocused)
                    .onSubmit(send)
                    .disabled(inFlight)
                Button {
                    send()
                } label: {
                    Image(systemName: "paperplane.fill")
                        .font(.system(size: 10))
                }
                .buttonStyle(.borderless)
                .disabled(input.trimmingCharacters(in: .whitespaces).isEmpty || inFlight)
            }
        }
    }

    private var tint: Color { .effectiveAccent }

    private func send() {
        let question = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !inFlight else { return }
        input = ""
        let history = messages
        messages.append(AIChatMessage(isUser: true, text: question))
        inFlight = true

        Task {
            do {
                let answer = try await AIChatService.send(question, history: history)
                messages.append(AIChatMessage(isUser: false, text: answer))
            } catch {
                messages.append(AIChatMessage(isUser: false, text: "⚠️ \(error.localizedDescription)"))
            }
            inFlight = false
        }
    }
}
