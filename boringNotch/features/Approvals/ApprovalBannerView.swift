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
    /// 所在屏幕（提问卡按该屏可见岛身宽度对齐；nil 按主屏）
    var screenUUID: String? = nil
    /// 「其他」输入小窗的宿主：观察 activeToken，编辑中的那一行要显示选中态
    @ObservedObject private var textPrompt = ApprovalTextPrompt.shared

    private var remaining: Int {
        hub.remainingSeconds(for: request)
    }

    private var accent: Color {
        remaining <= 10 ? .isletStatusCritical
            : (remaining <= 20 ? .isletStatusWarning : .white.opacity(0.72))
    }

    /// 摘要是不是一条裸路径（Edit / Write / Read 的 file_path 长这样）。
    /// 只看是否以 / 或 ~ 开头：路径里可能带空格（如 "Islet 小岛"），
    /// 不能再拿「有没有空格」当判断，否则带空格的路径会被当成普通文本截断。
    private var isPathDetail: Bool {
        let detail = request.detail
        return detail.hasPrefix("/") || detail.hasPrefix("~")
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
                    concurrencyChips
                }

                if isPathDetail {
                    // 路径类：完整目录（放不下自动换行，不省略）+ 文件一行
                    Text(detailDirectory)
                        .font(.system(size: 9))
                        .foregroundStyle(.white.opacity(0.45))
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(detailFileName)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    // 命令/文本类：完整换行，不省略关键参数。
                    // （命令可能很长——cd/管道/多个 && ——按行换行铺满，不截断；
                    //   极端巨大的脚本仍有上限，避免卡片无限高盖住整个屏。）
                    Text(request.detail.isEmpty ? String(localized: "Wants to run a tool") : request.detail)
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.66))
                        .lineLimit(10)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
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
        .frame(width: 460)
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
    /// 宽度与岛身（刘海）同宽——卡片像从刘海垂下来的下拉，不是一块悬浮板。
    private var questionCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            // 头部：谁在问 + 倒计时（提问只来自 AskUserQuestion，气泡图标已示意，不再重复工具名）
            HStack(spacing: 5) {
                Image(systemName: "questionmark.bubble.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.8))
                Text(request.agent)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                concurrencyChips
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

                        // 「其他」：AskUserQuestion 客户端自动带的自由输入项
                        otherOptionRow(current)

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
        // 与「上面的刘海」严丝合缝：宽度取组件条同款公式（左翼+物理刘海+右翼），
        // 水平位移也照搬它的 (右−左)/2 —— 组件条把刘海钉在屏幕正中、
        // 整条向右偏，卡片不跟着偏就会左右错开一截。
        .frame(width: questionBarMetrics.width, height: 224)
        .background(cardBackground)
        // offset 放最后：连背景一起平移。若放在 background 之前，背景会
        // 留在居中位置而文字被挪走（背景/内容是两套坐标）。
        .offset(x: questionBarMetrics.offsetX)
    }

    /// 提问卡要对齐的可见岛身（组件条）尺寸与位移。
    private var questionBarMetrics: IslandBarMetrics {
        collapsedIslandBarMetrics(screenUUID: screenUUID)
    }

    /// 队列位次 + 会话短标识：多个会话同时有待处理时，让用户知道
    /// 这是第几张（答完自动顶下一张）、是哪个会话发的。
    /// 只在并发（>1）时出现，避免平时添噪。
    @ViewBuilder
    private var concurrencyChips: some View {
        if hub.pending.count > 1 {
            Text("\(hub.queuePosition(for: request))/\(hub.pending.count)")
                .font(.system(size: 9, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.85))
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(Capsule().fill(Color.white.opacity(0.16)))

            if let tag = request.sessionTag {
                Text(tag)
                    .font(.system(size: 9, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.5))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(Color.white.opacity(0.10)))
            }
        }
    }

    /// 一个选项按钮（点一下就选中/取消）。
    /// 卡片收窄到岛身同宽后说明放不下同一行：标签一行，说明换行排在标签下
    /// （与标签左缘对齐），放不下自动折行——不省略。
    private func optionButton(
        _ option: ApprovalOption,
        question: ApprovalQuestion,
        index: Int
    ) -> some View {
        let picked = hub.selections(for: request)[index]?.contains(option.value) ?? false

        return Button {
            hub.toggleSelection(requestId: request.id, questionIndex: index, optionValue: option.value)
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Image(systemName: picked
                          ? (question.multiSelect ? "checkmark.square.fill" : "largecircle.fill.circle")
                          : (question.multiSelect ? "square" : "circle"))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(picked ? Color.isletStatusNormal : .white.opacity(0.45))

                    Text(option.label)
                        .font(.system(size: 11, weight: picked ? .semibold : .regular))
                        .foregroundStyle(picked ? Color.white : .white.opacity(0.8))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: 0)
                }

                if let description = option.description, !description.isEmpty {
                    Text(description)
                        .font(.system(size: 9))
                        .foregroundStyle(.white.opacity(0.42))
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.leading, 16) // 与标签左缘对齐（指示器 10 + 间距 6）
                }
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

    /// 「其他（手动输入）」一行：点开在岛下方弹一个可聚焦的小输入框。
    /// 岛窗口 canBecomeKey=false（永不抢焦点），输入框在岛里收不到键盘，
    /// 所以点它时另开一个 key 得上的小窗，输完回车写回。
    private func otherOptionRow(_ current: (index: Int, question: ApprovalQuestion)) -> some View {
        let text = hub.text(for: request, index: current.index)
        let picked = !text.isEmpty
        // 输入小窗正开着、且开的就是这一行 → 显示「正在编辑」选中态
        let token = "\(request.id)#\(current.index)"
        let active = textPrompt.activeToken == token
        let highlighted = active || picked
        return Button {
            ApprovalTextPrompt.shared.present(token: token, initial: text) { newText in
                hub.setText(requestId: request.id, questionIndex: current.index, text: newText)
                // 单题 + 单选：回车就当最终答案直接提交，省得再点「其他/提交」
                let typed = newText.trimmingCharacters(in: .whitespacesAndNewlines)
                if (request.questions?.count ?? 0) <= 1, !current.question.multiSelect, !typed.isEmpty {
                    hub.advanceOrSubmit(requestId: request.id)
                }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: active ? "square.and.pencil"
                      : (picked ? "checkmark.circle.fill" : "square.and.pencil"))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(highlighted ? Color.isletStatusNormal : .white.opacity(0.45))
                Text(picked ? text : "其他（手动输入）")
                    .font(.system(size: 11, weight: highlighted ? .semibold : .regular))
                    .foregroundStyle(highlighted ? Color.white : .white.opacity(0.6))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(highlighted ? Color.white.opacity(0.16) : Color.white.opacity(0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(
                        active ? Color.isletStatusNormal.opacity(0.7)
                            : (picked ? Color.white.opacity(0.35) : Color.white.opacity(0.10)),
                        lineWidth: active ? 1 : 0.5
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

// MARK: - 「其他」手打输入小窗
//
// 岛窗口 canBecomeKey=false（用户定的「永不抢焦点」），SwiftUI TextField
// 放在岛里永远拿不到键盘焦点。所以点「其他」时另开一个独立的 borderless
// keyable 小窗（只有用户主动点了才出现，才短暂激活 App），回车提交、Esc 取消。
final class ApprovalTextPrompt: NSObject, ObservableObject {
    static let shared = ApprovalTextPrompt()

    /// 当前正在编辑的那一行（"requestId#题号"）；非 nil 时对应行显示选中态。
    /// SwiftUI 侧 @ObservedObject 它，实时点亮「其他」行。
    @Published private(set) var activeToken: String?

    private var window: NSWindow?
    private var field: NSTextField?
    private var onCommit: ((String) -> Void)?
    private var escMonitor: Any?

    private final class KeyableWindow: NSWindow {
        override var canBecomeKey: Bool { true }
        override var canBecomeMain: Bool { false }
    }

    @MainActor
    func present(token: String, initial: String, onCommit: @escaping (String) -> Void) {
        // 已经开着就先把上一次的提交掉，避免叠加
        if window != nil { commitAndClose(commit: true) }
        self.onCommit = onCommit
        self.activeToken = token

        let width: CGFloat = 320, height: CGFloat = 40
        let w = KeyableWindow(
            contentRect: NSRect(x: 0, y: 0, width: width, height: height),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hasShadow = true
        // 岛窗口是 .mainMenu+3，输入框必须比它高，否则会被岛/卡片压到后面
        w.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 4)
        // 不要 .transient：transient 窗口在 App 失活时会自动消失
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let content = NSView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        content.wantsLayer = true
        content.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.95).cgColor
        content.layer?.cornerRadius = 10
        content.layer?.borderWidth = 0.5
        content.layer?.borderColor = NSColor.white.withAlphaComponent(0.18).cgColor

        let tf = NSTextField(frame: NSRect(x: 12, y: 9, width: width - 24, height: 22))
        tf.stringValue = initial
        tf.isBordered = false
        tf.isBezeled = false
        tf.drawsBackground = false
        tf.textColor = .white
        tf.focusRingType = .none
        tf.font = .systemFont(ofSize: 13)
        tf.placeholderString = "输入答案，回车确认"
        tf.target = self
        tf.action = #selector(commitAction)
        content.addSubview(tf)
        w.contentView = content

        window = w
        field = tf

        position(w)
        w.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        w.makeFirstResponder(tf)
        // 光标停在已填内容末尾
        tf.currentEditor()?.selectedRange = NSRange(location: tf.stringValue.count, length: 0)

        escMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] ev in
            if ev.keyCode == 53 { // Esc
                self?.commitAndClose(commit: false)
                return nil
            }
            return ev
        }
    }

    @objc private func commitAction() { commitAndClose(commit: true) }

    private func commitAndClose(commit: Bool) {
        let text = field?.stringValue ?? ""
        let cb = onCommit
        teardown()
        if commit { cb?(text) }
    }

    private func teardown() {
        if let m = escMonitor { NSEvent.removeMonitor(m); escMonitor = nil }
        window?.orderOut(nil)
        window = nil
        field = nil
        onCommit = nil
        // 收窗即熄灭「正在编辑」选中态
        activeToken = nil
    }

    /// 外部主动收起（超时/切下一题/请求结束），不提交、不回调。
    func dismiss() { teardown() }

    /// 贴在提问卡正下方居中（卡宽/水平位移与组件条同源），不跟鼠标乱跑。
    @MainActor
    private func position(_ w: NSWindow) {
        let frame = NSScreen.main?.frame ?? .zero
        let size = w.frame.size
        let notch = getClosedNotchSize()
        let bar = collapsedIslandBarMetrics()
        let cardTop = frame.maxY - (notch.height + 8)   // 卡片顶缘（贴刘海下方 8pt）
        let cardBottom = cardTop - 224                  // 卡片高度常量（与 ApprovalBannerView 一致）
        let centerX = frame.midX + bar.offsetX
        var x = centerX - size.width / 2
        x = min(max(x, frame.minX + 8), frame.maxX - size.width - 8)
        var y = cardBottom - size.height - 6            // 卡底下方 6pt
        y = max(y, frame.minY + 8)
        w.setFrameOrigin(NSPoint(x: x, y: y))
    }
}
