//
//  ApprovalHub.swift
//  Islet · AI 审批
//
//  审批队列的唯一数据源：收请求 → 上岛 → 等用户点 → 回传。
//  超时默认拒绝（安全侧）；「总是允许」按项目 + 工具记忆，命中后不再上岛。
//
//  两种请求共用一条链路：
//  - **授权类**：AI 要执行敏感操作 → 岛上 ✓/✗ → allow/deny 给 hook
//  - **提问类**：AI 反过来问用户（AskUserQuestion）→ 岛上列选项（单选/多选）
//    → 答案回填进工具入参（hook 的 updatedInput）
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
    /// 提问的当前进度（题号 / 每题选了什么）
    @Published private(set) var questionProgress: [String: ApprovalQuestionProgress] = [:]

    private var continuations: [String: CheckedContinuation<ApprovalDecision, Never>] = [:]
    private var timeoutTasks: [String: Task<Void, Never>] = [:]
    private var ticker: Timer?
    private var server: ApprovalServer?

    /// 提问卡比普通卡高得多：到岛/离岛都要让窗口跟着长一截（收起态）。
    private func notifyWindowResize() {
        NotificationCenter.default.post(name: Notification.Name.expandedSizeChanged, object: nil)
    }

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

        // 提问类：走另一条路（选完把答案回填，不是 allow/deny）
        if let questions = payload.questions, !questions.isEmpty {
            return await submitQuestion(
                payload: payload,
                project: project,
                tool: tool,
                agent: agent,
                questions: questions
            )
        }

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
            session: payload.session?.isEmpty == false ? payload.session : nil,
            receivedAt: Date(),
            deadline: Date().addingTimeInterval(Self.decisionTimeout),
            questions: nil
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

    // MARK: 提问

    /// 提问：把题目挂上岛，等用户选完（或超时）。
    private func submitQuestion(
        payload: ApprovalPayload,
        project: String,
        tool: String,
        agent: String,
        questions: [ApprovalQuestion]
    ) async -> ApprovalDecision {
        let requestId = payload.id?.isEmpty == false ? payload.id! : UUID().uuidString
        let request = ApprovalRequest(
            id: requestId,
            agent: agent,
            project: project,
            tool: tool,
            detail: questions.first?.question ?? "",
            risk: nil,
            session: payload.session?.isEmpty == false ? payload.session : nil,
            receivedAt: Date(),
            deadline: Date().addingTimeInterval(Self.decisionTimeout),
            questions: questions
        )

        return await withCheckedContinuation { continuation in
            continuations[requestId] = continuation
            pending.append(request)
            questionProgress[requestId] = ApprovalQuestionProgress(requestId: requestId)
            timeoutTasks[requestId] = Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(Self.decisionTimeout * 1_000_000_000))
                guard !Task.isCancelled else { return }
                self?.resolveQuestion(id: requestId, answers: [:])
            }
            notifyWindowResize()
        }
    }

    /// 选中/取消一个选项（单选时覆盖，多选时切换）。
    func toggleSelection(requestId: String, questionIndex: Int, optionValue: String) {
        guard var progress = questionProgress[requestId],
              let request = pending.first(where: { $0.id == requestId }),
              let question = request.questions?.safe(questionIndex)
        else { return }

        if question.multiSelect {
            var picked = progress.selected(in: questionIndex)
            if picked.contains(optionValue) {
                picked.remove(optionValue)
            } else {
                picked.insert(optionValue)
            }
            progress.selections[questionIndex] = picked
        } else {
            progress.selections[questionIndex] = [optionValue]
            // 单选与「其他」手输互斥：选了某个选项就清掉手打文字
            progress.texts[questionIndex] = nil
        }
        questionProgress[requestId] = progress
    }

    /// 「其他」手打输入（AskUserQuestion 自动带的那一项）。
    /// 单选时与选项互斥（写入文字即清空该题选项）；多选时可与选项并存。
    func setText(requestId: String, questionIndex: Int, text: String) {
        guard var progress = questionProgress[requestId],
              let request = pending.first(where: { $0.id == requestId }),
              let question = request.questions?.safe(questionIndex)
        else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        progress.texts[questionIndex] = trimmed.isEmpty ? nil : trimmed
        if !trimmed.isEmpty && !question.multiSelect {
            progress.selections[questionIndex] = []
        }
        questionProgress[requestId] = progress
    }

    /// 该题「其他」里已经手打的内容（供卡片渲染）。
    func text(for request: ApprovalRequest, index: Int) -> String {
        questionProgress[request.id]?.text(in: index) ?? ""
    }

    /// 该请求在待处理队列里的位次（1 起）——多会话并发时卡上的「1/3」角标。
    func queuePosition(for request: ApprovalRequest) -> Int {
        (pending.firstIndex { $0.id == request.id } ?? 0) + 1
    }

    /// 当前该答第几题。
    func currentQuestionIndex(for request: ApprovalRequest) -> Int {
        questionProgress[request.id]?.questionIndex ?? 0
    }

    /// 当前题（岛上一题一题地问；多选题时一次只摆一题）。
    func currentQuestion(for request: ApprovalRequest) -> (index: Int, question: ApprovalQuestion)? {
        guard let questions = request.questions, !questions.isEmpty else { return nil }
        let index = min(currentQuestionIndex(for: request), questions.count - 1)
        guard let question = questions.safe(index) else { return nil }
        return (index, question)
    }

    /// 还有没有下一题。
    func hasMoreQuestions(_ request: ApprovalRequest) -> Bool {
        guard let questions = request.questions else { return false }
        return currentQuestionIndex(for: request) + 1 < questions.count
    }

    /// ✓：还有下一题就翻页，最后一题才提交。
    func advanceOrSubmit(requestId: String) {
        ApprovalTextPrompt.shared.dismiss()
        guard let request = pending.first(where: { $0.id == requestId }) else { return }
        if hasMoreQuestions(request) {
            var progress = questionProgress[requestId] ?? ApprovalQuestionProgress(requestId: requestId)
            progress.questionIndex += 1
            questionProgress[requestId] = progress
            return
        }
        resolveQuestion(id: requestId, answers: answerMap(for: request))
    }

    /// ✗：拒答。工具那边看到的是「被拒绝」而不是一个空答案。
    func denyQuestion(requestId: String) {
        ApprovalTextPrompt.shared.dismiss()
        guard let continuation = continuations.removeValue(forKey: requestId) else { return }
        timeoutTasks.removeValue(forKey: requestId)?.cancel()
        let request = pending.first(where: { $0.id == requestId })
        pending.removeAll { $0.id == requestId }
        questionProgress.removeValue(forKey: requestId)
        notifyWindowResize()
        lastResolution = "\(request?.agent ?? "AI") · \(request?.tool ?? "AskUserQuestion") — Denied"
        continuation.resume(returning: ApprovalDecision(
            allow: false,
            reason: "Question denied in Islet",
            remember: false,
            answers: nil
        ))
    }

    /// 答完所有题 → 回填答案给 hook。
    func resolveQuestion(id: String, answers: [String: String]) {
        ApprovalTextPrompt.shared.dismiss()
        guard let continuation = continuations.removeValue(forKey: id) else { return }
        timeoutTasks.removeValue(forKey: id)?.cancel()

        let request = pending.first(where: { $0.id == id })
        pending.removeAll { $0.id == id }
        questionProgress.removeValue(forKey: id)
        notifyWindowResize()

        let summary = answers.isEmpty ? "No answer" : "Answered"
        lastResolution = "\(request?.agent ?? "AI") · \(request?.tool ?? "AskUserQuestion") — \(summary)"

        continuation.resume(returning: ApprovalDecision(
            allow: true,
            reason: answers.isEmpty ? "No answer given" : "Answered in Islet",
            remember: false,
            answers: answers
        ))
    }

    /// 当前题的选项与用户的选择（供卡片渲染）。
    func selections(for request: ApprovalRequest) -> [Int: Set<String>] {
        questionProgress[request.id]?.selections ?? [:]
    }

    /// 把选择汇总成 hook 要的格式：**题干 → 选中的标签**（多选用 ", " 连起来）。
    ///
    /// 键是题干原文，不是下标——ZCode 与 Claude Code 的 `answers` 字典
    /// 都以问题文本为键（Claude Code 文档明确写「Maps question text to the
    /// selected option label」，ZCode 的 schema 同样是 keyed by question text）。
    func answerMap(for request: ApprovalRequest) -> [String: String] {
        guard let questions = request.questions else { return [:] }
        let progress = questionProgress[request.id]
        var result: [String: String] = [:]
        for (index, question) in questions.enumerated() {
            let values = progress?.selected(in: index) ?? []
            let labels = question.options
                .filter { values.contains($0.value) }
                .map { $0.label }
                .sorted()
            // 「其他」手打文字：单选直接作为答案；多选与已选标签拼接
            let typed = (progress?.text(in: index) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

            if question.multiSelect {
                var parts = labels
                if !typed.isEmpty { parts.append(typed) }
                guard !parts.isEmpty else { continue }
                result[question.question] = parts.joined(separator: ", ")
            } else {
                if !typed.isEmpty {
                    result[question.question] = typed
                } else if let first = labels.first {
                    result[question.question] = first
                }
            }
        }
        return result
    }

    // MARK: 决定

    func resolve(
        id: String,
        allow: Bool,
        remember: Bool = false,
        reason: String? = nil
    ) {
        ApprovalTextPrompt.shared.dismiss()
        guard let continuation = continuations.removeValue(forKey: id) else { return }
        timeoutTasks.removeValue(forKey: id)?.cancel()

        guard let request = pending.first(where: { $0.id == id }) else {
            continuation.resume(returning: ApprovalDecision(
                allow: allow, reason: reason ?? "", remember: false
            ))
            return
        }

        pending.removeAll { $0.id == id }
        questionProgress.removeValue(forKey: id)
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

extension Array {
    /// 安全取下标（越界返回 nil，而不是崩）。
    fileprivate func safe(_ index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
