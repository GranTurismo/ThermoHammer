import SwiftUI

// ─────────────────────────────────────────────────────────────────────────────
// THE SHARED PARTS ("look A") — tokens and small views every screen is built from:
// white cards with a soft shadow on a pale ground, ink pills for the main action,
// round white header buttons, plain words in Geist. Green is "go / good / you";
// orange appears only for heat and slowdown; amber asks for attention. The dark
// stage, the presentation and the shared picture use ForgeStage instead.
// ─────────────────────────────────────────────────────────────────────────────

enum DS {
    static let teal = Color(hex: 0x00735A)               // green words and icons
    static let mint = Forge.phaseMeasured                 // green fills: bars, rings, check marks
    static let onTeal = Color.white                       // on a green, amber or blue fill
    static let amber = Color(hex: 0x8A5700)              // a notice: below typical, something to fix
    static let ember = Color(hex: 0xD9480F)              // heat: lines and icons
    static let emberText = Color(hex: 0xA8380A)          // heat, as words; also "delete"
    static let emberTint = Color(hex: 0xFFEDE4)          // heat, a filled badge
    static let ice = Forge.phaseCooldown                  // the phone check's icon, the other side of a comparison
    static let track = Color(hex: 0xDDE5E6)              // the empty part of a bar or ring
    static let hair = Forge.hairline                      // a line on the ground
    static let hair2 = Color(hex: 0xCDD4DA)              // a waiting step's ring, a bar's centre line
    static let divider = Color(hex: 0xECEFF1)            // between a card's rows
    static let pad: CGFloat = 20                          // the screen's side padding, a card's inner padding
    static let cardRadius: CGFloat = 28
    static let tileRadius: CGFloat = 22
    /// What the floating tab bar covers at the bottom of a tab: its scrolling content ends with this much room.
    static let tabBarSpace: CGFloat = 104

    /// The light ground of a pill or a badge that carries `c`'s meaning.
    static func tint(_ c: Color) -> Color {
        if c == Forge.ink0 || c == Forge.ink1 || c == Forge.ink2 { return Forge.interact }
        if c == ember || c == emberText { return emberTint }
        return Ramp.mix(Forge.surface, c, 0.10)
    }

    static func sectionColor(_ key: String) -> Color {
        switch key {
        case "cpu": return SectionTint.cpu
        case "mem": return SectionTint.mem
        case "gpu": return SectionTint.gpu
        case "ai": return SectionTint.ai
        default: return SectionTint.ux
        }
    }

    /// The bright colours the same sections have on the dark stage, the presentation and the shared picture.
    static func stageSectionColor(_ key: String) -> Color {
        switch key {
        case "cpu": return BenchColor.cpu
        case "mem": return BenchColor.mem
        case "gpu": return ForgeStage.phaseCalibration
        case "ai": return BenchColor.ai
        default: return ForgeStage.phaseMeasured
        }
    }

    static func sectionName(_ key: String) -> String {
        switch key {
        case "cpu": return "Processor"
        case "mem": return "Memory"
        case "gpu": return "Graphics"
        case "ux": return "Everyday"
        case "ai": return "AI"
        default: return key.uppercased()
        }
    }

    /// The same names as steps of a run and as headings, where there is room for the whole of it.
    static func sectionTitle(_ key: String) -> String { key == "ux" ? "Everyday apps" : sectionName(key) }

    static let sectionKeys = ["cpu", "mem", "gpu", "ux", "ai"]

    /// The word the app uses for this device: iPhone, iPad or Mac.
    static var deviceNoun: String {
        if LeaderboardService.isMac { return "Mac" }
        return UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone"
    }

    /// "Phone check" by this device's name ("iPad check").
    static var checkName: String { ["iPad", "Mac"].contains(deviceNoun) ? "\(deviceNoun) check" : "Phone check" }

    /// Other devices of the same model, in words ("of iPhone 16 Pro devices"); the name is the model's own.
    static func peers(_ model: String) -> String { "\(model) devices" }

    /// "Faster than 64% of …": the percent in green, the rest as it was. Plain text when there is no percent in it.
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

    /// The verdict's colours on the dark stage.
    static func stageTone(_ t: ResultVerdict.Tone) -> Color {
        switch t {
        case .good: return ForgeStage.teal
        case .attention: return ForgeStage.amber
        case .neutral: return ForgeStage.ink1
        }
    }

    /// "3% faster", "12% slower", "the same": a section's difference in words.
    static func diffWords(_ pct: Int) -> String { pct > 0 ? "\(pct)% faster" : pct < 0 ? "\(-pct)% slower" : "the same" }

    /// Green when it is faster, grey for the few percent every device varies by, amber from 10 % slower.
    static func diffColor(_ pct: Int) -> Color { pct > 0 ? teal : pct <= -10 ? amber : Forge.ink1 }

    /// A score as every screen shows it: the locale's grouping, a space-like gap made thin (ThermoNumber).
    static func points(_ v: Int) -> String { ThermoNumber.grouped(v) }
}

extension DynamicTypeSize {
    /// Text set clearly larger than normal: side-by-side pieces stack then.
    var isLarge: Bool { self >= .xxxLarge }
}

// MARK: - Text

/// Draws a text as it is, with room under its last line.
@available(iOS 18.0, macCatalyst 18.0, *)
private struct RoomForTails: TextRenderer {
    let below: CGFloat
    var displayPadding: EdgeInsets { EdgeInsets(top: 0, leading: 0, bottom: below, trailing: 0) }
    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        for line in layout { context.draw(line) }
    }
}

extension View {
    /// A screen's heading or a big number's words: semibold, tight.
    func dsH1(_ size: CGFloat = 30, color: Color = Forge.ink0) -> some View {
        font(ThermoFont.display(size, weight: .semibold)).tracking(-size * 0.035).tightLines(size).foregroundColor(color)
            .fixedSize(horizontal: false, vertical: true)
    }
    /// A big title's lines close together, as set in the design (iOS 26 can say so; older systems keep the font's own spacing).
    /// The room is taken from under the letters, and the text is cut off at its frame: the renderer draws the tails of g, p and y past it.
    @ViewBuilder func tightLines(_ size: CGFloat) -> some View {
        if #available(iOS 26.0, macCatalyst 26.0, *) {
            lineHeight(.multiple(factor: 1.14)).textRenderer(RoomForTails(below: ceil(size * 0.25)))
        } else { self }
    }
    /// A row's or a card's heading: semibold 17.
    func dsTitle(_ size: CGFloat = 17, color: Color = Forge.ink0) -> some View {
        font(ThermoFont.display(size, weight: .semibold)).tracking(-size * 0.01).foregroundColor(color)
    }
    /// Running text: 15, never under 14.
    func dsBody(_ size: CGFloat = 15, color: Color = Forge.ink1) -> some View {
        font(ThermoFont.body(max(14, size))).foregroundColor(color).lineSpacing(1.5).fixedSize(horizontal: false, vertical: true)
    }
    /// A quiet label above or beside a value: medium, never under 13.
    func dsCaption(_ size: CGFloat = 14, color: Color = Forge.ink2) -> some View {
        font(ThermoFont.body(max(13, size), weight: .medium)).foregroundColor(color)
    }
    /// Numbers in lists and tables: figures of one width.
    func dsNumber(_ size: CGFloat = 15, weight: Font.Weight = .medium, color: Color = Forge.ink0) -> some View {
        font(ThermoFont.number(max(13, size), weight: weight)).foregroundColor(color)
    }

    /// The white, softly shadowed surface of a card. `lift` is the floating tab bar's deeper shadow.
    func softCard(radius: CGFloat = DS.cardRadius, fill: Color = Forge.surface, lift: Bool = false) -> some View {
        background(
            RoundedRectangle(cornerRadius: radius, style: .continuous).fill(fill)
                .shadow(color: Forge.ink0.opacity(0.05), radius: 1, y: 1)
                .shadow(color: Forge.ink0.opacity(lift ? 0.13 : 0.06), radius: lift ? 17 : 15, y: lift ? 14 : 10)
        )
    }

    /// A card: white with a soft shadow, or flat on a tint (an amber or green note).
    func dsCard(padding: CGFloat = DS.pad, radius: CGFloat = DS.cardRadius, fill: Color = Forge.surface) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(CardGround(radius: radius, fill: fill))
    }

    /// The soft green light behind Start and a good score: gone at 68 % of `radius`, `centerY` below this view's top.
    func mintGlow(radius: CGFloat = 250, centerY: CGFloat, strength: Double = 0.20) -> some View {
        background(alignment: .top) {
            // it must be gone at this view's top edge, where a scrolling page cuts it off: squeezed a little then
            let squeeze = min(1, max(0.4, centerY / (radius * 0.68)))
            Circle()
                .fill(RadialGradient(stops: [.init(color: Forge.glow.opacity(strength), location: 0),
                                             .init(color: Forge.glow.opacity(strength * 0.45), location: 0.42),
                                             .init(color: Forge.glow.opacity(0), location: 0.68)],
                                     center: .center, startRadius: 0, endRadius: radius))
                .frame(width: radius * 2, height: radius * 2)
                .scaleEffect(x: 1, y: squeeze)
                .offset(y: centerY - radius)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

private struct CardGround: ViewModifier {
    let radius: CGFloat
    let fill: Color
    func body(content: Content) -> some View {
        if fill == Forge.surface { content.softCard(radius: radius) }
        else { content.background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(fill)) }
    }
}

/** The small quiet label over a block: sentence case, 14, medium. */
struct Eyebrow: View {
    let text: String
    var color: Color = Forge.ink2
    init(_ text: String, color: Color = Forge.ink2) { self.text = text; self.color = color }
    var body: some View {
        Text(text).dsCaption(14, color: color).fixedSize(horizontal: false, vertical: true)
    }
}

/** A screen's title: semibold, tight, a header for VoiceOver. */
struct ScreenTitle: View {
    let text: String
    var size: CGFloat = 30
    var color: Color = Forge.ink0
    init(_ text: String, size: CGFloat = 30, color: Color = Forge.ink0) { self.text = text; self.size = size; self.color = color }
    var body: some View { Text(text).dsH1(size, color: color).accessibilityAddTraits(.isHeader) }
}

// MARK: - Pills and chips

/** The status pill: a dot and the words in the verdict's colour, on its light tint (15 semibold). */
struct StatusPill: View {
    let text: String
    let color: Color
    init(_ text: String, color: Color) { self.text = text; self.color = color }
    var body: some View {
        HStack(spacing: 8) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(text).dsTitle(15, color: color).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 7).padding(.horizontal, 14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(DS.tint(color)))
        .accessibilityElement(children: .combine)
    }
}

struct VerdictPill: View {
    let text: String
    let tone: ResultVerdict.Tone
    var body: some View { StatusPill(text, color: DS.tone(tone)) }
}

/** A condition the run recorded, or a run's state: a small pill, amber or orange when it hurt the score. */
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
        Text(text).dsCaption(13, color: c).fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 5).padding(.horizontal, 11)
            .background(Capsule().fill(DS.tint(c)))
    }
}

/** Chips that wrap onto more lines (iOS 16 has no flow layout built in). */
struct WrapLayout: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 8

    private func size(_ s: LayoutSubview, in width: CGFloat) -> CGSize {
        let ideal = s.sizeThatFits(.unspecified)
        return ideal.width <= width ? ideal : s.sizeThatFits(ProposedViewSize(width: width, height: nil))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
        for s in subviews {
            let size = size(s, in: width)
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
            let size = size(s, in: bounds.width)
            if x > bounds.minX && x + size.width > bounds.maxX + 0.5 { y += line + lineSpacing; x = bounds.minX; line = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            line = max(line, size.height)
        }
    }
}

// MARK: - Buttons

/** The one main action: an ink pill, white words, 60 high. It grows with the text size instead of clipping it. */
struct PrimaryButtonStyle: ButtonStyle {
    var height: CGFloat = 60
    /// Beside another button: as high as the higher of the two.
    var fills = false
    func makeBody(configuration: Configuration) -> some View { PillLabel(configuration: configuration, kind: .primary, height: height, fills: fills) }
}

/** The second action: a grey pill, ink words, 56 high. */
struct SecondaryButtonStyle: ButtonStyle {
    var height: CGFloat = 56
    var color: Color = Forge.ink0
    var fontSize: CGFloat = 17
    var fills = false
    func makeBody(configuration: Configuration) -> some View {
        PillLabel(configuration: configuration, kind: .secondary, height: height, color: color, fontSize: fontSize, fills: fills)
    }
}

/** The quiet choice under a main action: green words, no fill ("Challenge a friend"). */
struct QuietButtonStyle: ButtonStyle {
    var height: CGFloat = 56
    var color: Color = DS.teal
    var fontSize: CGFloat = 17
    var fills = false
    func makeBody(configuration: Configuration) -> some View {
        PillLabel(configuration: configuration, kind: .quiet, height: height, color: color, fontSize: fontSize, fills: fills)
    }
}

private struct PillLabel: View {
    enum Kind { case primary, secondary, quiet }
    let configuration: ButtonStyle.Configuration
    let kind: Kind
    let height: CGFloat
    var color: Color = Forge.ink0
    var fontSize: CGFloat = 18
    var fills = false
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        let words = !enabled ? Forge.ink2 : kind == .primary ? Forge.onInk : color
        let ground: Color = {
            switch kind {
            case .primary: return enabled ? Forge.ink0 : Forge.interact
            case .secondary: return Forge.interact
            case .quiet: return configuration.isPressed ? Forge.interact : .clear
            }
        }()
        configuration.label
            .dsTitle(fontSize, color: words)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16).padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: fills ? .infinity : nil)
            .background(RoundedRectangle(cornerRadius: 34, style: .continuous).fill(ground))
            .opacity(configuration.isPressed && kind != .quiet ? 0.82 : 1)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .contentShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
    }
}

/** A small tinted pill inside a card or a row (Test again, Add): 44 high. */
struct SmallButtonStyle: ButtonStyle {
    var color: Color = DS.teal
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .dsTitle(15, color: enabled ? color : Forge.ink2)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 18).padding(.vertical, 6)
            .frame(minHeight: 44)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(enabled ? DS.tint(color) : Forge.interact))
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(Rectangle())
    }
}

/** Two buttons side by side, both as high as the higher one; under each other when the text is set very large. */
struct ButtonPair<A: View, B: View>: View {
    var spacing: CGFloat = 10
    @ViewBuilder let first: () -> A
    @ViewBuilder let second: () -> B
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        if type.isAccessibilitySize {
            VStack(spacing: spacing) { second(); first() }.fixedSize(horizontal: false, vertical: true)
        } else {
            HStack(spacing: spacing) { first(); second() }.fixedSize(horizontal: false, vertical: true)
        }
    }
}

/** Green words with a chevron ("Show every test"), 44 high. */
struct TextLink: View {
    let text: String
    var color: Color = DS.teal
    var chevron = true
    let action: () -> Void
    init(_ text: String, color: Color = DS.teal, chevron: Bool = true, action: @escaping () -> Void) {
        self.text = text; self.color = color; self.chevron = chevron; self.action = action
    }
    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(text).dsTitle(15, color: color).multilineTextAlignment(.leading)
                if chevron { Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundColor(color) }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/** The look of a header's round button: white, 48, a soft shadow. */
struct RoundIcon: View {
    let systemName: String
    init(_ systemName: String) { self.systemName = systemName }
    var body: some View {
        Image(systemName: systemName).font(.system(size: 18, weight: .medium)).foregroundColor(Forge.ink0)
            .frame(width: 48, height: 48)
            .background(Circle().fill(Forge.surface).shadow(color: Forge.ink0.opacity(0.09), radius: 8, y: 5))
            .contentShape(Circle())
    }
}

/** A header's round button (back, close, share, search) with a spoken label. */
struct IconButton: View {
    let systemName: String
    let label: String
    let action: () -> Void
    var body: some View {
        Button(action: action) { RoundIcon(systemName) }
            .buttonStyle(.plain)
            .accessibilityLabel(label)
    }
}

/** A 40-pt circle in the icon's own light tint, as in every row. */
struct IconCircle: View {
    let systemName: String
    let color: Color
    var size: CGFloat = 40
    var body: some View {
        Image(systemName: systemName).font(.system(size: size * 0.45, weight: .medium)).foregroundColor(color)
            .frame(width: size, height: size)
            .background(Circle().fill(DS.tint(color)))
            .accessibilityHidden(true)
    }
}

// MARK: - A pushed screen

/** A pushed screen's top bar: a round white back/close button, the title in the middle, an optional round action. */
struct ScreenHeader<Trailing: View>: View {
    let title: String
    var leadingSymbol: String = "chevron.left"
    var leadingLabel: String = "Back"
    let onLeading: () -> Void
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 8) {
            IconButton(systemName: leadingSymbol, label: leadingLabel, action: onLeading)
            Text(title).dsTitle(17).lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
                .accessibilityHidden(title.isEmpty)
            ZStack {
                Color.clear.frame(width: 48, height: 48)      // keeps the title in the middle without an action
                trailing()
            }
        }
        .frame(minHeight: 56)
    }
}

extension ScreenHeader where Trailing == EmptyView {
    init(title: String, leadingSymbol: String = "chevron.left", leadingLabel: String = "Back", onLeading: @escaping () -> Void) {
        self.init(title: title, leadingSymbol: leadingSymbol, leadingLabel: leadingLabel, onLeading: onLeading) { EmptyView() }
    }
}

/**
 A screen over the tabs: opaque, a header (back · title · action), scrolling content in one column, and the actions in a bar at
 the bottom, always in reach. A hairline shows over the bar while there is more above it to scroll to.
 */
struct KitScreen<Content: View, Trailing: View, Bottom: View>: View {
    let title: String
    /// A cross instead of the back arrow.
    var closes = false
    var width: CGFloat = Forge.columnWidth
    /// Room between the content's blocks.
    var spacing: CGFloat = 16
    var hasBottom = true
    let onClose: () -> Void
    @ViewBuilder let trailing: () -> Trailing
    @ViewBuilder let bottom: () -> Bottom
    @ViewBuilder let content: () -> Content

    @State private var contentEnd: CGFloat = 0
    @State private var viewHeight: CGFloat = 0

    private var showsBottom: Bool { hasBottom && Bottom.self != EmptyView.self }

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: title, leadingSymbol: closes ? "xmark" : "chevron.left", leadingLabel: closes ? "Close" : "Back",
                         onLeading: onClose, trailing: trailing)
                .padding(.horizontal, 14).padding(.vertical, 4)
                .frame(maxWidth: width + 40)
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: spacing) { content() }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, DS.pad).padding(.top, 8).padding(.bottom, 28)
                    .frame(maxWidth: width)
                    .frame(maxWidth: .infinity)
                    .background(GeometryReader { g in
                        Color.clear.preference(key: ScrollEnd.self, value: g.frame(in: .named("kitScreen")).maxY)
                    })
            }
            .coordinateSpace(name: "kitScreen")
            .background(GeometryReader { g in Color.clear.onAppear { viewHeight = g.size.height }.onChange(of: g.size.height) { viewHeight = $0 } })
            .onPreferenceChange(ScrollEnd.self) { contentEnd = $0 }
            if showsBottom {
                Rectangle().fill(contentEnd > viewHeight + 24 ? DS.hair : .clear).frame(height: 1)
                VStack(spacing: 10) { bottom() }
                    .padding(.horizontal, DS.pad).padding(.top, 10).padding(.bottom, LeaderboardService.isMac ? 22 : 12)
                    .frame(maxWidth: width)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Forge.bg.ignoresSafeArea())
    }
}

private struct ScrollEnd: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

extension KitScreen where Trailing == EmptyView {
    init(title: String, closes: Bool = false, width: CGFloat = Forge.columnWidth, spacing: CGFloat = 16, hasBottom: Bool = true,
         onClose: @escaping () -> Void, @ViewBuilder bottom: @escaping () -> Bottom, @ViewBuilder content: @escaping () -> Content) {
        self.init(title: title, closes: closes, width: width, spacing: spacing, hasBottom: hasBottom, onClose: onClose,
                  trailing: { EmptyView() }, bottom: bottom, content: content)
    }
}

extension KitScreen where Trailing == EmptyView, Bottom == EmptyView {
    init(title: String, closes: Bool = false, width: CGFloat = Forge.columnWidth, spacing: CGFloat = 16,
         onClose: @escaping () -> Void, @ViewBuilder content: @escaping () -> Content) {
        self.init(title: title, closes: closes, width: width, spacing: spacing, hasBottom: false, onClose: onClose,
                  trailing: { EmptyView() }, bottom: { EmptyView() }, content: content)
    }
}

/**
 A whole-screen message in place of a dialog card: a round badge, a heading, a line or two, whatever else belongs to it, and the
 actions at the bottom (a test that stopped, a missing connection).
 */
struct MessageScreen<Extra: View, Actions: View>: View {
    let symbol: String
    let color: Color
    let title: String
    let text: String
    @ViewBuilder let extra: () -> Extra
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { g in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        IconCircle(systemName: symbol, color: color, size: 96).padding(.bottom, 6)
                        ScreenTitle(title, size: 30).multilineTextAlignment(.center)
                        Text(text).dsBody(17).multilineTextAlignment(.center)
                        extra()
                    }
                    .padding(.horizontal, 28).padding(.vertical, 24)
                    .frame(maxWidth: 480)
                    .frame(maxWidth: .infinity, minHeight: g.size.height)
                }
            }
            VStack(spacing: 10) { actions() }
                .padding(.horizontal, DS.pad).padding(.top, 10).padding(.bottom, LeaderboardService.isMac ? 22 : 12)
                .frame(maxWidth: 480)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Forge.bg.ignoresSafeArea())
    }
}

extension MessageScreen where Extra == EmptyView {
    init(symbol: String, color: Color, title: String, text: String, @ViewBuilder actions: @escaping () -> Actions) {
        self.init(symbol: symbol, color: color, title: title, text: text, extra: { EmptyView() }, actions: actions)
    }
}

// MARK: - Segmented control

/** A two- to four-way switch: a grey track, the chosen one on a white pill. */
struct SegmentedPicker<T: Hashable>: View {
    let options: [(T, String)]
    @Binding var selection: T

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.0) { value, label in
                let on = value == selection
                Button {
                    ThermoHaptics.tap()
                    withAnimation(.easeOut(duration: 0.18)) { selection = value }
                } label: {
                    Text(label).font(ThermoFont.display(16, weight: on ? .semibold : .medium)).tracking(-0.16)
                        .foregroundColor(on ? Forge.ink0 : Forge.ink1)
                        .lineLimit(label.contains(" ") && label.count > 8 ? 2 : 1).minimumScaleFactor(0.6).multilineTextAlignment(.center)
                        .padding(.horizontal, 6).padding(.vertical, 6)
                        .frame(maxWidth: .infinity, minHeight: 46, maxHeight: .infinity)
                        .background {
                            if on {
                                RoundedRectangle(cornerRadius: 23, style: .continuous).fill(Forge.surface)
                                    .shadow(color: Forge.ink0.opacity(0.10), radius: 4, y: 2)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 27, style: .continuous).fill(Forge.interact))
    }
}

/** A filter chip, 44 high: chosen = ink with white words and a check mark, so it isn't colour alone. */
struct FilterChip: View {
    let text: String
    let on: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if on { Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)) }
                Text(text).font(ThermoFont.display(15, weight: .medium)).lineLimit(1)
            }
            .foregroundColor(on ? Forge.onInk : Forge.ink0)
            .padding(.horizontal, 16).padding(.vertical, 6).frame(minHeight: 44)
            .background(Capsule().fill(on ? Forge.ink0 : Forge.interact))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - Rows

/** The line between a card's rows. */
struct RowDivider: View {
    var inset: CGFloat = DS.pad
    var body: some View { Rectangle().fill(DS.divider).frame(height: 1).padding(.horizontal, inset) }
}

/** What a card's row shows: the icon in its circle, a title and one line, a chevron (68 high). */
struct ListRowLabel: View {
    let symbol: String
    let color: Color
    let title: String
    var sub: String? = nil
    /// A number in a small grey pill before the chevron ("2" heat tests not sent).
    var count: String? = nil
    var chevron = "chevron.right"
    /// Turned by this much (a list that is open under its row).
    var turn: Double = 0

    var body: some View {
        HStack(spacing: 14) {
            IconCircle(systemName: symbol, color: color)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).dsTitle(17).fixedSize(horizontal: false, vertical: true)
                if let sub { Text(sub).dsBody(15) }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let count {
                Text(count).dsNumber(14, weight: .semibold).padding(.horizontal, 9).padding(.vertical, 3)
                    .background(Capsule().fill(Forge.interact))
            }
            Image(systemName: chevron).font(.system(size: 14, weight: .semibold)).foregroundColor(Forge.ink2)
                .rotationEffect(.degrees(turn)).accessibilityHidden(true)
        }
        .padding(.horizontal, DS.pad).padding(.vertical, 11)
        .frame(minHeight: 68)
        .contentShape(Rectangle())
    }
}

/** A row of a card that opens something. The card has no padding of its own: `dsCard(padding: 0)`. */
struct ListRow: View {
    let symbol: String
    let color: Color
    let title: String
    var sub: String? = nil
    var count: String? = nil
    let action: () -> Void
    var body: some View {
        Button(action: action) { ListRowLabel(symbol: symbol, color: color, title: title, sub: sub, count: count) }
            .buttonStyle(RowPressStyle())
    }
}

/** A row's press: the row turns a little grey, nothing moves. */
struct RowPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.background(configuration.isPressed ? Forge.inset : .clear)
    }
}

/** One fact of a card, the name on the left and the value on the right: "Cores" · "2 performance + 4 efficiency". */
struct FactRow: View {
    let label: String
    let value: String
    var color: Color = Forge.ink0
    var minHeight: CGFloat = 40
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        Group {
            if type.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) { name; number.multilineTextAlignment(.leading) }
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    name
                    number.multilineTextAlignment(.trailing).frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
        }
        .padding(.vertical, 6)
        .frame(minHeight: minHeight)
        .accessibilityElement(children: .combine)
    }
    private var name: some View { Text(label).dsBody(15) }
    private var number: some View {
        Text(value).font(ThermoFont.number(15, weight: .semibold)).foregroundColor(color).fixedSize(horizontal: false, vertical: true)
    }
}

/** A small round dot in a section's or a side's colour. */
struct SectionDot: View {
    let color: Color
    var size: CGFloat = 8
    var body: some View { Circle().fill(color).frame(width: size, height: size).accessibilityHidden(true) }
}

/**
 A compact banner of the Test tab: icon, title and one line, the action at the trailing edge and a small dismiss control, so
 two of them leave Start on the first screen. Tapping the banner itself (not its buttons) opens the full story: `onOpen`.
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
    @Environment(\.dynamicTypeSize) private var type

    private var words: some View {
        Button(action: onOpen) {
            HStack(spacing: 14) {
                IconCircle(systemName: symbol, color: color)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).dsTitle(16).fixedSize(horizontal: false, vertical: true)
                    Text(sub).dsBody(15)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(openHint)
    }

    private var action: some View { Button(actionTitle, action: onAction).buttonStyle(SmallButtonStyle(color: color)) }

    private var dismiss: some View {
        Button(action: onDismiss) {
            Image(systemName: "xmark").font(.system(size: 12, weight: .semibold)).foregroundColor(Forge.ink2)
                .frame(width: 32, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(dismissLabel)
    }

    var body: some View {
        Group {
            if type.isLarge {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top, spacing: 4) { words; dismiss }
                    action
                }
            } else {
                ViewThatFits(in: .horizontal) {          // on one line each, or the button under the words
                    HStack(spacing: 4) {
                        words
                        action.fixedSize().padding(.leading, 4)
                        dismiss
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .top, spacing: 4) { words; dismiss }
                        action.fixedSize().padding(.leading, 54)
                    }
                }
            }
        }
        .padding(.leading, DS.pad).padding(.trailing, 8).padding(.vertical, 12)
        .frame(minHeight: 72)
        .softCard()
    }
}

// MARK: - The five sections against a typical device

/**
 One section against a typical unit: its name and points, a bar that leaves a centre line to the right (faster) or the left
 (slower), and the difference in words. Without a comparison (`diff` nil): a plain bar of `plain` (0…1) in the section's colour.
 */
struct SectionBarRow: View {
    let key: String
    let points: Int
    /// Another name than the section's ("Overall").
    var label: String? = nil
    var diff: Int? = nil
    var plain: Double = 0

    private var name: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label ?? DS.sectionName(key)).dsTitle(17)
            Text("\(DS.points(points)) points").dsBody(14)
        }
    }

    private func words(_ diff: Int) -> some View {
        Text(DS.diffWords(diff)).dsTitle(15, color: DS.diffColor(diff)).fixedSize().frame(minWidth: 88, alignment: .trailing)
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                name.fixedSize().frame(minWidth: 96, alignment: .leading)
                if let diff {
                    DiffBar(diff: diff).frame(minWidth: 64, idealWidth: 64, maxWidth: 220, minHeight: 24, maxHeight: 24).frame(maxWidth: .infinity)
                    words(diff)
                } else {
                    PlainBar(fraction: plain, color: DS.sectionColor(key)).frame(minWidth: 80, idealWidth: 80, minHeight: 8, maxHeight: 8)
                }
            }
            // no room for the bar (a narrow screen, large text): the words say it all
            HStack(spacing: 10) {
                name.frame(maxWidth: .infinity, alignment: .leading)
                if let diff { words(diff) }
            }
        }
        .padding(.vertical, 6)
        .frame(minHeight: 62)
        .accessibilityElement(children: .combine)
    }
}

/** ±25 % fills a side of the centre line; a small difference still shows as a dot. */
struct DiffBar: View {
    let diff: Int
    var body: some View {
        GeometryReader { g in
            let h: CGFloat = 8, c = g.size.width / 2, gap: CGFloat = 3, room = c - gap
            let w = min(room, max(h, room * CGFloat(abs(diff)) / 25))
            ZStack(alignment: .topLeading) {
                Capsule().fill(DS.hair2).frame(width: 2, height: g.size.height - 4).offset(x: c - 1, y: 2)
                if diff != 0 {
                    Capsule().fill(diff > 0 ? DS.mint : diff <= -10 ? DS.amber : Forge.ink2)
                        .frame(width: w, height: h).offset(x: diff > 0 ? c + gap : c - gap - w, y: (g.size.height - h) / 2)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/** A plain bar: `fraction` (0…1) of the track. */
struct PlainBar: View {
    let fraction: Double
    var color: Color = DS.mint
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(DS.track)
                Capsule().fill(color).frame(width: max(g.size.height, g.size.width * CGFloat(min(1, max(0, fraction)))))
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - The ring and the gauge

/** A progress ring (the running screen's): 0…1 in green on a pale track, the numbers in the middle. */
struct ProgressRing<Center: View>: View {
    let progress: Double
    var size: CGFloat = 240
    @ViewBuilder let center: () -> Center
    var body: some View {
        let stroke = size * 15 / 240
        ZStack {
            Circle().stroke(DS.track, lineWidth: stroke)
            Circle().trim(from: 0, to: CGFloat(min(1, max(0, progress))))
                .stroke(DS.mint, style: StrokeStyle(lineWidth: stroke, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.4), value: progress)
            VStack(spacing: 2) { center() }.multilineTextAlignment(.center).padding(.horizontal, size * 0.12)
        }
        .padding(size * 16 / 240)
        .frame(width: size, height: size)
    }
}

/**
 The result's score inside an arc: where this run sits between the slower and the faster runs of the same model, with a tick
 where the typical one is. `you` and `typical` are 0…1 (SpeedPosition). Never drawn without a comparison; `below` turns it amber.
 */
struct SpeedGauge<Center: View>: View {
    let you: Double
    var typical: Double = 0.5
    var below = false
    var spoken = ""
    @ViewBuilder let center: () -> Center
    @State private var shown: Double = 0
    @Environment(\.dynamicTypeSize) private var type

    private struct Arc: Shape {
        var to: Double
        var animatableData: Double { get { to } set { to = newValue } }
        func path(in r: CGRect) -> Path {
            let u = r.width / 320
            var p = Path()
            p.addArc(center: CGPoint(x: 160 * u, y: 150 * u), radius: 130 * u, startAngle: .degrees(160), endAngle: .degrees(160 + 220 * to),
                     clockwise: false)
            return p
        }
    }
    /// The end of the arc: a green ring around a white dot.
    private struct Marker: Shape {
        var at: Double
        let radius: CGFloat
        var animatableData: Double { get { at } set { at = newValue } }
        func path(in r: CGRect) -> Path {
            let u = r.width / 320, a = (160 + 220 * at) * .pi / 180
            let c = CGPoint(x: (160 + 130 * cos(a)) * u, y: (150 + 130 * sin(a)) * u)
            return Path(ellipseIn: CGRect(x: c.x - radius * u, y: c.y - radius * u, width: 2 * radius * u, height: 2 * radius * u))
        }
    }
    private struct Tick: Shape {
        let at: Double
        func path(in r: CGRect) -> Path {
            let u = r.width / 320, a = (160 + 220 * at) * .pi / 180
            var p = Path()
            p.move(to: CGPoint(x: (160 + 142 * cos(a)) * u, y: (150 + 142 * sin(a)) * u))
            p.addLine(to: CGPoint(x: (160 + 149 * cos(a)) * u, y: (150 + 149 * sin(a)) * u))
            return p
        }
    }

    var body: some View {
        let fill = below ? DS.amber : DS.mint
        VStack(spacing: 0) {
            ZStack {
                GeometryReader { g in
                    let u = g.size.width / 320
                    Arc(to: 1).stroke(DS.track, style: StrokeStyle(lineWidth: 16 * u, lineCap: .round))
                    Arc(to: shown).stroke(fill, style: StrokeStyle(lineWidth: 16 * u, lineCap: .round))
                    Tick(at: min(1, max(0, typical))).stroke(Forge.ink0.opacity(0.55), style: StrokeStyle(lineWidth: 2.5 * u, lineCap: .round))
                    Marker(at: shown, radius: 18.5).fill(fill)
                    Marker(at: shown, radius: 11.5).fill(Forge.surface)
                }
                VStack(spacing: 0) { center() }.dynamicTypeSize(...DynamicTypeSize.xLarge).padding(.top, 34).padding(.horizontal, 56)
                if !type.isLarge {
                    HStack { Text("Slower").dsBody(14); Spacer(); Text("Faster").dsBody(14) }
                        .padding(.horizontal, 14).frame(maxHeight: .infinity, alignment: .bottom)
                }
            }
            .aspectRatio(320 / 226, contentMode: .fit)
            // the two words don't fit beside the arc's ends in large type: a line of their own then
            if type.isLarge { HStack { Text("Slower").dsBody(14); Spacer(); Text("Faster").dsBody(14) } }
        }
        .frame(maxWidth: 320)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .onAppear { withAnimation(.easeOut(duration: 0.7)) { shown = min(1, max(0, you)) } }
        .onChange(of: you) { v in withAnimation(.easeOut(duration: 0.7)) { shown = min(1, max(0, v)) } }
    }
}
