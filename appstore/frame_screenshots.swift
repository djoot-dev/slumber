import AppKit
import CoreGraphics
import Foundation

struct SlideSpec {
    let inputFile: String
    let outputFile: String
    let eyebrow: String
    let headline: String
    let subtitle: String
    let accentHex: UInt32
}

let slides: [SlideSpec] = [
    SlideSpec(
        inputFile: "raw/01-home-sleeping.png",
        outputFile: "01-one-tap-tracking.png",
        eyebrow: "NIGHT-FRIENDLY DESIGN",
        headline: "Track every nap\nin one tap",
        subtitle: "Pure OLED black & warm amber for dark nurseries",
        accentHex: 0xF59E0B
    ),
    SlideSpec(
        inputFile: "raw/02-home-awake.png",
        outputFile: "02-smart-predictions.png",
        eyebrow: "WAKE-WINDOW PREDICTIONS",
        headline: "Know when the next\nsleep is coming",
        subtitle: "Adaptive predictions & silent sleep-window alerts",
        accentHex: 0xF59E0B
    ),
    SlideSpec(
        inputFile: "raw/03-quick-trackers.png",
        outputFile: "03-quick-trackers.png",
        eyebrow: "OPT-IN QUICK TRACKERS",
        headline: "Diapers, feeds & pumping\nin one tap",
        subtitle: "Enable only what you need — zero clutter",
        accentHex: 0xF59E0B
    ),
    SlideSpec(
        inputFile: "raw/04-trends.png",
        outputFile: "04-trends-rhythm.png",
        eyebrow: "TRENDS & 24-HOUR RHYTHM",
        headline: "See sleep & feed patterns\nat a glance",
        subtitle: "Daily totals, averages & 24-hour rhythm charts",
        accentHex: 0xF59E0B
    ),
    SlideSpec(
        inputFile: "raw/05-multi-baby.png",
        outputFile: "05-multi-baby.png",
        eyebrow: "TWINS & SIBLINGS",
        headline: "Track every baby\nside by side",
        subtitle: "Individual timelines, trackers & OLED-safe colors",
        accentHex: 0x60A5FA
    ),
    SlideSpec(
        inputFile: "raw/06-profile.png",
        outputFile: "06-baby-profile.png",
        eyebrow: "100% PRIVATE & ICLOUD SYNC",
        headline: "Tailored to your\nbaby's age",
        subtitle: "No accounts, no ads — optional iCloud sharing",
        accentHex: 0xF59E0B
    )
]

func nsColor(hex: UInt32, alpha: CGFloat = 1.0) -> NSColor {
    let r = CGFloat((hex >> 16) & 0xFF) / 255.0
    let g = CGFloat((hex >> 8) & 0xFF) / 255.0
    let b = CGFloat(hex & 0xFF) / 255.0
    return NSColor(srgbRed: r, green: g, blue: b, alpha: alpha)
}

func renderSlide(_ spec: SlideSpec, baseDir: URL) throws {
    let canvasW: Int = 1320
    let canvasH: Int = 2868
    let width = CGFloat(canvasW)
    let height = CGFloat(canvasH)

    let inputURL = baseDir.appendingPathComponent(spec.inputFile)
    let outputURL = baseDir.appendingPathComponent("framed").appendingPathComponent(spec.outputFile)
    let outputSmallURL = baseDir.appendingPathComponent("framed-1206x2622").appendingPathComponent(spec.outputFile)
    try FileManager.default.createDirectory(
        at: outputURL.deletingLastPathComponent(),
        withIntermediateDirectories: true
    )
    try FileManager.default.createDirectory(
        at: outputSmallURL.deletingLastPathComponent(),
        withIntermediateDirectories: true
    )

    guard let rawImage = NSImage(contentsOf: inputURL),
          let cgScreenshot = rawImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
        throw NSError(domain: "FrameError", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to load \(inputURL.path)"])
    }

    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: canvasW,
        pixelsHigh: canvasH,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .calibratedRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else {
        throw NSError(domain: "FrameError", code: 2, userInfo: [NSLocalizedDescriptionKey: "Failed to create bitmap"])
    }
    rep.size = NSSize(width: width, height: height)

    NSGraphicsContext.saveGraphicsState()
    guard let nsCtx = NSGraphicsContext(bitmapImageRep: rep) else {
        throw NSError(domain: "FrameError", code: 3, userInfo: [NSLocalizedDescriptionKey: "Failed to create context"])
    }
    NSGraphicsContext.current = nsCtx
    let ctx = nsCtx.cgContext
    ctx.interpolationQuality = .high
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    // 1. Deep OLED dark gradient background
    let bgColors = [
        nsColor(hex: 0x0B0907).cgColor,
        nsColor(hex: 0x040405).cgColor,
        nsColor(hex: 0x000000).cgColor
    ] as CFArray
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    if let bgGrad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 0.55, 1.0]) {
        ctx.drawLinearGradient(bgGrad, start: CGPoint(x: width / 2, y: height), end: CGPoint(x: width / 2, y: 0), options: [])
    }

    // 2. Soft ambient glow behind the top & device
    let glowColors = [
        nsColor(hex: spec.accentHex, alpha: 0.24).cgColor,
        nsColor(hex: spec.accentHex, alpha: 0.08).cgColor,
        nsColor(hex: spec.accentHex, alpha: 0.0).cgColor
    ] as CFArray
    if let glowGrad = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 0.45, 1.0]) {
        let glowCenter = CGPoint(x: width * 0.5, y: height * 0.72)
        ctx.drawRadialGradient(glowGrad, startCenter: glowCenter, startRadius: 20, endCenter: glowCenter, endRadius: width * 0.85, options: [])
    }

    // 3. Typography (AppKit coordinates: y=0 at bottom, y=height at top)
    let para = NSMutableParagraphStyle()
    para.alignment = .center
    para.lineSpacing = 8

    // Eyebrow pill
    let eyebrowAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 32, weight: .bold),
        .foregroundColor: nsColor(hex: spec.accentHex),
        .kern: 3.2,
        .paragraphStyle: para
    ]
    let eyebrowStr = NSAttributedString(string: spec.eyebrow, attributes: eyebrowAttrs)
    let eyebrowSize = eyebrowStr.size()
    let pillPadX: CGFloat = 34
    let pillPadY: CGFloat = 14
    let pillW = eyebrowSize.width + pillPadX * 2
    let pillH = eyebrowSize.height + pillPadY * 2
    let pillY = height - 190 - pillH
    let pillRect = NSRect(x: (width - pillW) / 2, y: pillY, width: pillW, height: pillH)

    let pillPath = NSBezierPath(roundedRect: pillRect, xRadius: pillH / 2, yRadius: pillH / 2)
    nsColor(hex: spec.accentHex, alpha: 0.14).setFill()
    pillPath.fill()
    nsColor(hex: spec.accentHex, alpha: 0.36).setStroke()
    pillPath.lineWidth = 2.5
    pillPath.stroke()

    eyebrowStr.draw(in: NSRect(x: pillRect.minX, y: pillRect.minY + pillPadY - 2, width: pillRect.width, height: eyebrowSize.height + 4))

    // Headline
    let headlinePara = NSMutableParagraphStyle()
    headlinePara.alignment = .center
    headlinePara.lineSpacing = 6
    let headlineAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 94, weight: .bold),
        .foregroundColor: nsColor(hex: 0xF5EFE6),
        .kern: -1.5,
        .paragraphStyle: headlinePara
    ]
    let headlineStr = NSAttributedString(string: spec.headline, attributes: headlineAttrs)
    let headlineRect = NSRect(x: 70, y: pillY - 260, width: width - 140, height: 240)
    headlineStr.draw(in: headlineRect)

    // Subtitle
    let subAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 40, weight: .medium),
        .foregroundColor: nsColor(hex: 0xA8A29E),
        .paragraphStyle: para
    ]
    let subStr = NSAttributedString(string: spec.subtitle, attributes: subAttrs)
    let subRect = NSRect(x: 80, y: pillY - 348, width: width - 160, height: 70)
    subStr.draw(in: subRect)

    // 4. Device Frame + Screenshot
    let aspect = CGFloat(cgScreenshot.width) / CGFloat(cgScreenshot.height)
    let screenW: CGFloat = 980
    let screenH: CGFloat = screenW / aspect
    let bezel: CGFloat = 28
    let frameW = screenW + bezel * 2
    let frameH = screenH + bezel * 2
    let frameX = (width - frameW) / 2
    let frameY: CGFloat = -95 // slightly anchored off bottom for sleek App Store editorial crop

    let frameRect = NSRect(x: frameX, y: frameY, width: frameW, height: frameH)
    let screenRect = NSRect(x: frameX + bezel, y: frameY + bezel, width: screenW, height: screenH)
    let outerRadius: CGFloat = 152
    let screenRadius: CGFloat = 126

    // Soft drop shadow behind phone
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -24), blur: 80, color: nsColor(hex: spec.accentHex, alpha: 0.22).cgColor)
    let shadowPath = NSBezierPath(roundedRect: frameRect, xRadius: outerRadius, yRadius: outerRadius)
    nsColor(hex: 0x111113).setFill()
    shadowPath.fill()
    ctx.restoreGState()

    // Outer metallic titanium rim
    let outerPath = NSBezierPath(roundedRect: frameRect, xRadius: outerRadius, yRadius: outerRadius)
    nsColor(hex: 0x161618).setFill()
    outerPath.fill()
    nsColor(hex: 0x3F3F46, alpha: 0.9).setStroke()
    outerPath.lineWidth = 6
    outerPath.stroke()

    // Inner subtle highlight
    let innerRimRect = frameRect.insetBy(dx: 5, dy: 5)
    let innerRimPath = NSBezierPath(roundedRect: innerRimRect, xRadius: outerRadius - 5, yRadius: outerRadius - 5)
    nsColor(hex: 0x09090B).setFill()
    innerRimPath.fill()

    // Clipped Screenshot
    ctx.saveGState()
    let clipPath = CGPath(roundedRect: screenRect, cornerWidth: screenRadius, cornerHeight: screenRadius, transform: nil)
    ctx.addPath(clipPath)
    ctx.clip()
    ctx.draw(cgScreenshot, in: screenRect)
    ctx.restoreGState()

    // Subtle hairline around screen glass
    let glassPath = NSBezierPath(roundedRect: screenRect, xRadius: screenRadius, yRadius: screenRadius)
    nsColor(hex: 0xFFFFFF, alpha: 0.08).setStroke()
    glassPath.lineWidth = 2
    glassPath.stroke()

    NSGraphicsContext.restoreGraphicsState()

    // Export opaque RGB PNG (no alpha channel for App Store Connect compliance)
    guard let finalCG = rep.cgImage else {
        throw NSError(domain: "FrameError", code: 4, userInfo: [NSLocalizedDescriptionKey: "Failed to get final CGImage"])
    }
    guard let opaqueCtx = CGContext(
        data: nil,
        width: canvasW,
        height: canvasH,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    ) else {
        throw NSError(domain: "FrameError", code: 5, userInfo: [NSLocalizedDescriptionKey: "Failed to create opaque context"])
    }
    opaqueCtx.draw(finalCG, in: CGRect(x: 0, y: 0, width: width, height: height))
    guard let opaqueImage = opaqueCtx.makeImage() else {
        throw NSError(domain: "FrameError", code: 6, userInfo: [NSLocalizedDescriptionKey: "Failed to make opaque image"])
    }

    let finalRep = NSBitmapImageRep(cgImage: opaqueImage)
    guard let pngData = finalRep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "FrameError", code: 7, userInfo: [NSLocalizedDescriptionKey: "Failed to encode PNG"])
    }
    try pngData.write(to: outputURL)
    print("Generated \(outputURL.path) (\(canvasW)x\(canvasH))")

    // Also export 1206x2622 (6.3" iPhone) opaque RGB PNG
    let smallW = 1206
    let smallH = 2622
    guard let smallCtx = CGContext(
        data: nil,
        width: smallW,
        height: smallH,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    ) else {
        throw NSError(domain: "FrameError", code: 8, userInfo: [NSLocalizedDescriptionKey: "Failed to create 1206x2622 context"])
    }
    smallCtx.interpolationQuality = .high
    smallCtx.draw(opaqueImage, in: CGRect(x: 0, y: 0, width: smallW, height: smallH))
    guard let smallImage = smallCtx.makeImage(),
          let smallPng = NSBitmapImageRep(cgImage: smallImage).representation(using: .png, properties: [:]) else {
        throw NSError(domain: "FrameError", code: 9, userInfo: [NSLocalizedDescriptionKey: "Failed to encode 1206x2622 PNG"])
    }
    try smallPng.write(to: outputSmallURL)
    print("Generated \(outputSmallURL.path) (\(smallW)x\(smallH))")
}

let baseDir = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : FileManager.default.currentDirectoryPath)
for slide in slides {
    try renderSlide(slide, baseDir: baseDir)
}
