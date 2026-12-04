// Uygulama simgesini çizer: koyu degrade zemin üzerinde parlayan bir "dinamik ada".
// Kullanım: swift Tools/make_icon.swift Resources/AppIcon.iconset
import AppKit

let outDir = CommandLine.arguments[1]
try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

func draw(size: Int) -> Data {
    let s = CGFloat(size)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext

    // macOS simge ızgarası: 1024'te 824'lük kare, köşe yarıçapı ~185.
    let inset = s * 100 / 1024
    let body = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let radius = body.width * 0.225
    let bodyPath = CGPath(roundedRect: body, cornerWidth: radius, cornerHeight: radius, transform: nil)

    // Gölge
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.012), blur: s * 0.03,
                  color: NSColor.black.withAlphaComponent(0.45).cgColor)
    ctx.addPath(bodyPath); ctx.setFillColor(NSColor.black.cgColor); ctx.fillPath()
    ctx.restoreGState()

    // Zemin degradesi
    ctx.saveGState()
    ctx.addPath(bodyPath); ctx.clip()
    let bg = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [
        NSColor(red: 0.20, green: 0.16, blue: 0.42, alpha: 1).cgColor,
        NSColor(red: 0.05, green: 0.06, blue: 0.14, alpha: 1).cgColor,
    ] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(bg, start: CGPoint(x: body.minX, y: body.maxY),
                           end: CGPoint(x: body.maxX, y: body.minY), options: [])
    // Yumuşak renkli parıltı
    let glow = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [
        NSColor(red: 0.35, green: 0.75, blue: 1.0, alpha: 0.55).cgColor,
        NSColor(red: 0.35, green: 0.75, blue: 1.0, alpha: 0).cgColor,
    ] as CFArray, locations: [0, 1])!
    let gc = CGPoint(x: body.midX, y: body.midY + body.height * 0.08)
    ctx.drawRadialGradient(glow, startCenter: gc, startRadius: 0, endCenter: gc, endRadius: body.width * 0.55, options: [])
    // Üstten cam yansıması
    let shine = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [
        NSColor.white.withAlphaComponent(0.18).cgColor, NSColor.white.withAlphaComponent(0).cgColor,
    ] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(shine, start: CGPoint(x: body.midX, y: body.maxY),
                           end: CGPoint(x: body.midX, y: body.midY), options: [])
    ctx.restoreGState()

    // Kenar çizgisi
    ctx.addPath(bodyPath)
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.12).cgColor)
    ctx.setLineWidth(max(1, s * 0.004))
    ctx.strokePath()

    // Ada (kapsül)
    let pillW = body.width * 0.62, pillH = body.width * 0.2
    let pill = CGRect(x: body.midX - pillW / 2, y: body.midY - pillH / 2 + body.height * 0.08, width: pillW, height: pillH)
    let pillPath = CGPath(roundedRect: pill, cornerWidth: pillH / 2, cornerHeight: pillH / 2, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: s * 0.05, color: NSColor(red: 0.4, green: 0.8, blue: 1, alpha: 0.8).cgColor)
    ctx.addPath(pillPath); ctx.setFillColor(NSColor.black.cgColor); ctx.fillPath()
    ctx.restoreGState()
    ctx.addPath(pillPath)
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.25).cgColor)
    ctx.setLineWidth(max(1, s * 0.004))
    ctx.strokePath()

    // Adanın içinde: solda yeşil nokta, sağda ekolayzır çubukları
    let dotR = pillH * 0.16
    ctx.setFillColor(NSColor(red: 0.3, green: 0.9, blue: 0.5, alpha: 1).cgColor)
    ctx.fillEllipse(in: CGRect(x: pill.minX + pillH * 0.42, y: pill.midY - dotR, width: dotR * 2, height: dotR * 2))
    let barW = pillH * 0.09
    let heights: [CGFloat] = [0.35, 0.6, 0.45, 0.7]
    for (i, h) in heights.enumerated() {
        let x = pill.maxX - pillH * 0.45 - CGFloat(heights.count - 1 - i) * barW * 1.9
        let bh = pillH * h
        let r = CGRect(x: x, y: pill.midY - bh / 2, width: barW, height: bh)
        ctx.addPath(CGPath(roundedRect: r, cornerWidth: barW / 2, cornerHeight: barW / 2, transform: nil))
        ctx.setFillColor(NSColor(red: 0.45, green: 0.8, blue: 1, alpha: 1).cgColor)
        ctx.fillPath()
    }

    // Altta küçük bir "açılan ada" ipucu: üç yumuşak çizgi
    for i in 0..<3 {
        let w = body.width * (0.42 - CGFloat(i) * 0.1)
        let y = pill.minY - body.height * (0.12 + CGFloat(i) * 0.07)
        let r = CGRect(x: body.midX - w / 2, y: y, width: w, height: pillH * 0.13)
        ctx.addPath(CGPath(roundedRect: r, cornerWidth: r.height / 2, cornerHeight: r.height / 2, transform: nil))
        ctx.setFillColor(NSColor.white.withAlphaComponent(0.22 - CGFloat(i) * 0.06).cgColor)
        ctx.fillPath()
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for base in [16, 32, 128, 256, 512] {
    try! draw(size: base).write(to: URL(fileURLWithPath: "\(outDir)/icon_\(base)x\(base).png"))
    try! draw(size: base * 2).write(to: URL(fileURLWithPath: "\(outDir)/icon_\(base)x\(base)@2x.png"))
}
