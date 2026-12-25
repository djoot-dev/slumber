import AppKit
import CoreGraphics
import Foundation

func nsColor(hex: UInt32, alpha: CGFloat = 1.0) -> NSColor {
    let r = CGFloat((hex >> 16) & 0xFF) / 255.0
    let g = CGFloat((hex >> 8) & 0xFF) / 255.0
    let b = CGFloat(hex & 0xFF) / 255.0
    return NSColor(srgbRed: r, green: g, blue: b, alpha: alpha)
}

func loadCGImage(at url: URL) throws -> CGImage {
    guard let img = NSImage(contentsOf: url),
          let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
        throw NSError(domain: "CreativeError", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to load \(url.path)"])
    }
    return cg
}

func drawPhone(
    in ctx: CGContext,
    screenshot: CGImage,
    centerX: CGFloat,
    bottomY: CGFloat,
    screenW: CGFloat,
    bezel: CGFloat,
    rotationDegrees: CGFloat = 0,
    glowHex: UInt32 = 0xF59E0B,
    glowAlpha: CGFloat = 0.24
) {
    let aspect = CGFloat(screenshot.width) / CGFloat(screenshot.height)
    let screenH = screenW / aspect
    let frameW = screenW + bezel * 2
    let frameH = screenH + bezel * 2
    let outerRadius = frameW * 0.148
    let screenRadius = screenW * 0.128

    ctx.saveGState()
    let pivotX = centerX
    let pivotY = bottomY + frameH / 2
    ctx.translateBy(x: pivotX, y: pivotY)
    if rotationDegrees != 0 {
        ctx.rotate(by: rotationDegrees * .pi / 180.0)
    }

    let frameRect = NSRect(x: -frameW / 2, y: -frameH / 2, width: frameW, height: frameH)
    let screenRect = NSRect(x: -screenW / 2, y: -screenH / 2, width: screenW, height: screenH)

    // Soft drop shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -24), blur: 90, color: nsColor(hex: glowHex, alpha: glowAlpha).cgColor)
    let shadowPath = NSBezierPath(roundedRect: frameRect, xRadius: outerRadius, yRadius: outerRadius)
    nsColor(hex: 0x0F0F12).setFill()
    shadowPath.fill()
    ctx.restoreGState()

    // Outer titanium rim
    let outerPath = NSBezierPath(roundedRect: frameRect, xRadius: outerRadius, yRadius: outerRadius)
    nsColor(hex: 0x18181B).setFill()
    outerPath.fill()
    nsColor(hex: 0x52525B, alpha: 0.85).setStroke()
    outerPath.lineWidth = max(4, bezel * 0.22)
    outerPath.stroke()

    // Inner bezel
    let innerRect = frameRect.insetBy(dx: bezel * 0.22, dy: bezel * 0.22)
    let innerPath = NSBezierPath(roundedRect: innerRect, xRadius: outerRadius - bezel * 0.2, yRadius: outerRadius - bezel * 0.2)
    nsColor(hex: 0x09090B).setFill()
    innerPath.fill()

    // Clipped screenshot
    ctx.saveGState()
    let clipPath = CGPath(roundedRect: screenRect, cornerWidth: screenRadius, cornerHeight: screenRadius, transform: nil)
    ctx.addPath(clipPath)
    ctx.clip()
    ctx.draw(screenshot, in: screenRect)
    ctx.restoreGState()

    // Subtle glass hairline
    let glassPath = NSBezierPath(roundedRect: screenRect, xRadius: screenRadius, yRadius: screenRadius)
    nsColor(hex: 0xFFFFFF, alpha: 0.09).setStroke()
    glassPath.lineWidth = 2
    glassPath.stroke()

    ctx.restoreGState()
}

func drawPill(
    text: String,
    origin: CGPoint,
    fontSize: CGFloat,
    accentHex: UInt32,
    kern: CGFloat = 2.0,
    fillAlpha: CGFloat = 0.14,
    strokeAlpha: CGFloat = 0.36
) -> CGSize {
    let attrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: fontSize, weight: .bold),
        .foregroundColor: nsColor(hex: accentHex),
        .kern: kern
    ]
    let str = NSAttributedString(string: text, attributes: attrs)
    let sz = str.size()
    let padX = fontSize * 0.95
    let padY = fontSize * 0.44
    let rect = NSRect(x: origin.x, y: origin.y, width: sz.width + padX * 2, height: sz.height + padY * 2)

    let path = NSBezierPath(roundedRect: rect, xRadius: rect.height / 2, yRadius: rect.height / 2)
    nsColor(hex: accentHex, alpha: fillAlpha).setFill()
    path.fill()
    nsColor(hex: accentHex, alpha: strokeAlpha).setStroke()
    path.lineWidth = 2.5
    path.stroke()

    str.draw(at: NSPoint(x: rect.minX + padX, y: rect.minY + padY - 1))
    return rect.size
}

func exportOpaquePNG(rep: NSBitmapImageRep, width: Int, height: Int, to url: URL) throws {
    guard let finalCG = rep.cgImage else {
        throw NSError(domain: "CreativeError", code: 4, userInfo: [NSLocalizedDescriptionKey: "Missing CGImage"])
    }
    guard let opaqueCtx = CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    ) else {
        throw NSError(domain: "CreativeError", code: 5, userInfo: [NSLocalizedDescriptionKey: "Failed to create opaque context"])
    }
    opaqueCtx.draw(finalCG, in: CGRect(x: 0, y: 0, width: width, height: height))
    guard let opaqueImage = opaqueCtx.makeImage() else {
        throw NSError(domain: "CreativeError", code: 6, userInfo: [NSLocalizedDescriptionKey: "Failed to create opaque image"])
    }
    let finalRep = NSBitmapImageRep(cgImage: opaqueImage)
    guard let pngData = finalRep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "CreativeError", code: 7, userInfo: [NSLocalizedDescriptionKey: "Failed to encode PNG"])
    }
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try pngData.write(to: url)
    print("Generated \(url.path) (\(width)x\(height))")
}

func makeCanvas(width: Int, height: Int) throws -> (NSBitmapImageRep, NSGraphicsContext, CGContext) {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: width,
        pixelsHigh: height,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .calibratedRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else {
        throw NSError(domain: "CreativeError", code: 2, userInfo: [NSLocalizedDescriptionKey: "Failed to allocate bitmap"])
    }
    rep.size = NSSize(width: CGFloat(width), height: CGFloat(height))
    guard let nsCtx = NSGraphicsContext(bitmapImageRep: rep) else {
        throw NSError(domain: "CreativeError", code: 3, userInfo: [NSLocalizedDescriptionKey: "Failed to create NSGraphicsContext"])
    }
    return (rep, nsCtx, nsCtx.cgContext)
}

func renderProductPageHeader(baseDir: URL, iconURL: URL) throws {
    let w = 3840
    let h = 1646
    let width = CGFloat(w)
    let height = CGFloat(h)

    let shotSleeping = try loadCGImage(at: baseDir.appendingPathComponent("raw/01-home-sleeping.png"))
    let shotTrends = try loadCGImage(at: baseDir.appendingPathComponent("raw/04-trends.png"))
    let iconCG = try loadCGImage(at: iconURL)

    let (rep, nsCtx, ctx) = try makeCanvas(width: w, height: h)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = nsCtx
    ctx.interpolationQuality = .high
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    let cs = CGColorSpaceCreateDeviceRGB()

    // Background gradient
    let bgColors = [
        nsColor(hex: 0x0C0906).cgColor,
        nsColor(hex: 0x040405).cgColor,
        nsColor(hex: 0x000000).cgColor
    ] as CFArray
    if let grad = CGGradient(colorsSpace: cs, colors: bgColors, locations: [0.0, 0.55, 1.0]) {
        ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: height), end: CGPoint(x: width, y: 0), options: [])
    }

    // Warm amber radial glow behind right-side phones
    let glowColors = [
        nsColor(hex: 0xF59E0B, alpha: 0.28).cgColor,
        nsColor(hex: 0xF59E0B, alpha: 0.10).cgColor,
        nsColor(hex: 0xF59E0B, alpha: 0.0).cgColor
    ] as CFArray
    if let glow = CGGradient(colorsSpace: cs, colors: glowColors, locations: [0.0, 0.45, 1.0]) {
        let center = CGPoint(x: width * 0.72, y: height * 0.42)
        ctx.drawRadialGradient(glow, startCenter: center, startRadius: 40, endCenter: center, endRadius: height * 0.95, options: [])
    }

    // Subtle secondary glow behind left icon
    let leftGlowColors = [
        nsColor(hex: 0xF59E0B, alpha: 0.14).cgColor,
        nsColor(hex: 0xF59E0B, alpha: 0.0).cgColor
    ] as CFArray
    if let lGlow = CGGradient(colorsSpace: cs, colors: leftGlowColors, locations: [0.0, 1.0]) {
        let center = CGPoint(x: 340, y: height - 380)
        ctx.drawRadialGradient(lGlow, startCenter: center, startRadius: 10, endCenter: center, endRadius: 550, options: [])
    }

    // Left Column: Brand + Headline + Subline + Pills
    let leftX: CGFloat = 240

    // Rounded app icon
    let iconSize: CGFloat = 152
    let iconRect = NSRect(x: leftX, y: height - 390, width: iconSize, height: iconSize)
    ctx.saveGState()
    let iconClip = CGPath(roundedRect: iconRect, cornerWidth: 36, cornerHeight: 36, transform: nil)
    ctx.addPath(iconClip)
    ctx.clip()
    ctx.draw(iconCG, in: iconRect)
    ctx.restoreGState()

    // Wordmark next to icon
    let brandAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 96, weight: .bold),
        .foregroundColor: nsColor(hex: 0xF5EFE6),
        .kern: -2.0
    ]
    NSAttributedString(string: "slumber.", attributes: brandAttrs)
        .draw(at: NSPoint(x: leftX + iconSize + 36, y: iconRect.minY + 18))

    // Main Headline
    let headlinePara = NSMutableParagraphStyle()
    headlinePara.lineSpacing = 12
    let headlineAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 132, weight: .bold),
        .foregroundColor: nsColor(hex: 0xF5EFE6),
        .kern: -2.5,
        .paragraphStyle: headlinePara
    ]
    let headlineStr = NSAttributedString(string: "Calm baby sleep tracking\nfor dark nurseries.", attributes: headlineAttrs)
    headlineStr.draw(in: NSRect(x: leftX, y: height - 860, width: 1760, height: 380))

    // Subline
    let subAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 52, weight: .medium),
        .foregroundColor: nsColor(hex: 0xA8A29E)
    ]
    NSAttributedString(string: "One-tap sleep, feeds & diapers • Smart wake windows • 100% private", attributes: subAttrs)
        .draw(at: NSPoint(x: leftX, y: height - 975))

    // Feature pills row
    var pillX = leftX
    let pillY = height - 1145
    for label in ["LIVE ACTIVITIES", "QUICK TRACKERS", "WIDGETS & SIRI"] {
        let sz = drawPill(text: label, origin: CGPoint(x: pillX, y: pillY), fontSize: 34, accentHex: 0xF59E0B, kern: 2.2)
        pillX += sz.width + 24
    }

    // Right side: Two staggered dark-titanium phones
    // Back phone (Trends)
    drawPhone(
        in: ctx,
        screenshot: shotTrends,
        centerX: width * 0.84,
        bottomY: -470,
        screenW: 780,
        bezel: 24,
        rotationDegrees: -5.5,
        glowHex: 0xF59E0B,
        glowAlpha: 0.18
    )

    // Front phone (Active Sleep)
    drawPhone(
        in: ctx,
        screenshot: shotSleeping,
        centerX: width * 0.66,
        bottomY: -320,
        screenW: 830,
        bezel: 26,
        rotationDegrees: 2.5,
        glowHex: 0xF59E0B,
        glowAlpha: 0.28
    )

    NSGraphicsContext.restoreGraphicsState()
    try exportOpaquePNG(
        rep: rep,
        width: w,
        height: h,
        to: baseDir.appendingPathComponent("creative/product-page-header-3840x1646.png")
    )
}

func renderSearchResults(baseDir: URL) throws {
    let w = 3840
    let h = 2560
    let width = CGFloat(w)
    let height = CGFloat(h)

    let shotSleeping = try loadCGImage(at: baseDir.appendingPathComponent("raw/01-home-sleeping.png"))
    let shotQuickTrackers = try loadCGImage(at: baseDir.appendingPathComponent("raw/03-quick-trackers.png"))
    let shotTrends = try loadCGImage(at: baseDir.appendingPathComponent("raw/04-trends.png"))

    let (rep, nsCtx, ctx) = try makeCanvas(width: w, height: h)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = nsCtx
    ctx.interpolationQuality = .high
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    let cs = CGColorSpaceCreateDeviceRGB()

    // Background gradient
    let bgColors = [
        nsColor(hex: 0x0D0A06).cgColor,
        nsColor(hex: 0x050506).cgColor,
        nsColor(hex: 0x000000).cgColor
    ] as CFArray
    if let grad = CGGradient(colorsSpace: cs, colors: bgColors, locations: [0.0, 0.55, 1.0]) {
        ctx.drawLinearGradient(grad, start: CGPoint(x: width / 2, y: height), end: CGPoint(x: width / 2, y: 0), options: [])
    }

    // Central warm amber glow
    let glowColors = [
        nsColor(hex: 0xF59E0B, alpha: 0.28).cgColor,
        nsColor(hex: 0xF59E0B, alpha: 0.09).cgColor,
        nsColor(hex: 0xF59E0B, alpha: 0.0).cgColor
    ] as CFArray
    if let glow = CGGradient(colorsSpace: cs, colors: glowColors, locations: [0.0, 0.45, 1.0]) {
        let center = CGPoint(x: width * 0.5, y: height * 0.52)
        ctx.drawRadialGradient(glow, startCenter: center, startRadius: 60, endCenter: center, endRadius: width * 0.52, options: [])
    }

    // Centered top header
    let eyebrowText = "NIGHT-FRIENDLY BABY SLEEP TRACKER"
    let eyebrowFontSize: CGFloat = 44
    let eyebrowAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: eyebrowFontSize, weight: .bold),
        .foregroundColor: nsColor(hex: 0xF59E0B),
        .kern: 3.5
    ]
    let eSize = NSAttributedString(string: eyebrowText, attributes: eyebrowAttrs).size()
    let pillW = eSize.width + eyebrowFontSize * 1.9
    _ = drawPill(
        text: eyebrowText,
        origin: CGPoint(x: (width - pillW) / 2, y: height - 265),
        fontSize: eyebrowFontSize,
        accentHex: 0xF59E0B,
        kern: 3.5
    )

    let centerPara = NSMutableParagraphStyle()
    centerPara.alignment = .center

    let headlineAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 162, weight: .bold),
        .foregroundColor: nsColor(hex: 0xF5EFE6),
        .kern: -3.0,
        .paragraphStyle: centerPara
    ]
    NSAttributedString(string: "Track every nap in one tap.", attributes: headlineAttrs)
        .draw(in: NSRect(x: 160, y: height - 510, width: width - 320, height: 210))

    let subAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 64, weight: .medium),
        .foregroundColor: nsColor(hex: 0xA8A29E),
        .paragraphStyle: centerPara
    ]
    NSAttributedString(string: "Pure OLED black • Smart wake windows • Optional quick trackers", attributes: subAttrs)
        .draw(in: NSRect(x: 160, y: height - 620, width: width - 320, height: 90))

    // 3-phone editorial showcase along the bottom
    // Left phone (Quick Trackers)
    drawPhone(
        in: ctx,
        screenshot: shotQuickTrackers,
        centerX: width * 0.22,
        bottomY: -540,
        screenW: 920,
        bezel: 26,
        rotationDegrees: 4.5,
        glowHex: 0xF59E0B,
        glowAlpha: 0.16
    )

    // Right phone (Trends)
    drawPhone(
        in: ctx,
        screenshot: shotTrends,
        centerX: width * 0.78,
        bottomY: -540,
        screenW: 920,
        bezel: 26,
        rotationDegrees: -4.5,
        glowHex: 0xF59E0B,
        glowAlpha: 0.16
    )

    // Center hero phone (Active Sleep)
    drawPhone(
        in: ctx,
        screenshot: shotSleeping,
        centerX: width * 0.50,
        bottomY: -440,
        screenW: 1000,
        bezel: 28,
        rotationDegrees: 0,
        glowHex: 0xF59E0B,
        glowAlpha: 0.30
    )

    NSGraphicsContext.restoreGraphicsState()
    try exportOpaquePNG(
        rep: rep,
        width: w,
        height: h,
        to: baseDir.appendingPathComponent("creative/search-results-3840x2560.png")
    )
}

let baseDir = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : FileManager.default.currentDirectoryPath)
let iconURL = baseDir.deletingLastPathComponent().appendingPathComponent("slumber/Assets.xcassets/AppIcon.appiconset/AppIcon.png")

try renderProductPageHeader(baseDir: baseDir, iconURL: iconURL)
try renderSearchResults(baseDir: baseDir)
