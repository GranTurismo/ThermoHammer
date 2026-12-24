import SwiftUI

// ─────────────────────────────────────────────────────────────────────────────
// POLISH ROUND (SPEC-redesign-polish.md) — the shared pieces: numbers with a
// thin grouping gap (A3), the device's title on Home (A2), the dialog that
// replaced the old overlay chrome, the speed chart every stress view draws
// with, and the facts a stress comparison may show (unit-free only, B2).
// ─────────────────────────────────────────────────────────────────────────────

// MARK: - A3. Numbers

/**
 Every score on screen goes through here. The locale's grouping stays ("13,800" in English, "13’800" in Swiss German),
 but a space-like separator (fr, ru, ka …) becomes one narrow no-break space, U+202F: about a third of a digit wide beside
 Geist. JetBrains Mono (the dark stage) has none, so its text draws the gap as a third-size space instead (`mono`).
 */
enum ThermoNumber {
    static let narrowSpace: Character = "\u{202F}"
    private static let spaces: Set<Character> = [" ", "\u{00A0}", "\u{2007}", "\u{2009}", "\u{202F}"]

    /// 13800 → "13,800" / "13 800" (U+202F) / "13’800", by the locale.
    static func grouped(_ v: Int, locale: Locale = .current) -> String {
        normalized(v.formatted(.number.grouping(.automatic).locale(locale)))
    }

    /// A rate or a measurement with `fraction` decimals, grouped the same way.
    static func grouped(_ v: Double, fraction: Int, locale: Locale = .current) -> String {
        normalized(v.formatted(.number.grouping(.automatic).precision(.fractionLength(fraction)).locale(locale)))
    }

    /// A space-like character between two digits (a grouping separator) → U+202F; everything else, word spaces
    /// included, as it was.
    static func normalized(_ s: String) -> String {
        let c = Array(s)
        var out = ""
        for i in c.indices {
            let between = i > 0 && i < c.count - 1 && c[i - 1].isNumber && c[i + 1].isNumber
            out.append(between && spaces.contains(c[i]) ? narrowSpace : c[i])
        }
        return out
    }

    /// A string cut at its thin gaps: "12 818 points" (U+202F) → ["12", "818 points"].
    static func segments(_ s: String) -> [String] {
        normalized(s).split(separator: narrowSpace, omittingEmptySubsequences: false).map(String.init)
    }

    /// A number in JetBrains Mono, for the dark stage and the shared picture: `ThermoNumber.mono(13_800, size: 40)`.
    static func mono(_ v: Int, size: CGFloat, weight: Font.Weight = .bold) -> Text {
        mono(grouped(v), size: size, weight: weight)
    }

    /// Any formatted string in JetBrains Mono (a rate, "12 818 points" …), with the thin gap. JetBrains Mono has no narrow
    /// space and draws every space a full digit wide (0.6 em), so the gap is the font's own no-break space at a third of
    /// the size (0.2 em): a font size, not a fixed kern, so it shrinks with the text when a frame scales it down.
    static func mono(_ s: String, size: CGFloat, weight: Font.Weight = .bold) -> Text {
        let font = ThermoFont.mono(size, weight: weight)
        let parts = segments(s)
        var t = Text(parts[0]).font(font)
        for p in parts.dropFirst() {
            t = t + Text("\u{00A0}").font(ThermoFont.mono(size / 3, weight: weight)) + Text(p).font(font)
        }
        return t
    }
}

// MARK: - A2. The device's title on Home

/**
 What Home calls this device. A model the app can name is the title as it is; a raw identifier ("iPhone19,7", or the
 fallback "iPhone (iPhone19,7)") never is: the title is then the family in normal case and the code goes to the small
 line. The same rule as Android and Windows for a code (`isCode`).
 */
enum DeviceTitle {
    struct Shown: Equatable {
        let title: String
        let code: String?
    }

    static func shown(_ raw: String, maker: String = "Apple") -> Shown {
        let name = raw.trimmingCharacters(in: .whitespaces)
        // the app's own fallback for an identifier it can't name: "iPhone (iPhone19,7)", "iPad (iPad16,3)"
        if let open = name.firstIndex(of: "("), name.hasSuffix(")") {
            let inner = String(name[name.index(after: open)..<name.index(before: name.endIndex)])
            if isAppleIdentifier(inner) { return Shown(title: family(inner, maker: maker), code: inner) }
        }
        if isAppleIdentifier(name) { return Shown(title: family(name, maker: maker), code: name) }
        if isCode(name) { return Shown(title: maker, code: name) }
        return Shown(title: name, code: nil)
    }

    /// "iPhone17,3", "iPad16,6", "iPod9,1", "Mac16,10".
    static func isAppleIdentifier(_ s: String) -> Bool {
        s.range(of: #"^(iPhone|iPad|iPod|Mac|MacBookPro|MacBookAir|Macmini|iMac)\d+,\d+$"#, options: .regularExpression) != nil
    }

    /// The shared rule for a model code (Android's MyDeviceName.looksLikeCode): contains "_", or it is one token of letters,
    /// digits and hyphens with 4 or more digits ("A3101", "2107113SG"), or such a token with a hyphen and a digit ("SM-S921B").
    static func isCode(_ raw: String) -> Bool {
        let s = raw.trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty else { return false }
        if s.contains("_") { return true }
        guard !s.contains(where: \.isWhitespace), s.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" }) else { return false }
        let digits = s.filter(\.isNumber).count
        return digits >= 4 || (s.contains("-") && digits >= 1 && s.contains(where: \.isLetter))
    }

    private static func family(_ id: String, maker: String) -> String {
        for f in ["iPhone", "iPad", "iPod"] where id.hasPrefix(f) { return f }
        return id.hasPrefix("Mac") || id.hasPrefix("iMac") ? "Mac" : maker
    }
}

/** A title that shrinks to fit one line, down to `minSize`; below that it wraps to two lines and never cuts a word. */
struct FittingTitle: View {
    let text: String
    var maxSize: CGFloat = 34
    var minSize: CGFloat = 22

    private func line(_ size: CGFloat) -> some View {
        Text(text).font(ThermoFont.display(size, weight: .semibold)).tracking(-size * 0.035).foregroundColor(Forge.ink0)
            .lineLimit(1).fixedSize(horizontal: true, vertical: false)
    }

    var body: some View {
        let step = (maxSize - minSize) / 4
        ViewThatFits(in: .horizontal) {
            line(maxSize)
            line(maxSize - step)
            line(maxSize - 2 * step)
            line(maxSize - 3 * step)
            line(minSize)
            Text(text).font(ThermoFont.display(minSize, weight: .semibold)).tracking(-minSize * 0.035).foregroundColor(Forge.ink0)
                .lineLimit(2).minimumScaleFactor(0.75).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Dialog

/** A white card over a dimmed screen: a title, a line or two, and its buttons. */
struct DSDialog<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        ZStack {
            Forge.ink0.opacity(0.45).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 12) {
                ScreenTitle(title, size: 24)
                content()
            }
            .padding(24)
            .frame(maxWidth: 380, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: DS.cardRadius, style: .continuous).fill(Forge.raised))
            .padding(.horizontal, 24)
        }
        .transition(.opacity)
    }
}

// MARK: - Stat tile

/** A labelled number in a small card: "Slows from / 2:11". */
struct StatTile: View {
    let label: String
    let value: String
    var sub: String? = nil
    var color: Color = Forge.ink0
    var valueSize: CGFloat = 22
    /// A word beside the value ("31 °C fine").
    var suffix: String? = nil
    var suffixColor: Color = DS.teal
    /// Whose number it is: a side's dot before the value (a comparison).
    var marker: Color? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).dsCaption(14, color: Forge.ink1).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)            // a neighbour's label may take two lines: the values stay level
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if let marker { SectionDot(color: marker, size: 10) }
                Text(value).font(ThermoFont.display(valueSize, weight: .semibold)).foregroundColor(color).lineLimit(1).minimumScaleFactor(0.6)
                if let suffix { Text(suffix).dsTitle(15, color: suffixColor).lineLimit(1).minimumScaleFactor(0.7) }
            }
            if let sub { Text(sub).dsBody(14) }
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .softCard(radius: DS.tileRadius)
        .accessibilityElement(children: .combine)
    }
}

/** Tiles side by side, all as high as the highest; under each other when the text is set large. */
struct TileRow<Tiles: View>: View {
    @ViewBuilder let tiles: () -> Tiles
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        if type.isLarge { VStack(spacing: 10) { tiles() }.fixedSize(horizontal: false, vertical: true) }
        else { HStack(spacing: 10) { tiles() }.fixedSize(horizontal: false, vertical: true) }
    }
}

// MARK: - Where a run stands with the rankings

/**
 A finished run's place, as a card's first row: on the rankings, being added, will be added when online, or not added, with the
 reason under it and, where one tap adds it, "Add it".
 */
struct RankStatusRow: View {
    enum Mark { case done, waiting, off, busy }
    let mark: Mark
    let text: String
    var note: String? = nil
    var error: String? = nil
    var enabled = true
    var onAdd: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 14) {
                if mark == .busy {
                    ProgressView().tint(DS.mint).frame(width: 40, height: 40).background(Circle().fill(DS.tint(DS.teal)))
                } else {
                    IconCircle(systemName: mark == .done ? "checkmark" : mark == .waiting ? "clock" : "minus", color: mark == .done ? DS.teal : Forge.ink1)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(text).dsTitle(17).fixedSize(horizontal: false, vertical: true)
                    if let note { Text(note).dsBody(15) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let onAdd { Button("Add it", action: onAdd).buttonStyle(SmallButtonStyle()).fixedSize().disabled(!enabled) }
            }
            if let error { Text(error).dsBody(15, color: DS.emberText).padding(.leading, 54) }
        }
        .padding(.horizontal, DS.pad).padding(.vertical, 12)
        .frame(minHeight: 68)
    }
}

// MARK: - Speed chart

/** One run's speed over time, as % of its own start speed: (seconds, %) pairs. */
struct SpeedSeries {
    let color: Color
    let points: [(t: Double, pct: Double)]
    var label: String? = nil

    /// From a run's samples: `percent` already relative to its start (StressCurve), averaged down to `max` points.
    static func of(elapsedMs: [Int], percent: [Double], color: Color, label: String? = nil, max: Int = 180) -> SpeedSeries {
        let n = min(elapsedMs.count, percent.count)
        guard n > 0 else { return SpeedSeries(color: color, points: [], label: label) }
        let bucket = Swift.max(1, Int((Double(n) / Double(max)).rounded(.up)))
        var pts: [(t: Double, pct: Double)] = []
        var i = 0
        while i < n {
            let j = Swift.min(n, i + bucket)
            let t = Double(elapsedMs[j - 1]) / 1000
            let v = percent[i..<j].reduce(0, +) / Double(j - i)
            pts.append((t, v))
            i = j
        }
        return SpeedSeries(color: color, points: pts, label: label)
    }
}

/**
 A heat test's speed as % of its start speed (100 % dashed) over the run, one line per series, the x axis in minutes over the
 longest series. Optionally the heat level as a dashed orange step line and a first-slowdown marker. `stage`: on the dark ground
 of the shared picture and the presentation, where `scale` enlarges type and strokes together.
 */
struct SpeedChart: View {
    let series: [SpeedSeries]
    let durationS: Double
    var heat: [(t: Double, level: Int)] = []
    var markerSec: Int? = nil
    var scale: CGFloat = 1
    var stage = false

    private var lowest: Double {
        let m = series.flatMap { $0.points.map(\.pct) }.min() ?? 100
        return Swift.max(0, Swift.min(50, ((m - 5) / 25).rounded(.down) * 25))
    }

    private var quiet: Color { stage ? ForgeStage.ink2 : Forge.ink1 }
    private func label(_ s: String, bold: Bool = false) -> Text {
        Text(s).font(stage ? ThermoFont.mono(9 * scale) : ThermoFont.fixed(13, weight: bold ? .semibold : .medium))
    }

    var body: some View {
        let span = Swift.max(1, durationS)
        let top: Double = 110, bottom = lowest
        VStack(spacing: 6 * scale) {
            Canvas { ctx, size in
                let plot = stage ? size.width : size.width - 46      // on white the scale stands beside the lines, not on them
                func y(_ v: Double) -> CGFloat { CGFloat((top - Swift.max(bottom, Swift.min(top, v))) / (top - bottom)) * size.height }
                func x(_ t: Double) -> CGFloat { CGFloat(Swift.min(1, Swift.max(0, t / span))) * plot }
                // grid: 100 % dashed, every 25 % below it
                var g = 100.0
                while g >= bottom {
                    let gy = Swift.min(y(g), size.height - 0.5)
                    var p = Path(); p.move(to: CGPoint(x: 0, y: gy)); p.addLine(to: CGPoint(x: plot, y: gy))
                    ctx.stroke(p, with: .color(g == 100 ? quiet.opacity(0.6) : stage ? ForgeStage.divider : DS.divider),
                               style: StrokeStyle(lineWidth: Swift.max(1, scale * 0.8), dash: g == 100 ? [4 * scale, 3 * scale] : []))
                    if stage {
                        ctx.draw(label("\(Int(g))%").foregroundColor(quiet), at: CGPoint(x: 2, y: gy - 7 * scale), anchor: .leading)
                    } else {
                        ctx.draw(label("\(Int(g))%").foregroundColor(quiet), at: CGPoint(x: size.width, y: Swift.min(gy, size.height - 8)), anchor: .trailing)
                    }
                    g -= 25
                }
                if heat.count > 1, heat.contains(where: { $0.level > 0 }) {
                    // cool at the bottom, very hot near the top
                    var p = Path()
                    for (i, h) in heat.enumerated() {
                        let pt = CGPoint(x: x(h.t), y: size.height - CGFloat(h.level) / 3 * size.height * 0.9 - 2)
                        if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                    }
                    ctx.stroke(p, with: .color(stage ? ForgeStage.ember : DS.ember), style: StrokeStyle(lineWidth: 1.5 * scale, dash: [5 * scale, 3 * scale]))
                }
                for s in series where s.points.count > 1 {
                    var p = Path()
                    for (i, v) in s.points.enumerated() {
                        let pt = CGPoint(x: x(v.t), y: y(v.pct))
                        if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                    }
                    ctx.stroke(p, with: .color(s.color), style: StrokeStyle(lineWidth: (stage ? 2 : 2.5) * scale, lineCap: .round, lineJoin: .round))
                    if !stage, let end = s.points.last {                 // where this run ended
                        let c = CGPoint(x: x(end.t), y: y(end.pct))
                        ctx.fill(Path(ellipseIn: CGRect(x: c.x - 4, y: c.y - 4, width: 8, height: 8)), with: .color(s.color))
                    }
                }
                if let s = markerSec {
                    let px = x(Double(s)), c = stage ? ForgeStage.amber : DS.emberText
                    var p = Path(); p.move(to: CGPoint(x: px, y: 0)); p.addLine(to: CGPoint(x: px, y: size.height))
                    ctx.stroke(p, with: .color(c.opacity(0.8)), style: StrokeStyle(lineWidth: Swift.max(1, scale), dash: [4 * scale, 3 * scale]))
                    ctx.draw(label(stage ? "first slowdown \(StressCurve.mmss(s))" : "Slows from \(StressCurve.mmss(s))", bold: true).foregroundColor(c),
                             at: CGPoint(x: px > plot * 0.6 ? px - 6 * scale : px + 6 * scale, y: size.height - (stage ? 6 : 10) * scale),
                             anchor: px > plot * 0.6 ? .trailing : .leading)
                }
            }
            HStack {
                Text(stage ? "0 min" : "Start")
                Spacer()
                if span >= 120 { Text(Self.timeLabel(span / 2)); Spacer() }
                Text(Self.timeLabel(span))
            }
            .font(stage ? ThermoFont.mono(10 * scale) : ThermoFont.fixed(13)).foregroundColor(quiet)
            .padding(.trailing, stage ? 0 : 46)
        }
    }
}

extension SpeedChart {
    /// "5 min" on a whole minute, else "2:30".
    static func timeLabel(_ s: Double) -> String {
        let sec = Int(s.rounded())
        return sec % 60 == 0 ? "\(sec / 60) min" : StressCurve.mmss(sec)
    }
}

/** A line of colour and a word, for a chart's legend. */
struct LegendItem: View {
    let color: Color
    let label: String
    var dashed = false
    var body: some View {
        HStack(spacing: 8) {
            Path { p in p.move(to: CGPoint(x: 0, y: 4)); p.addLine(to: CGPoint(x: 18, y: 4)) }
                .stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: dashed ? [4, 4] : []))
                .frame(width: 18, height: 8)
            Text(label).dsCaption(14, color: Forge.ink1).fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Comparing two runs (words shared with Android and Windows)

enum CompareWords {
    /// The same model on both sides: the words say "This run" / "That run" instead of the name twice.
    static func sameModel(_ a: String, _ b: String) -> Bool {
        a.trimmingCharacters(in: .whitespaces).caseInsensitiveCompare(b.trimmingCharacters(in: .whitespaces)) == .orderedSame
    }

    /// "Galaxy S25 is 12% faster overall"; within ±3 %: "About the same overall". `sameModel`: "This run" / "That run".
    static func benchmarkVerdict(totalA: Int, totalB: Int, nameA: String, nameB: String, sameModel: Bool) -> String {
        guard totalA > 0, totalB > 0 else { return "About the same overall" }
        let aLeads = totalA >= totalB
        let hi = Double(max(totalA, totalB)), lo = Double(min(totalA, totalB))
        let n = Int(((hi / lo - 1) * 100).rounded())
        if n <= 3 { return "About the same overall" }
        let who = sameModel ? (aLeads ? "This run" : "That run") : (aLeads ? nameA : nameB)
        return "\(who) is \(n)% faster overall"
    }

    /// A section's lead in whole percent (the leader over the other); nil when a side is missing.
    static func lead(_ a: Int?, _ b: Int?) -> (side: Lead, pct: Int)? {
        guard let a, let b, a > 0, b > 0 else { return nil }
        if a == b { return (.even, 0) }
        let hi = Double(max(a, b)), lo = Double(min(a, b))
        return (a > b ? .a : .b, Int(((hi / lo - 1) * 100).rounded()))
    }

    /// "Galaxy S25 keeps 92% of its speed, iPhone 16 keeps 81%"; the same model on both sides: "This run" / "That run".
    static func stressHeadline(nameA: String, keptA: Double, nameB: String, keptB: Double, sameModel: Bool) -> String {
        let a = sameModel ? "This run" : nameA, b = sameModel ? "that run" : nameB
        return "\(a) keeps \(Int(keptA.rounded()))% of its speed, \(b) keeps \(Int(keptB.rounded()))%"
    }
}
