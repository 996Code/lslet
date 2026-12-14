//
//  ApprovalHub.swift
//  Islet · AI 审批
//
//  审批队列的唯一数据源：收请求 → 上岛 → 等用户点 → 回传。
//  超时默认拒绝（安全侧）；「总是允许」按项目 + 工具记忆，命中后不再上岛。
//

import Defaults
import Foundation
import SwiftUI

@MainActor
final class ApprovalHub: ObservableObject {
    static let shared = ApprovalHub()

    /// 用户在岛上做决定的时间上限。hook 侧留 5s 余量（配置 55s），
    /// 保证脚本总能拿到一个明确答复而不是被 harness 掐死。
    static let decisionTimeout: TimeInterval = 45

    /// 待处理队列（卡片只画第一条；其余按到达顺序等）。
    @Published private(set) var pending: [ApprovalRequest] = []
    /// 1Hz 心跳：卡片倒计时依赖它刷新
    @Published private(set) var tick: Int = 0
    /// 最近一次结论（设置页显示「上次：允许」这类反馈）
    @Published private(set) var lastResolution: String?

    private var continuations: [String: CheckedContinuation<ApprovalDecision, Never>] = [:]
    private var timeoutTasks: [String: Task<Void, Never>] = [:]
    private var ticker: Timer?
    private var server: ApprovalServer?

    private init() {}

    var isRunning: Bool { server?.isRunning == true }
    var port: UInt16? { server?.port }

    // MARK: 生命周期

    func startIfEnabled() {
        // 旧版规则是 project|tool 两段，新版是 project|agent|tool 三段。
        // 清掉两段的，免得设置页显示成一串看不懂的路径。
        let legacy = Defaults[.aiApprovalAlwaysAllow].filter { $0.split(separator: "|").count < 3 }
        if !legacy.isEmpty {
            Defaults[.aiApprovalAlwaysAllow] = Defaults[.aiApprovalAlwaysAllow]
                .filter { $0.split(separator: "|").count >= 3 }
        }
        guard Defaults[.aiApprovalsEnabled] else { return }
        start()
    }

    func setEnabled(_ on: Bool) {
        Defaults[.aiApprovalsEnabled] = on
        if on { start() } else { stop() }
    }

    func start() {
        guard server == nil else { return }
        let next = ApprovalServer(hub: self)
        do {
            try next.start()
            server = next
            startTicker()
        } catch {
            // 端口占用/权限问题：不阻塞 App 启动，设置页会显示「未连接」
            NSLog("Islet approval server failed to start: \(error.localizedDescription)")
        }
    }

    func stop() {
        for id in pending.map(\.id) {
            resolve(id: id, allow: false, remember: false, reason: "Islet approval stopped")
        }
        server?.stop()
        server = nil
        ticker?.invalidate()
        ticker = nil
    }

    // MARK: 收请求（由本地服务调用；挂起到用户决定）

    func submit(_ payload: ApprovalPayload) async -> ApprovalDecision {
        let project = payload.project ?? ""
        let tool = (payload.tool?.isEmpty == false) ? payload.tool! : "Tool"
        let agent = payload.agent ?? "AI"

        // 记忆规则先命中：不打扰用户，直接放行
        if isAlwaysAllowed(project: project, agent: agent, tool: tool) {
            return ApprovalDecision(
                allow: true,
                reason: "Always allowed for \(tool)",
                remember: false
            )
        }

        let request = ApprovalRequest(
            id: payload.id?.isEmpty == false ? payload.id! : UUID().uuidString,
            agent: agent,
            project: project,
            tool: tool,
            detail: payload.detail ?? "",
            risk: payload.risk?.isEmpty == false ? payload.risk : nil,
            receivedAt: Date(),
            deadline: Date().addingTimeInterval(Self.decisionTimeout)
        )

        return await withCheckedContinuation { continuation in
            continuations[request.id] = continuation
            pending.append(request)
            timeoutTasks[request.id] = Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(Self.decisionTimeout * 1_000_000_000))
                guard !Task.isCancelled else { return }
                self?.resolve(
                    id: request.id,
                    allow: false,
                    remember: false,
                    reason: "Timed out — denied by default"
                )
            }
        }
    }

    // MARK: 决定

    func resolve(
        id: String,
        allow: Bool,
        remember: Bool = false,
        reason: String? = nil
    ) {
        guard let continuation = continuations.removeValue(forKey: id) else { return }
        timeoutTasks.removeValue(forKey: id)?.cancel()

        guard let request = pending.first(where: { $0.id == id }) else {
            continuation.resume(returning: ApprovalDecision(
                allow: allow, reason: reason ?? "", remember: false
            ))
            return
        }

        pending.removeAll { $0.id == id }
        if allow, remember {
            addAlwaysAllowed(project: request.project, agent: request.agent, tool: request.tool)
        }

        let summary = allow
            ? (remember ? "Allowed · remembered" : "Allowed")
            : (reason ?? "Denied")
        lastResolution = "\(request.agent) · \(request.tool) — \(summary)"

        continuation.resume(returning: ApprovalDecision(
            allow: allow,
            reason: reason ?? (allow ? "Approved in Islet" : "Denied in Islet"),
            remember: remember
        ))
    }

    /// 撤销一条「总是允许」规则
    func removeRule(_ key: String) {
        Defaults[.aiApprovalAlwaysAllow].removeAll { $0 == key }
    }

    func remainingSeconds(for request: ApprovalRequest) -> Int {
        // 读一下 tick：让 body 跟着 1Hz 刷新（@Published 已触发整页重算，
        // 这里只是显式表达依赖）
        _ = tick
        return request.remainingSeconds
    }

    // MARK: 记忆规则（project|agent|tool）

    func ruleKey(project: String, agent: String, tool: String) -> String {
        "\(project)|\(agent)|\(tool)"
    }

    func isAlwaysAllowed(project: String, agent: String, tool: String) -> Bool {
        Defaults[.aiApprovalAlwaysAllow].contains(
            ruleKey(project: project, agent: agent, tool: tool)
        )
    }

    func addAlwaysAllowed(project: String, agent: String, tool: String) {
        let key = ruleKey(project: project, agent: agent, tool: tool)
        var rules = Defaults[.aiApprovalAlwaysAllow]
        guard !rules.contains(key) else { return }
        rules.append(key)
        Defaults[.aiApprovalAlwaysAllow] = rules
    }

    /// 设置页展示用：「项目名 · 工具」
    func ruleDisplay(_ key: String) -> String {
        let parts = key.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 3 else { return key }
        let name = URL(fileURLWithPath: parts[0]).lastPathComponent
        return "\((name.isEmpty ? parts[0] : name)) · \(parts[2])"
    }

    // MARK: ticker

    private func startTicker() {
        guard ticker == nil else { return }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tick &+= 1
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
    }
}