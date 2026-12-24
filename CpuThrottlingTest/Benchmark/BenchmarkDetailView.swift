import SwiftUI

/** One leaderboard run, as GET /benchmark/{id} returns it: every section's numbers already formatted by the server. */
struct BenchmarkDetail: Decodable {
    struct Row: Decodable {
        let label: String
        let value: String
        /// The measurement behind `value`, for comparing two runs; nil for text, or when the test didn't run.
        let number: Double?
        /// "higher" or "lower": which way `number` is better; nil when it's context rather than performance.
        let better: String?
    }
    struct Group: Decodable { let title: String; let points: Int?; let rows: [Row] }
    struct Section: Decodable, Identifiable {
        let key: String
        let title: String
        let score: Int
        let groups: [Group]
        var id: String { key }
    }

    let id: Int
    let createdAt: String
    let deviceManufacturer: String
    let deviceModel: String
    let socModel: String?
    let gpuName: String?
    let os: Int
    let osVersion: String
    let osBuild: String?
    let appVersion: String?
    let totalScore: Int
    private let serverSections: [Section]
    /// The run's sections — without an LLM one, a test this app no longer has (runs from before scoring version 5)
    var sections: [Section] { serverSections.filter { $0.key != "llm" } }
    /// The server's best lines about the run on today's board, best first; none from an older server.
    let highlights: [Highlight]
    /// The challenge this run answered — the duel, from its owner's side; nil if none.
    let challenge: ChallengeDuel?
    /// The runs that took this run's challenge, newest first.
    let answers: [ChallengeAnswer]
    /// What the device is made of, as the server words it (Cores, RAM…): ready-made rows to show as they are; none from an
    /// older server, or for a run whose app sent no specs.
    let hardware: [Row]

    private enum CodingKeys: String, CodingKey {
        case id, createdAt, deviceManufacturer, deviceModel, socModel, gpuName, os, osVersion, osBuild, appVersion, totalScore
        case serverSections = "sections"
        case highlights, challenge, answers, hardware
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        createdAt = try c.decode(String.self, forKey: .createdAt)
        deviceManufacturer = try c.decode(String.self, forKey: .deviceManufacturer)
        deviceModel = try c.decode(String.self, forKey: .deviceModel)
        socModel = try c.decodeIfPresent(String.self, forKey: .socModel)
        gpuName = try c.decodeIfPresent(String.self, forKey: .gpuName)
        os = try c.decode(Int.self, forKey: .os)
        osVersion = try c.decode(String.self, forKey: .osVersion)
        osBuild = try c.decodeIfPresent(String.self, forKey: .osBuild)
        appVersion = try c.decodeIfPresent(String.self, forKey: .appVersion)
        totalScore = try c.decode(Int.self, forKey: .totalScore)
        serverSections = try c.decode([Section].self, forKey: .serverSections)
        // newer servers' extras: optional, and never the reason a run can't be opened
        highlights = (try? c.decodeIfPresent([Highlight].self, forKey: .highlights)) ?? []
        challenge = try? c.decodeIfPresent(ChallengeDuel.self, forKey: .challenge)
        answers = (try? c.decodeIfPresent([ChallengeAnswer].self, forKey: .answers)) ?? []
        hardware = (try? c.decodeIfPresent([Row].self, forKey: .hardware)) ?? []
    }

    /// UTC time of the run, "27 Oct 2026" — the server sends .NET's 7 fractional digits, which are dropped here.
    var date: String? { createdDate?.formatted(date: .abbreviated, time: .omitted) }

    var createdDate: Date? { ISO8601DateFormatter().date(from: String(createdAt.prefix(19)) + "Z") }
}

extension BenchmarkUpload {
    /// Nil when the run is gone from the board (404): unverified runs are never served.
    static func fetchDetail(id: Int) async throws -> BenchmarkDetail? {
        let (data, response) = try await URLSession.shared.data(from: baseURL.appendingPathComponent("benchmark/\(id)"))
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 404 { return nil }
        guard (200...299).contains(status) else {
            throw NSError(domain: "BenchmarkUpload", code: status, userInfo: [NSLocalizedDescriptionKey: "Run unavailable (HTTP \(status))"])
        }
        return try JSONDecoder().decode(BenchmarkDetail.self, from: data)
    }
}

/** A speed test from the rankings, opened: the device, its score, its parts, and every number the server keeps about the run. */
struct BenchmarkDetailOverlay: View {
    let entry: BenchmarkDto
    /// Its place on the board as it is shown.
    var rank: Int? = nil
    var onCompare: (() -> Void)? = nil
    /// TAKE THE CHALLENGE: any run but this device's own.
    var canChallenge = false
    let onClose: () -> Void
    /// Screenshot tests hand the run over; the app loads it.
    var preloaded: BenchmarkDetail? = nil
    @State private var detail: BenchmarkDetail?
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var gone = false
    @State private var expanded: Set<String> = []

    /// The run as the share card and the presentation show it (every leaderboard run is a verified one).
    private var card: BenchmarkCard {
        BenchmarkCard(device: entry.name, os: LeaderboardService.osLabel(detail?.os ?? entry.os, detail?.osVersion ?? entry.osVersion),
                      date: detail?.createdDate, chip: detail?.socModel ?? entry.socModel, total: detail?.totalScore ?? entry.totalScore,
                      sections: SectionScore.of(entry), verified: true, serverId: entry.id, mine: false)
    }

    var body: some View {
        KitScreen(title: entry.name, closes: true, hasBottom: onCompare != nil || canChallenge, onClose: onClose) {
            AnchoredButton(action: { ShareService.share(.benchmark(card), from: $0) }) { RoundIcon("square.and.arrow.up") }
                .buttonStyle(.plain)
                .accessibilityLabel("Share")
        } bottom: {
            if let onCompare, canChallenge {
                ButtonPair {
                    Button("Compare", action: onCompare).buttonStyle(SecondaryButtonStyle(height: 60, fills: true))
                } second: { challengeButton }
            } else if let onCompare {
                Button("Compare", action: onCompare).buttonStyle(SecondaryButtonStyle(height: 60))
            } else {
                challengeButton
            }
        } content: {
            header
            if let lines = detail?.highlights, !lines.isEmpty { HighlightLines(lines: lines).dsCard() }
            parts
            if isLoading {
                ProgressView().tint(DS.mint).frame(maxWidth: .infinity).padding(40)
            } else if gone {
                Text("This run is no longer in the rankings.").dsBody(15).frame(maxWidth: .infinity).padding(.vertical, 20)
            } else if let errorMessage {
                VStack(alignment: .leading, spacing: 10) {
                    Text(errorMessage).dsBody(15, color: DS.emberText)
                    Button("Try again") { Task { await load() } }.buttonStyle(SmallButtonStyle())
                }
                .dsCard()
            } else if let detail {
                HardwareCard(rows: detail.hardware)
                everyNumber(detail)
            }
            ListRow(symbol: "play.rectangle", color: Forge.ink1, title: "Present", sub: "Full screen, for a camera or a reviewer") {
                AppOverlays.shared.present = .benchmark(card)
            }
            .clipShape(RoundedRectangle(cornerRadius: DS.cardRadius, style: .continuous))
            .softCard()
        }
        .task { await load() }
    }

    /// This run becomes the challenge the next speed test answers; the Test tab shows it.
    private var challengeButton: some View {
        Button("Take the challenge") {
            ChallengeStore.shared.receive(entry.id, source: "board", opponent: detail.map(ChallengeOpponent.init) ?? ChallengeOpponent(entry))
            onClose()
        }
        .buttonStyle(PrimaryButtonStyle(fills: onCompare != nil))
    }

    private var header: some View {
        let d = detail
        let os = LeaderboardService.osLabel(d?.os ?? entry.os, d?.osVersion ?? entry.osVersion)
        let place = [rank.map { "#\($0) in the rankings" }, entry.runs > 1 ? "best of \(entry.runs) runs" : nil].compactMap { $0 }.joined(separator: " · ")
        return VStack(alignment: .leading, spacing: 4) {
            Eyebrow(place.isEmpty ? "In the rankings" : place)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 10) { score(52); Text("points").dsBody(17) }
                VStack(alignment: .leading, spacing: 0) { score(44).minimumScaleFactor(0.5); Text("points").dsBody(17) }
            }
            .accessibilityElement(children: .combine)
            let chip = [d?.socModel ?? entry.socModel, d?.gpuName ?? entry.gpuName].compactMap { $0 }.joined(separator: " · ")
            if !chip.isEmpty { Text(chip).dsBody(15) }
            Text([os, d?.osBuild, d?.appVersion.map { "app \($0)" }, d?.date].compactMap { $0 }.joined(separator: " · ")).dsBody(14, color: Forge.ink2)
            ConditionChip(text: "Verified", kind: .good).padding(.top, 6)
        }
        .padding(.horizontal, 4)
    }

    private func score(_ size: CGFloat) -> some View {
        Text(DS.points(detail?.totalScore ?? entry.totalScore)).font(ThermoFont.display(size, weight: .semibold)).tracking(-size * 0.035)
            .foregroundColor(Forge.ink0).lineLimit(1)
    }

    /// The five parts against the reference phone, as on the result.
    private var parts: some View {
        let points: [(String, Int)] = [("cpu", entry.cpuScore), ("mem", entry.memScore), ("gpu", entry.score), ("ux", entry.uxScore), ("ai", entry.aiScore)]
        let top = max(BenchmarkScore.refPoints * 1.5, Double(points.map(\.1).max() ?? 0))
        return VStack(alignment: .leading, spacing: 4) {
            Eyebrow("Each part").accessibilityAddTraits(.isHeader)
            ForEach(points, id: \.0) { key, p in SectionBarRow(key: key, points: p, plain: Double(p) / top) }
            Text("The reference phone scores 9,000 in each part.").dsBody(14)
        }
        .dsCard()
    }

    /// Every number of the run, one part at a time.
    private func everyNumber(_ d: BenchmarkDetail) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Eyebrow("Every number").padding(.bottom, 4).accessibilityAddTraits(.isHeader)
            ForEach(Array(d.sections.enumerated()), id: \.element.id) { i, s in
                if i > 0 { RowDivider(inset: 0) }
                sectionRows(s)
            }
        }
        .padding(.horizontal, DS.pad).padding(.top, DS.pad).padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .softCard()
    }

    private func sectionRows(_ s: BenchmarkDetail.Section) -> some View {
        let open = expanded.contains(s.key)
        return VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.easeOut(duration: 0.2)) { if open { expanded.remove(s.key) } else { expanded.insert(s.key) } }
            } label: {
                HStack(spacing: 10) {
                    Text(DS.sectionKeys.contains(s.key) ? DS.sectionTitle(s.key) : s.title).dsTitle(17)
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(DS.points(s.score)).dsNumber(17, weight: .semibold)
                    Image(systemName: "chevron.down").font(.system(size: 13, weight: .semibold)).foregroundColor(Forge.ink2)
                        .rotationEffect(.degrees(open ? 180 : 0)).accessibilityHidden(true)
                }
                .frame(minHeight: 56)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(open ? "Hides its numbers" : "Shows its numbers")
            if open {
                ForEach(Array(s.groups.enumerated()), id: \.offset) { _, g in
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(g.title).dsTitle(15).fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 12)
                            if let p = g.points { Text("\(DS.points(p)) points").dsNumber(14, weight: .semibold, color: DS.teal).fixedSize() }
                        }
                        .padding(.vertical, 4)
                        ForEach(Array(g.rows.enumerated()), id: \.offset) { _, r in FactRow(label: r.label, value: r.value, minHeight: 32) }
                    }
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Forge.inset))
                }
                Color.clear.frame(height: 4)
            }
        }
    }

    private func load() async {
        if let preloaded { detail = preloaded; isLoading = false; return }
        isLoading = true
        errorMessage = nil
        gone = false
        do {
            if let d = try await BenchmarkUpload.fetchDetail(id: entry.id) { detail = d } else { gone = true }
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }
}

/** A run's best lines as the server words them, best first, at most three. */
struct HighlightLines: View {
    let lines: [Highlight]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(lines.prefix(3).enumerated()), id: \.offset) { i, h in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Image(systemName: i == 0 ? "star.fill" : "arrow.up.right").font(.system(size: 14, weight: .semibold))
                        .foregroundColor(DS.teal).frame(width: 20).accessibilityHidden(true)
                    Text(h.text).dsBody(15, color: Forge.ink0)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
