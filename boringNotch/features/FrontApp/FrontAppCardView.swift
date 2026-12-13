//
//  FrontAppCardView.swift
//  Islet · 前台应用卡
//
//  当前前台 App + 今日使用 Top。数据来自 FrontAppManager（事件驱动），
//  onAppear 时结算并刷新。
//

import Defaults
import SwiftUI

struct FrontAppCardView: View {
    @ObservedObject private var manager = FrontAppManager.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "macwindow.on.rectangle")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.effectiveAccent)
                Text("Front app")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                Spacer(minLength: 0)
            }

            if manager.topApps.isEmpty {
                IsletEmptyState(
                    icon: "macwindow",
                    title: "Switch apps to start tracking"
                )
            } else {
                ForEach(Array(manager.topApps.enumerated()), id: \.element.id) { index, app in
                    if index > 0 {
                        Divider()
                            .overlay(Color.white.opacity(0.08))
                    }
                    HStack(spacing: 8) {
                        if let icon = app.icon {
                            Image(nsImage: icon)
                                .resizable()
                                .aspectRatio(1, contentMode: .fit)
                                .frame(width: 16, height: 16)
                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        } else {
                            IsletRowIcon(systemName: "app.dashed", size: 13)
                        }
                        Text(app.name)
                            .font(.system(size: 11, weight: app.bundleID == manager.current?.bundleID ? .semibold : .regular))
                            .foregroundStyle(.white.opacity(app.bundleID == manager.current?.bundleID ? 1 : 0.75))
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        if app.bundleID == manager.current?.bundleID {
                            Text("In use")
                                .font(.system(size: 9, weight: .medium))
                                .foregroundStyle(Color.effectiveAccent)
                        }
                        Text(app.durationText)
                            .font(.system(size: 10, weight: .medium).monospacedDigit())
                            .foregroundStyle(.white.opacity(0.6))
                    }
                }
            }
        }
        .padding(.horizontal, 2)
        // 贪婪填满卡片帧：卡背景按内容自然尺寸画，不填满就会「卡片变矮」
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear { manager.refresh() }
    }
}
