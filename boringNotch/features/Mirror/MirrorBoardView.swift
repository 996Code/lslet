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
        // 填满岛身内区（ContentView 已给出四周留边/圆角），不再写死 624×444。
        // 之前写死宽度 → 624+16 加上外层横向留边后总宽 > 640 窗口，圆角被窗口
        // 裁掉（用户看到的「外侧一个长方形框子把整体框住、超出去的被裁掉」）；
        // 高度 444+留边又超过可用高度 → 视频底部被裁。现在窗口尺寸完全由
        // updateWindowSize 控制、宿主 sizingOptions 已禁用，弹性帧安全。
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: IsletRadius.card, style: .continuous))
        .onAppear {
            // 先无条件 refresh（对齐上游设置页的恢复阀门）：用户从系统设置
            // 授权回来后，只有 refresh 能把状态推离「已拒绝」卡死
            camera.refresh()
            // 首次打开时 availableCameras 可能还没被 refresh 的异步事件填好，
            // 之前用 cameraAvailable 做门禁会「第一次点开是黑的、第二次才有画面」。
            // 改为：只要已授权/未决就 startSession —— 内部在设备尚未发现时
            // 先置 isIntendedRunning，设备事件到达后自动续启。
            if camera.authorizationStatus == .authorized || camera.authorizationStatus == .notDetermined {
                camera.startSession()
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
                // 用 GeometryReader 给预览一个**确定的**非零尺寸。
                // NSViewRepresentable 没有固有尺寸：若只靠 ZStack 的弹性布局，
                // 首次出现时宿主可能给它 0×0（系统会打印 “view ... zero height
                // or width” 警告），AVCaptureVideoPreviewLayer 以零尺寸建连接后
                // 永远黑屏，只有重建视图（第二次打开）才拿到尺寸 —— 即用户反馈
                // 「第一次黑、第二次才显示」。这里显式喂尺寸即可根治。
                GeometryReader { geo in
                    CameraPreviewLayerView(
                        session: session,
                        isMirrored: isMirrored,
                        fillFrame: mirrorFill
                    )
                    .frame(width: geo.size.width, height: geo.size.height)
                    .scaleEffect(zoom)
                    .clipped()
                }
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
