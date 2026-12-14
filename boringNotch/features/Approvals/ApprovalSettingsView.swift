//
//  ApprovalSettingsView.swift
//  Islet · AI 审批
//
//  设置侧栏里的独立页。这个页面的定位是**告知**，不是操作台：
//
//  打开页面时扫一遍本机装了哪些 AI 编码工具，然后对每个工具回答三个问题：
//     ① 检测到装了吗？          → 状态徽章
//     ② 装了能不能直接用？      → 能力说明
//     ③ 要不要配 hook？配在哪？ → 接入说明 + 可复制的配置片段
//
//  Islet 不替用户改任何第三方工具的配置文件——那动作留给用户自己粘贴。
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
                    Text(detection.installed
                         ? "Detected on this Mac."
                         : "Not detected on this Mac.")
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

            // ③ 要不要配 hook
            if detection.installed {
                hookHint(detection)
            }
        }
        .padding(.horizontal, IsletSpacing.xl)
        .padding(.vertical, IsletSpacing.s)
    }

    /// 状态徽章：已接入 / 待配置 / 只能否决 / 未安装。
    private func statusBadge(_ detection: AgentDetection) -> some View {
        let (text, color): (LocalizedStringKey, Color) = {
            if !detection.installed { return ("Not installed", .isletLabelTertiary) }
            if detection.connected { return ("Connected", .isletStatusNormal) }
            switch detection.agent.capability {
            case .full: return ("Needs hook", .isletStatusWarning)
            case .veto: return ("Veto only", .isletStatusWarning)
            case .none: return ("Not supported", .isletLabelTertiary)
            }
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
            return "Install the tool first, then come back — Islet only talks to tools it can find."
        }

        switch detection.agent.capability {
        case .full:
            if detection.connected {
                return "Ready. Permission requests show up on the island instead of the terminal."
            }
            if !detection.cliAvailable {
                return "Its command-line program isn't on PATH, so the agent can't be started from a terminal here. The hook still works for the app's own sessions."
            }
            return "Works as-is once the hook is registered: the island replaces the terminal's permission prompt."
        case .veto:
            if detection.connected {
                return "Connected, but this tool can only be blocked here — it still asks for approval in its own terminal."
            }
            return "This tool can only block requests from the island; it keeps asking for approval in its own terminal."
        case .none:
            return "This tool has no hook channel that can carry a decision."
        }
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
            } else if agent.capability == .veto {
                Text("Optional. Add a `BeforeTool` hook in \(agent.configPath) to block risky calls from here.")
                    .font(.system(size: IsletFont.caption))
                    .foregroundStyle(Color.isletLabelTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("One step needed: add a `\(agent.hookEvent)` hook in \(agent.configPath), then the island takes over.")
                    .font(.system(size: IsletFont.caption))
                    .foregroundStyle(Color.isletLabelTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if agent.capability != .none {
                HStack(spacing: IsletSpacing.l) {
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

            // 有些工具贴完片段还差一步（Codex 要信任 hook、Gemini 要信任文件夹）
            if let extra = agent.extraStep {
                Label {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(extra.title)
                            .font(.system(size: IsletFont.caption, weight: .medium))
                            .foregroundStyle(Color.isletStatusWarning)
                        Text(extra.detail)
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
