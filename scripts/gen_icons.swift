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

    // ===== 画布：近黑背景（屏幕外围）=====
    NSColor(red: 0.04, green: 0.04, blue: 0.06, alpha: 1).setFill()
    let canvas = NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: s, height: s),
                              xRadius: s * 0.225, yRadius: s * 0.225)
    canvas.fill()

    // ===== 屏幕：圆角矩形（Mac 显示器正面）=====
    let screenX = s * 0.06, screenY = s * 0.10
    let screenW = s * 0.88, screenH = s * 0.78
    let screenRadius = s * 0.09

    // 屏幕内全部内容裁剪到屏幕矩形
    NSGraphicsContext.current?.saveGraphicsState()
    let screenClip = NSBezierPath(roundedRect: NSRect(x: screenX, y: screenY,
                                                      width: screenW, height: screenH),
                                  xRadius: screenRadius, yRadius: screenRadius)
    screenClip.addClip()
    let sw = screenW, sh = screenH
    let sx = screenX, sy = screenY

    // 屏幕内容 1：夜海壁纸渐变
    let sky = NSGradient(colors: [
        NSColor(red: 0.12, green: 0.15, blue: 0.32, alpha: 1),
        NSColor(red: 0.08, green: 0.10, blue: 0.22, alpha: 1),
        NSColor(red: 0.05, green: 0.07, blue: 0.16, alpha: 1),
    ])!
    sky.draw(in: NSRect(x: sx, y: sy, width: sw, height: sh), angle: -90)

    // 屏幕内容 2：星星
    for _ in 0..<40 {
        let x = sx + rnd() * sw
        let y = sy + sh * 0.42 + rnd() * sh * 0.52
        let r = (0.004 + rnd() * 0.008) * s
        NSColor.white.withAlphaComponent(0.25 + rnd() * 0.5).setFill()
        NSBezierPath(ovalIn: NSRect(x: x - r, y: y - r, width: r * 2, height: r * 2)).fill()
    }

    // 屏幕内容 3：硬件刘海（黑色，挂屏幕顶中央）
    let notchW = sw * 0.22, notchH = sh * 0.085
    NSColor.black.setFill()
    NSBezierPath(roundedRect: NSRect(x: sx + (sw - notchW) / 2, y: sy + sh - notchH,
                                     width: notchW, height: notchH),
                 xRadius: s * 0.02, yRadius: s * 0.02).fill()

    // 屏幕内容 4：海面（下 28%）
    let seaH = sh * 0.28
    let seaY = sy
    let sea = NSGradient(colors: [
        NSColor(red: 0.06, green: 0.09, blue: 0.20, alpha: 1),
        NSColor(red: 0.04, green: 0.06, blue: 0.14, alpha: 1),
    ])!
    sea.draw(in: NSRect(x: sx, y: seaY, width: sw, height: seaH), angle: -90)

    // 屏幕内容 5：发光音乐胶囊（悬在海面上方 = App 的灵魂元素）
    let pillW = sw * 0.36, pillH = sh * 0.12
    let pillCX = sx + sw * 0.50, pillCY = sy + sh * 0.55
    NSGraphicsContext.current?.saveGraphicsState()
    let haloRect = NSRect(x: pillCX - s * 0.26, y: pillCY - s * 0.20,
                          width: s * 0.52, height: s * 0.40)
    NSBezierPath(ovalIn: haloRect).addClip()
    let halo = NSGradient(colors: [
        NSColor(red: 1.0, green: 0.92, blue: 0.66, alpha: 0.35),
        NSColor(red: 1.0, green: 0.92, blue: 0.66, alpha: 0.0),
    ])!
    halo.draw(in: haloRect, angle: -90)
    NSGraphicsContext.current?.restoreGraphicsState()
    let pillRect = NSRect(x: pillCX - pillW / 2, y: pillCY - pillH / 2, width: pillW, height: pillH)
    let pill = NSBezierPath(roundedRect: pillRect, xRadius: pillH / 2, yRadius: pillH / 2)
    let pillFill = NSGradient(colors: [
        NSColor(red: 1.0, green: 0.98, blue: 0.93, alpha: 1),
        NSColor(red: 1.0, green: 0.88, blue: 0.62, alpha: 1),
    ])!
    pillFill.draw(in: pillRect, angle: -90)
    // 咬口记号
    NSGraphicsContext.current?.saveGraphicsState()
    let biteRect = NSRect(x: pillCX - s * 0.028, y: pillCY + pillH / 2 - s * 0.024,
                          width: s * 0.056, height: s * 0.026)
    NSBezierPath(roundedRect: biteRect, xRadius: s * 0.01, yRadius: s * 0.01).addClip()
    NSColor(red: 0.55, green: 0.50, blue: 0.40, alpha: 1).setFill()
    biteRect.fill()
    NSGraphicsContext.current?.restoreGraphicsState()

    // 海面倒影（暖光碎斑，对齐胶囊）
    for i in 0..<5 {
        let w = (0.18 - CGFloat(i) * 0.025) * s
        let x = pillCX - w / 2 + (rnd() - 0.5) * s * 0.04
        let y = seaY + seaH - s * 0.03 - CGFloat(i) * s * 0.04
        NSColor(red: 1.0, green: 0.90, blue: 0.62, alpha: 0.26 - CGFloat(i) * 0.04).setFill()
        NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: s * 0.011),
                     xRadius: s * 0.006, yRadius: s * 0.006).fill()
    }

    // 屏幕内容 6：小岛 + 棕榈剪影（海平线上）
    let islandY = seaY + seaH
    NSColor(red: 0.02, green: 0.04, blue: 0.10, alpha: 1).setFill()
    let island = NSBezierPath()
    island.move(to: NSPoint(x: sx + sw * 0.28, y: islandY))
    island.curve(to: NSPoint(x: sx + sw * 0.44, y: islandY + sh * 0.085),
                 controlPoint1: NSPoint(x: sx + sw * 0.33, y: islandY + sh * 0.015),
                 controlPoint2: NSPoint(x: sx + sw * 0.38, y: islandY + sh * 0.07))
    island.line(to: NSPoint(x: sx + sw * 0.60, y: islandY + sh * 0.085))
    island.curve(to: NSPoint(x: sx + sw * 0.75, y: islandY),
                 controlPoint1: NSPoint(x: sx + sw * 0.66, y: islandY + sh * 0.07),
                 controlPoint2: NSPoint(x: sx + sw * 0.70, y: islandY + sh * 0.015))
    island.close()
    island.fill()
    let trunk = NSBezierPath()
    trunk.move(to: NSPoint(x: sx + sw * 0.502, y: islandY + sh * 0.085))
    trunk.curve(to: NSPoint(x: sx + sw * 0.523, y: islandY + sh * 0.20),
                controlPoint1: NSPoint(x: sx + sw * 0.503, y: islandY + sh * 0.125),
                controlPoint2: NSPoint(x: sx + sw * 0.515, y: islandY + sh * 0.17))
    trunk.curve(to: NSPoint(x: sx + sw * 0.536, y: islandY + sh * 0.085),
                controlPoint1: NSPoint(x: sx + sw * 0.527, y: islandY + sh * 0.17),
                controlPoint2: NSPoint(x: sx + sw * 0.522, y: islandY + sh * 0.125))
    trunk.close()
    trunk.fill()
    let fronds = NSBezierPath()
    let top = NSPoint(x: sx + sw * 0.521, y: islandY + sh * 0.20)
    for (dx, dy, c1x, c1y) in [(-0.085, 0.055, -0.045, 0.075), (0.085, 0.055, 0.045, 0.075),
                               (-0.07, -0.012, -0.042, 0.018), (0.07, -0.012, 0.042, 0.018)] {
        fronds.move(to: top)
        fronds.curve(to: NSPoint(x: top.x + sw * CGFloat(dx) * 0.06, y: top.y + sh * CGFloat(dy) * 0.4),
                     controlPoint1: NSPoint(x: top.x + sw * CGFloat(c1x) * 0.06, y: top.y + sh * CGFloat(c1y) * 0.4),
                     controlPoint2: NSPoint(x: top.x + sw * CGFloat(c1x) * 0.04, y: top.y + sh * CGFloat(c1y) * 0.25))
        fronds.close()
    }
    fronds.fill()

    // 暗角（屏幕内）
    let vignette = NSGradient(colors: [
        NSColor.black.withAlphaComponent(0.0),
        NSColor.black.withAlphaComponent(0.20),
    ])!
    vignette.draw(in: NSRect(x: sx, y: sy, width: sw, height: sh), angle: -90)
    NSGraphicsContext.current?.restoreGraphicsState()

    // ===== 屏幕边框（细描边）=====
    NSColor.white.withAlphaComponent(0.10).setStroke()
    let border = NSBezierPath(roundedRect: NSRect(x: screenX, y: screenY,
                                                  width: screenW, height: screenH),
                              xRadius: screenRadius, yRadius: screenRadius)
    border.lineWidth = s * 0.008
    border.stroke()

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
