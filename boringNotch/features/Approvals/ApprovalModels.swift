//
//  ApprovalModels.swift
//  Islet · AI 审批
//
//  AI 编码工具（ZCode / Claude Code / Codex / Gemini CLI）要执行敏感操作时，
//  把权限弹窗委托到岛上：本地 hook → 本地 socket → 岛上卡片 → 用户点允许/拒绝 → 回传 hook。
//
//  这里只描述「协议与本机现状」，不替用户改任何工具的配置文件：
//  设置页负责告知（装没装 / 能不能直接用 / 要不要配 hook），配置片段由用户自己粘贴。
//

import Foundation

/// 本地审批服务收到的一次请求。
struct ApprovalRequest: Identifiable, Equatable {
    let id: String
    /// 哪个工具发起（ZCode / Claude Code / Codex / Gemini CLI）
    let agent: String
    /// 工作目录（按项目记忆「总是允许」的键）
    let project: String
    /// 工具名（Bash / Write / Edit …）
    let tool: String
    /// 一行摘要（Bash 命令 / 文件路径 / 搜索词）
    let detail: String
    let risk: String?
    let receivedAt: Date
    /// 超时时间点：到点自动拒绝（安全侧默认）
    let deadline: Date

    /// 项目名（路径最后一段），卡片上比全路径好读
    var projectName: String {
        let name = URL(fileURLWithPath: project).lastPathComponent
        return name.isEmpty ? project : name
    }

    var remainingSeconds: Int {
        max(0, Int(ceil(deadline.timeIntervalSinceNow)))
    }
}

/// 回给 hook 的结论。
struct ApprovalDecision {
    let allow: Bool
    let reason: String
    let remember: Bool
}

/// hook 脚本 POST 上来的 JSON。字段可缺省——不同 harness 的事件结构不完全一样。
struct ApprovalPayload: Codable {
    var id: String?
    var agent: String?
    var session: String?
    var project: String?
    var tool: String?
    var detail: String?
    var risk: String?

    init(
        id: String? = nil,
        agent: String? = nil,
        session: String? = nil,
        project: String? = nil,
        tool: String? = nil,
        detail: String? = nil,
        risk: String? = nil
    ) {
        self.id = id
        self.agent = agent
        self.session = session
        self.project = project
        self.tool = tool
        self.detail = detail
        self.risk = risk
    }
}

/// 本地服务与脚本的固定路径。
enum ApprovalPaths {
    static var root: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".islet", isDirectory: true)
    }

    static var discovery: URL {
        root.appendingPathComponent("approval.json")
    }

    static var hookScript: URL {
        root.appendingPathComponent("bin/islet-hook")
    }

    static var zcodeConfig: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".zcode/cli/config.json")
    }

    static var claudeSettings: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude/settings.json")
    }

    static var codexHooks: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".codex/hooks.json")
    }

    static var geminiSettings: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".gemini/settings.json")
    }
}

// MARK: - 主流 AI 编码工具

/// 接入的主流 AI 编码工具。设置页会扫描本机安装情况并按工具显示不同状态。
enum ApprovalAgent: String, CaseIterable, Identifiable {
    case zcode
    case claude
    case codex
    case gemini

    var id: String { rawValue }

    /// 展示名（专有名词，不做本地化）
    var displayName: String {
        switch self {
        case .zcode: return "ZCode"
        case .claude: return "Claude Code"
        case .codex: return "Codex CLI"
        case .gemini: return "Gemini CLI"
        }
    }

    /// hook 脚本的格式参数（脚本按它输出对应 harness 的决定 JSON）
    var scriptFormat: String { rawValue }

    var icon: String {
        switch self {
        case .zcode: return "sparkles"
        case .claude: return "chevron.left.forwardslash.chevron.right"
        case .codex: return "terminal"
        case .gemini: return "diamond"
        }
    }

    /// 审批通道的能力等级。
    ///
    /// - `.full`：hook 能返回 allow/deny，**代替**工具自己的授权提示（ZCode / Claude Code / Codex）
    /// - `.veto`：hook 只能否决，工具自己的授权提示仍会出现在原处（Gemini CLI）
    /// - `.none`：没有可用的 hook 通道
    enum Capability {
        case full
        case veto
        case none
    }

    var capability: Capability {
        switch self {
        case .zcode, .claude, .codex: return .full
        case .gemini: return .veto
        }
    }

    /// 该工具用来拦工具调用的 hook 事件名。
    var hookEvent: String {
        switch self {
        case .zcode, .claude: return "PreToolUse"
        case .codex: return "PermissionRequest"
        case .gemini: return "BeforeTool"
        }
    }

    /// 配置文件里那段 hook 的路径（用户自己粘贴片段用）。
    var configPath: String {
        switch self {
        case .zcode: return "~/.zcode/cli/config.json"
        case .claude: return "~/.claude/settings.json"
        case .codex: return "~/.codex/hooks.json"
        case .gemini: return "~/.gemini/settings.json"
        }
    }

    /// hook 匹配的工具名（只拦写操作和执行命令，读操作不打扰）。
    var matcher: String {
        switch self {
        case .zcode, .claude:
            return "Bash|Write|Edit|MultiEdit|NotebookEdit|ApplyPatch"
        case .codex:
            return "Bash|apply_patch|Write|Edit"
        case .gemini:
            return "run_shell_command|write_file|replace"
        }
    }

    /// 贴完配置片段之后，用户还得做的一步（没有就是 nil）。
    ///
    /// - Codex：配置里的 hook 默认是「未信任」的，Codex 启动时会弹一次
    ///   hook 审阅确认；不点信任，handler 直接被跳过（Islet 收不到请求）。
    /// - Gemini：hook 只在「已信任的文件夹」里生效，未信任的目录会直接禁用。
    var extraStep: (title: String, detail: String)? {
        switch self {
        case .codex:
            return (
                "One more step: trust the hook",
                "Codex treats config hooks as untrusted until you confirm them. On the next Codex start, choose Trust all and continue in the hook review prompt — until then Codex skips the hook entirely."
            )
        case .gemini:
            return (
                "One more step: trust the folder",
                "Gemini CLI only runs hooks in folders you have trusted. Run /permissions in the project and raise its trust level, otherwise the hook is skipped."
            )
        case .zcode, .claude:
            return nil
        }
    }
}

/// 一个工具在本机的检测结果。
struct AgentDetection: Identifiable {
    let agent: ApprovalAgent
    /// 检测到工具本身（命令程序或它的配置目录）
    let installed: Bool
    /// 命令行程序能直接调用
    let cliAvailable: Bool
    /// hook 已经接上（配置文件里已指向 Islet 的脚本）
    let connected: Bool

    var id: String { agent.rawValue }
}

/// 安装检测：GUI App 拿不到用户 shell 的 PATH（通常只有 /usr/bin:/bin），
/// 所以「常见目录直查 + 登录 shell 补一刀」两步走。
enum AgentDetector {
    private static let agentBinNames: [ApprovalAgent: String] = [
        .claude: "claude",
        .codex: "codex",
        .gemini: "gemini",
    ]

    static func detectAll() -> [AgentDetection] {
        ApprovalAgent.allCases.map { agent in
            AgentDetection(
                agent: agent,
                installed: isInstalled(agent),
                cliAvailable: cliAvailable(agent),
                connected: ApprovalHookBridge.isConnected(agent)
            )
        }
    }

    static func isInstalled(_ agent: ApprovalAgent) -> Bool {
        let home = FileManager.default.homeDirectoryForCurrentUser.path

        switch agent {
        case .zcode:
            // 本机跑着 Islet 就等于有 ZCode；目录/应用双保险
            return FileManager.default.fileExists(atPath: home + "/.zcode")
                || FileManager.default.fileExists(atPath: "/Applications/ZCode.app")
        case .claude:
            if cliAvailable(agent) { return true }
            // 二进制不在常见目录时，配置目录存在也算用过（CLI 可能装在自定义 PATH）
            return FileManager.default.fileExists(atPath: home + "/.claude")
        case .codex:
            if cliAvailable(agent) { return true }
            return FileManager.default.fileExists(atPath: home + "/.codex")
        case .gemini:
            if cliAvailable(agent) { return true }
            return FileManager.default.fileExists(atPath: home + "/.gemini")
        }
    }

    /// 命令行程序能不能直接跑起来。
    static func cliAvailable(_ agent: ApprovalAgent) -> Bool {
        switch agent {
        case .zcode:
            // ZCode 是 GUI 应用，自带 CLI 在包内
            return FileManager.default.fileExists(
                atPath: "/Applications/ZCode.app/Contents/Resources/glm/zcode.cjs")
        case .claude, .codex, .gemini:
            guard let name = agentBinNames[agent] else { return false }
            return binLocation(name) != nil
        }
    }

    /// 在主流安装目录里找命令（nvm 的多版本目录用 glob 展开）。
    private static func binLocation(_ name: String) -> String? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        var dirs = [
            "/opt/homebrew/bin",
            "/usr/local/bin",
            home + "/.local/bin",
            home + "/bin",
            home + "/.volta/bin",
            home + "/.npm-global/bin",
            home + "/.claude/local",
        ]
        // nvm：所有已装版本的全局 bin
        let nvmRoot = home + "/.nvm/versions/node"
        if let versions = try? FileManager.default.contentsOfDirectory(atPath: nvmRoot) {
            dirs += versions.map { nvmRoot + "/" + $0 + "/bin" }
        }
        for dir in dirs {
            let candidate = dir + "/" + name
            if FileManager.default.isExecutableFile(atPath: candidate) {
                return candidate
            }
        }
        return nil
    }
}
