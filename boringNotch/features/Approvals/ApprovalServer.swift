//
//  ApprovalServer.swift
//  Islet · AI 审批
//
//  本地回环审批服务：只绑 127.0.0.1 的随机端口，token 写进 0600 的
//  ~/.islet/approval.json，hook 脚本读它来连接。
//
//  为什么用 HTTP + token 而不是 unix socket：curl / 任意语言都能接，
//  排查时 `curl -H "X-Islet-Token: ..."` 一把梭；loopback + 随机端口 +
//  0600 token 已足够防伪造（同机其它用户读不到 token，外部网络连不上）。
//

import Foundation
import Network
import Security

final class ApprovalServer {
    private let queue = DispatchQueue(label: "com.islet.approval.server")
    private let hub: ApprovalHub
    private let token: String
    private var listener: NWListener?

    private(set) var port: UInt16?
    private(set) var isRunning = false

    /// 单次请求体上限：审批摘要远小于这个，超了直接拒
    private static let maxBodyBytes = 64 * 1024
    /// 连接整体接收上限（含请求头），防止慢速灌水
    private static let maxBufferBytes = 256 * 1024

    init(hub: ApprovalHub) {
        self.hub = hub
        self.token = Self.makeToken()
    }

    // MARK: 启停

    func start() throws {
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        // 只绑回环：外部机器连不上，同机其它进程没有 token 也进不来
        parameters.requiredLocalEndpoint = .hostPort(
            host: .ipv4(.loopback),
            port: .any
        )

        let listener = try NWListener(using: parameters)
        listener.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .ready:
                self.port = listener.port?.rawValue
                self.isRunning = true
                self.writeDiscovery()
            case .failed(let error):
                NSLog("Islet approval listener failed: \(error.localizedDescription)")
                self.isRunning = false
            case .cancelled:
                self.isRunning = false
            default:
                break
            }
        }
        listener.newConnectionHandler = { [weak self] connection in
            self?.handle(connection)
        }
        self.listener = listener
        listener.start(queue: queue)
    }

    func stop() {
        listener?.cancel()
        listener = nil
        isRunning = false
        port = nil
        try? FileManager.default.removeItem(at: ApprovalPaths.discovery)
    }

    // MARK: 发现文件

    private func writeDiscovery() {
        guard let port else { return }
        let payload: [String: Any] = [
            "app": "Islet",
            "port": Int(port),
            "token": token,
            "pid": Int(ProcessInfo.processInfo.processIdentifier),
        ]
        do {
            try FileManager.default.createDirectory(
                at: ApprovalPaths.root,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
            let data = try JSONSerialization.data(
                withJSONObject: payload,
                options: [.prettyPrinted, .sortedKeys]
            )
            let url = ApprovalPaths.discovery
            try data.write(to: url, options: .atomic)
            try FileManager.default.setAttributes(
                [.posixPermissions: 0o600],
                ofItemAtPath: url.path
            )
        } catch {
            NSLog("Islet approval discovery write failed: \(error.localizedDescription)")
        }
    }

    // MARK: 连接处理

    private func handle(_ connection: NWConnection) {
        connection.start(queue: queue)
        receive(connection, buffer: Data())
    }

    private func receive(_ connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) {
            [weak self] data, _, isComplete, error in
            guard let self else {
                connection.cancel()
                return
            }
            if let error {
                _ = error
                connection.cancel()
                return
            }

            var buffer = buffer
            if let data { buffer.append(data) }
            if buffer.count > Self.maxBufferBytes {
                self.respond(connection, status: 413, body: ["error": "request too large"])
                return
            }

            if let request = Self.parse(buffer) {
                self.route(request, on: connection)
                return
            }

            if isComplete {
                if buffer.isEmpty {
                    connection.cancel()
                } else {
                    self.respond(connection, status: 400, body: ["error": "incomplete request"])
                }
                return
            }

            self.receive(connection, buffer: buffer)
        }
    }

    /// 最小 HTTP/1.1 解析：等头部结束 + Content-Length 满足才交付。
    private static func parse(_ data: Data) -> (head: String, body: Data)? {
        guard let separator = data.range(of: Data("\r\n\r\n".utf8)) else { return nil }
        let headData = data[data.startIndex..<separator.lowerBound]
        let head = String(decoding: headData, as: UTF8.self)

        var contentLength = 0
        for line in head.components(separatedBy: "\r\n").dropFirst() {
            let parts = line.split(separator: ":", maxSplits: 1)
            guard parts.count == 2 else { continue }
            if parts[0].trimmingCharacters(in: .whitespaces).lowercased() == "content-length" {
                contentLength = Int(parts[1].trimmingCharacters(in: .whitespaces)) ?? 0
            }
        }
        guard contentLength >= 0, contentLength <= maxBodyBytes else { return nil }

        let bodyStart = separator.upperBound
        guard data.distance(from: bodyStart, to: data.endIndex) >= contentLength else {
            return nil
        }
        let bodyEnd = data.index(bodyStart, offsetBy: contentLength)
        return (head, Data(data[bodyStart..<bodyEnd]))
    }

    private func route(_ request: (head: String, body: Data), on connection: NWConnection) {
        let lines = request.head.components(separatedBy: "\r\n")
        let parts = (lines.first ?? "").split(separator: " ", maxSplits: 2)
        guard parts.count >= 2 else {
            respond(connection, status: 400, body: ["error": "bad request line"])
            return
        }
        let method = String(parts[0])
        let path = String(parts[1])

        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let name = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            headers[name] = value
        }

        if method == "GET", path == "/v1/ping" {
            respond(connection, status: 200, body: ["ok": true, "app": "Islet"])
            return
        }

        guard method == "POST", path == "/v1/approval" else {
            respond(connection, status: 404, body: ["error": "not found"])
            return
        }
        guard headers["x-islet-token"] == token else {
            respond(connection, status: 401, body: ["error": "invalid token"])
            return
        }
        guard let payload = try? JSONDecoder().decode(ApprovalPayload.self, from: request.body) else {
            respond(connection, status: 422, body: ["error": "invalid payload"])
            return
        }

        // 挂起直到用户决定/超时。connection 在此期间保持打开——hook 脚本
        // 就是在等这个响应（harness 的 hook 超时是 55s，这里 45s 必回）。
        Task { @MainActor [weak self] in
            guard let self else { return }
            let decision = await self.hub.submit(payload)
            var body: [String: Any] = [
                "decision": decision.allow ? "allow" : "deny",
                "reason": decision.reason,
                "remember": decision.remember,
            ]
            // 提问场景：把答案一起带回去（hook 用它填 updatedInput）
            if let answers = decision.answers {
                body["answers"] = answers
            }
            self.respond(connection, status: 200, body: body)
        }
    }

    // MARK: 响应

    private func respond(_ connection: NWConnection, status: Int, body: [String: Any]) {
        let json = (try? JSONSerialization.data(withJSONObject: body, options: [.sortedKeys]))
            ?? Data("{}".utf8)
        var head = "HTTP/1.1 \(status) \(Self.reason(status))\r\n"
        head += "Content-Type: application/json; charset=utf-8\r\n"
        head += "Content-Length: \(json.count)\r\n"
        head += "Connection: close\r\n"
        head += "\r\n"

        var response = Data(head.utf8)
        response.append(json)

        connection.send(content: response, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }

    private static func reason(_ status: Int) -> String {
        switch status {
        case 200: return "OK"
        case 400: return "Bad Request"
        case 401: return "Unauthorized"
        case 404: return "Not Found"
        case 413: return "Payload Too Large"
        case 422: return "Unprocessable Entity"
        default: return "Error"
        }
    }

    private static func makeToken() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return bytes.map { String(format: "%02x", $0) }.joined()
    }
}