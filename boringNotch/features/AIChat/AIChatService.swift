//
//  AIChatService.swift
//  Islet · AI 对话
//
//  OpenAI 兼容接口的轻量客户端（DeepSeek / 通义兼容模式 / 自定义端点均可）。
//  非流式请求，接口 Key 与模型在设置里配置。
//

import Defaults
import Foundation

/// 一条对话消息。
struct AIChatMessage: Identifiable, Equatable {
    let id = UUID()
    let isUser: Bool
    let text: String
}

/// AI 请求服务。
enum AIChatService {

    struct ConfigError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    /// 发送对话（携带最近 10 条上下文），返回回复文本。
    static func send(_ userText: String, history: [AIChatMessage]) async throws -> String {
        let key = Defaults[.aiAPIKey].trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            throw ConfigError(message: "请先在 设置 → 效率面板 → AI 对话 里填写 API Key")
        }
        let base = Defaults[.aiBaseURL]
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: "\(base)/chat/completions") else {
            throw ConfigError(message: "接口地址无效")
        }
        let model = Defaults[.aiModel]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")

        // 系统提示 + 最近 10 条上下文
        var context: [[String: String]] = [
            ["role": "system", "content": "你是 macOS 刘海效率工具 Islet 里的 AI 助手，回答简洁实用。"]
        ]
        for m in history.suffix(10) {
            context.append(["role": m.isUser ? "user" : "assistant", "content": m.text])
        }
        context.append(["role": "user", "content": userText])

        let body: [String: Any] = ["model": model, "messages": context, "temperature": 0.7]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw ConfigError(message: "网络响应异常")
        }
        guard http.statusCode == 200 else {
            let detail = String(data: data, encoding: .utf8) ?? ""
            throw ConfigError(message: "请求失败（\(http.statusCode)）：\(detail.prefix(200))")
        }

        struct ChatResponse: Decodable {
            struct Choice: Decodable {
                struct Msg: Decodable {
                    let content: String?
                }
                let message: Msg
            }
            let choices: [Choice]?
        }
        let decoded = try JSONDecoder().decode(ChatResponse.self, from: data)
        guard let content = decoded.choices?.first?.message.content, !content.isEmpty else {
            throw ConfigError(message: "AI 返回了空回复")
        }
        return content
    }
}
