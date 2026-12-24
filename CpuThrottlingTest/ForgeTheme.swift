import SwiftUI
import UIKit

// ─────────────────────────────────────────────────────────────────────────────
// THERMOHAMMER FORGE — design tokens, the same light look on every platform ("look A"): white cards on a pale ground,
// ink text, one green for "go / good / you", orange only for heat and slowdown. Three things stay dark, on `ForgeStage`:
// the picture of a running test, the full-screen presentation and the picture people share.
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
    static let bg       = Color(hex: 0xF7F9FA)  // ground
    static let surface  = Color(hex: 0xFFFFFF)  // cards, round buttons, the tab bar
    static let raised   = Color(hex: 0xFFFFFF)  // dialogs
    static let inset    = Color(hex: 0xF1F4F5)  // a quiet panel inside a card
    static let interact = Color(hex: 0xE9EDEF)  // grey buttons, chips, the segmented control's track
    static let hairline = Color(hex: 0xE6EAED)
    static let ink0     = Color(hex: 0x101418)  // primary text; the main action's fill
    static let onInk    = Color(hex: 0xFFFFFF)  // text on ink
    static let ink1     = Color(hex: 0x56606B)  // secondary text
    static let ink2     = Color(hex: 0x626C78)  // quiet text: captions, labels, chevrons

    // the round Start button, top to bottom, and the glow behind it
    static let startTop    = Color(hex: 0x10B58A)
    static let startMid    = Color(hex: 0x039370)
    static let startBottom = Color(hex: 0x007A60)
    static let glow        = Color(hex: 0x26D6A4)
    // the green "your place" card of Rankings
    static let placeTop    = Color(hex: 0x008264)
    static let placeBottom = Color(hex: 0x006F56)

    static let phasePreFlight   = Color(hex: 0x1F6FC4)  // signal blue
    static let phaseCooldown    = Color(hex: 0x0B66A0)  // ice blue — shedding heat
    static let phaseWarmup      = Color(hex: 0x7A8792)  // dormant steel
    static let phaseCalibration = Color(hex: 0x5B45C9)  // arc violet
    static let phaseMeasured    = Color(hex: 0x0AA37D)  // the green of fills and lines

    /// The widest the app's column gets (an iPad in portrait): wider screens center it.
    static let columnWidth: CGFloat = 600
    /// From this wide (a Mac window, an iPad in landscape) the app lays out like a desktop app: a sidebar and two columns.
    static let desktopWidth: CGFloat = 860
}

/// The dark tokens of what stays dark: a running test's picture, the presentation, the shared picture.
enum ForgeStage {
    static let bg       = Color(hex: 0x0A0E12)
    static let surface  = Color(hex: 0x121820)
    static let raised   = Color(hex: 0x18212A)
    static let interact = Color(hex: 0x1C2832)
    static let ink0     = Color(hex: 0xF2F6F8)
    static let ink1     = Color(hex: 0xA3B2BB)
    static let ink2     = Color(hex: 0x8A9BA5)
    static let hair     = Color.white.opacity(0.07)
    static let hair2    = Color.white.opacity(0.18)
    static let divider  = Color.white.opacity(0.07)
    static let track    = Color.white.opacity(0.10)

    static let teal      = Color(hex: 0x3DE8C2)
    static let onTeal    = Color(hex: 0x06090B)
    static let amber     = Color(hex: 0xFFB545)
    static let ember     = Color(hex: 0xFF8A5C)
    static let emberText = Color(hex: 0xFFB08A)

    static let phaseCooldown    = Color(hex: 0x5BC8FF)
    static let phaseWarmup      = Color(hex: 0x5A6B73)
    static let phaseCalibration = Color(hex: 0x9D7BFF)
    static let phaseMeasured    = Color(hex: 0x3DE8C2)
}

/// The five sections' colours on white: dark enough for a thin outline or a word. On the dark stage they are `BenchColor`'s.
enum SectionTint {
    static let cpu = Color(hex: 0x8A6A00)
    static let mem = Color(hex: 0x9A5200)
    static let gpu = Color(hex: 0x5B45C9)
    static let ux  = Color(hex: 0x0B7F64)
    static let ai  = Color(hex: 0x8A3FB0)
}

/// The Thermal Ramp — continuous position 0..1. t=0 cool green → t=1 molten.
enum Ramp {
    private static let stops: [(Double, Color)] = [
        (0.00, Color(hex: 0x0AA37D)),
        (0.25, Color(hex: 0x5F9A12)),
        (0.50, Color(hex: 0xC98200)),
        (0.68, Color(hex: 0xD9480F)),
        (0.85, Color(hex: 0xD11F3F)),
        (1.00, Color(hex: 0x8E1230)),
    ]

    static func at(_ t: Double) -> Color { at(t, stops) }

    fileprivate static func at(_ t: Double, _ stops: [(Double, Color)]) -> Color {
        let c = min(1, max(0, t))
        for i in 0..<(stops.count - 1) {
            let (p0, c0) = stops[i]; let (p1, c1) = stops[i + 1]
            if c <= p1 {
                let f = p1 > p0 ? (c - p0) / (p1 - p0) : 0
                return mix(c0, c1, f)
            }
        }
        return stops.last!.1
    }

    /// `a` blended toward `b` by `f` (0…1).
    static func mix(_ a: Color, _ b: Color, _ f: Double) -> Color {
        let ac = UIColor(a).cgColor.components ?? [0, 0, 0, 1]
        let bc = UIColor(b).cgColor.components ?? [0, 0, 0, 1]
        return Color(.sRGB,
                     red: ac[0] + (bc[0] - ac[0]) * f,
                     green: ac[1] + (bc[1] - ac[1]) * f,
                     blue: ac[2] + (bc[2] - ac[2]) * f,
                     opacity: ac[3] + (bc[3] - ac[3]) * f)
    }
}

/// The ramp on the dark stage.
enum RampStage {
    private static let stops: [(Double, Color)] = [
        (0.00, Color(hex: 0x3DE8C2)),
        (0.25, Color(hex: 0x9EE86A)),
        (0.50, Color(hex: 0xFFB545)),
        (0.68, Color(hex: 0xFF6A3D)),
        (0.85, Color(hex: 0xFF3D5E)),
        (1.00, Color(hex: 0xFFE9D6)),
    ]

    static func at(_ t: Double) -> Color { Ramp.at(t, stops) }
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

// MARK: - Typography — the bundled Geist everywhere; JetBrains Mono only on the dark stage and the shared picture

enum ThermoFont {
    static let monoRegular  = "JetBrainsMono-Regular"
    static let monoMedium   = "JetBrainsMono-Medium"
    static let monoBold     = "JetBrainsMono-Bold"
    static let monoBlack    = "JetBrainsMono-ExtraBold"
    // The PostScript names inside the bundled files. A name that doesn't match makes iOS fall back to the system font
    // silently (FontTests looks for that).
    static let uiRegular    = "Geist-Regular"
    static let uiMedium     = "Geist-Medium"
    static let uiSemibold   = "Geist-SemiBold"
    static let uiBold       = "Geist-Bold"

    static func uiName(_ weight: Font.Weight) -> String {
        switch weight {
        case .bold, .heavy, .black: return uiBold
        case .semibold:             return uiSemibold
        case .medium:               return uiMedium
        default:                    return uiRegular
        }
    }

    /// The dark stage's instrument type: labels and live numbers.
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
    /// Headings and big numbers.
    static func display(_ size: CGFloat, weight: Font.Weight = .medium) -> Font { .custom(uiName(weight), size: size) }
    /// Running text, scaled with Dynamic Type like every bundled font.
    static func body(_ size: CGFloat, weight: Font.Weight = .regular) -> Font { .custom(uiName(weight), size: size) }
    /// Numbers that line up in a list or a table: figures of one width.
    static func number(_ size: CGFloat, weight: Font.Weight = .medium) -> Font { .custom(uiName(weight), size: size).monospacedDigit() }
    /// Words inside a drawing: they never grow, the drawing doesn't either.
    static func fixed(_ size: CGFloat, weight: Font.Weight = .medium) -> Font { .custom(uiName(weight), fixedSize: size) }
}

extension View {
    /// `ThermoFont.body` as a modifier.
    func bodyFont(_ size: CGFloat, weight: Font.Weight = .regular) -> some View { font(ThermoFont.body(size, weight: weight)) }
}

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
