//
//  MirrorSettingsView.swift
//  Islet · 镜子设置
//
//  设置侧栏「媒体」分类下的镜子功能页：镜像翻转 / 填满画面 / 数字变焦。
//

import Defaults
import SwiftUI

struct MirrorSettingsView: View {
    @Default(.isMirrored) private var isMirrored
    @Default(.mirrorFill) private var mirrorFill
    @Default(.mirrorZoom) private var mirrorZoom
    private var camera = CameraModel.shared

    var body: some View {
        IsletSettingsForm(title: "Mirror") {
            // 授权阀门：途经设置页时 refresh 一次（对齐上游 WebcamSettingsView），
            // 用户从系统设置授权回来后状态即可推离「已拒绝」
            Section {
                Toggle("Flip video", isOn: $isMirrored)
                Toggle("Flip video", isOn: $isMirrored)
            } header: {
                IsletFormSectionHeader("Flip video")
            } footer: {
                Text("Mirror the preview so your movements match what you see.")
                    .foregroundStyle(.secondary)
                    .font(.caption)
            }

            Section {
                Toggle("Fill", isOn: $mirrorFill)
                Slider(value: $mirrorZoom, in: 1.0...2.0, step: 0.1)
                Text(String(format: "%.1fx", mirrorZoom))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } header: {
                IsletFormSectionHeader("Framing")
            } footer: {
                Text("Fill crops the frame to the panel; turning it off shows the full camera view. Zoom enlarges the picture digitally.")
                    .foregroundStyle(.secondary)
                    .font(.caption)
            }
        }
        .onAppear {
            camera.refresh()
        }
    }
}
