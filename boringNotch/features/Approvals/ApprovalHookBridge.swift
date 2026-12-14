//
//  ApprovalHookBridge.swift
//  Islet · AI 审批
//
//  桥接层做三件事：
//
//  1. 把 hook 脚本写进 ~/.islet/bin/islet-hook（自己的目录，无害、幂等）。
//  2. **只读**各工具的配置文件，判断「hook 有没有接上」，并生成用户可以
//     自己粘贴的配置片段。
//  3. **一键接入/断开**（2026-12-14 用户拍板加入）：用户在设置页点按钮，
//     Islet 才替他改工具配置——只动 hooks 段里指向 Islet 的条目、写前
//     必备份、写后校验；绝不是 AI 或 App 擅自改（AI 改配置 = AI 给自己
//     发授权）。手动粘贴片段的路径保留，作为不想授权写入时的替代。
//

import Foundation

enum ApprovalHookBridge {
    /// harness 端 hook 超时（秒/毫秒按各家单位）：比 Islet 的 45s 决定窗
    /// 多 10s，保证脚本总能拿到明确答复而不是被 harness 先掐断。
    static let zcodeHookTimeoutMs = 55_000
    static let shellHookTimeoutSec = 55

    static var scriptPath: String { ApprovalPaths.hookScript.path }

    // MARK: 脚本（启动时幂等写，无害：没有 discovery 文件时直接 exit 0）

    static func ensureScript() {
        try? installScript()
    }

    // MARK: 状态（只读检测）

    /// 工具的配置里是否已经指向 Islet 的脚本。
    static func isConnected(_ agent: ApprovalAgent) -> Bool {
        switch agent {
        case .zcode:
            // ZCode 的配置钩子整体有个 enabled 开关，关着就等于没接上。
            guard zcodeHooksEnabled else { return false }
            return entries(in: ApprovalPaths.zcodeConfig, event: "PreToolUse")
                .contains(where: isOurs)
        case .claude:
            return entries(in: ApprovalPaths.claudeSettings, event: "PreToolUse")
                .contains(where: isOurs)
        case .codex:
            return entries(in: ApprovalPaths.codexHooks, event: "PermissionRequest")
                .contains(where: isOurs)
        }
    }

    /// ZCode 的 hooks.enabled（缺省 false：配置钩子默认不开）。
    private static var zcodeHooksEnabled: Bool {
        guard let root = try? readJSON(ApprovalPaths.zcodeConfig),
              let hooks = root["hooks"] as? [String: Any],
              let enabled = hooks["enabled"] as? Bool
        else { return false }
        return enabled
    }

    /// 工具的配置文件里，hook 段落的路径（给用户看的）。
    static func configPath(_ agent: ApprovalAgent) -> String { agent.configPath }

    // MARK: 配置片段（给用户自己粘贴用）

    /// 生成「贴进 <configPath> 就能接上」的 JSON 片段。
    static func configSnippet(_ agent: ApprovalAgent) -> String {
        let command: String
        switch agent {
        case .zcode:
            command = scriptPath
        case .claude, .codex:
            command = "\(scriptPath) \(agent.scriptFormat)"
        }

        let handler: [String: Any]
        switch agent {
        case .zcode:
            // ZCode 的 process 类型走 argv（不经 shell），最稳
            handler = [
                "type": "process",
                "command": command,
                "args": [agent.scriptFormat],
                "timeoutMs": zcodeHookTimeoutMs,
            ]
        case .claude, .codex:
            // Claude Code / Codex 的 timeout 单位是秒
            handler = [
                "type": "command",
                "command": command,
                "timeout": shellHookTimeoutSec,
            ]
        }

        var root: [String: Any] = [:]
        switch agent {
        case .zcode:
            // ZCode 的配置钩子默认关闭，必须显式 enabled。
            root = [
                "hooks": [
                    "enabled": true,
                    "events": [
                        agent.hookEvent: [
                            ["matcher": agent.matcher, "hooks": [handler]]
                        ]
                    ],
                ]
            ]
        default:
            root = [
                "hooks": [
                    agent.hookEvent: [
                        ["matcher": agent.matcher, "hooks": [handler]]
                    ]
                ]
            ]
        }

        guard let data = try? JSONSerialization.data(
            withJSONObject: root,
            options: [.prettyPrinted, .sortedKeys]
        ), let text = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return text
    }

    // MARK: - 一键接入 / 断开（用户在设置页点击触发）

    enum HookConfigError: Error {
        /// 配置文件存在但不是合法 JSON 对象——绝不能把它覆盖掉
        case existingConfigUnreadable
    }

    /// 接入：把 Islet 的 hook 条目写进工具配置（幂等，重复点不会叠多条）。
    static func connect(_ agent: ApprovalAgent) throws {
        try setConnected(true, agent: agent, configFile: configURL(agent))
    }

    /// 断开：只摘除指向 Islet 脚本的条目，其他 hook 一概不动。
    static func disconnect(_ agent: ApprovalAgent) throws {
        try setConnected(false, agent: agent, configFile: configURL(agent))
    }

    private static func configURL(_ agent: ApprovalAgent) -> URL {
        switch agent {
        case .zcode: return ApprovalPaths.zcodeConfig
        case .claude: return ApprovalPaths.claudeSettings
        case .codex: return ApprovalPaths.codexHooks
        }
    }

    /// 核心写入。边界（用户拍板的产品行为）：
    /// - 只增删「指向 Islet 脚本」的条目，hooks 里的其他条目与其他顶层键
    ///   （mcpServers、API key 等）原样保留；
    /// - 每次写入前先把原文件备份成 `<名字>.islet-backup-<时间戳>.json`；
    /// - 序列化后先回读校验再落盘；配置已损坏（非 JSON）时直接抛错不覆盖。
    static func setConnected(_ connected: Bool, agent: ApprovalAgent, configFile: URL) throws {
        let fm = FileManager.default
        var root: [String: Any] = [:]
        if fm.fileExists(atPath: configFile.path) {
            let data = try Data(contentsOf: configFile)
            guard let parsed = try? JSONSerialization.jsonObject(with: data),
                  let object = parsed as? [String: Any]
            else { throw HookConfigError.existingConfigUnreadable }
            root = object
        }

        var hooks = root["hooks"] as? [String: Any] ?? [:]
        let event = agent.hookEvent

        switch agent {
        case .zcode:
            // ZCode 布局：hooks.enabled（整体开关）+ hooks.events.<事件>
            if connected { hooks["enabled"] = true }
            var events = hooks["events"] as? [String: Any] ?? [:]
            var list = events[event] as? [[String: Any]] ?? []
            list = list.filter { !isOurs($0) }
            if connected {
                list.append(matcherEntry(agent))
                events[event] = list
            } else if list.isEmpty {
                events.removeValue(forKey: event)
            } else {
                events[event] = list
            }
            if events.isEmpty {
                hooks.removeValue(forKey: "events")
            } else {
                hooks["events"] = events
            }
        case .claude, .codex:
            // Claude / Codex 布局：hooks.<事件>
            var list = hooks[event] as? [[String: Any]] ?? []
            list = list.filter { !isOurs($0) }
            if connected {
                list.append(matcherEntry(agent))
                hooks[event] = list
            } else if list.isEmpty {
                hooks.removeValue(forKey: event)
            } else {
                hooks[event] = list
            }
            if hooks.isEmpty { root.removeValue(forKey: "hooks") }
        }
        if !hooks.isEmpty || agent == .zcode { root["hooks"] = hooks }

        // 序列化 → 回读校验 → 原子落盘（写坏了宁可抛错，不留半个文件）
        let data = try JSONSerialization.data(
            withJSONObject: root,
            options: [.prettyPrinted, .sortedKeys]
        )
        guard (try? JSONSerialization.jsonObject(with: data)) != nil else {
            throw HookConfigError.existingConfigUnreadable
        }

        try fm.createDirectory(
            at: configFile.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        if fm.fileExists(atPath: configFile.path) {
            let stamp = Self.backupFormatter.string(from: Date())
            let backupURL = configFile.deletingPathExtension()
                .appendingPathExtension("islet-backup-\(stamp)")
                .appendingPathExtension(configFile.pathExtension)
            try? fm.removeItem(at: backupURL) // 同秒重试不至 copy 失败
            try fm.copyItem(at: configFile, to: backupURL)
        }
        try data.write(to: configFile, options: .atomic)
    }

    /// 我们的 hook 条目（与 configSnippet 生成的片段同源，别让两处分叉）。
    private static func matcherEntry(_ agent: ApprovalAgent) -> [String: Any] {
        let handler: [String: Any]
        switch agent {
        case .zcode:
            // ZCode 的 process 类型走 argv（不经 shell），最稳
            handler = [
                "type": "process",
                "command": scriptPath,
                "args": [agent.scriptFormat],
                "timeoutMs": zcodeHookTimeoutMs,
            ]
        case .claude, .codex:
            // Claude Code / Codex 的 timeout 单位是秒
            handler = [
                "type": "command",
                "command": "\(scriptPath) \(agent.scriptFormat)",
                "timeout": shellHookTimeoutSec,
            ]
        }
        return ["matcher": agent.matcher, "hooks": [handler]]
    }

    private static let backupFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter
    }()

    // MARK: - 读取工具配置

    /// 取某个事件下的 hook 段落。
    ///
    /// 两种布局都要认：
    /// - ZCode：`hooks.events.PreToolUse`（还多一层 `enabled` 开关）
    /// - Claude / Codex / Gemini：`hooks.PreToolUse`
    private static func entries(in url: URL, event: String) -> [[String: Any]] {
        guard let root = try? readJSON(url),
              let hooks = root["hooks"] as? [String: Any]
        else { return [] }

        if let list = hooks[event] as? [[String: Any]] {
            return list
        }
        // ZCode 的嵌套布局
        if let events = hooks["events"] as? [String: Any],
           let list = events[event] as? [[String: Any]] {
            return list
        }
        return []
    }

    /// 是不是「我们那条」——命令指向 Islet 的脚本。
    private static func isOurs(_ entry: [String: Any]) -> Bool {
        (entry["hooks"] as? [[String: Any]])?.contains { hook in
            guard let command = hook["command"] as? String else { return false }
            return command.hasPrefix(scriptPath)
        } ?? false
    }

    private static func readJSON(_ url: URL) throws -> [String: Any] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [:] }
        let data = try Data(contentsOf: url)
        return (try JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }

    // MARK: 脚本

    private static func installScript() throws {
        let url = ApprovalPaths.hookScript
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        try script.write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o755],
            ofItemAtPath: url.path
        )
    }

    // MARK: 脚本正文
    //
    // - 第一个参数决定输出格式：zcode / claude / codex
    //   · zcode → PreToolUse（ZCode 与 Claude Code 同款）：
    //       {"hookSpecificOutput":{"hookEventName":"PreToolUse",
    //        "permissionDecision":"allow"|"deny","permissionDecisionReason":"…"}}
    //   · claude → PreToolUse（同上；但 Claude Code 的 deny 必须带 reason）
    //   · codex → PermissionRequest：
    //       {"hookSpecificOutput":{"hookEventName":"PermissionRequest",
    //        "decision":{"behavior":"allow"|"deny","message":"…"}}}
    // - **提问场景**（AskUserQuestion）：脚本把题目和选项送去岛上，用户选完
    //   再把答案通过 `updatedInput` 写回工具入参（ZCode / Claude Code 都支持）。
    // - 读 stdin 的 hook JSON → 汇总成一行摘要 → POST 到 Islet
    // - 只读命令直接放行，不打扰用户（各家工具都会对每次工具调用触发 hook）
    // - **完全访问/自治模式不拦截**：ZCode 源码核实，yolo/guarded 模式下
    //   权限服务本来就直接 allow；hook 在 PreToolUse 抢先 allow/deny 等于
    //   在用户放权后又卡一层（用户反馈「太鸡肋」）。事件带 mode=yolo/
    //   guarded（Claude 的 bypassPermissions 同义）→ 脚本不输出、exit 0，
    //   决定权交还工具原生流程。提问不受影响（答案必须人给）。
    // - Islet 不在 / 没开 / 任何异常：**什么都不输出、exit 0**，
    //   harness 自然回落到它自己的授权提示（fail-open 到原生流程，
    //   不是 fail-open 到放行）
    private static let script = #"""
#!/usr/bin/env python3
"""Islet ← AI coding agent hook bridge (ZCode / Claude Code / Codex CLI).

Usage: islet-hook [zcode|claude|codex]

Reads the hook JSON on stdin, asks Islet's local approval service, and prints
the decision in the matching format. If Islet is not running, prints nothing
and exits 0 so the harness falls back to its own permission prompt.

Also handles AskUserQuestion: the questions go to the island, and the chosen
answers are written back into the tool input via `updatedInput`.

Local only: 127.0.0.1 + token from ~/.islet/approval.json (0600).
"""

import json
import os
import re
import socket
import sys

DISCOVERY = os.path.expanduser("~/.islet/approval.json")
TIMEOUT = 50
FORMAT = (sys.argv[1] if len(sys.argv) > 1 else "zcode").lower()

AGENT_NAMES = {
    "zcode": "ZCode",
    "claude": "Claude Code",
    "codex": "Codex CLI",
}

# 每次工具调用都会触发 hook，纯只读命令不该打扰用户：直接放行。
# 只读 Bash 直接放行；写文件类工具由 matcher 兜住，全部送审批。
READ_ONLY_BASH = re.compile(
    r"^\s*("
    r"ls|pwd|cat|head|tail|grep|rg|find|fd|which|whoami|id|date|echo|printf|"
    r"wc|du|df|file|stat|env|printenv|uname|sw_vers|"
    r"git (status|log|diff|show|branch|remote|tag|stash list)|"
    r"node (-v|--version)|npm (ls|list|view|run|test)|"
    r"python3? (-V|--version)|pip3? (list|show)|swift (--version)|swiftc (--version)|"
    r"xcodebuild (-version|-list)|plutil (-lint)|defaults (read|find)"
    r")\b"
)

SHELL_TOOLS = ("Bash", "run_shell_command", "shell", "BashOutput")
QUESTION_TOOLS = ("AskUserQuestion", "ask_user", "request_user_input")


def summarize(tool, tool_input):
    if not isinstance(tool_input, dict):
        return str(tool_input)[:400]
    for key in ("command", "cmd", "script"):
        if key in tool_input:
            return str(tool_input[key])[:400]
    for key in ("file_path", "path", "notebook_path", "url", "query", "pattern"):
        if key in tool_input:
            return str(tool_input[key])[:400]
    return json.dumps(tool_input, ensure_ascii=False)[:400]


def extract_questions(tool_input):
    """把工具入参里的选择题拆成统一结构（题目 + 选项 + 能否多选）。

    ZCode / Claude Code 的 AskUserQuestion：
        questions: [{question, header, options: [{label, description?, value?}], multiSelect}]
    返回 (原始 questions 数组, 归一化后的列表)。原始数组要原样回填给工具。
    """
    if not isinstance(tool_input, dict):
        return ([], [])
    raw = tool_input.get("questions")
    if not isinstance(raw, list) or not raw:
        return ([], [])

    normalized = []
    for item in raw:
        if not isinstance(item, dict):
            continue
        question = str(item.get("question") or item.get("prompt") or "")
        if not question:
            continue
        options = []
        for option in item.get("options") or []:
            if not isinstance(option, dict):
                continue
            label = str(option.get("label") or option.get("value") or "")
            if not label:
                continue
            options.append({
                "value": str(option.get("value") or label),
                "label": label,
                "description": str(option.get("description")) if option.get("description") else None,
            })
        if not options:
            continue
        normalized.append({
            "question": question,
            "header": str(item.get("header")) if item.get("header") else None,
            "options": options,
            "multiSelect": bool(item.get("multiSelect")),
        })
    return (raw, normalized)


def emit(decision, reason, updated_input=None):
    """把结论按各家 harness 的格式打印出来。"""
    allow = decision == "allow"

    if FORMAT == "codex":
        # Codex CLI：PermissionRequest 事件，decision.behavior = allow / deny。
        # deny 必须带 message（Codex 侧没有 message 会自己兜一句，
        # 但我们自己给更清楚）。
        payload = {
            "hookSpecificOutput": {
                "hookEventName": "PermissionRequest",
                "decision": {
                    "behavior": "allow" if allow else "deny",
                },
            }
        }
        if not allow:
            payload["hookSpecificOutput"]["decision"]["message"] = (
                reason or "Denied in Islet"
            )
        print(json.dumps(payload))
        sys.exit(0)

    # ZCode / Claude Code：PreToolUse，permissionDecision = allow / deny。
    # Claude Code 规定 deny 必须带 reason；ZCode 允许空串。
    payload = {
        "hookSpecificOutput": {
            "hookEventName": "PreToolUse",
            "permissionDecision": "allow" if allow else "deny",
            "permissionDecisionReason": reason or "",
        }
    }
    if updated_input is not None:
        # 提问场景：把答案写回工具入参，工具就不会再弹自己的选择框。
        payload["hookSpecificOutput"]["updatedInput"] = updated_input
    print(json.dumps(payload))
    sys.exit(0)


def main():
    raw = sys.stdin.read()
    try:
        event = json.loads(raw) if raw.strip() else {}
    except Exception:
        event = {}
    if not isinstance(event, dict):
        event = {}

    tool = str(event.get("tool_name") or event.get("toolName") or "Tool")
    tool_input = event.get("tool_input") or event.get("toolInput") or {}

    # 完全访问 / 自治模式不表态：交给工具自己的权限层。
    # ZCode 源码核实（zcode.cjs checkPermission）：mode=yolo/guarded 时
    # 权限服务直接 allow（"Yolo mode bypasses permission prompts"）。
    # 而 PreToolUse hook 的 allow/deny 先于这套流程生效——在用户明确
    # 放权的模式里再卡一层审批，就是「完全访问还被拦」的根源。
    # 这里读到 yolo/guarded 就什么都不输出、exit 0，回落原生流程。
    # 提问（AskUserQuestion）不受此影响：答案必须人给，照常上岛。
    mode = str(
        event.get("mode")
        or event.get("permission_mode")
        or event.get("permissionMode")
        or ""
    ).strip().lower()
    if tool not in QUESTION_TOOLS and mode in ("yolo", "guarded", "bypasspermissions"):
        sys.exit(0)

    # 只读命令直接放行：让用户只为「有后果」的操作被打扰
    if tool in SHELL_TOOLS and isinstance(tool_input, dict):
        command = str(tool_input.get("command", ""))
        if READ_ONLY_BASH.match(command):
            emit("allow", "Read-only command")

    raw_questions = []
    questions = []
    if tool in QUESTION_TOOLS:
        (raw_questions, questions) = extract_questions(tool_input)

    try:
        with open(DISCOVERY, "r", encoding="utf-8") as handle:
            discovery = json.load(handle)
        port = int(discovery["port"])
        token = str(discovery["token"])
    except Exception:
        # Islet 没运行：不干预，交给工具自己的授权提示
        sys.exit(0)

    payload = {
        "id": str(
            event.get("tool_use_id")
            or event.get("toolUseId")
            or event.get("tool_call_id")
            or ""
        ),
        "agent": AGENT_NAMES.get(FORMAT, FORMAT),
        "session": str(event.get("session_id") or event.get("sessionId") or ""),
        "project": str(
            event.get("cwd")
            or os.environ.get("ZCODE_PROJECT_DIR")
            or os.environ.get("CLAUDE_PROJECT_DIR")
            or ""
        ),
        "tool": tool,
        "detail": summarize(tool, tool_input),
        "risk": str(event.get("riskLevel") or event.get("risk_level") or ""),
    }
    if questions:
        payload["questions"] = questions

    body = json.dumps(payload, ensure_ascii=False).encode("utf-8")
    request = (
        "POST /v1/approval HTTP/1.1\r\n"
        "Host: 127.0.0.1\r\n"
        "Content-Type: application/json\r\n"
        "X-Islet-Token: {}\r\n"
        "Content-Length: {}\r\n"
        "Connection: close\r\n\r\n"
    ).format(token, len(body)).encode("utf-8") + body

    try:
        sock = socket.create_connection(("127.0.0.1", port), timeout=TIMEOUT)
        sock.sendall(request)
        chunks = []
        while True:
            chunk = sock.recv(65536)
            if not chunk:
                break
            chunks.append(chunk)
        sock.close()
    except Exception:
        # 服务没响应：回落到工具自己的授权提示
        sys.exit(0)

    data = b"".join(chunks)
    head, _, response_body = data.partition(b"\r\n\r\n")
    if b" 200 " not in head.split(b"\r\n", 1)[0]:
        sys.exit(0)

    try:
        answer = json.loads(response_body.decode("utf-8"))
    except Exception:
        sys.exit(0)

    if answer.get("decision") != "allow":
        emit("deny", answer.get("reason") or "Denied in Islet")

    # 提问场景：把答案写回工具入参
    if questions:
        answers = answer.get("answers")
        if not isinstance(answers, dict) or not answers:
            # 没答案（超时/拒答）：当成拒绝，别让工具拿着空答案去执行。
            emit("deny", answer.get("reason") or "No answer given in Islet")
        updated = {"questions": raw_questions, "answers": answers}
        emit("allow", answer.get("reason") or "Answered in Islet", updated)

    emit("allow", answer.get("reason") or "Approved in Islet")


if __name__ == "__main__":
    main()
"""#
}
