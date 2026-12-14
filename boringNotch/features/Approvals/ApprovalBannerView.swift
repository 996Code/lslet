//
//  ApprovalBannerView.swift
//  Islet · AI 审批
//
//  岛上的审批卡：AI 工具要执行操作时浮在刘海下方（收起态）或面板底部
//  （展开态）。不抢焦点、不弹独立窗口——这是用户对「通知类」交互定下的调子。
//
//  两种卡片：
//  - **授权卡**：AI 要执行敏感操作 → ✓ 允许 / ✗ 拒绝
//  - **提问卡**：AI 反过来问用户（AskUserQuestion）→ 列选项让用户选
//    （单选/多选），选完回填给工具，工具不再弹自己的选择框
//
//  排版约束：**任何文案都不允许被省略号吞掉关键信息**——
//  路径类拆「目录一行 + 文件一行」；命令类换行到两行；提问卡内容放滚动区。
//
//  交互：
//   - ✓ 允许 / ✗ 拒绝（提问卡：✓ 提交 / ✗ 拒答）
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

    /// 摘要是不是一条裸路径（Edit / Write / Read 的 file_path 长这样）
    private var isPathDetail: Bool {
        let detail = request.detail
        return (detail.hasPrefix("/") || detail.hasPrefix("~")) && !detail.contains(" ")
    }

    /// 路径的目录部分：家目录缩成 ~，完整显示（放不下换行，不省略）。
    private var detailDirectory: String {
        let detail = request.detail
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        var dir = (detail as NSString).deletingLastPathComponent
        if dir.hasPrefix(home) { dir = "~" + dir.dropFirst(home.count) }
        return dir
    }

    private var detailFileName: String {
        (request.detail as NSString).lastPathComponent
    }

    var body: some View {
        if request.isQuestion {
            questionCard
        } else {
            permissionCard
        }
    }

    // MARK: - 授权卡

    private var permissionCard: some View {
        HStack(alignment: .top, spacing: 10) {
            // 左侧图标：深色底上一个暖色小点，和岛身的黑底区分开
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.white.opacity(0.10))
                    .frame(width: 28, height: 28)
                Image(systemName: "sparkles")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(request.agent)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                    Text("· \(request.tool)")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.55))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }

                if isPathDetail {
                    // 路径类：完整目录（放不下自动换行，不省略）+ 文件一行
                    Text(detailDirectory)
                        .font(.system(size: 9))
                        .foregroundStyle(.white.opacity(0.45))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(detailFileName)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                        .lineLimit(1)
                } else {
                    // 命令/文本类：换行到两行
                    Text(request.detail.isEmpty ? String(localized: "Wants to run a tool") : request.detail)
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.66))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 4)

            VStack(spacing: 6) {
                Text("\(remaining)")
                    .font(.system(size: 11, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(accent)
                    .frame(minWidth: 18)
                HStack(spacing: 6) {
                    iconButton("xmark", tint: .white.opacity(0.75), background: Color.white.opacity(0.10)) {
                        hub.resolve(id: request.id, allow: false)
                    }
                    iconButton("checkmark", tint: .black, background: .isletStatusNormal) {
                        hub.resolve(id: request.id, allow: true)
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(width: 360)
        .background(cardBackground)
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

    // MARK: - 提问卡

    /// AI 反过来问用户：把题目和选项摆出来，选完回填给工具。
    /// 中间内容放进固定高度里的滚动区——题多/选项长时滚一滚，不出卡也不被裁。
    private var questionCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            // 头部：谁在问 + 倒计时
            HStack(spacing: 5) {
                Image(systemName: "questionmark.bubble.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.8))
                Text(request.agent)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                Text("· \(request.tool)")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text("\(remaining)")
                    .font(.system(size: 11, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(accent)
                    .frame(minWidth: 18)
            }

            if let current = hub.currentQuestion(for: request) {
                ScrollView(.vertical) {
                    VStack(alignment: .leading, spacing: 6) {
                        // 题干（多题时给个小 chip 标注是哪块）
                        if let header = current.question.header, !header.isEmpty {
                            Text(header)
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.5))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(Color.white.opacity(0.12)))
                        }

                        Text(current.question.question)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white)
                            .fixedSize(horizontal: false, vertical: true)

                        // 选项一行一个：单选是圆点，多选是方框
                        VStack(alignment: .leading, spacing: 5) {
                            ForEach(current.question.options) { option in
                                optionButton(option, question: current.question, index: current.index)
                            }
                        }

                        // 多题时给个进度
                        if let questions = request.questions, questions.count > 1 {
                            Text("\(current.index + 1) / \(questions.count)")
                                .font(.system(size: 9))
                                .foregroundStyle(.white.opacity(0.4))
                        }
                    }
                }
            }

            // 底部动作
            HStack(spacing: 8) {
                Button {
                    hub.denyQuestion(requestId: request.id)
                } label: {
                    Text("Skip")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                }
                .buttonStyle(.plain)

                Spacer(minLength: 0)

                Button {
                    hub.advanceOrSubmit(requestId: request.id)
                } label: {
                    Text(hub.hasMoreQuestions(request) ? "Next" : "Submit")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.white.opacity(0.92)))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(width: 440, height: 224)
        .background(cardBackground)
    }

    /// 一个选项按钮（点一下就选中/取消）。
    /// 宽度够：标签 + 说明同一行，一行一个选项。
    private func optionButton(
        _ option: ApprovalOption,
        question: ApprovalQuestion,
        index: Int
    ) -> some View {
        let picked = hub.selections(for: request)[index]?.contains(option.value) ?? false

        return Button {
            hub.toggleSelection(requestId: request.id, questionIndex: index, optionValue: option.value)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: picked
                      ? (question.multiSelect ? "checkmark.square.fill" : "largecircle.fill.circle")
                      : (question.multiSelect ? "square" : "circle"))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(picked ? Color.isletStatusNormal : .white.opacity(0.45))

                Text(option.label)
                    .font(.system(size: 11, weight: picked ? .semibold : .regular))
                    .foregroundStyle(picked ? Color.white : .white.opacity(0.8))
                    .lineLimit(1)

                if let description = option.description, !description.isEmpty {
                    Text(description)
                        .font(.system(size: 9))
                        .foregroundStyle(.white.opacity(0.42))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(picked ? Color.white.opacity(0.16) : Color.white.opacity(0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(
                        picked ? Color.white.opacity(0.35) : Color.white.opacity(0.10),
                        lineWidth: 0.5
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - 组件

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(Color.black.opacity(0.94))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5)
            )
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
