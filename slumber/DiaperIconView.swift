import SwiftUI

/// OLED-friendly accent colors for Diaper and Pumping UI elements.
enum QuickTrackerPalette {
    static let wet = Color(hex: 0x60A5FA)
    static let dirty = Color(hex: 0xC68B59)
    static let pump = Color(hex: 0xEC6B90)
    static let nursing = Color(hex: 0xA78BFA)
    static let bottle = Color(hex: 0xF9735B)
    static let success = Color(hex: 0x5EBA8C)
}

/// Minimal monochrome baby bottle silhouette (nipple tip, collar, rounded body) matching SF Symbol weight.
struct BabyBottleShape: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 16.0
        let sy = rect.height / 16.0
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy)
        }

        var path = Path()

        // Nipple tip (centered top)
        path.addRoundedRect(
            in: CGRect(x: rect.minX + 6.5 * sx, y: rect.minY + 0.8 * sy, width: 3.0 * sx, height: 2.8 * sy),
            cornerSize: CGSize(width: 1.5 * sx, height: 1.5 * sy)
        )

        // Collar ring
        path.addRoundedRect(
            in: CGRect(x: rect.minX + 4.4 * sx, y: rect.minY + 3.8 * sy, width: 7.2 * sx, height: 2.0 * sy),
            cornerSize: CGSize(width: 1.0 * sx, height: 1.0 * sy)
        )

        // Main bottle body
        path.addRoundedRect(
            in: CGRect(x: rect.minX + 3.6 * sx, y: rect.minY + 6.4 * sy, width: 8.8 * sx, height: 8.8 * sy),
            cornerSize: CGSize(width: 2.4 * sx, height: 2.4 * sy)
        )

        return path
    }
}

/// Crisp baby bottle icon in warm coral.
struct BabyBottleIconView: View {
    var size: CGFloat = 14
    var color: Color = QuickTrackerPalette.bottle

    var body: some View {
        BabyBottleShape()
            .fill(color)
            .frame(width: size, height: size)
    }
}

/// Minimal monochrome swirl silhouette for Dirty diapers — crisp SF-weight vector with no cartoon face.
struct DirtySwirlShape: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 16.0
        let sy = rect.height / 16.0
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy)
        }

        var path = Path()
        path.move(to: pt(8.6, 1.5))
        path.addCurve(to: pt(7.1, 4.2), control1: pt(8.9, 2.7), control2: pt(8.1, 3.7))
        path.addCurve(to: pt(11.2, 7.1), control1: pt(9.4, 4.3), control2: pt(11.2, 5.4))
        path.addCurve(to: pt(11.0, 8.0), control1: pt(11.2, 7.4), control2: pt(11.1, 7.7))
        path.addCurve(to: pt(14.0, 11.4), control1: pt(12.7, 8.4), control2: pt(14.0, 9.7))
        path.addCurve(to: pt(10.2, 14.5), control1: pt(14.0, 13.3), control2: pt(12.4, 14.5))
        path.addLine(to: pt(5.8, 14.5))
        path.addCurve(to: pt(2.0, 11.4), control1: pt(3.6, 14.5), control2: pt(2.0, 13.3))
        path.addCurve(to: pt(5.0, 8.0), control1: pt(2.0, 9.7), control2: pt(3.3, 8.4))
        path.addCurve(to: pt(4.8, 7.1), control1: pt(4.9, 7.7), control2: pt(4.8, 7.4))
        path.addCurve(to: pt(7.7, 4.2), control1: pt(4.8, 5.5), control2: pt(6.2, 4.4))
        path.addCurve(to: pt(8.6, 1.5), control1: pt(6.8, 3.6), control2: pt(6.8, 2.1))
        path.closeSubpath()
        return path
    }
}

/// Option 3 diaper glyph: SF `drop.fill` (Wet), minimal monochrome swirl (Dirty), or paired drop + swirl (Both).
struct DiaperIconView: View {
    let kind: DiaperKind
    var size: CGFloat = 13

    var body: some View {
        switch kind {
        case .wet:
            Image(systemName: "drop.fill")
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(QuickTrackerPalette.wet)

        case .dirty:
            DirtySwirlShape()
                .fill(QuickTrackerPalette.dirty)
                .frame(width: size, height: size)

        case .both:
            HStack(spacing: -1.5) {
                Image(systemName: "drop.fill")
                    .font(.system(size: size * 0.88, weight: .semibold))
                    .foregroundStyle(QuickTrackerPalette.wet)

                DirtySwirlShape()
                    .fill(QuickTrackerPalette.dirty)
                    .frame(width: size * 0.92, height: size * 0.92)
                    .offset(y: size * 0.08)
            }
        }
    }
}

/// Circular tinted icon badge used in Recent History rows for diaper events.
struct DiaperHistoryBadge: View {
    let kind: DiaperKind

    private var tintBackground: Color {
        switch kind {
        case .wet: QuickTrackerPalette.wet.opacity(0.15)
        case .dirty: QuickTrackerPalette.dirty.opacity(0.16)
        case .both: Color.white.opacity(0.09)
        }
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(tintBackground)
                .frame(width: 38, height: 38)

            DiaperIconView(kind: kind, size: 14)
        }
    }
}
