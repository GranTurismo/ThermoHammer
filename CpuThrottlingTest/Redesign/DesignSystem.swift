import SwiftUI

// ─────────────────────────────────────────────────────────────────────────────
// THE REDESIGN'S PARTS — tokens and small views every new screen is built from
// (redesign spec "Tokens"; artboards Main / Result / Rankings …). Plain words,
// sentence case, Space Grotesk for words, JetBrains Mono for numbers.
// ─────────────────────────────────────────────────────────────────────────────

enum DS {
    static let teal = Forge.phaseMeasured                 // primary action, good verdict, active tab
    static let amber = Color(hex: 0xFFB545)              // below typical / attention
    static let ember = Color(hex: 0xFF6A3D)              // heat
    static let emberText = Color(hex: 0xFF8A63)          // heat, as text (contrast)
    static let ice = Forge.phaseCooldown                  // the phone check's icon
    static let hair = Color.white.opacity(0.08)           // card borders
    static let hair2 = Color.white.opacity(0.15)          // secondary buttons, chips
    static let divider = Color.white.opacity(0.06)        // rows inside cards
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
        case "ux": return "Everyday apps"
        case "ai": return "AI"
        default: return key.uppercased()
        }
    }

    static let sectionKeys = ["cpu", "mem", "gpu", "ux", "ai"]

    /// The word the app uses for this device: phone, iPad or Mac.
    static var deviceNoun: String {
        if LeaderboardService.isMac { return "Mac" }
        return UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "phone"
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

/** Mono 11, uppercase, letter-spaced — the small label over a block. */
struct Eyebrow: View {
    let text: String
    var color: Color = Forge.ink2
    init(_ text: String, color: Color = Forge.ink2) { self.text = text; self.color = color }
    var body: some View {
        Text(text.uppercased()).font(ThermoFont.mono(11, weight: .medium)).tracking(1.5).foregroundColor(color)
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
        Text(text).font(ThermoFont.display(size, weight: .bold)).tracking(-size * 0.03).foregroundColor(color)
            .lineSpacing(-size * 0.06)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

extension View {
    /// Body text: Space Grotesk 15, ink1.
    func dsBody(_ size: CGFloat = 15, color: Color = Forge.ink1) -> some View {
        font(ThermoFont.display(size)).foregroundColor(color).fixedSize(horizontal: false, vertical: true)
    }

    /// A card: surface, hairline border, radius 18.
    func dsCard(padding: CGFloat = 18, radius: CGFloat = 18, fill: Color = Forge.surface, border: Color = DS.hair) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: radius).fill(fill))
            .overlay(RoundedRectangle(cornerRadius: radius).stroke(border, lineWidth: 1))
    }
}

// MARK: - Pills and chips

/** The verdict pill: a dot and the words, in the verdict's colour. */
struct VerdictPill: View {
    let text: String
    let tone: ResultVerdict.Tone
    var body: some View {
        let c = DS.tone(tone)
        HStack(spacing: 7) {
            Circle().fill(c).frame(width: 7, height: 7)
            // one line on a 390-pt phone (the words never name the model); a narrower screen shrinks it a little
            Text(text).font(ThermoFont.display(13, weight: .bold)).foregroundColor(c).lineLimit(1).minimumScaleFactor(0.8)
        }
        .padding(.vertical, 6).padding(.horizontal, 12)
        .background(Capsule().fill(c.opacity(tone == .neutral ? 0.06 : 0.12)))
        .overlay(Capsule().stroke(c.opacity(tone == .neutral ? 0.3 : 0.4), lineWidth: 1))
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
        Text(text).font(ThermoFont.mono(11, weight: .medium)).foregroundColor(c).lineLimit(1)
            .padding(.vertical, 5).padding(.horizontal, 10)
            .overlay(Capsule().stroke(kind == .plain ? DS.hair2 : c.opacity(0.5), lineWidth: 1))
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

/** Teal fill, dark text, radius 18. */
struct PrimaryButtonStyle: ButtonStyle {
    var height: CGFloat = 60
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
                .font(ThermoFont.display(18, weight: .bold))
                .foregroundColor(Forge.bg)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: height)
                .background(RoundedRectangle(cornerRadius: 18).fill(enabled ? color : Forge.interact))
                .opacity(configuration.isPressed ? 0.85 : 1)
                .scaleEffect(configuration.isPressed ? 0.985 : 1)
        }
    }
}

/** A hairline outline, light text. */
struct SecondaryButtonStyle: ButtonStyle {
    var height: CGFloat = 56
    var color: Color = Forge.ink0
    var radius: CGFloat = 16
    var fontSize: CGFloat = 16
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(ThermoFont.display(fontSize, weight: .bold))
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

/** A screen's top bar: back/close on the left, a title, an optional action on the right. 44 tall. */
struct ScreenHeader<Trailing: View>: View {
    let title: String
    var leadingSymbol: String = "chevron.left"
    var leadingLabel: String = "Back"
    let onLeading: () -> Void
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 8) {
            IconButton(systemName: leadingSymbol, label: leadingLabel, action: onLeading)
            Spacer(minLength: 4)
            Text(title).font(ThermoFont.display(16, weight: .bold)).foregroundColor(Forge.ink0).lineLimit(1)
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

/** Surface track, the chosen one on `interact`. */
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
                    Text(label).font(ThermoFont.display(compact ? 13 : 14, weight: .bold))
                        .foregroundColor(on ? Forge.ink0 : Forge.ink1)
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: compact ? 36 : 40)
                        .background(RoundedRectangle(cornerRadius: 10).fill(on ? Forge.interact : .clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 14).fill(Forge.surface))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(DS.hair, lineWidth: 1))
    }
}

/** A filter chip: ink0 fill when chosen. */
struct FilterChip: View {
    let text: String
    let on: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(text).font(ThermoFont.display(13, weight: .bold))
                .foregroundColor(on ? Forge.bg : Forge.ink1)
                .padding(.horizontal, 14).frame(minHeight: 34)
                .background(Capsule().fill(on ? Forge.ink0 : Color.clear))
                .overlay(Capsule().stroke(on ? Color.clear : DS.hair2, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - Typical-range bar

/**
 The model's middle half as a teal band, its median as a dashed tick, this run as a "You" marker; the scale runs from
 min(total, p25)×0.9 to max(total, best)×1.02. With fewer than five other runs only the median and You are drawn.
 */
struct TypicalRangeBar: View {
    let total: Int
    let median, p25, p75, best: Int
    let others: Int
    var showBand: Bool { others >= ResultVerdict.minForSpread }
    var youColor: Color = Forge.ink0

    var body: some View {
        let scale = TypicalRangeScale(total: total, p25: showBand ? p25 : min(p25, median), best: max(best, median))
        VStack(alignment: .leading, spacing: 6) {
            GeometryReader { geo in
                let w = geo.size.width
                let x = { (v: Int) in CGFloat(scale.position(v)) * w }
                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 4).fill(Forge.raised)
                        .frame(width: w, height: 8).offset(y: 22)
                    if showBand {
                        RoundedRectangle(cornerRadius: 4).fill(DS.teal.opacity(0.35))
                            .frame(width: max(3, x(p75) - x(p25)), height: 8).offset(x: x(p25), y: 22)
                    }
                    Path { p in p.move(to: CGPoint(x: x(median), y: 16)); p.addLine(to: CGPoint(x: x(median), y: 36)) }
                        .stroke(Forge.ink1, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2]))
                    // You: a line through the track and its label above
                    let ux = x(total)
                    Rectangle().fill(youColor).frame(width: 2, height: 24).offset(x: ux - 1, y: 14)
                    Text("You").font(ThermoFont.mono(11, weight: .bold)).foregroundColor(youColor)
                        .fixedSize()
                        .frame(width: 60, alignment: ux < 30 ? .leading : ux > w - 30 ? .trailing : .center)
                        .offset(x: min(max(ux - 30, 0), w - 60), y: -2)
                    Text("median").font(ThermoFont.mono(10)).foregroundColor(Forge.ink2)
                        .fixedSize()
                        .frame(width: 60, alignment: .center)
                        .offset(x: min(max(x(median) - 30, 0), w - 60), y: 38)
                        .opacity(abs(x(median) - ux) < 34 ? 0 : 1)
                }
            }
            .frame(height: 52)
            HStack {
                Text("\(others) verified \(others == 1 ? "run" : "runs")")
                Spacer()
                if showBand { ThermoNumber.mono("typical \(DS.points(p25))–\(DS.points(p75))", size: 11, weight: .regular) }
                else { ThermoNumber.mono("median \(DS.points(median))", size: 11, weight: .regular) }
            }
            .font(ThermoFont.mono(11)).foregroundColor(Forge.ink2)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(showBand
            ? "Your score \(total). Typical range \(p25) to \(p75), median \(median), from \(others) verified runs."
            : "Your score \(total). Median \(median), from \(others) verified runs.")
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
                    Text(title).font(ThermoFont.display(15, weight: .bold)).foregroundColor(Forge.ink0)
                    if let sub { Text(sub).font(ThermoFont.display(13)).foregroundColor(Forge.ink1) }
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
