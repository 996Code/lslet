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
    // 统一坐标：P(水平分数, 距顶部分数)——消除底原点坐标系的心智负担
    func P(_ fx: CGFloat, _ fy: CGFloat) -> NSPoint {
        NSPoint(x: fx * s, y: s * (1 - fy))
    }

    let bg = NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: s, height: s),
                          xRadius: s * 0.225, yRadius: s * 0.225)
    bg.addClip()

    // ===== 天空（上 55%）：浅蓝渐变 =====
    let sky = NSGradient(colors: [
        NSColor(red: 0.80, green: 0.91, blue: 0.97, alpha: 1),
        NSColor(red: 0.58, green: 0.82, blue: 0.94, alpha: 1),
    ])!
    sky.draw(in: NSRect(x: 0, y: 0, width: s, height: s), angle: 90)

    // ===== 海鸥（简笔 M 弧线）=====
    NSColor(red: 0.25, green: 0.35, blue: 0.45, alpha: 0.7).setStroke()
    for (gx, gy, gw) in [(0.30, 0.20, 0.10), (0.44, 0.13, 0.08), (0.63, 0.17, 0.09)] {
        let g = NSBezierPath()
        g.move(to: P(gx - gw / 2, gy))
        g.curve(to: P(gx + gw / 2, gy),
                controlPoint1: P(gx - gw * 0.2, gy + 0.045),
                controlPoint2: P(gx + gw * 0.2, gy + 0.045))
        g.lineWidth = s * 0.018
        g.lineCapStyle = .round
        g.stroke()
    }

    // ===== 海面（下 45%）：蓝渐变 =====
    let seaTop = 0.55
    let sea = NSGradient(colors: [
        NSColor(red: 0.36, green: 0.68, blue: 0.86, alpha: 1),
        NSColor(red: 0.18, green: 0.44, blue: 0.66, alpha: 1),
    ])!
    sea.draw(in: NSRect(x: 0, y: s * (1 - 0.45), width: s, height: s * 0.45), angle: -90)

    // ===== 礁石：青苔帽 + 岩石身 =====
    let rock = NSBezierPath()
    rock.move(to: P(0.16, 0.58))
    rock.curve(to: P(0.44, 0.30),
               controlPoint1: P(0.20, 0.46),
               controlPoint2: P(0.30, 0.34))
    rock.curve(to: P(0.58, 0.285),
               controlPoint1: P(0.52, 0.295),
               controlPoint2: P(0.55, 0.29))
    rock.curve(to: P(0.84, 0.58),
               controlPoint1: P(0.66, 0.29),
               controlPoint2: P(0.78, 0.44))
    rock.line(to: P(0.16, 0.58))
    rock.close()
    let rockFill = NSGradient(colors: [
        NSColor(red: 0.65, green: 0.50, blue: 0.34, alpha: 1),
        NSColor(red: 0.52, green: 0.40, blue: 0.28, alpha: 1),
    ])!
    rockFill.draw(in: rock, angle: -90)

    // 青苔帽
    let moss = NSBezierPath()
    moss.move(to: P(0.24, 0.46))
    moss.curve(to: P(0.46, 0.30),
               controlPoint1: P(0.28, 0.38),
               controlPoint2: P(0.36, 0.31))
    moss.curve(to: P(0.66, 0.32),
               controlPoint1: P(0.53, 0.30),
               controlPoint2: P(0.60, 0.31))
    moss.curve(to: P(0.78, 0.47),
               controlPoint1: P(0.71, 0.33),
               controlPoint2: P(0.76, 0.40))
    moss.curve(to: P(0.24, 0.46),
               controlPoint1: P(0.60, 0.44),
               controlPoint2: P(0.38, 0.48))
    moss.close()
    let mossFill = NSGradient(colors: [
        NSColor(red: 0.45, green: 0.60, blue: 0.38, alpha: 1),
        NSColor(red: 0.34, green: 0.50, blue: 0.32, alpha: 1),
    ])!
    mossFill.draw(in: moss, angle: -90)

    // 白色鸟粪条纹
    NSColor.white.withAlphaComponent(0.55).setFill()
    for (sx2, sy2, sw2, sh2) in [(0.42, 0.34, 0.022, 0.10), (0.52, 0.33, 0.02, 0.12), (0.60, 0.36, 0.018, 0.09)] {
        NSBezierPath(roundedRect: NSRect(x: s * sx2, y: s * (1 - sy2 - sh2), width: s * sw2, height: s * sh2),
                     xRadius: s * 0.01, yRadius: s * 0.01).fill()
    }

    // ===== 浪花：水线白沫带 + 礁石基部白浪 =====
    NSColor.white.withAlphaComponent(0.85).setFill()
    NSBezierPath(roundedRect: NSRect(x: s * 0.10, y: s * (1 - 0.575), width: s * 0.80, height: s * 0.028),
                 xRadius: s * 0.014, yRadius: s * 0.014).fill()
    NSColor.white.withAlphaComponent(0.45).setFill()
    NSBezierPath(ovalIn: NSRect(x: s * 0.08, y: s * (1 - 0.56), width: s * 0.30, height: s * 0.06)).fill()
    NSBezierPath(ovalIn: NSRect(x: s * 0.62, y: s * (1 - 0.56), width: s * 0.30, height: s * 0.06)).fill()

    // ===== 海面波纹 =====
    NSColor.white.withAlphaComponent(0.5).setStroke()
    for (wx, wy, ww) in [(0.24, 0.66, 0.16), (0.66, 0.72, 0.14)] {
        let wv = NSBezierPath()
        wv.move(to: P(wx, wy))
        wv.curve(to: P(wx + ww, wy),
                 controlPoint1: P(wx + ww * 0.3, wy + 0.03),
                 controlPoint2: P(wx + ww * 0.7, wy + 0.03))
        wv.lineWidth = s * 0.014
        wv.lineCapStyle = .round
        wv.stroke()
    }

    img.unlockFocus()
    return img
}

/// 菜单栏模板图标：黑色礁石小岛剪影（立于水线上），透明底。
func drawMenuBarIcon(size: CGFloat) -> NSImage {
    let img = NSImage(size: NSSize(width: size, height: size))
    img.lockFocus()
    let s = size
    NSColor.black.setFill()

    // 礁石丘（顶部圆弧、底部略宽）
    let rock = NSBezierPath()
    rock.move(to: NSPoint(x: s * 0.16, y: s * 0.24))
    rock.curve(to: NSPoint(x: s * 0.50, y: s * 0.72),
               controlPoint1: NSPoint(x: s * 0.24, y: s * 0.44),
               controlPoint2: NSPoint(x: s * 0.34, y: s * 0.66))
    rock.curve(to: NSPoint(x: s * 0.84, y: s * 0.24),
               controlPoint1: NSPoint(x: s * 0.66, y: s * 0.66),
               controlPoint2: NSPoint(x: s * 0.76, y: s * 0.44))
    rock.line(to: NSPoint(x: s * 0.16, y: s * 0.24))
    rock.close()
    rock.fill()

    // 水线（横贯底部的圆角细条，中段留白断开成两截更像海浪）
    NSBezierPath(roundedRect: NSRect(x: s * 0.06, y: s * 0.10, width: s * 0.34, height: s * 0.10),
                 xRadius: s * 0.05, yRadius: s * 0.05).fill()
    NSBezierPath(roundedRect: NSRect(x: s * 0.52, y: s * 0.10, width: s * 0.30, height: s * 0.10),
                 xRadius: s * 0.05, yRadius: s * 0.05).fill()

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
