//
//  ApprovalHookBridge.swift
//  Islet · AI 审批
//
//  桥接层只做两件事：
//
//  1. 把 hook 脚本写进 ~/.islet/bin/islet-hook（自己的目录，无害、幂等）。
//  2. **只读**各工具的配置文件，判断「hook 有没有接上」，并生成用户可以
//     自己粘贴的配置片段。
//
//  这里刻意**不写**任何第三方工具的配置文件——设置页只做告知，
//  改不改 ~/.zcode、~/.claude、~/.codex、~/.gemini 由用户自己决定。
//

import Foundation

enum ApprovalHookBridge {
    /// harness 端 hook 超时（秒/毫秒按各家单位）：比 Islet 的 45s 决定窗
    /// 多 10s，保证脚本总能拿到明确答复而不是被 harness 先掐断。
    static let zcodeHookTimeoutMs = 55_000
    static let shellHookTimeoutSec = 55
    static let geminiHookTimeoutMs = 55_000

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
        case .gemini:
            return entries(in: ApprovalPaths.geminiSettings, event: "BeforeTool")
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
        case .claude, .codex, .gemini:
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
        case .claude:
            // Claude Code 的 timeout 单位是秒
            handler = [
                "type": "command",
                "command": command,
                "timeout": shellHookTimeoutSec,
            ]
        case .codex:
            // Codex 的 timeout 单位也是秒
            handler = [
                "type": "command",
                "command": command,
                "timeout": shellHookTimeoutSec,
            ]
        case .gemini:
            // Gemini CLI 的 timeout 单位是毫秒
            handler = [
                "type": "command",
                "command": command,
                "timeout": geminiHookTimeoutMs,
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
    // - 第一个参数决定输出格式：zcode / claude / codex / gemini
    //   · zcode → PreToolUse（ZCode 与 Claude Code 同款）：
    //       {"hookSpecificOutput":{"hookEventName":"PreToolUse",
    //        "permissionDecision":"allow"|"deny","permissionDecisionReason":"…"}}
    //   · claude → PreToolUse（同上；但 Claude Code 的 deny 必须带 reason）
    //   · codex → PermissionRequest：
    //       {"hookSpecificOutput":{"hookEventName":"PermissionRequest",
    //        "decision":{"behavior":"allow"|"deny","message":"…"}}}
    //   · gemini → BeforeTool（顶层字段，没有 hookSpecificOutput）：
    //       {"decision":"allow"} 或 {"decision":"deny","reason":"…"}
    // - 读 stdin 的 hook JSON → 汇总成一行摘要 → POST 到 Islet
    // - 只读命令直接放行，不打扰用户（各家工具都会对每次工具调用触发 hook）
    // - Islet 不在 / 没开 / 任何异常：**什么都不输出、exit 0**，
    //   harness 自然回落到它自己的授权提示（fail-open 到原生流程，
    //   不是 fail-open 到放行）
    private static let script = #"""
#!/usr/bin/env python3
"""Islet ← AI coding agent hook bridge (ZCode / Claude Code / Codex CLI / Gemini CLI).

Usage: islet-hook [zcode|claude|codex|gemini]

Reads the hook JSON on stdin, asks Islet's local approval service, and prints
the decision in the matching format. If Islet is not running, prints nothing
and exits 0 so the harness falls back to its own permission prompt.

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
    "gemini": "Gemini CLI",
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


def emit(decision, reason):
    """把结论按各家 harness 的格式打印出来。"""
    allow = decision == "allow"

    if FORMAT == "gemini":
        # Gemini CLI：顶层字段，没有 hookSpecificOutput。
        if allow:
            print(json.dumps({"decision": "allow"}))
        else:
            print(json.dumps({
                "decision": "deny",
                "reason": reason or "Denied in Islet",
            }))
        sys.exit(0)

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
    print(json.dumps({
        "hookSpecificOutput": {
            "hookEventName": "PreToolUse",
            "permissionDecision": "allow" if allow else "deny",
            "permissionDecisionReason": reason or "",
        }
    }))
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

    # 只读命令直接放行：让用户只为「有后果」的操作被打扰
    if tool in SHELL_TOOLS and isinstance(tool_input, dict):
        command = str(tool_input.get("command", ""))
        if READ_ONLY_BASH.match(command):
            emit("allow", "Read-only command")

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

    if answer.get("decision") == "allow":
        emit("allow", answer.get("reason") or "Approved in Islet")
    else:
        emit("deny", answer.get("reason") or "Denied in Islet")


if __name__ == "__main__":
    main()
"""#
}
