import SwiftUI

/** The two sides of a comparison: A teal, B ice (polish spec B1) — the duel and the challenge use them too. */
enum CompareColor {
    static let a = DS.teal
    static let b = DS.ice
    static func of(_ lead: Lead) -> Color { lead == .a ? a : lead == .b ? b : Forge.ink1 }
}

/**
 Two leaderboard runs head to head (polish spec B1): both runs at the top (dot, name, OS, score, verified), one line
 on who's faster overall, then each section as A · B with a bar from the centre toward the leader and its lead, and
 the devices' facts. Tapping a section opens each test's numbers. Swap and Close at the bottom. `a` and `b` are board
 entries; their full runs are loaded here (every board run is a verified one).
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
    @State private var open: Set<String> = []

    private var entryA: BenchmarkDto { swapped ? b : a }
    private var entryB: BenchmarkDto { swapped ? a : b }
    private var comparison: BenchmarkComparison? {
        guard let d = details else { return nil }
        return swapped ? .make(d.1, d.0) : .make(d.0, d.1)
    }
    private var sameModel: Bool { CompareWords.sameModel(entryA.name, entryB.name) }

    var body: some View {
        ZStack {
            Forge.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        ScreenHeader(title: "Compare", leadingSymbol: "xmark", leadingLabel: "Close", onLeading: onClose)
                        if let c = comparison {
                            content(c)
                        } else if let errorMessage {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(errorMessage).dsBody(14, color: DS.emberText)
                                Button("Try again") { Task { await load() } }
                                    .buttonStyle(SecondaryButtonStyle(height: 44, radius: 12, fontSize: 14)).frame(width: 160)
                            }
                        } else {
                            HStack(spacing: 10) {
                                ProgressView().tint(DS.teal)
                                Text("Loading both runs…").dsBody(14)
                            }
                            .frame(maxWidth: .infinity, minHeight: 200)
                        }
                    }
                    .padding(.horizontal, DS.pad).padding(.top, 8).padding(.bottom, 20)
                }
                HStack(spacing: 10) {
                    Button { withAnimation(.easeInOut(duration: 0.25)) { swapped.toggle() } } label: {
                        Label("Swap", systemImage: "arrow.left.arrow.right")
                    }
                    .buttonStyle(SecondaryButtonStyle(height: 56))
                    Button("Close", action: onClose).buttonStyle(PrimaryButtonStyle(height: 56))
                        .keyboardShortcut(.cancelAction)
                }
                .padding(.horizontal, DS.pad).padding(.bottom, 12).padding(.top, 8)
            }
            .frame(maxWidth: Forge.columnWidth)
        }
        .task { await load() }
    }

    @ViewBuilder
    private func content(_ c: BenchmarkComparison) -> some View {
        HStack(alignment: .top, spacing: 10) {
            runColumn(entryA, d: c.a, color: CompareColor.a, side: "A")
            runColumn(entryB, d: c.b, color: CompareColor.b, side: "B")
        }
        .fixedSize(horizontal: false, vertical: true)
        Text(CompareWords.benchmarkVerdict(totalA: c.a.totalScore, totalB: c.b.totalScore, nameA: entryA.name, nameB: entryB.name,
                                           sameModel: sameModel))
            .font(ThermoFont.display(22, weight: .bold)).foregroundColor(Forge.ink0)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
        sections(c)
        facts(c)
    }

    private func runColumn(_ e: BenchmarkDto, d: BenchmarkDetail, color: Color, side: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 10, height: 10)
                Text(sameModel ? (side == "A" ? "This run" : "That run") : "Run \(side)")
                    .font(ThermoFont.mono(11, weight: .medium)).foregroundColor(Forge.ink2)
            }
            Text(e.name).font(ThermoFont.display(16, weight: .bold)).foregroundColor(Forge.ink0)
                .lineLimit(2).minimumScaleFactor(0.8).fixedSize(horizontal: false, vertical: true)
            Text(LeaderboardService.osLabel(d.os, d.osVersion)).font(ThermoFont.mono(11)).foregroundColor(Forge.ink1)
            Spacer(minLength: 4)
            ThermoNumber.mono(d.totalScore, size: 26).foregroundColor(color).lineLimit(1).minimumScaleFactor(0.6)
            ConditionChip(text: "Verified", kind: .good)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 18).fill(color.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(color.opacity(0.35), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    private func sections(_ c: BenchmarkComparison) -> some View {
        let leads = c.sections.map { CompareWords.lead($0.scoreA, $0.scoreB) }
        let scale = max(10, leads.compactMap { $0?.pct }.max() ?? 10)
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Section by section").font(ThermoFont.display(17, weight: .bold)).foregroundColor(Forge.ink0)
                Spacer()
                Text("tap for each test").font(ThermoFont.mono(11)).foregroundColor(Forge.ink2)
            }
            .padding(.bottom, 6)
            ForEach(Array(c.sections.enumerated()), id: \.element.id) { i, s in
                if i > 0 { Rectangle().fill(DS.divider).frame(height: 1) }
                SectionCompareRow(s: s, lead: leads[i], scale: scale, open: open.contains(s.key)) {
                    withAnimation(.easeOut(duration: 0.2)) { if open.contains(s.key) { open.remove(s.key) } else { open.insert(s.key) } }
                }
            }
        }
        .dsCard(padding: 16)
    }

    private func facts(_ c: BenchmarkComparison) -> some View {
        let rows: [(String, String?, String?)] = [
            ("Chip", c.a.socModel, c.b.socModel),
            ("Graphics", c.a.gpuName, c.b.gpuName),
            ("System", LeaderboardService.osLabel(c.a.os, c.a.osVersion), LeaderboardService.osLabel(c.b.os, c.b.osVersion)),
            ("Build", c.a.osBuild, c.b.osBuild),
            ("App", c.a.appVersion, c.b.appVersion),
            ("Run date", c.a.date, c.b.date),
            ("Runs on the rankings", "\(entryA.runs)", "\(entryB.runs)"),
        ]
        return VStack(alignment: .leading, spacing: 0) {
            Text("The two devices").font(ThermoFont.display(17, weight: .bold)).foregroundColor(Forge.ink0).padding(.bottom, 6)
            ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                if i > 0 { Rectangle().fill(DS.divider).frame(height: 1) }
                VStack(alignment: .leading, spacing: 4) {
                    Text(r.0).font(ThermoFont.display(12, weight: .bold)).foregroundColor(Forge.ink2)
                    HStack(alignment: .top, spacing: 10) {
                        Text(r.1 ?? "—").foregroundColor(Forge.ink0).frame(maxWidth: .infinity, alignment: .leading)
                        Text(r.2 ?? "—").foregroundColor(Forge.ink0).multilineTextAlignment(.trailing)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    .font(ThermoFont.mono(12))
                }
                .padding(.vertical, 8)
            }
        }
        .dsCard(padding: 16)
    }

    private func load() async {
        errorMessage = nil
        if details == nil, let preloaded { details = preloaded }
        guard details == nil else { return }
        do {
            async let da = BenchmarkUpload.fetchDetail(id: a.id)
            async let db = BenchmarkUpload.fetchDetail(id: b.id)
            let (x, y) = try await (da, db)
            guard let x, let y else { errorMessage = "One of these runs is no longer on the rankings."; return }
            details = (x, y)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/** A section of both runs: its name, A's and B's points, and a bar from the centre toward the leader with its lead. */
private struct SectionCompareRow: View {
    let s: ComparedSection
    let lead: (side: Lead, pct: Int)?
    let scale: Int
    let open: Bool
    let toggle: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: toggle) {
                VStack(spacing: 6) {
                    HStack(spacing: 8) {
                        Circle().fill(DS.sectionColor(s.key)).frame(width: 8, height: 8)
                        Text(DS.sectionName(s.key)).font(ThermoFont.display(15, weight: .bold)).foregroundColor(Forge.ink0)
                            .lineLimit(1).minimumScaleFactor(0.8)
                        Spacer(minLength: 4)
                        value(s.scoreA, .a)
                        value(s.scoreB, .b)
                        Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold)).foregroundColor(Forge.ink2)
                            .rotationEffect(.degrees(open ? 180 : 0))
                    }
                    bar
                }
                .padding(.vertical, 10)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibility)
            .accessibilityHint(open ? "Hides each test's numbers" : "Shows each test's numbers")
            if open {
                ForEach(s.groups) { g in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(g.title).font(ThermoFont.display(13, weight: .bold)).foregroundColor(Forge.ink1)
                            Spacer()
                            points(g.pointsA, g.duel, .a)
                            points(g.pointsB, g.duel, .b)
                        }
                        ForEach(g.rows) { r in
                            HStack(alignment: .top, spacing: 8) {
                                Text(r.label).font(ThermoFont.mono(11)).foregroundColor(Forge.ink2)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                cell(r.a, r.duel, .a)
                                cell(r.b, r.duel, .b)
                            }
                        }
                    }
                    .padding(.bottom, 8)
                }
            }
        }
    }

    private func value(_ v: Int?, _ side: Lead) -> some View {
        Group {
            if let v { ThermoNumber.mono(v, size: 14, weight: lead?.side == side ? .bold : .regular) } else { Text("—").font(ThermoFont.mono(14)) }
        }
        .foregroundColor(lead?.side == side ? CompareColor.of(side) : Forge.ink0)
        .lineLimit(1).minimumScaleFactor(0.7)
        .frame(width: 66, alignment: .trailing)
    }

    private func points(_ v: Int?, _ duel: Duel, _ side: Lead) -> some View {
        Group { if let v { ThermoNumber.mono(v, size: 11, weight: .medium) } else { Text("—").font(ThermoFont.mono(11)) } }
            .foregroundColor(duel.winner == side ? CompareColor.of(side) : Forge.ink1)
            .frame(width: 66, alignment: .trailing)
    }

    private func cell(_ text: String?, _ duel: Duel, _ side: Lead) -> some View {
        ThermoNumber.mono(text ?? "—", size: 11, weight: duel.winner == side ? .bold : .regular)
            .foregroundColor(duel.winner == side ? CompareColor.of(side) : Forge.ink0)
            .multilineTextAlignment(.trailing)
            .frame(width: 80, alignment: .trailing)
    }

    /// The lead as a bar from the centre: toward A on the left, toward B on the right; nothing when a side is missing.
    private var bar: some View {
        GeometryReader { geo in
            let half = geo.size.width / 2
            ZStack(alignment: .leading) {
                Capsule().fill(Forge.ink0.opacity(0.05)).frame(height: 6)
                Rectangle().fill(DS.hair2).frame(width: 1, height: 14).offset(x: half)
                if let l = lead, l.side == .a || l.side == .b {
                    let len = max(4, half * CGFloat(min(1, Double(l.pct) / Double(scale))))
                    let color = CompareColor.of(l.side)
                    Capsule().fill(color).frame(width: len, height: 6).offset(x: l.side == .a ? half - len : half)
                    Text("+\(l.pct)%").font(ThermoFont.mono(11, weight: .bold)).foregroundColor(color)
                        .fixedSize()
                        .offset(x: l.side == .a ? max(0, half - len - 44) : min(geo.size.width - 44, half + len + 6), y: -12)
                }
            }
            .frame(height: geo.size.height)
        }
        .frame(height: 28)
        .padding(.top, 4)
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
