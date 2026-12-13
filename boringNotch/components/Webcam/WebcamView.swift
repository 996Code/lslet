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
        if previewLayer != nil { layoutPreview() }
    }

    override func layout() {
        super.layout()
        layoutPreview()
    }

    func attach(session: AVCaptureSession, isMirrored: Bool, fillFrame: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        self.isMirrored = isMirrored
        self.fillFrame = fillFrame

        if let previewLayer, previewLayer.session === session {
            applyMirroring(to: previewLayer)
            previewLayer.videoGravity = fillFrame ? .resizeAspectFill : .resizeAspect
            layoutPreview()
            return
        }

        previewLayer?.removeFromSuperlayer()

        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = fillFrame ? .resizeAspectFill : .resizeAspect
        layer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        layer.frame = bounds
        self.layer?.addSublayer(layer)
        previewLayer = layer

        applyMirroring(to: layer)
    }

    func detach() {
        previewLayer?.removeFromSuperlayer()
        previewLayer = nil
    }

    private func layoutPreview() {
        guard let previewLayer else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        previewLayer.frame = bounds
        CATransaction.commit()
    }

    /// 镜像属于采集连接，不属于视图层级。
    private func applyMirroring(to layer: AVCaptureVideoPreviewLayer) {
        if let connection = layer.connection, connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = isMirrored
        }
    }
}
