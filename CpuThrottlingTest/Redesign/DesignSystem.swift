import SwiftUI

// ─────────────────────────────────────────────────────────────────────────────
// THE REDESIGN'S PARTS — tokens and small views every screen is built from (the
// simple design: Main / Running / Result / Heat / Rankings / MyPhone). Plain words,
// sentence case; Space Grotesk for headings and big numbers, the platform's UI font
// for body text, JetBrains Mono only for raw measurements. One accent: mint is
// "go / good / you"; ember orange appears only for heat and slowdown.
// ─────────────────────────────────────────────────────────────────────────────

enum DS {
    static let teal = Forge.phaseMeasured                 // mint: primary action, good verdict, active tab, "you"
    static let amber = Color(hex: 0xFFB545)              // a notice: below typical, something to fix
    static let ember = Color(hex: 0xFF8A5C)              // heat: lines and icons
    static let emberText = Color(hex: 0xFFB08A)          // heat, as text on dark
    static let emberTint = Color(hex: 0xFF7A45, alpha: 0.14)   // heat, a filled badge
    static let mintTint = Color(hex: 0x3DE8C2, alpha: 0.12)    // a mint chip or pill
    static let mintSelected = Color(hex: 0x3DE8C2, alpha: 0.16) // the chosen segment
    static let onMint = Color(hex: 0x06090B)             // text on a mint fill
    static let tabBar = Color(hex: 0x0E141A)             // the tab bar
    static let track = Color.white.opacity(0.09)          // the empty part of a bar or ring
    static let ice = Forge.phaseCooldown                  // the phone check's icon
    static let hair = Color.white.opacity(0.07)           // card borders
    static let hair2 = Color.white.opacity(0.18)          // secondary buttons, chips
    static let divider = Color.white.opacity(0.07)        // rows inside cards
    static let pad: CGFloat = 20

    static func sectionColor(_ key: String) -> Color {
        switch key {
        case "cpu": return BenchColor.cpu
        case "mem": return BenchColor.mem
        case "gpu": return Forge.phaseCalibration
        case "ai": return BenchColor.ai
        default: return Forge.phaseMeasured
        }
    }

    static func sectionName(_ key: String) -> String {
        switch key {
        case "cpu": return "Processor"
        case "mem": return "Memory"
        case "gpu": return "Graphics"
        case "ux": return "Smoothness"
        case "ai": return "AI features"
        default: return key.uppercased()
        }
    }

    static let sectionKeys = ["cpu", "mem", "gpu", "ux", "ai"]

    /// The word the app uses for this device: iPhone, iPad or Mac.
    static var deviceNoun: String {
        if LeaderboardService.isMac { return "Mac" }
        return UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone"
    }

    /// Other devices of the same model, in words ("of iPhone 16 Pro devices"); the name is the model's own.
    static func peers(_ model: String) -> String { "\(model) devices" }

    /// "Faster than 64% of …": the percent in mint, the rest as it was. Plain text when there is no percent in it.
    static func mintPercent(_ line: String) -> Text {
        guard let r = line.range(of: #"\d{1,3}%"#, options: .regularExpression) else { return Text(line) }
        return Text(line[..<r.lowerBound]) + Text(line[r]).foregroundColor(teal) + Text(line[r.upperBound...])
    }

    static func tone(_ t: ResultVerdict.Tone) -> Color {
        switch t {
        case .good: return teal
        case .attention: return amber
        case .neutral: return Forge.ink1
        }
    }

    /// A score as every screen shows it: the locale's grouping, a space-like gap made thin (ThermoNumber).
    static func points(_ v: Int) -> String { ThermoNumber.grouped(v) }
}

// MARK: - Text

/** The small quiet label over a block: sentence case, 13, medium (the design dropped the all-caps mono eyebrows). */
struct Eyebrow: View {
    let text: String
    var color: Color = Forge.ink2
    init(_ text: String, color: Color = Forge.ink2) { self.text = text; self.color = color }
    var body: some View {
        Text(text).bodyFont(13, weight: .medium).foregroundColor(color)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/** A screen's title: Space Grotesk bold, tight. */
struct ScreenTitle: View {
    let text: String
    var size: CGFloat = 30
    var color: Color = Forge.ink0
    init(_ text: String, size: CGFloat = 30, color: Color = Forge.ink0) { self.text = text; self.size = size; self.color = color }
    var body: some View {
        Text(text).font(ThermoFont.display(size, weight: .bold)).tracking(-size * 0.02).foregroundColor(color)
            .lineSpacing(-size * 0.06)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

extension View {
    /// Body text: the UI font 15, ink1.
    func dsBody(_ size: CGFloat = 15, color: Color = Forge.ink1) -> some View {
        bodyFont(size).foregroundColor(color).fixedSize(horizontal: false, vertical: true)
    }

    /// A card: surface, hairline border, radius 20.
    func dsCard(padding: CGFloat = 16, radius: CGFloat = 20, fill: Color = Forge.surface, border: Color = DS.hair) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: radius).fill(fill))
            .overlay(RoundedRectangle(cornerRadius: radius).stroke(border, lineWidth: 1))
    }
}

// MARK: - Pills and chips

/** The status pill: a dot and the words in the verdict's colour, on a quiet tint (14 semibold). */
struct VerdictPill: View {
    let text: String
    let tone: ResultVerdict.Tone
    var body: some View {
        let c = DS.tone(tone)
        HStack(spacing: 8) {
            Circle().fill(c).frame(width: 8, height: 8)
            Text(text).bodyFont(14, weight: .semibold).foregroundColor(c).lineLimit(2).minimumScaleFactor(0.85)
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, 6).padding(.horizontal, 14)
        .background(Capsule().fill(tone == .neutral ? Color.white.opacity(0.07) : c.opacity(0.12)))
        .accessibilityElement(children: .combine)
    }
}

/** A condition the run recorded: mono 11 in a pill; amber or ember when it hurt the score. */
struct ConditionChip: View {
    enum Kind { case plain, attention, heat, good }
    let text: String
    var kind: Kind = .plain
    var body: some View {
        let c: Color = {
            switch kind {
            case .plain: return Forge.ink1
            case .attention: return DS.amber
            case .heat: return DS.emberText
            case .good: return DS.teal
            }
        }()
        Text(text).bodyFont(12, weight: .semibold).foregroundColor(c).lineLimit(1)
            .padding(.vertical, 4).padding(.horizontal, 10)
            .background(Capsule().fill(kind == .plain ? Color.white.opacity(0.07) : c.opacity(0.12)))
    }
}

/** Chips that wrap onto more lines (iOS 16 has no flow layout built in). */
struct WrapLayout: Layout {
    var spacing: CGFloat = 6
    var lineSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width { y += line + lineSpacing; x = 0; line = 0 }
            x += size.width + spacing
            line = max(line, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: proposal.width ?? widest, height: y + line)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, line: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX { y += line + lineSpacing; x = bounds.minX; line = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            line = max(line, size.height)
        }
    }
}

// MARK: - Buttons

/** Mint fill, dark text, 56 high, radius 18. */
struct PrimaryButtonStyle: ButtonStyle {
    var height: CGFloat = 56
    var color: Color = DS.teal
    func makeBody(configuration: Configuration) -> some View {
        Primary(configuration: configuration, height: height, color: color)
    }
    private struct Primary: View {
        let configuration: Configuration
        let height: CGFloat
        let color: Color
        @Environment(\.isEnabled) private var enabled
        var body: some View {
            configuration.label
                .bodyFont(17, weight: .bold)
                .foregroundColor(enabled ? DS.onMint : Forge.ink2)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: height)
                .background(RoundedRectangle(cornerRadius: 18).fill(enabled ? color : Forge.interact))
                .opacity(configuration.isPressed ? 0.85 : 1)
                .scaleEffect(configuration.isPressed ? 0.985 : 1)
                .contentShape(Rectangle())
        }
    }
}

/** A 1 px outline, light text, 52 high, radius 18. */
struct SecondaryButtonStyle: ButtonStyle {
    var height: CGFloat = 52
    var color: Color = Forge.ink0
    var radius: CGFloat = 18
    var fontSize: CGFloat = 16
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .bodyFont(fontSize, weight: .semibold)
            .foregroundColor(color)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(RoundedRectangle(cornerRadius: radius).fill(configuration.isPressed ? Forge.raised : Color.clear))
            .overlay(RoundedRectangle(cornerRadius: radius).stroke(color == Forge.ink0 ? DS.hair2 : color.opacity(0.5), lineWidth: 1))
            .contentShape(Rectangle())
    }
}

/** A 44-pt round icon button with a spoken label. */
struct IconButton: View {
    let systemName: String
    let label: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: systemName).font(.system(size: 17, weight: .semibold)).foregroundColor(Forge.ink0)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Forge.surface))
                .overlay(Circle().stroke(DS.hair, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/** A round tinted badge with a symbol: checklist rows, tiles. */
struct IconCircle: View {
    let systemName: String
    let color: Color
    var size: CGFloat = 28
    var body: some View {
        Image(systemName: systemName).font(.system(size: size * 0.46, weight: .bold)).foregroundColor(color)
            .frame(width: size, height: size)
            .background(Circle().fill(color.opacity(0.13)))
            .accessibilityHidden(true)
    }
}

/** A screen's top bar: back/close on the left (a plain chevron), the title, an optional action on the right. 44 tall. */
struct ScreenHeader<Trailing: View>: View {
    let title: String
    var leadingSymbol: String = "chevron.left"
    var leadingLabel: String = "Back"
    let onLeading: () -> Void
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 4) {
            Button(action: onLeading) {
                Image(systemName: leadingSymbol).font(.system(size: 19, weight: .semibold)).foregroundColor(Forge.ink0)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(leadingLabel)
            .padding(.leading, -10)
            Text(title).font(ThermoFont.display(20, weight: .bold)).foregroundColor(Forge.ink0).lineLimit(1).minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 4)
            trailing().frame(minWidth: 44, minHeight: 44)
        }
        .frame(minHeight: 44)
    }
}

extension ScreenHeader where Trailing == EmptyView {
    init(title: String, leadingSymbol: String = "chevron.left", leadingLabel: String = "Back", onLeading: @escaping () -> Void) {
        self.init(title: title, leadingSymbol: leadingSymbol, leadingLabel: leadingLabel, onLeading: onLeading) { EmptyView() }
    }
}

// MARK: - Segmented control

/** A two- or three-way switch: a card track, the chosen one on a mint tint with mint text (44 high). */
struct SegmentedPicker<T: Hashable>: View {
    let options: [(T, String)]
    @Binding var selection: T
    var compact = false

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.0) { value, label in
                let on = value == selection
                Button {
                    ThermoHaptics.tap()
                    withAnimation(.easeOut(duration: 0.18)) { selection = value }
                } label: {
                    Text(label).bodyFont(compact ? 14 : 15, weight: .semibold)
                        .foregroundColor(on ? DS.teal : Forge.ink1)
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: compact ? 40 : 44)
                        .background(RoundedRectangle(cornerRadius: 14).fill(on ? DS.mintSelected : .clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 18).fill(Forge.surface))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(DS.hair, lineWidth: 1))
    }
}

/** A filter chip: a mint tint when chosen. */
struct FilterChip: View {
    let text: String
    let on: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(text).bodyFont(14, weight: .semibold)
                .foregroundColor(on ? DS.teal : Forge.ink1)
                .padding(.horizontal, 14).frame(minHeight: 44)
                .background(Capsule().fill(on ? DS.mintSelected : Color.clear))
                .overlay(Capsule().stroke(on ? DS.teal.opacity(0.4) : DS.hair2, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - Slower | Typical | Faster

/**
 Where this run stands among its model, drawn as the result's bar: a mint fill up to "You", the typical score as a tick at
 the middle, three quiet words under it. `position` is 0…1 (SpeedPosition).
 */
struct SpeedPositionBar: View {
    let position: Double
    var spoken = ""

    var body: some View {
        GeometryReader { g in
            let w = g.size.width
            let x = w * CGFloat(min(1, max(0, position)))
            ZStack(alignment: .topLeading) {
                Capsule().fill(DS.track).frame(width: w, height: 10).offset(y: 26)
                Capsule().fill(DS.teal).frame(width: max(10, x), height: 10).offset(y: 26)
                Rectangle().fill(Forge.ink0.opacity(0.45)).frame(width: 2, height: 18).offset(x: w / 2 - 1, y: 22)
                ZStack {
                    Circle().fill(DS.teal).frame(width: 26, height: 26)
                    Circle().fill(Forge.bg).frame(width: 22, height: 22)
                    Circle().fill(Forge.ink0).frame(width: 14, height: 14)
                }
                .offset(x: x - 13, y: 18)
                Text("You").bodyFont(13, weight: .bold).foregroundColor(Forge.ink0).fixedSize()
                    .frame(width: 60).offset(x: min(max(x - 30, 0), w - 60), y: -2)
                Text("Slower").bodyFont(13).foregroundColor(Forge.ink2).offset(y: 46)
                Text("Typical").bodyFont(13).foregroundColor(Forge.ink1).frame(width: 80).offset(x: w / 2 - 40, y: 46)
                Text("Faster").bodyFont(13).foregroundColor(Forge.ink2).frame(width: w, alignment: .trailing).offset(y: 46)
            }
        }
        .frame(height: 70)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken.isEmpty ? "Your score on a scale from slower to faster, the typical score at the middle." : spoken)
    }
}

// MARK: - Diverging bars

/** One row of "vs a typical model": label, a bar right (teal, +) or left (amber, −) of the middle, the difference. */
struct DivergingRow: View {
    let label: String
    let dot: Color?
    let percent: Int?
    let text: String
    var scale: Int = 10
    var bold = false

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 7) {
                if let dot { Circle().fill(dot).frame(width: 8, height: 8) }
                Text(label).font(ThermoFont.display(14, weight: bold ? .bold : .medium))
                    .foregroundColor(bold ? Forge.ink0 : Forge.ink1).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(width: 118, alignment: .leading)
            GeometryReader { geo in
                let half = geo.size.width / 2
                let p = percent ?? 0
                let len = half * CGFloat(min(1, Double(abs(p)) / Double(max(10, scale))))
                ZStack(alignment: .leading) {
                    Rectangle().fill(DS.hair2).frame(width: 1, height: 18).offset(x: half)
                    if p > 0 {
                        RoundedRectangle(cornerRadius: 3).fill(DS.teal).frame(width: max(2, len), height: 10).offset(x: half)
                    } else if p < 0 {
                        RoundedRectangle(cornerRadius: 3).fill(DS.amber).frame(width: max(2, len), height: 10).offset(x: half - max(2, len))
                    }
                }
                .frame(height: geo.size.height)
            }
            .frame(height: 22)
            Text(text).font(ThermoFont.mono(13, weight: bold ? .bold : .medium))
                .foregroundColor((percent ?? 0) < 0 ? DS.amber : (percent ?? 0) > 0 ? DS.teal : Forge.ink1)
                .frame(width: 70, alignment: .trailing)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(minHeight: 34)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(text)")
    }
}

/** A plain bar against the 9,000 reference: the first run of a model has nothing else to compare with. */
struct ReferenceRow: View {
    let key: String
    let points: Int
    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 7) {
                Circle().fill(DS.sectionColor(key)).frame(width: 8, height: 8)
                Text(DS.sectionName(key)).font(ThermoFont.display(14)).foregroundColor(Forge.ink1).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(width: 118, alignment: .leading)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 3).fill(Forge.raised).frame(height: 10)
                    RoundedRectangle(cornerRadius: 3).fill(DS.sectionColor(key))
                        .frame(width: geo.size.width * CGFloat(min(1, Double(points) / Double(BenchmarkScore.refPoints) / 1.5)), height: 10)
                    Rectangle().fill(Forge.ink1).frame(width: 1, height: 16).offset(x: geo.size.width / 1.5)
                }
                .frame(height: geo.size.height)
            }
            .frame(height: 22)
            ThermoNumber.mono(points, size: 13, weight: .medium).foregroundColor(Forge.ink0)
                .frame(width: 70, alignment: .trailing).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(minHeight: 34)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(DS.sectionName(key)): \(points) points, reference \(BenchmarkScore.refPoints)")
    }
}

// MARK: - Rows

/** A row inside a card: divider above, optional chevron. */
struct CardRow<Content: View>: View {
    var divider = true
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(spacing: 0) {
            if divider { Rectangle().fill(DS.divider).frame(height: 1) }
            content().frame(minHeight: 46)
        }
    }
}

/** A "More" list row: icon, title, sub-line, chevron. */
struct MoreRow: View {
    let symbol: String
    let color: Color
    let title: String
    let sub: String?
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                IconCircle(systemName: symbol, color: color, size: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).bodyFont(15, weight: .semibold).foregroundColor(Forge.ink0)
                    if let sub { Text(sub).bodyFont(13).foregroundColor(Forge.ink1) }
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundColor(Forge.ink2)
            }
            .padding(.vertical, 10)
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/**
 A compact Home banner (Main.dc.html's update row): icon, a one-line title, a one-line sub-line, the action at the
 trailing edge and a small dismiss control. About 68 pt tall, so two of them leave Run benchmark on the first screen.
 Tapping the banner itself (not its buttons) opens the full story: `onOpen`.
 */
struct HomeBanner: View {
    let symbol: String
    let color: Color
    let title: String
    let sub: String
    let actionTitle: String
    let onAction: () -> Void
    var dismissLabel = "Not now"
    let onDismiss: () -> Void
    var openHint = "Shows the details"
    let onOpen: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onOpen) {
                HStack(spacing: 12) {
                    Image(systemName: symbol).font(.system(size: 19, weight: .semibold)).foregroundColor(color)
                        .frame(width: 24).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(ThermoFont.display(14, weight: .bold)).foregroundColor(Forge.ink0)
                            .lineLimit(1).minimumScaleFactor(0.85)
                        Text(sub).font(ThermoFont.display(13)).foregroundColor(Forge.ink1)
                            .lineLimit(1).minimumScaleFactor(0.85)
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint(openHint)
            .layoutPriority(1)
            Button(actionTitle, action: onAction)
                .font(ThermoFont.display(14, weight: .bold)).foregroundColor(color)
                .lineLimit(1).fixedSize()
                .padding(.horizontal, 14).frame(minHeight: 44)
                .background(RoundedRectangle(cornerRadius: 12).fill(color.opacity(0.14)))
                .buttonStyle(.plain)
            Button(action: onDismiss) {
                Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundColor(Forge.ink2)
                    .frame(width: 24, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(dismissLabel)
        }
        .padding(.leading, 14).padding(.trailing, 6).padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 16).fill(color.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(color.opacity(0.35), lineWidth: 1))
    }
}
