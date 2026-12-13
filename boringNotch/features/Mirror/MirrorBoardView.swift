//
//  MirrorBoardView.swift
//  Islet · 镜子页
//
//  展开态的独立内容页（与置物架/启动台同级）：摄像头预览铺满面板。
//  进页面启动采集、离开即停；授权引导复用空态样式。
//

import AVFoundation
import Defaults
import SwiftUI

extension CameraModel {
    /// 全局唯一摄像头依赖（上游 CameraModel 为 @Observable 状态机）
    static let shared = CameraModel()
}

struct MirrorBoardView: View {
    // CameraModel 是 @Observable（Observation 框架），SwiftUI 用普通属性即可追踪，
    // 不能挂 @ObservedObject（那要求 ObservableObject）
    private var camera = CameraModel.shared
    @Default(.isMirrored) private var isMirrored
    @Default(.mirrorZoom) private var zoom
    @Default(.mirrorFill) private var mirrorFill

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: IsletRadius.card, style: .continuous)
                .fill(Color.black)

            content
        }
        // 显式尺寸：640 面板 - 左右留边 16 = 624 宽；480 - tab 行(28) - 上下留边 10 = 444 高。
        // 不用 .infinity 弹性帧——无界内容会让 NSHostingView 的窗口极值测量
        // 拿到歧义值，把窗口按旧高度（168）钉死（镜子错位根因）
        .frame(width: 624, height: 444)
        .clipShape(RoundedRectangle(cornerRadius: IsletRadius.card, style: .continuous))
        // 内嵌卡片式：顶部让出 tab 行，四周留边——与看板卡同一设计语言，
        // 不做全出血（全出血会把预览顶到 tab 行背后）
        .padding(.top, 2)
        .padding([.horizontal, .bottom], 8)
        .onAppear {
            // 先无条件 refresh（对齐上游设置页的恢复阀门）：用户从系统设置
            // 授权回来后，只有 refresh 能把状态推离「已拒绝」卡死
            camera.refresh()
            switch camera.state {
            case .permissionDenied, .unavailable:
                break  // 引导态由 content 呈现
            default:
                // startSession 内部会走授权流程（未决则弹窗并置
                // startAfterAuthorization，通过后模型自动续启）
                if camera.cameraAvailable || camera.state == .permissionRequired {
                    camera.startSession()
                }
            }
        }
        .onDisappear {
            camera.stopSession()
        }
    }

    @ViewBuilder
    private var content: some View {
        switch camera.state {
        case .running:
            if let session = camera.activeSession {
                CameraPreviewLayerView(
                    session: session,
                    isMirrored: isMirrored,
                    fillFrame: mirrorFill
                )
                .scaleEffect(zoom)
                .clipped()
            } else {
                ProgressView().controlSize(.small)
            }
        case .starting, .requestingPermission:
            VStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(String(localized: "Starting camera…"))
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.5))
            }
        case .permissionDenied:
            IsletEmptyState(
                icon: "video.badge.exclamationmark",
                title: "Camera access denied — enable it in System Settings",
                actionTitle: "Open System Settings",
                action: {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") {
                        NSWorkspace.shared.open(url)
                    }
                }
            )
        case .permissionRequired:
            IsletEmptyState(
                icon: "video.fill",
                title: "Camera access needed for the mirror",
                actionTitle: "Grant",
                action: { camera.requestAccess() }
            )
        case .unavailable:
            IsletEmptyState(icon: "video.slash", title: "No camera available")
        case .interrupted:
            // 系统中断（他 App 占用/休眠）：给手动复位入口，不等引擎自动恢复
            IsletEmptyState(
                icon: "video.fill",
                title: "Paused",
                actionTitle: "Restart",
                action: {
                    camera.stopSession()
                    camera.startSession()
                }
            )
        case .stopped:
            IsletEmptyState(icon: "video.fill", title: "Starting camera…")
        case .failed(let message):
            IsletEmptyState(
                icon: "exclamationmark.triangle",
                title: "Camera failed: \(message)",
                actionTitle: "Restart",
                action: {
                    camera.stopSession()
                    camera.startSession()
                }
            )
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.5))
        }
    }
}
