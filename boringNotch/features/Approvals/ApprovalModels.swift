//
//  ApprovalModels.swift
//  Islet · AI 审批
//
//  AI 编码工具（ZCode / Claude Code / Codex CLI）要执行敏感操作时，
//  把权限弹窗委托到岛上：本地 hook → 本地 socket → 岛上卡片 → 用户点允许/拒绝 → 回传 hook。
//
//  同一条链路还承接「AI 反过来问用户问题」：AskUserQuestion 的选择题
//  （单选/多选）也搬到岛上答，答案通过 hook 的 updatedInput 写回工具入参。
//
//  这里只描述「协议与本机现状」，不替用户改任何工具的配置文件：
//  设置页负责告知（装没装 / 能不能直接用 / 要不要配 hook），配置片段由用户自己粘贴。
//

import Foundation

/// 本地审批服务收到的一次请求。
struct ApprovalRequest: Identifiable, Equatable {
    let id: String
    /// 哪个工具发起（ZCode / Claude Code / Codex CLI）
    let agent: String
    /// 工作目录（按项目记忆「总是允许」的键）
    let project: String
    /// 工具名（Bash / Write / Edit / AskUserQuestion …）
    let tool: String
    /// 一行摘要（Bash 命令 / 文件路径 / 搜索词）
    let detail: String
    let risk: String?
    /// 发起方会话标识（同一工具开多个会话时，用来在卡上区分是谁在问）
    var session: String? = nil
    let receivedAt: Date
    /// 超时时间点：到点自动拒绝（安全侧默认）
    let deadline: Date
    /// 非空 = 这是「提问」而不是「要授权」：带题目与选项，让用户选完再回填
    let questions: [ApprovalQuestion]?

    /// 项目名（路径最后一段），卡片上比全路径好读
    var projectName: String {
        let name = URL(fileURLWithPath: project).lastPathComponent
        return name.isEmpty ? project : name
    }

    /// 会话短标识（取 id 尾 4 位），多会话并发时放在卡上区分
    var sessionTag: String? {
        guard let session, !session.isEmpty else { return nil }
        let trimmed = session.hasPrefix("sess_") ? String(session.dropFirst(5)) : session
        return String(trimmed.suffix(4))
    }

    var remainingSeconds: Int {
        max(0, Int(ceil(deadline.timeIntervalSinceNow)))
    }

    var isQuestion: Bool { !(questions?.isEmpty ?? true) }
}

/// 一次提问里的一个选项。
struct ApprovalOption: Codable, Equatable, Identifiable {
    /// 选项标识（ZCode / Claude 的选项只有 label，value 直接用 label）
    let value: String
    let label: String
    let description: String?

    var id: String { value }
}

/// 一次提问（一题多选，或多题各自选）。
struct ApprovalQuestion: Codable, Equatable, Identifiable {
    /// 题干（同时用作 answers 字典的键）
    let question: String
    /// 短标签（题目上方的小 chip）
    let header: String?
    let options: [ApprovalOption]
    /// 能不能多选
    let multiSelect: Bool

    var id: String { question }
}

/// 提问的进度：现在第几题、每题选了什么、可以自由输入什么。
struct ApprovalQuestionProgress: Equatable {
    let requestId: String
    var questionIndex: Int = 0
    /// 题号 → 选中的选项 value
    var selections: [Int: Set<String>] = [:]
    /// 题号 → 「其他」里手打的文字（AskUserQuestion 的自动 Other 项）
    var texts: [Int: String] = [:]

    func selected(in index: Int) -> Set<String> { selections[index] ?? [] }
    func text(in index: Int) -> String { texts[index] ?? "" }
}

/// 回给 hook 的结论。
struct ApprovalDecision {
    let allow: Bool
    let reason: String
    let remember: Bool
    /// 提问场景：题号 → 选中的标签（多选用 ", " 连起来，与 Claude Code / ZCode 一致）
    var answers: [String: String]? = nil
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
    /// 提问时带上：题目 + 选项
    var questions: [ApprovalQuestion]?

    init(
        id: String? = nil,
        agent: String? = nil,
        session: String? = nil,
        project: String? = nil,
        tool: String? = nil,
        detail: String? = nil,
        risk: String? = nil,
        questions: [ApprovalQuestion]? = nil
    ) {
        self.id = id
        self.agent = agent
        self.session = session
        self.project = project
        self.tool = tool
        self.detail = detail
        self.risk = risk
        self.questions = questions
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
}

// MARK: - 主流 AI 编码工具

/// 接入的主流 AI 编码工具。设置页会扫描本机安装情况并按工具显示不同状态。
///
/// 收录标准：**hook 能把结论带回岛上才算数**。
/// Gemini CLI 的 `BeforeTool` 只能否决、放不了行（它的 `allow` 不映射成权限，
/// 终端照样弹窗），接进来等于摆设——按「不支持就不放进来」已移出本列表。
enum ApprovalAgent: String, CaseIterable, Identifiable {
    case zcode
    case claude
    case codex

    var id: String { rawValue }

    /// 展示名（专有名词，不做本地化）
    var displayName: String {
        switch self {
        case .zcode: return "ZCode"
        case .claude: return "Claude Code"
        case .codex: return "Codex CLI"
        }
    }

    /// hook 脚本的格式参数（脚本按它输出对应 harness 的决定 JSON）
    var scriptFormat: String { rawValue }

    var icon: String {
        switch self {
        case .zcode: return "sparkles"
        case .claude: return "chevron.left.forwardslash.chevron.right"
        case .codex: return "terminal"
        }
    }

    /// 该工具用来拦工具调用的 hook 事件名。
    var hookEvent: String {
        switch self {
        case .zcode, .claude: return "PreToolUse"
        case .codex: return "PermissionRequest"
        }
    }

    /// 配置文件里那段 hook 的路径（用户自己粘贴片段用）。
    var configPath: String {
        switch self {
        case .zcode: return "~/.zcode/cli/config.json"
        case .claude: return "~/.claude/settings.json"
        case .codex: return "~/.codex/hooks.json"
        }
    }

    /// hook 匹配的工具名（只拦写操作、执行命令和提问，读操作不打扰）。
    var matcher: String {
        switch self {
        case .zcode, .claude:
            return "Bash|Write|Edit|MultiEdit|NotebookEdit|ApplyPatch|AskUserQuestion"
        case .codex:
            return "Bash|apply_patch|Write|Edit"
        }
    }

    /// 能不能把「向用户提问」（单选/多选）也搬到岛上回答。
    ///
    /// - ZCode / Claude Code：有 `AskUserQuestion` 工具，且 `PreToolUse` 的
    ///   `updatedInput` 能把答案写回工具入参 → 弹窗可以被岛接管。
    /// - Codex：答案走 app-server 的 `item/tool/requestUserInput` RPC，
    ///   **不在 hook 体系内** → hook 只能看见问题，代答不了。
    var supportsQuestions: Bool {
        switch self {
        case .zcode, .claude: return true
        case .codex: return false
        }
    }

    /// 贴完配置片段之后，用户还得做的一步（没有就是 nil）。
    ///
    /// - Codex：配置里的 hook 默认是「未信任」的，Codex 启动时会弹一次
    ///   hook 审阅确认；不点信任，handler 直接被跳过（Islet 收不到请求）。
    var extraStep: (title: String, detail: String)? {
        switch self {
        case .codex:
            return (
                "One more step: trust the hook",
                "Codex treats config hooks as untrusted until you confirm them. On the next Codex start, choose Trust all and continue in the hook review prompt — until then Codex skips the hook entirely."
            )
        case .zcode, .claude:
            return nil
        }
    }
}

/// 一个工具在本机的检测结果。
struct AgentDetection: Identifiable {
    let agent: ApprovalAgent
    /// 工具本身在不在（命令程序能跑，或 GUI 应用在）
    let installed: Bool
    /// 命令行程序能直接调用
    let cliAvailable: Bool
    /// hook 已经接上（配置文件里已指向 Islet 的脚本）
    let connected: Bool
    /// 工具没装，但留下了配置目录（残迹，不能当成「装过」）
    let leftoverConfig: Bool

    var id: String { agent.rawValue }
}

/// 安装检测：GUI App 拿不到用户 shell 的 PATH（通常只有 /usr/bin:/bin），
/// 所以「常见目录直查」这一条路。
enum AgentDetector {
    private static let agentBinNames: [ApprovalAgent: String] = [
        .claude: "claude",
        .codex: "codex",
    ]

    static func detectAll() -> [AgentDetection] {
        ApprovalAgent.allCases.map { agent in
            AgentDetection(
                agent: agent,
                installed: isInstalled(agent),
                cliAvailable: cliAvailable(agent),
                connected: ApprovalHookBridge.isConnected(agent),
                leftoverConfig: hasLeftoverConfig(agent)
            )
        }
    }

    /// 工具本身在不在。**配置目录不算数**——`~/.claude` 这种空壳目录
    /// 常常是别的工具留下的，不能因此说「装过」。
    static func isInstalled(_ agent: ApprovalAgent) -> Bool {
        switch agent {
        case .zcode:
            // ZCode 是 GUI 应用，自带 CLI 在包内
            return FileManager.default.fileExists(
                atPath: "/Applications/ZCode.app/Contents/Resources/glm/zcode.cjs")
                || FileManager.default.fileExists(atPath: "/Applications/ZCode.app")
        case .claude, .codex:
            return cliAvailable(agent)
        }
    }

    /// 只有配置目录、没有程序 = 残迹。
    static func hasLeftoverConfig(_ agent: ApprovalAgent) -> Bool {
        guard !isInstalled(agent) else { return false }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        switch agent {
        case .zcode: return false
        case .claude: return FileManager.default.fileExists(atPath: home + "/.claude")
        case .codex: return FileManager.default.fileExists(atPath: home + "/.codex")
        }
    }

    /// 命令行程序能不能直接跑起来。
    static func cliAvailable(_ agent: ApprovalAgent) -> Bool {
        switch agent {
        case .zcode:
            return FileManager.default.fileExists(
                atPath: "/Applications/ZCode.app/Contents/Resources/glm/zcode.cjs")
        case .claude, .codex:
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
