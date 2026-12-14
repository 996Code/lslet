//
//  ApprovalSettingsView.swift
//  Islet · AI 审批
//
//  设置侧栏里的独立页。定位是「告知 + 用户点按钮才动配置」：
//
//  打开页面时扫一遍本机装了哪些 AI 编码工具，然后对每个工具回答三个问题：
//     ① 检测到装了吗？          → 状态徽章
//     ② 装了能不能直接用？      → 能力说明
//     ③ 要不要配 hook？配在哪？ → 一键接入/断开（用户点击触发，写前备份）
//                                 + 可复制片段（不想授权写入时自己贴）
//
//  Islet 绝不擅自改第三方工具的配置：写入只发生在用户点「一键接入」时，
//  AI 也无权代劳（AI 改配置 = AI 给自己发授权）。
//

import Defaults
import SwiftUI
import AppKit

struct ApprovalSettingsView: View {
    @ObservedObject private var hub = ApprovalHub.shared
    @Default(.aiApprovalsEnabled) private var enabled
    @Default(.aiApprovalAlwaysAllow) private var rules

    @State private var detections: [AgentDetection] = []
    @State private var scanning = true
    /// 展开了配置片段的工具
    @State private var expandedSnippet: ApprovalAgent?
    /// 一键接入/断开的操作反馈（按工具记）
    @State private var actionNotes: [ApprovalAgent: String] = [:]

    var body: some View {
        IsletSettingsPage(
            title: "AI approvals",
            subtitle: "Approve AI tool actions from the island instead of the terminal."
        ) {
            approvalsSection
            if enabled {
                agentsSection
                if !rules.isEmpty {
                    rulesSection
                }
                diagnosticsRow
            }
            IsletPageFooter(text: "Runs a local-only service on 127.0.0.1 — nothing leaves this Mac. Requests you don't answer are denied after 45 seconds. The hook script falls back to the terminal prompt whenever Islet isn't running.")
        }
        .navigationTitle("")
        .onAppear {
            scan()
        }
    }

    // MARK: - 开关

    private var approvalsSection: some View {
        VStack(alignment: .leading, spacing: IsletSpacing.m) {
            IsletSectionHeader(title: "Approvals")

            IsletGroupCard {
                row(
                    icon: "sparkles",
                    iconTint: .isletLabelSecondary,
                    title: "Show AI tool approvals on the island",
                    subtitle: enabled
                        ? "Permission requests appear here, even while the island is collapsed."
                        : "Requests stay in the terminal until this is on."
                ) {
                    Toggle("", isOn: $enabled)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .labelsHidden()
                }
                .onChange(of: enabled) { _, on in
                    ApprovalHub.shared.setEnabled(on)
                }
            }
        }
    }

    // MARK: - 检测到的工具

    private var agentsSection: some View {
        VStack(alignment: .leading, spacing: IsletSpacing.m) {
            IsletSectionHeader(title: "Detected tools")

            IsletGroupCard {
                if scanning {
                    HStack(spacing: IsletSpacing.l) {
                        ProgressView()
                            .controlSize(.small)
                        Text("Scanning for installed tools…")
                            .font(.system(size: IsletFont.caption))
                            .foregroundStyle(Color.isletLabelTertiary)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, IsletSpacing.xl)
                    .frame(minHeight: IsletMetrics.rowHeight)
                } else {
                    ForEach(Array(detections.enumerated()), id: \.element.id) { index, detection in
                        if index > 0 { IsletDivider(inset: 44) }
                        agentBlock(detection)
                    }
                }
            }
        }
    }

    /// 一个工具的完整信息块：状态 + 能力 + 接入方式。
    private func agentBlock(_ detection: AgentDetection) -> some View {
        let agent = detection.agent

        return VStack(alignment: .leading, spacing: IsletSpacing.s) {
            HStack(spacing: IsletSpacing.xl) {
                IsletRowIcon(systemName: agent.icon, size: 15)
                    .foregroundStyle(detection.installed ? Color.isletLabel : Color.isletLabelTertiary)

                VStack(alignment: .leading, spacing: 1) {
                    Text(agent.displayName)
                        .font(.system(size: IsletFont.rowTitle))
                        .foregroundStyle(Color.isletLabel)
                    Text(installedText(detection))
                        .font(.system(size: IsletFont.caption))
                        .foregroundStyle(Color.isletLabelSecondary)
                }

                Spacer(minLength: IsletSpacing.l)

                statusBadge(detection)
            }

            // ② 能不能直接用
            Text(capabilityText(detection))
                .font(.system(size: IsletFont.caption))
                .foregroundStyle(Color.isletLabelSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, IsletSpacing.xl + 15)

            // 提问能不能上岛（ZCode / Claude 能代答；Codex 的答案走应用层协议）
            Text(questionText(detection))
                .font(.system(size: IsletFont.caption))
                .foregroundStyle(Color.isletLabelTertiary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, IsletSpacing.xl + 15)

            // ③ 要不要配 hook
            if detection.installed {
                hookHint(detection)
            }
        }
        .padding(.horizontal, IsletSpacing.xl)
        .padding(.vertical, IsletSpacing.s)
    }

    /// 「装没装」那一句。配置目录残留要说清楚，不能让人以为装过。
    private func installedText(_ detection: AgentDetection) -> LocalizedStringKey {
        if detection.installed {
            return "Detected on this Mac."
        }
        if detection.leftoverConfig {
            return "Not installed — only a leftover config folder."
        }
        return "Not detected on this Mac."
    }

    /// 状态徽章：已接入 / 待配置 / 未安装。
    private func statusBadge(_ detection: AgentDetection) -> some View {
        let (text, color): (LocalizedStringKey, Color) = {
            if !detection.installed {
                return detection.leftoverConfig
                    ? ("Config only", .isletLabelTertiary)
                    : ("Not installed", .isletLabelTertiary)
            }
            if detection.connected { return ("Connected", .isletStatusNormal) }
            return ("Needs hook", .isletStatusWarning)
        }()

        return Text(text)
            .font(.system(size: IsletFont.caption, weight: .medium))
            .foregroundStyle(color)
            .padding(.horizontal, IsletSpacing.s)
            .padding(.vertical, 2)
            .background(Capsule().fill(color.opacity(0.14)))
    }

    /// ② 能不能直接用的说明。
    private func capabilityText(_ detection: AgentDetection) -> LocalizedStringKey {
        guard detection.installed else {
            return detection.leftoverConfig
                ? "The program itself isn't here — only a settings folder left behind. Install the tool and come back; Islet only talks to tools it can find."
                : "Install the tool first, then come back — Islet only talks to tools it can find."
        }

        if detection.connected {
            return "Ready. Permission requests show up on the island instead of the terminal."
        }
        if !detection.cliAvailable {
            return "Its command-line program isn't on PATH, so the agent can't be started from a terminal here. The hook still works for the app's own sessions."
        }
        return "Works as-is once the hook is registered: the island replaces the terminal's permission prompt."
    }

    /// 提问能不能上岛的说明。
    private func questionText(_ detection: AgentDetection) -> LocalizedStringKey {
        detection.agent.supportsQuestions
            ? "Its multiple-choice questions (single/multi select) can also be answered on the island."
            : "Only permission requests are intercepted — its own questions can't be hooked."
    }

    /// ③ 接入说明：写在哪、要贴什么。
    @ViewBuilder
    private func hookHint(_ detection: AgentDetection) -> some View {
        let agent = detection.agent
        let expanded = expandedSnippet == agent

        VStack(alignment: .leading, spacing: IsletSpacing.s) {
            if detection.connected {
                Label("Hook is registered.", systemImage: "checkmark.circle")
                    .font(.system(size: IsletFont.caption))
                    .foregroundStyle(Color.isletStatusNormal)
            } else {
                Text("One step needed: add a `\(agent.hookEvent)` hook in \(agent.configPath), then the island takes over.")
                    .font(.system(size: IsletFont.caption))
                    .foregroundStyle(Color.isletLabelTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: IsletSpacing.l) {
                // 一键接入/断开：只动 hooks 段里指向 Islet 的条目，
                // 写前备份原配置（AI/App 都不得擅自改，必须用户点这里）
                Button {
                    toggleConnection(detection)
                } label: {
                    Text(detection.connected ? "断开接入" : "一键接入")
                        .font(.system(size: IsletFont.footnote, weight: .semibold))
                        .foregroundStyle(detection.connected ? Color.isletLabelSecondary : Color.black)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3)
                        .background(
                            Capsule().fill(
                                detection.connected
                                    ? Color.isletFill.opacity(0.8)
                                    : Color.white.opacity(0.92)
                            )
                        )
                }
                .buttonStyle(.plain)

                Button {
                    expandedSnippet = expanded ? nil : agent
                } label: {
                    Text(expanded ? "Hide snippet" : "Show snippet")
                        .font(.system(size: IsletFont.footnote, weight: .medium))
                }
                .buttonStyle(.borderless)

                Button {
                    copySnippet(agent)
                } label: {
                    Text("Copy snippet")
                        .font(.system(size: IsletFont.footnote, weight: .medium))
                }
                .buttonStyle(.borderless)

                Spacer(minLength: 0)
            }

            // 操作反馈（verbatim：含路径插值，不走本地化表）
            if let note = actionNotes[agent] {
                Text(note)
                    .font(.system(size: IsletFont.caption))
                    .foregroundStyle(Color.isletLabelTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if expanded {
                Text(ApprovalHookBridge.configSnippet(agent))
                    .font(.system(size: IsletFont.caption, design: .monospaced))
                    .foregroundStyle(Color.isletLabelSecondary)
                    .textSelection(.enabled)
                    .padding(IsletSpacing.s)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: IsletRadius.small, style: .continuous)
                            .fill(Color.isletFill.opacity(0.6))
                    )
            }

            // 有些工具贴完片段还差一步（Codex 要信任 hook）
            if let extra = agent.extraStep {
                Label {
                    VStack(alignment: .leading, spacing: 1) {
                        // extraStep 里的字符串是目录的 key，要包一层才会查表
                        Text(LocalizedStringKey(extra.title))
                            .font(.system(size: IsletFont.caption, weight: .medium))
                            .foregroundStyle(Color.isletStatusWarning)
                        Text(LocalizedStringKey(extra.detail))
                            .font(.system(size: IsletFont.caption))
                            .foregroundStyle(Color.isletLabelTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } icon: {
                    Image(systemName: "exclamationmark.triangle")
                        .foregroundStyle(Color.isletStatusWarning)
                }
            }
        }
        .padding(.leading, IsletSpacing.xl + 15)
    }

    private func copySnippet(_ agent: ApprovalAgent) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(ApprovalHookBridge.configSnippet(agent), forType: .string)
    }

    /// 一键接入/断开。写入必须由用户点这个按钮触发（AI/App 都不擅自改
    /// 第三方配置）；核心逻辑在 ApprovalHookBridge.setConnected——
    /// 只动 hooks 段里指向 Islet 的条目、写前备份、写后校验。
    private func toggleConnection(_ detection: AgentDetection) {
        let agent = detection.agent
        do {
            if detection.connected {
                try ApprovalHookBridge.disconnect(agent)
                actionNotes[agent] = "已从 \(agent.configPath) 摘除（原配置已备份），重启 \(agent.displayName) 后生效。"
            } else {
                try ApprovalHookBridge.connect(agent)
                actionNotes[agent] = "已写入 \(agent.configPath)（原配置已备份），重启 \(agent.displayName) 后生效。"
            }
        } catch ApprovalHookBridge.HookConfigError.existingConfigUnreadable {
            actionNotes[agent] = "\(agent.configPath) 不是合法 JSON，未改动——请先手动修复那个文件再接入。"
        } catch {
            actionNotes[agent] = "写入失败，配置保持原样。"
        }
        scan()
    }

    // MARK: - always allow

    private var rulesSection: some View {
        VStack(alignment: .leading, spacing: IsletSpacing.m) {
            IsletSectionHeader(title: "Always allowed")

            IsletGroupCard {
                ForEach(Array(rules.enumerated()), id: \.element) { index, rule in
                    if index > 0 { IsletDivider(inset: 44) }
                    ruleRow(rule)
                }
            }
        }
    }

    private func ruleRow(_ rule: String) -> some View {
        HStack(spacing: IsletSpacing.xl) {
            IsletRowIcon(systemName: "checkmark.shield", size: 15)
                .foregroundStyle(Color.isletStatusNormal)

            Text(ApprovalHub.shared.ruleDisplay(rule))
                .font(.system(size: IsletFont.cardTitle))
                .foregroundStyle(Color.isletLabel)
                .lineLimit(1)

            Spacer(minLength: 0)

            Button {
                ApprovalHub.shared.removeRule(rule)
            } label: {
                Image(systemName: "minus.circle")
                    .font(.system(size: 13))
                    .foregroundStyle(Color.isletLabelTertiary)
            }
            .buttonStyle(.borderless)
            .help("Stop always allowing this tool in this project")
        }
        .padding(.horizontal, IsletSpacing.xl)
        .frame(minHeight: 32)
    }

    // MARK: - 诊断

    private var diagnosticsRow: some View {
        HStack(spacing: IsletSpacing.l) {
            Button {
                Task {
                    _ = await ApprovalHub.shared.submit(ApprovalPayload(
                        agent: "Islet",
                        project: FileManager.default.homeDirectoryForCurrentUser.path,
                        tool: "Bash",
                        detail: "echo \"Hello from Islet\""
                    ))
                }
            } label: {
                Label("Send a test request", systemImage: "paperplane")
                    .font(.system(size: IsletFont.footnote, weight: .medium))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            if let last = hub.lastResolution {
                Text(last)
                    .font(.system(size: IsletFont.caption))
                    .foregroundStyle(Color.isletLabelTertiary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: - 扫描

    private func scan() {
        scanning = true
        Task.detached(priority: .userInitiated) {
            let result = AgentDetector.detectAll()
            await MainActor.run {
                detections = result
                scanning = false
            }
        }
    }

    // MARK: - 组件

    private func row<Trailing: View>(
        icon: String,
        iconTint: Color,
        title: LocalizedStringKey,
        subtitle: LocalizedStringKey,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        HStack(spacing: IsletSpacing.xl) {
            IsletRowIcon(systemName: icon, size: 15)
                .foregroundStyle(iconTint)

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: IsletFont.rowTitle))
                    .foregroundStyle(Color.isletLabel)
                Text(subtitle)
                    .font(.system(size: IsletFont.caption))
                    .foregroundStyle(Color.isletLabelSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: IsletSpacing.l)
            trailing()
        }
        .padding(.horizontal, IsletSpacing.xl)
        .padding(.vertical, IsletSpacing.s)
        .frame(minHeight: IsletMetrics.rowHeight)
    }
}
