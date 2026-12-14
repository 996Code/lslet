//
//  WebcamView.swift
//  Islet · 镜子
//
//  AppKit 原生预览：自带 AVCaptureVideoPreviewLayer 子层；
//  镜像翻转作用于采集连接层（不经过 SwiftUI 变换，性能与正确性兼得）。
//  自上游 boring.notch 恢复（33d8b8a），裁剪为纯预览组件供镜子页使用。
//

import AVFoundation
import SwiftUI

struct CameraPreviewLayerView: NSViewRepresentable {
    let session: AVCaptureSession
    let isMirrored: Bool
    /// fill = 裁边铺满；fit = 完整显示（留黑边）
    var fillFrame: Bool = true

    func makeNSView(context: Context) -> CameraPreviewNSView {
        let view = CameraPreviewNSView()
        view.attach(session: session, isMirrored: isMirrored, fillFrame: fillFrame)
        return view
    }

    func updateNSView(_ nsView: CameraPreviewNSView, context: Context) {
        nsView.attach(session: session, isMirrored: isMirrored, fillFrame: fillFrame)
    }

    func dismantleNSView(_ nsView: CameraPreviewNSView, coordinator: ()) {
        nsView.detach()
    }
}

final class CameraPreviewNSView: NSView {
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private var desiredSession: AVCaptureSession?
    private var isMirrored = true
    private var fillFrame = true

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        // 背层必须先存在，attach 添加子层才不会静默失效
        wantsLayer = true
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        wantsLayer = true
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        syncPreviewLayer()
    }

    /// SwiftUI 首次挂载 NSViewRepresentable 时，视图是以零尺寸创建的，
    /// 随后宿主才把它设成真正 frame。
    /// **关键**：`AVCaptureVideoPreviewLayer` 一旦在 0×0 时挂到会话上，
    /// AVFoundation 会按零尺寸给采集连接建 graph（系统日志可见
    /// `addVideoPreviewLayer` 后紧跟 `minRate=0 maxRate=0 attribs=null`），
    /// 结果整块黑；只有把视图重建（第二次打开）才拿到正确尺寸——
    /// 这正是「第一次点开是黑的、第二次才显示」。因此任何一次尺寸变化
    /// 都尝试（重新）安装预览层，且 **零尺寸时绝不安装**。
    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        syncPreviewLayer()
    }

    override func layout() {
        super.layout()
        syncPreviewLayer()
    }

    func attach(session: AVCaptureSession, isMirrored: Bool, fillFrame: Bool) {
        self.desiredSession = session
        self.isMirrored = isMirrored
        self.fillFrame = fillFrame
        syncPreviewLayer()
    }

    /// 把会话/镜像/填充意图落到实际的 AVCaptureVideoPreviewLayer 上。
    /// 只有拿到有效（非零）尺寸后才真正创建并挂载预览层。
    private func syncPreviewLayer() {
        guard let session = desiredSession else { return }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        // 已有同会话的预览层：只更新属性与尺寸，不重建。
        if let previewLayer, previewLayer.session === session {
            applyMirroring(to: previewLayer)
            previewLayer.videoGravity = fillFrame ? .resizeAspectFill : .resizeAspect
            if previewLayer.frame != bounds { previewLayer.frame = bounds }
            return
        }

        // 尺寸还没定下来：先不挂载，等下一次 layout/setFrameSize。
        guard bounds.width > 1, bounds.height > 1, let host = self.layer else { return }

        previewLayer?.removeFromSuperlayer()
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = fillFrame ? .resizeAspectFill : .resizeAspect
        layer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        layer.frame = bounds
        host.addSublayer(layer)
        previewLayer = layer
        applyMirroring(to: layer)
    }

    func detach() {
        previewLayer?.removeFromSuperlayer()
        previewLayer = nil
        desiredSession = nil
    }

    /// 镜像属于采集连接，不属于视图层级。
    private func applyMirroring(to layer: AVCaptureVideoPreviewLayer) {
        if let connection = layer.connection, connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = isMirrored
        }
    }
}
