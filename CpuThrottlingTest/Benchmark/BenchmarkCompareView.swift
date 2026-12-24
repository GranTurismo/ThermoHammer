import SwiftUI

/** The two sides of a comparison: A green, B blue. Every side also carries its letter, its name or its number. */
enum CompareColor {
    static let a = DS.teal
    static let b = DS.ice
    static func of(_ lead: Lead) -> Color { lead == .a ? a : lead == .b ? b : Forge.ink1 }
}

/**
 Two leaderboard runs head to head: both runs at the top (dot, name, OS, score, verified), one line on who's faster overall,
 then each section with both scores and a bar from the centre toward the leader, and the devices' facts. Tapping a section
 opens each test's numbers. Swap and Close at the bottom. `a` and `b` are board entries; their full runs are loaded here
 (every board run is a verified one).
 */
struct BenchmarkCompareOverlay: View {
    let a: BenchmarkDto
    let rankA: Int
    let b: BenchmarkDto
    let rankB: Int
    let onClose: () -> Void
    /// Both runs already loaded (screenshot tests); nil loads them here.
    var preloaded: (BenchmarkDetail, BenchmarkDetail)? = nil

    @State private var details: (BenchmarkDetail, BenchmarkDetail)?
    @State private var errorMessage: String?
    @State private var swapped = false
    @State var open: Set<String> = []            // not private: screenshot tests open them

    private var entryA: BenchmarkDto { swapped ? b : a }
    private var entryB: BenchmarkDto { swapped ? a : b }
    private var comparison: BenchmarkComparison? {
        guard let d = details else { return nil }
        return swapped ? .make(d.1, d.0) : .make(d.0, d.1)
    }
    private var sameModel: Bool { CompareWords.sameModel(entryA.name, entryB.name) }

    var body: some View {
        KitScreen(title: "Compare", closes: true, onClose: onClose) {
            ButtonPair {
                Button("Swap") { withAnimation(.easeInOut(duration: 0.25)) { swapped.toggle() } }
                    .buttonStyle(SecondaryButtonStyle(height: 60, fills: true))
            } second: {
                Button("Close", action: onClose).buttonStyle(PrimaryButtonStyle(fills: true))
                    .keyboardShortcut(.cancelAction)
            }
        } content: {
            if let c = comparison {
                content(c)
            } else if let errorMessage {
                VStack(alignment: .leading, spacing: 10) {
                    Text(errorMessage).dsBody(15, color: DS.emberText)
                    Button("Try again") { Task { await load() } }.buttonStyle(SmallButtonStyle())
                }
                .dsCard()
            } else {
                VStack(spacing: 12) {
                    ProgressView().tint(DS.mint)
                    Text("Loading both runs…").dsBody(15)
                }
                .frame(maxWidth: .infinity, minHeight: 200)
            }
        }
        .task { await load() }
    }

    @ViewBuilder
    private func content(_ c: BenchmarkComparison) -> some View {
        TileRow {
            runCard(entryA, d: c.a, rank: swapped ? rankB : rankA, color: CompareColor.a, side: "A")
            runCard(entryB, d: c.b, rank: swapped ? rankA : rankB, color: CompareColor.b, side: "B")
        }
        ScreenTitle(CompareWords.benchmarkVerdict(totalA: c.a.totalScore, totalB: c.b.totalScore, nameA: entryA.name, nameB: entryB.name,
                                                  sameModel: sameModel), size: 26)
            .padding(.horizontal, 4).padding(.vertical, 4)
        sections(c)
        facts(c)
    }

    private func runCard(_ e: BenchmarkDto, d: BenchmarkDetail, rank: Int, color: Color, side: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 7) {
                SectionDot(color: color, size: 10)
                Text(sameModel ? (side == "A" ? "This run" : "That run") : "Run \(side)").dsBody(14)
            }
            Text(e.name).dsTitle(17).fixedSize(horizontal: false, vertical: true)
            Text([LeaderboardService.osLabel(d.os, d.osVersion), rank > 0 ? "#\(rank)" : nil].compactMap { $0 }.joined(separator: " · ")).dsBody(14)
            Spacer(minLength: 6)
            Text(DS.points(d.totalScore)).font(ThermoFont.display(30, weight: .semibold)).tracking(-0.9).foregroundColor(Forge.ink0)
                .lineLimit(1).minimumScaleFactor(0.6)
            Text("points").dsBody(14)
            HStack(spacing: 5) {
                Image(systemName: "checkmark").font(.system(size: 12, weight: .bold))
                Text("Verified").font(ThermoFont.display(14, weight: .medium))
            }
            .foregroundColor(DS.teal).padding(.top, 4)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .softCard(radius: DS.tileRadius)
        .accessibilityElement(children: .combine)
    }

    private func sections(_ c: BenchmarkComparison) -> some View {
        let keys = Set(c.sections.map(\.key))
        let allOpen = open.isSuperset(of: keys)
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Eyebrow("By section").accessibilityAddTraits(.isHeader)
                Spacer()
                TextLink(allOpen ? "Close all" : "Open all", chevron: false) {
                    withAnimation(.easeOut(duration: 0.2)) { open = allOpen ? [] : keys }
                }
            }
            .padding(.vertical, -8)
            ForEach(Array(c.sections.enumerated()), id: \.element.id) { i, s in
                if i > 0 { RowDivider(inset: 0) }
                SectionCompareRow(s: s, lead: CompareWords.lead(s.scoreA, s.scoreB), open: open.contains(s.key)) {
                    withAnimation(.easeOut(duration: 0.2)) { if open.contains(s.key) { open.remove(s.key) } else { open.insert(s.key) } }
                }
            }
        }
        .padding(.horizontal, DS.pad).padding(.top, DS.pad).padding(.bottom, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .softCard()
    }

    private func facts(_ c: BenchmarkComparison) -> some View {
        let rows: [(String, String?, String?)] = [
            ("Chip", c.a.socModel, c.b.socModel),
            ("Graphics", c.a.gpuName, c.b.gpuName),
            ("System", LeaderboardService.osLabel(c.a.os, c.a.osVersion), LeaderboardService.osLabel(c.b.os, c.b.osVersion)),
            ("Build", c.a.osBuild, c.b.osBuild),
            ("App", c.a.appVersion, c.b.appVersion),
            ("Run date", c.a.date, c.b.date),
            ("Runs in the rankings", "\(entryA.runs)", "\(entryB.runs)"),
        ]
        return VStack(alignment: .leading, spacing: 0) {
            Eyebrow("About the two runs").padding(.bottom, 4).accessibilityAddTraits(.isHeader)
            ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                if i > 0 { RowDivider(inset: 0) }
                VStack(alignment: .leading, spacing: 4) {
                    Text(r.0).dsBody(14)
                    HStack(alignment: .top, spacing: 12) {
                        side(r.1, CompareColor.a)
                        side(r.2, CompareColor.b)
                    }
                }
                .padding(.vertical, 10)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(r.0): A \(r.1 ?? "unknown"), B \(r.2 ?? "unknown")")
            }
        }
        .dsCard()
    }

    private func side(_ text: String?, _ color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            SectionDot(color: color)
            Text(text ?? "—").font(ThermoFont.number(15, weight: .medium)).foregroundColor(Forge.ink0).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func load() async {
        errorMessage = nil
        if details == nil, let preloaded { details = preloaded }
        guard details == nil else { return }
        do {
            async let da = BenchmarkUpload.fetchDetail(id: a.id)
            async let db = BenchmarkUpload.fetchDetail(id: b.id)
            let (x, y) = try await (da, db)
            guard let x, let y else { errorMessage = "One of these runs is no longer in the rankings."; return }
            details = (x, y)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/** A section of both runs: its name, A's score, a bar from the centre toward the leader with its lead, and B's score. */
private struct SectionCompareRow: View {
    let s: ComparedSection
    let lead: (side: Lead, pct: Int)?
    let open: Bool
    let toggle: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button(action: toggle) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        SectionDot(color: DS.sectionColor(s.key))
                        Text(DS.sectionTitle(s.key)).dsTitle(16).frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "chevron.down").font(.system(size: 13, weight: .semibold)).foregroundColor(Forge.ink2)
                            .rotationEffect(.degrees(open ? 180 : 0))
                    }
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 10) {
                            value(s.scoreA, .a).frame(minWidth: 58, alignment: .leading)
                            bar.frame(minWidth: 164, idealWidth: 164)
                            value(s.scoreB, .b).frame(minWidth: 58, alignment: .trailing)
                        }
                        VStack(spacing: 4) {
                            HStack { value(s.scoreA, .a); Spacer(); value(s.scoreB, .b) }
                            bar
                        }
                    }
                }
                .padding(.vertical, 12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibility)
            .accessibilityHint(open ? "Hides each test's numbers" : "Shows each test's numbers")
            if open {
                ForEach(s.groups) { g in
                    VStack(alignment: .leading, spacing: 8) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(g.title).dsTitle(15).fixedSize(horizontal: false, vertical: true)
                            pair(g.pointsA.map { "\(DS.points($0)) points" }, g.pointsB.map { "\(DS.points($0)) points" }, g.duel)
                        }
                        ForEach(g.rows) { r in
                            VStack(alignment: .leading, spacing: 1) {
                                Text(r.label).dsBody(14)
                                pair(r.a, r.b, r.duel)
                            }
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Forge.inset))
                }
                Color.clear.frame(height: 4)
            }
        }
    }

    /// Both sides' numbers on one line, the better one in its side's colour and semibold.
    private func pair(_ a: String?, _ b: String?, _ duel: Duel) -> some View {
        HStack(alignment: .top, spacing: 10) {
            cell(a, duel, .a).frame(maxWidth: .infinity, alignment: .leading)
            cell(b, duel, .b).multilineTextAlignment(.trailing).frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private func cell(_ text: String?, _ duel: Duel, _ side: Lead) -> some View {
        let wins = duel.winner == side
        return Text(text ?? "—").font(ThermoFont.number(14, weight: wins ? .semibold : .medium)).foregroundColor(wins ? CompareColor.of(side) : Forge.ink0)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func value(_ v: Int?, _ side: Lead) -> some View {
        Text(v.map(DS.points) ?? "—").font(ThermoFont.number(16, weight: lead?.side == side ? .semibold : .medium))
            .foregroundColor(lead?.side == side ? CompareColor.of(side) : Forge.ink0)
            .lineLimit(1).fixedSize()
    }

    /// The lead as a bar from the centre, toward A on the left or B on the right (+50 % fills a side; small leads still show),
    /// with "+12%" past its end; "even" when there is none, nothing when a side is missing.
    private var bar: some View {
        GeometryReader { g in
            let half = g.size.width / 2, word: CGFloat = 46, h: CGFloat = 8
            ZStack(alignment: .topLeading) {
                Capsule().fill(DS.hair2).frame(width: 2, height: g.size.height).offset(x: half - 1)
                if let l = lead, l.side == .a || l.side == .b {
                    let room = max(12, half - 5 - word)
                    let len = max(h, room * CGFloat(min(1, (Double(l.pct) / 50).squareRoot())))
                    let left = l.side == .a
                    Capsule().fill(CompareColor.of(l.side)).frame(width: len, height: h)
                        .offset(x: left ? half - 4 - len : half + 4, y: (g.size.height - h) / 2)
                    Text("+\(l.pct)%").font(ThermoFont.fixed(13, weight: .semibold)).monospacedDigit().foregroundColor(CompareColor.of(l.side))
                        .fixedSize().frame(width: word, height: g.size.height, alignment: left ? .trailing : .leading)
                        .offset(x: left ? half - 4 - len - 4 - word : half + 4 + len + 4)
                } else if lead != nil {
                    Text("even").font(ThermoFont.fixed(13)).foregroundColor(Forge.ink1).fixedSize()
                        .frame(height: g.size.height).offset(x: half + 8)
                }
            }
        }
        .frame(height: 24)
    }

    private var accessibility: String {
        let a = s.scoreA.map { "\($0) points" } ?? "no result"
        let b = s.scoreB.map { "\($0) points" } ?? "no result"
        let l: String = {
            guard let lead else { return "" }
            switch lead.side {
            case .a: return ", A leads by \(lead.pct)%"
            case .b: return ", B leads by \(lead.pct)%"
            default: return ", even"
            }
        }()
        return "\(DS.sectionName(s.key)): A \(a), B \(b)\(l)"
    }
}
