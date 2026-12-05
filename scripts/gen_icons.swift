//
//  gen_icons.swift — 生成 Islet 的应用图标全套 + 菜单栏模板图标。
//  用法: swift scripts/gen_icons.swift <输出目录>
//  设计语言：夜海·小岛——深夜渐变星空、月亮与光斑、海面倒影、小岛与棕榈剪影。
//

import AppKit
import CoreGraphics
import Foundation

// MARK: - 确定性伪随机（保证每次生成一致）
var seed: UInt64 = 0x18437D
func rnd() -> Double {
    seed = seed &* 6364136223846793005 &+ 1442695040888963407
    return Double((seed >> 33) & 0x7FFFFFFF) / Double(0x7FFFFFFF)
}

func drawAppIcon(size: CGFloat) -> NSImage {
    let img = NSImage(size: NSSize(width: size, height: size))
    img.lockFocus()
    let s = size

    // ===== 彩色渐变屏幕：日落 → 暮紫 → 深蓝（艳色）=====
    let bg = NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: s, height: s),
                          xRadius: s * 0.225, yRadius: s * 0.225)
    bg.addClip()
    let aurora = NSGradient(colors: [
        NSColor(red: 1.00, green: 0.62, blue: 0.30, alpha: 1),   // 日落橙
        NSColor(red: 0.98, green: 0.44, blue: 0.56, alpha: 1),   // 玫粉
        NSColor(red: 0.62, green: 0.40, blue: 0.98, alpha: 1),   // 亮紫
        NSColor(red: 0.22, green: 0.28, blue: 0.90, alpha: 1),   // 靛蓝
    ])!
    aurora.draw(in: NSRect(x: 0, y: 0, width: s, height: s), angle: -90)

    // 顶部中央柔白光斑（衬托刘海）
    NSGraphicsContext.current?.saveGraphicsState()
    let glowRect = NSRect(x: s * 0.24, y: s * 0.58, width: s * 0.52, height: s * 0.46)
    NSBezierPath(ovalIn: glowRect).addClip()
    let glow = NSGradient(colors: [
        NSColor.white.withAlphaComponent(0.55),
        NSColor.white.withAlphaComponent(0.0),
    ])!
    glow.draw(in: glowRect, angle: -90)
    NSGraphicsContext.current?.restoreGraphicsState()

    // ===== 黑色刘海胶囊（挂在屏幕顶中央）=====
    let notchW = s * 0.30, notchH = s * 0.115
    let notchX = (s - notchW) / 2
    let notchY = s - s * 0.055 - notchH
    NSColor.black.setFill()
    NSBezierPath(roundedRect: NSRect(x: notchX, y: notchY, width: notchW, height: notchH),
                 xRadius: s * 0.035, yRadius: s * 0.035).fill()
    // 摄像头小点（白色镂空圆点，刘海正中偏右）
    NSGraphicsContext.current?.compositingOperation = .clear
    let camR = s * 0.022
    NSBezierPath(ovalIn: NSRect(x: notchX + notchW * 0.72 - camR, y: notchY + notchH / 2 - camR,
                                width: camR * 2, height: camR * 2)).fill()
    NSGraphicsContext.current?.compositingOperation = .sourceOver

    // ===== 底部：海平线暗色过渡（压住下半部，突出上部的暖色）=====
    let fade = NSGradient(colors: [
        NSColor.black.withAlphaComponent(0.0),
        NSColor(red: 0.05, green: 0.02, blue: 0.18, alpha: 0.55),
    ])!
    fade.draw(in: NSRect(x: 0, y: 0, width: s, height: s * 0.45), angle: -90)

    // ===== 斜向高光（玻璃质感）=====
    NSGraphicsContext.current?.saveGraphicsState()
    let sheenRect = NSRect(x: 0, y: 0, width: s, height: s)
    bg.addClip()
    let sheen = NSGradient(colors: [
        NSColor.white.withAlphaComponent(0.0),
        NSColor.white.withAlphaComponent(0.28),
        NSColor.white.withAlphaComponent(0.0),
    ])!
    sheen.draw(in: NSRect(x: -s * 0.2, y: s * 0.45, width: s * 1.4, height: s * 0.5), angle: -65)
    NSGraphicsContext.current?.restoreGraphicsState()

    img.unlockFocus()
    return img
}

/// 菜单栏模板图标：电脑屏幕（描边）+ 顶部中央黑色刘海，整体居中。
func drawMenuBarIcon(size: CGFloat) -> NSImage {
    let img = NSImage(size: NSSize(width: size, height: size))
    img.lockFocus()
    let s = size

    // 屏幕轮廓：圆角矩形描边（内部透明）
    let screenW = s * 0.62, screenH = s * 0.44
    let sx = (s - screenW) / 2, sy = (s - screenH) / 2
    let stroke = s * 0.055
    NSColor.black.setStroke()
    let screen = NSBezierPath(roundedRect: NSRect(x: sx, y: sy, width: screenW, height: screenH),
                              xRadius: s * 0.09, yRadius: s * 0.09)
    screen.lineWidth = stroke
    screen.stroke()

    // 刘海：顶部中央的实心黑圆角条（挂在上边框上）
    NSColor.black.setFill()
    let notchW = s * 0.19, notchH = s * 0.08
    NSBezierPath(roundedRect: NSRect(x: s / 2 - notchW / 2,
                                     y: sy + screenH - notchH,
                                     width: notchW, height: notchH),
                 xRadius: s * 0.04, yRadius: s * 0.04).fill()

    img.unlockFocus()
    return img
}

func write(_ img: NSImage, pixels: Int, to dir: URL, name: String) {
    let resized = NSImage(size: NSSize(width: pixels, height: pixels))
    resized.lockFocus()
    img.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
    resized.unlockFocus()
    guard let tiff = resized.tiffRepresentation,
          let out = NSBitmapImageRep(data: tiff),
          let png = out.representation(using: NSBitmapImageRep.FileType.png, properties: [:]) else {
        print("生成失败: \(name)")
        return
    }
    try! png.write(to: dir.appendingPathComponent(name))
}

let outDir = URL(fileURLWithPath: CommandLine.arguments.count > 1
    ? CommandLine.arguments[1] : "build/icons")
try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

let app = drawAppIcon(size: 1024)
write(app, pixels: 1024, to: outDir, name: "icon_512@2x.png")
write(app, pixels: 512, to: outDir, name: "icon_512.png")
write(app, pixels: 256, to: outDir, name: "icon_256@2x.png")
write(app, pixels: 256, to: outDir, name: "icon_256.png")
write(app, pixels: 128, to: outDir, name: "icon_128@2x.png")
write(app, pixels: 128, to: outDir, name: "icon_128.png")
write(app, pixels: 64, to: outDir, name: "icon_32@2x.png")
write(app, pixels: 32, to: outDir, name: "icon_32.png")
write(app, pixels: 32, to: outDir, name: "icon_16@2x.png")
write(app, pixels: 16, to: outDir, name: "icon_16.png")

let menu = drawMenuBarIcon(size: 54)
write(menu, pixels: 54, to: outDir, name: "menubar@3x.png")
write(menu, pixels: 36, to: outDir, name: "menubar@2x.png")
write(menu, pixels: 18, to: outDir, name: "menubar.png")
print("生成完毕 → \(outDir.path)")
