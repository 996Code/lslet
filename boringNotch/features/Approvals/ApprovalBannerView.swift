//
//  ApprovalBannerView.swift
//  Islet · AI 审批
//
//  岛上的审批卡：AI 工具要执行操作时浮在刘海下方（收起态）或面板底部
//  （展开态）。不抢焦点、不弹独立窗口——这是用户对「通知类」交互定下的调子。
//
//  交互：
//   - ✓ 允许 / ✗ 拒绝
//   - 右键卡片 →「总是允许此项目中的此工具」（按 project+tool 记忆）
//   - 倒计时到 0 自动拒绝（安全侧默认）
//

import SwiftUI

struct ApprovalBannerView: View {
    let request: ApprovalRequest
    @ObservedObject var hub: ApprovalHub

    private var remaining: Int {
        hub.remainingSeconds(for: request)
    }

    private var accent: Color {
        remaining <= 10 ? .isletStatusCritical
            : (remaining <= 20 ? .isletStatusWarning : .white.opacity(0.72))
    }

    var body: some View {
        HStack(spacing: 10) {
            // 左侧图标：深色底上一个暖色小点，和岛身的黑底区分开
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.white.opacity(0.10))
                    .frame(width: 28, height: 28)
                Image(systemName: "sparkles")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(request.agent)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                    Text("· \(request.tool)")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.55))
                    Text(request.projectName)
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.38))
                        .lineLimit(1)
                }
                Text(request.detail.isEmpty ? String(localized: "Wants to run a tool") : request.detail)
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.66))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: 4)

            Text("\(remaining)")
                .font(.system(size: 11, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(accent)
                .frame(minWidth: 18)

            iconButton("xmark", tint: .white.opacity(0.75), background: Color.white.opacity(0.10)) {
                hub.resolve(id: request.id, allow: false)
            }
            iconButton("checkmark", tint: .black, background: .isletStatusNormal) {
                hub.resolve(id: request.id, allow: true)
            }
        }
        .padding(.horizontal, 10)
        .frame(width: 360, height: 52)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.black.opacity(0.94))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5)
                )
        )
        .contextMenu {
            Button("Always allow \(request.tool) in \(request.projectName)") {
                hub.resolve(id: request.id, allow: true, remember: true)
            }
            Button("Deny") {
                hub.resolve(id: request.id, allow: false)
            }
        }
        .help(request.detail.isEmpty ? request.tool : request.detail)
    }

    private func iconButton(
        _ name: String,
        tint: Color,
        background: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: name)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 22, height: 22)
                .background(Circle().fill(background))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
    }
}