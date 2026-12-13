import SwiftUI
import UIKit

// ─────────────────────────────────────────────────────────────────────────────
// THERMOHAMMER FORGE — design tokens (iOS port of the Android Forge system)
// "The forge is dark. The metal glows. The instrument tells the truth beautifully."
// ─────────────────────────────────────────────────────────────────────────────

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}

enum Forge {
    // The simple design's tokens (ground, card, text): near-black ground, one mint accent, ember only for heat.
    static let bg       = Color(hex: 0x0A0E12)  // ground
    static let surface  = Color(hex: 0x121820)  // card surface
    static let raised   = Color(hex: 0x18212A)  // raised panels / overlay cards
    static let interact = Color(hex: 0x1C2832)  // interactive elements
    static let hairline = Color.white.opacity(0.07)
    static let ink0     = Color(hex: 0xF2F6F8)  // primary text
    static let ink1     = Color(hex: 0xA3B2BB)  // secondary text
    static let ink2     = Color(hex: 0x8A9BA5)  // quiet text: captions, labels

    static let phasePreFlight   = Color(hex: 0x4A9EFF)  // signal blue
    static let phaseCooldown    = Color(hex: 0x5BC8FF)  // ice blue — shedding heat
    static let phaseWarmup      = Color(hex: 0x5A6B73)  // dormant steel
    static let phaseCalibration = Color(hex: 0x9D7BFF)  // arc violet
    static let phaseMeasured    = Color(hex: 0x3DE8C2)  // forge teal

    /// The widest the app's column gets (an iPad in portrait): wider screens center it.
    static let columnWidth: CGFloat = 600
    /// From this wide (a Mac window, an iPad in landscape) the app lays out like a desktop app: a sidebar and two columns.
    static let desktopWidth: CGFloat = 860
}

/// The Thermal Ramp — continuous position 0..1. t=0 cool teal → t=1 molten.
enum Ramp {
    private static let stops: [(Double, Color)] = [
        (0.00, Color(hex: 0x3DE8C2)),
        (0.25, Color(hex: 0x9EE86A)),
        (0.50, Color(hex: 0xFFB545)),
        (0.68, Color(hex: 0xFF6A3D)),
        (0.85, Color(hex: 0xFF3D5E)),
        (1.00, Color(hex: 0xFFE9D6)),
    ]

    static func at(_ t: Double) -> Color {
        let c = min(1, max(0, t))
        for i in 0..<(stops.count - 1) {
            let (p0, c0) = stops[i]; let (p1, c1) = stops[i + 1]
            if c <= p1 {
                let f = p1 > p0 ? (c - p0) / (p1 - p0) : 0
                return lerpColor(c0, c1, f)
            }
        }
        return stops.last!.1
    }

    private static func lerpColor(_ a: Color, _ b: Color, _ f: Double) -> Color {
        let ac = UIColor(a).cgColor.components ?? [0, 0, 0, 1]
        let bc = UIColor(b).cgColor.components ?? [0, 0, 0, 1]
        return Color(.sRGB,
                     red: ac[0] + (bc[0] - ac[0]) * f,
                     green: ac[1] + (bc[1] - ac[1]) * f,
                     blue: ac[2] + (bc[2] - ac[2]) * f,
                     opacity: ac[3] + (bc[3] - ac[3]) * f)
    }
}


/// What kept a stress run from being verified, in plain words.
func validityFlagNames(_ flags: Int) -> [String] {
    var out: [String] = []
    if flags & ValidityFlag.warmStarted      != 0 { out.append("Started warm") }
    if flags & ValidityFlag.interference     != 0 { out.append("Other work running") }
    if flags & ValidityFlag.powerEvent       != 0 { out.append("Charger plugged in or out") }
    if flags & ValidityFlag.freqMissing      != 0 { out.append("No clock data") }
    if flags & ValidityFlag.shortRun         != 0 { out.append("Short run") }
    if flags & ValidityFlag.envCapped        != 0 { out.append("Low Power Mode") }
    if flags & ValidityFlag.suspiciousBoost  != 0 { out.append("Unusual speed boost") }
    if flags & ValidityFlag.cooldownTimeout  != 0 { out.append("Didn't cool down in time") }
    if flags & ValidityFlag.baselineExceeded != 0 { out.append("Faster than its start") }
    return out
}

// MARK: - Typography — bundled JetBrains Mono + Space Grotesk

enum ThermoFont {
    static let monoRegular  = "JetBrainsMono-Regular"
    static let monoMedium   = "JetBrainsMono-Medium"
    static let monoBold     = "JetBrainsMono-Bold"
    static let monoBlack    = "JetBrainsMono-ExtraBold"
    // The PostScript names inside the bundled files (weights 500 and 700, cut from the variable font, whose default
    // instance is "Light" — hence the name). A name that doesn't match makes iOS fall back to the system font silently.
    static let displayMed   = "SpaceGroteskLight-Medium"
    static let displayBold  = "SpaceGroteskLight-Bold"

    static func mono(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        let name: String
        switch weight {
        case .bold:           name = monoBold
        case .black, .heavy:  name = monoBlack
        case .medium:         name = monoMedium
        default:              name = monoRegular
        }
        return .custom(name, size: size)
    }
    static func display(_ size: CGFloat, weight: Font.Weight = .medium) -> Font {
        .custom(weight == .bold ? displayBold : displayMed, size: size)
    }
    /// Body text in the platform's UI font (the design's Inter is not bundled), scaled with Dynamic Type like the
    /// bundled fonts are. Read the size category in the view that uses it, so a change re-draws it (`bodyText`).
    static func body(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: UIFontMetrics.default.scaledValue(for: size), weight: weight)
    }
}

extension View {
    /// `ThermoFont.body` that follows the Dynamic Type setting live.
    func bodyFont(_ size: CGFloat, weight: Font.Weight = .regular) -> some View {
        modifier(BodyFont(size: size, weight: weight))
    }
}

private struct BodyFont: ViewModifier {
    let size: CGFloat
    let weight: Font.Weight
    @Environment(\.dynamicTypeSize) private var dynamicType
    func body(content: Content) -> some View {
        _ = dynamicType      // reading it re-draws the view when the setting changes
        return content.font(ThermoFont.body(size, weight: weight))
    }
}

// MARK: - Modifiers & drawing helpers

// MARK: - Haptics

enum ThermoHaptics {
    static func onset() {
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
    }
    static func confirmed() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
    static func rejected() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }
    static func tap() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}
