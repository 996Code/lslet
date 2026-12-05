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

    let bg = NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: s, height: s),
                          xRadius: s * 0.225, yRadius: s * 0.225)
    bg.addClip()

    // 夜空
    let sky = NSGradient(colors: [
        NSColor(red: 0.13, green: 0.16, blue: 0.34, alpha: 1),
        NSColor(red: 0.09, green: 0.11, blue: 0.24, alpha: 1),
        NSColor(red: 0.06, green: 0.08, blue: 0.18, alpha: 1),
    ])!
    sky.draw(in: NSRect(x: 0, y: 0, width: s, height: s), angle: -90)

    // 星星
    for _ in 0..<50 {
        let x = rnd() * s
        let y = s * 0.45 + rnd() * s * 0.52
        let big = rnd() > 0.82
        let r = (big ? 0.007 : 0.0035 + rnd() * 0.006) * s
        NSColor.white.withAlphaComponent(big ? 0.85 : 0.25 + rnd() * 0.45).setFill()
        NSBezierPath(ovalIn: NSRect(x: x - r, y: y - r, width: r * 2, height: r * 2)).fill()
    }

    // 海面（下 0.30）
    let seaTop = s * 0.30
    let sea = NSGradient(colors: [
        NSColor(red: 0.07, green: 0.10, blue: 0.24, alpha: 1),
        NSColor(red: 0.05, green: 0.07, blue: 0.16, alpha: 1),
    ])!
    sea.draw(in: NSRect(x: 0, y: 0, width: s, height: seaTop), angle: -90)

    // 小岛 + 棕榈（矮，居中偏左）
    let islandY = seaTop
    NSColor(red: 0.03, green: 0.05, blue: 0.12, alpha: 1).setFill()
    let island = NSBezierPath()
    island.move(to: NSPoint(x: s * 0.30, y: islandY))
    island.curve(to: NSPoint(x: s * 0.46, y: islandY + s * 0.075),
                 controlPoint1: NSPoint(x: s * 0.36, y: islandY + s * 0.012),
                 controlPoint2: NSPoint(x: s * 0.40, y: islandY + s * 0.06))
    island.line(to: NSPoint(x: s * 0.58, y: islandY + s * 0.075))
    island.curve(to: NSPoint(x: s * 0.72, y: islandY),
                 controlPoint1: NSPoint(x: s * 0.64, y: islandY + s * 0.06),
                 controlPoint2: NSPoint(x: s * 0.68, y: islandY + s * 0.012))
    island.close()
    island.fill()
    NSColor(red: 0.02, green: 0.04, blue: 0.10, alpha: 1).setFill()
    let palmTop = islandY + s * 0.075
    let trunk = NSBezierPath()
    trunk.move(to: NSPoint(x: s * 0.502, y: palmTop))
    trunk.curve(to: NSPoint(x: s * 0.522, y: palmTop + s * 0.05),
                controlPoint1: NSPoint(x: s * 0.503, y: palmTop + s * 0.02),
                controlPoint2: NSPoint(x: s * 0.515, y: palmTop + s * 0.035))
    trunk.curve(to: NSPoint(x: s * 0.534, y: palmTop),
                controlPoint1: NSPoint(x: s * 0.526, y: palmTop + s * 0.035),
                controlPoint2: NSPoint(x: s * 0.522, y: palmTop + s * 0.02))
    trunk.close()
    trunk.fill()
    let fronds = NSBezierPath()
    let top = NSPoint(x: s * 0.521, y: palmTop + s * 0.05)
    for (dx, dy, c1x, c1y) in [(-0.075, 0.045, -0.04, 0.065), (0.075, 0.045, 0.04, 0.065),
                               (-0.06, -0.01, -0.038, 0.015), (0.06, -0.01, 0.038, 0.015)] {
        fronds.move(to: top)
        fronds.curve(to: NSPoint(x: top.x + s * CGFloat(dx), y: top.y + s * CGFloat(dy)),
                     controlPoint1: NSPoint(x: top.x + s * CGFloat(c1x), y: top.y + s * CGFloat(c1y)),
                     controlPoint2: NSPoint(x: top.x + s * CGFloat(c1x * 0.6), y: top.y + s * CGFloat(c1y * 0.5)))
        fronds.close()
    }
    fronds.fill()

    // ===== 主角：发光刘海胶囊（悬在小岛上空）=====
    let pillW = s * 0.36, pillH = s * 0.115
    let pillCX = s * 0.50, pillCY = s * 0.62
    // 大光晕（圆形裁剪，柔和）
    NSGraphicsContext.current?.saveGraphicsState()
    let haloRect = NSRect(x: pillCX - s * 0.34, y: pillCY - s * 0.26,
                          width: s * 0.68, height: s * 0.52)
    NSBezierPath(ovalIn: haloRect).addClip()
    let halo = NSGradient(colors: [
        NSColor(red: 1.0, green: 0.92, blue: 0.66, alpha: 0.30),
        NSColor(red: 1.0, green: 0.92, blue: 0.66, alpha: 0.0),
    ])!
    halo.draw(in: haloRect, angle: -90)
    NSGraphicsContext.current?.restoreGraphicsState()
    // 胶囊：暖白渐变 + 底部微阴影
    let pillRect = NSRect(x: pillCX - pillW / 2, y: pillCY - pillH / 2, width: pillW, height: pillH)
    NSColor.black.withAlphaComponent(0.25).setFill()
    NSBezierPath(roundedRect: pillRect.offsetBy(dx: 0, dy: -s * 0.008),
                 xRadius: pillH / 2, yRadius: pillH / 2).fill()
    let pill = NSBezierPath(roundedRect: pillRect, xRadius: pillH / 2, yRadius: pillH / 2)
    let pillFill = NSGradient(colors: [
        NSColor(red: 1.0, green: 0.99, blue: 0.94, alpha: 1),
        NSColor(red: 1.0, green: 0.90, blue: 0.64, alpha: 1),
    ])!
    pillFill.draw(in: pillRect, angle: -90)
    pill.stroke()
    // 品牌记号：胶囊顶部中央的小刘海咬口（天空色小凹槽）
    NSGraphicsContext.current?.saveGraphicsState()
    let biteRect = NSRect(x: pillCX - s * 0.032, y: pillCY + pillH / 2 - s * 0.028,
                          width: s * 0.064, height: s * 0.03)
    NSBezierPath(roundedRect: biteRect, xRadius: s * 0.012, yRadius: s * 0.012).addClip()
    NSColor(red: 0.55, green: 0.52, blue: 0.42, alpha: 1).setFill()
    NSRect(biteRect).fill()
    NSGraphicsContext.current?.restoreGraphicsState()

    // 海面暖光倒影（对齐胶囊）
    for i in 0..<5 {
        let w = (0.20 - CGFloat(i) * 0.028) * s
        let x = pillCX - w / 2 + (rnd() - 0.5) * s * 0.04
        let y = seaTop - s * 0.025 - CGFloat(i) * s * 0.04
        NSColor(red: 1.0, green: 0.90, blue: 0.62, alpha: 0.28 - CGFloat(i) * 0.04).setFill()
        NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: s * 0.012),
                     xRadius: s * 0.006, yRadius: s * 0.006).fill()
    }

    // 暗角
    let vignette = NSGradient(colors: [
        NSColor.black.withAlphaComponent(0.0),
        NSColor.black.withAlphaComponent(0.20),
    ])!
    vignette.draw(in: NSRect(x: 0, y: 0, width: s, height: s), angle: -90)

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
