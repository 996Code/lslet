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

    // 背景：夜空垂直渐变
    let bg = NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: s, height: s), xRadius: s * 0.22, yRadius: s * 0.22)
    bg.addClip()
    let sky = NSGradient(colors: [
        NSColor(red: 0.10, green: 0.13, blue: 0.28, alpha: 1),
        NSColor(red: 0.07, green: 0.09, blue: 0.20, alpha: 1),
        NSColor(red: 0.05, green: 0.07, blue: 0.16, alpha: 1),
    ])!
    sky.draw(in: NSRect(x: 0, y: 0, width: s, height: s), angle: -90)

    // 星星
    for _ in 0..<46 {
        let x = rnd() * s, y = s * 0.35 + rnd() * s * 0.62
        let r = (0.004 + rnd() * 0.010) * s
        let alpha = 0.25 + rnd() * 0.6
        NSColor.white.withAlphaComponent(alpha).setFill()
        NSBezierPath(ovalIn: NSRect(x: x - r, y: y - r, width: r * 2, height: r * 2)).fill()
    }

    // 月亮 + 圆形光晕（右上）
    let moonCX = s * 0.68, moonCY = s * 0.66, moonR = s * 0.13
    NSGraphicsContext.current?.saveGraphicsState()
    let haloRect = NSRect(x: moonCX - moonR * 2.4, y: moonCY - moonR * 2.4,
                          width: moonR * 4.8, height: moonR * 4.8)
    NSBezierPath(ovalIn: haloRect).addClip()
    let halo = NSGradient(colors: [
        NSColor(red: 0.95, green: 0.93, blue: 0.78, alpha: 0.45),
        NSColor(red: 0.95, green: 0.93, blue: 0.78, alpha: 0.0),
    ])!
    halo.draw(in: haloRect, angle: -90)
    NSGraphicsContext.current?.restoreGraphicsState()
    NSColor(red: 0.98, green: 0.96, blue: 0.86, alpha: 1).setFill()
    NSBezierPath(ovalIn: NSRect(x: moonCX - moonR, y: moonCY - moonR, width: moonR * 2, height: moonR * 2)).fill()
    // 月牙阴影（小咬痕，让月亮有立体感）
    NSColor(red: 0.13, green: 0.16, blue: 0.32, alpha: 1).setFill()
    NSBezierPath(ovalIn: NSRect(x: moonCX + moonR * 0.05, y: moonCY + moonR * 0.08,
                                width: moonR * 1.35, height: moonR * 1.35)).fill()

    // 海面（下 1/3）
    let seaRect = NSRect(x: 0, y: 0, width: s, height: s * 0.34)
    let sea = NSGradient(colors: [
        NSColor(red: 0.06, green: 0.10, blue: 0.22, alpha: 1),
        NSColor(red: 0.04, green: 0.07, blue: 0.16, alpha: 1),
    ])!
    sea.draw(in: seaRect, angle: -90)
    // 海面月光倒影（横向光斑）
    for i in 0..<7 {
        let w = (0.10 + rnd() * 0.16) * s
        let x = moonCX - w / 2 + (rnd() - 0.5) * s * 0.12
        let y = s * 0.28 - CGFloat(i) * s * 0.045
        NSColor(red: 0.95, green: 0.93, blue: 0.78, alpha: 0.20 - CGFloat(i) * 0.024).setFill()
        NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: s * 0.012), xRadius: s * 0.006, yRadius: s * 0.006).fill()
    }

    // 小岛剪影（居中，骑在海平线上）
    let islandY = s * 0.34
    let island = NSBezierPath()
    island.move(to: NSPoint(x: s * 0.26, y: islandY))
    island.curve(to: NSPoint(x: s * 0.42, y: islandY + s * 0.10),
                 controlPoint1: NSPoint(x: s * 0.32, y: islandY + s * 0.015),
                 controlPoint2: NSPoint(x: s * 0.36, y: islandY + s * 0.08))
    island.line(to: NSPoint(x: s * 0.60, y: islandY + s * 0.10))
    island.curve(to: NSPoint(x: s * 0.76, y: islandY),
                 controlPoint1: NSPoint(x: s * 0.66, y: islandY + s * 0.08),
                 controlPoint2: NSPoint(x: s * 0.70, y: islandY + s * 0.015))
    island.line(to: NSPoint(x: s * 0.26, y: islandY))
    island.close()
    NSColor(red: 0.03, green: 0.05, blue: 0.12, alpha: 1).setFill()
    island.fill()

    // 棕榈树剪影（岛上）
    NSColor(red: 0.02, green: 0.04, blue: 0.10, alpha: 1).setFill()
    let trunk = NSBezierPath()
    trunk.move(to: NSPoint(x: s * 0.50, y: islandY + s * 0.10))
    trunk.curve(to: NSPoint(x: s * 0.53, y: islandY + s * 0.235),
                controlPoint1: NSPoint(x: s * 0.50, y: islandY + s * 0.15),
                controlPoint2: NSPoint(x: s * 0.52, y: islandY + s * 0.20))
    trunk.curve(to: NSPoint(x: s * 0.545, y: islandY + s * 0.10),
                controlPoint1: NSPoint(x: s * 0.545, y: islandY + s * 0.19),
                controlPoint2: NSPoint(x: s * 0.535, y: islandY + s * 0.14))
    trunk.close()
    trunk.fill()
    let fronds = NSBezierPath()
    let top = NSPoint(x: s * 0.535, y: islandY + s * 0.235)
    for (dx, dy, cx, cy) in [(-0.09, 0.05, -0.05, 0.075), (0.09, 0.05, 0.05, 0.075),
                             (-0.07, -0.01, -0.045, 0.02), (0.07, -0.01, 0.045, 0.02)] {
        fronds.move(to: top)
        fronds.curve(to: NSPoint(x: top.x + s * CGFloat(dx), y: top.y + s * CGFloat(dy)),
                     controlPoint1: NSPoint(x: top.x + s * CGFloat(cx), y: top.y + s * CGFloat(cy)),
                     controlPoint2: NSPoint(x: top.x + s * CGFloat(cx * 0.7), y: top.y + s * CGFloat(cy * 0.5)))
        fronds.close()
    }
    fronds.fill()

    // 内描边（提升精致度）
    NSColor.white.withAlphaComponent(0.10).setStroke()
    let inner = NSBezierPath(roundedRect: NSRect(x: s * 0.012, y: s * 0.012,
                                                 width: s * 0.976, height: s * 0.976),
                             xRadius: s * 0.21, yRadius: s * 0.21)
    inner.lineWidth = s * 0.006
    inner.stroke()

    img.unlockFocus()
    return img
}

/// 菜单栏模板图标：顶部中央带刘海凹陷的圆角屏——单一平滑形状，小尺寸清晰。
func drawMenuBarIcon(size: CGFloat) -> NSImage {
    let img = NSImage(size: NSSize(width: size, height: size))
    img.lockFocus()
    let s = size
    NSColor.black.setFill()

    let w = s * 0.90, h = s * 0.46
    let x0 = (s - w) / 2, y0 = (s - h) / 2
    let r = s * 0.14          // 圆角
    let dip = s * 0.20        // 顶部中央凹陷深度
    let cx = s / 2            // 中线
    let dipHalf = s * 0.11    // 凹陷半宽

    let path = NSBezierPath()
    path.move(to: NSPoint(x: x0 + w - r, y: y0))
    path.curve(to: NSPoint(x: x0 + w, y: y0 + r),
               controlPoint1: NSPoint(x: x0 + w, y: y0),
               controlPoint2: NSPoint(x: x0 + w, y: y0 + r * 0.55))
    path.line(to: NSPoint(x: x0 + w, y: y0 + h - r))
    path.curve(to: NSPoint(x: x0 + w - r, y: y0 + h),
               controlPoint1: NSPoint(x: x0 + w, y: y0 + h - r * 0.55),
               controlPoint2: NSPoint(x: x0 + w, y: y0 + h))

    // 顶边：右段 → 中央凹陷 → 左段（平滑曲线）
    path.curve(to: NSPoint(x: cx, y: y0 + h - dip),
               controlPoint1: NSPoint(x: cx + dipHalf * 1.1, y: y0 + h),
               controlPoint2: NSPoint(x: cx + dipHalf * 0.75, y: y0 + h - dip * 0.15))
    path.curve(to: NSPoint(x: x0 + r, y: y0 + h),
               controlPoint1: NSPoint(x: cx - dipHalf * 0.75, y: y0 + h - dip * 0.15),
               controlPoint2: NSPoint(x: cx - dipHalf * 1.1, y: y0 + h))

    // 左上圆角 + 左缘 + 底部
    path.curve(to: NSPoint(x: x0, y: y0 + h - r),
               controlPoint1: NSPoint(x: x0, y: y0 + h),
               controlPoint2: NSPoint(x: x0, y: y0 + h - r * 0.55))
    path.line(to: NSPoint(x: x0, y: y0 + r))
    path.curve(to: NSPoint(x: x0 + r, y: y0),
               controlPoint1: NSPoint(x: x0, y: y0),
               controlPoint2: NSPoint(x: x0 + r, y: y0))
    path.close()
    path.fill()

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
