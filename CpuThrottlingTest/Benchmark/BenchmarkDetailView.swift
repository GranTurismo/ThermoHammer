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

    private enum CodingKeys: String, CodingKey {
        case id, createdAt, deviceManufacturer, deviceModel, socModel, gpuName, os, osVersion, osBuild, appVersion, totalScore
        case serverSections = "sections"
        case highlights, challenge, answers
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

/** A benchmark leaderboard row opened: the device and its sections, each a card that unfolds into its groups and rows. */
struct BenchmarkDetailOverlay: View {
    let entry: BenchmarkDto
    var onCompare: (() -> Void)? = nil
    /// TAKE THE CHALLENGE: any run but this device's own.
    var canChallenge = false
    let onClose: () -> Void
    @State private var detail: BenchmarkDetail?
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var gone = false
    @State private var expanded: Set<String> = []

    private func accent(_ key: String) -> Color {
        switch key {
        case "cpu": return BenchColor.cpu
        case "mem": return BenchColor.mem
        case "gpu": return Forge.phaseCalibration
        case "ai": return BenchColor.ai
        default: return Forge.phaseMeasured
        }
    }

    /// The run as the share card and the presentation show it (every leaderboard run is a verified one).
    private var card: BenchmarkCard {
        BenchmarkCard(device: entry.name, os: LeaderboardService.osLabel(detail?.os ?? entry.os, detail?.osVersion ?? entry.osVersion),
                      date: detail?.createdDate, chip: detail?.socModel ?? entry.socModel, total: detail?.totalScore ?? entry.totalScore,
                      sections: SectionScore.of(entry), verified: true, serverId: entry.id, mine: false)
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.85).ignoresSafeArea().onTapGesture(perform: onClose)
            VStack(spacing: 14) {
                header
                if let lines = detail?.highlights, !lines.isEmpty { HighlightLines(lines: lines, alignment: .leading) }
                HStack(spacing: 8) {
                    AnchoredButton(action: { ShareService.share(.benchmark(card), from: $0) }) { RunActionLabel(text: "SHARE", size: 9) }
                    Button { AppOverlays.shared.present = .benchmark(card) } label: { RunActionLabel(text: "PRESENT", size: 9) }
                }
                Divider().background(Forge.hairline)
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 10) {
                        if isLoading {
                            ProgressView().tint(Forge.phasePreFlight).padding(40)
                        } else if gone {
                            Text("This run is no longer on the board.")
                                .font(ThermoFont.mono(11)).foregroundColor(Forge.ink0.opacity(0.4)).padding(30)
                        } else if let errorMessage {
                            VStack(spacing: 8) {
                                Text("⚠ \(errorMessage)").font(ThermoFont.mono(12, weight: .bold)).foregroundColor(Ramp.at(0.85))
                                    .multilineTextAlignment(.center)
                                Button { Task { await load() } } label: {
                                    Text("RETRY").font(ThermoFont.mono(10)).foregroundColor(Forge.ink0)
                                        .padding(.horizontal, 14).padding(.vertical, 6).background(Forge.ink0.opacity(0.1)).cornerRadius(8)
                                }
                            }
                            .padding(30)
                        } else if let detail {
                            ForEach(detail.sections) { sectionCard($0) }
                        }
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: Forge.columnWidth, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 24).fill(Forge.raised)
                .overlay(RoundedRectangle(cornerRadius: 24).stroke(Forge.hairline, lineWidth: 1)))
            .padding(16)
        }
        .task { await load() }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.name).font(ThermoFont.mono(16, weight: .black)).foregroundColor(Forge.ink0)
                let d = detail
                let os = LeaderboardService.osLabel(d?.os ?? entry.os, d?.osVersion ?? entry.osVersion)
                Text([d?.socModel ?? entry.socModel, d?.gpuName ?? entry.gpuName, os, d?.appVersion.map { "app \($0)" }, d?.date]
                        .compactMap { $0 }.joined(separator: " · "))
                    .font(ThermoFont.mono(9)).foregroundColor(Forge.ink0.opacity(0.4))
                Text((d?.totalScore ?? entry.totalScore).formatted()).font(ThermoFont.mono(30, weight: .black)).foregroundColor(Forge.ink0)
                Text("TOTAL POINTS").font(ThermoFont.mono(7)).foregroundColor(Forge.ink2)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 6) {
                if let onCompare { headerButton("⇄ COMPARE", Forge.phaseMeasured, action: onCompare) }
                // this run becomes the challenge the next benchmark answers; the start screen shows it
                if canChallenge {
                    headerButton("TAKE THE CHALLENGE", CompareColor.b) {
                        ChallengeStore.shared.receive(entry.id, source: "board",
                                                      opponent: detail.map(ChallengeOpponent.init) ?? ChallengeOpponent(entry))
                        onClose()
                    }
                }
            }
            Button(action: onClose) {
                Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).foregroundColor(Forge.ink0)
                    .frame(width: 32, height: 32).background(Forge.ink0.opacity(0.08)).clipShape(Circle())
            }
        }
    }

    private func headerButton(_ text: String, _ color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).font(ThermoFont.mono(9, weight: .black)).foregroundColor(color).lineLimit(1)
                .padding(.horizontal, 10).padding(.vertical, 7)
                .background(color.opacity(0.1)).cornerRadius(8)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(color.opacity(0.5), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func sectionCard(_ s: BenchmarkDetail.Section) -> some View {
        let color = accent(s.key)
        let open = expanded.contains(s.key)
        return VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.easeOut(duration: 0.2)) { if open { expanded.remove(s.key) } else { expanded.insert(s.key) } }
            } label: {
                HStack {
                    Text(s.title).font(ThermoFont.mono(13, weight: .black)).foregroundColor(color)
                    Spacer()
                    Text(s.score.formatted()).font(ThermoFont.mono(16, weight: .black)).foregroundColor(Forge.ink0)
                    Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).foregroundColor(Forge.ink2)
                        .rotationEffect(.degrees(open ? 180 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open {
                ForEach(Array(s.groups.enumerated()), id: \.offset) { _, g in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(g.title.uppercased()).font(ThermoFont.mono(9, weight: .bold)).foregroundColor(Forge.ink1)
                            Spacer()
                            if let p = g.points { Text("\(p.formatted()) PTS").font(ThermoFont.mono(9, weight: .bold)).foregroundColor(color) }
                        }
                        ForEach(Array(g.rows.enumerated()), id: \.offset) { _, r in
                            HStack(alignment: .top) {
                                Text(r.label).font(ThermoFont.mono(10)).foregroundColor(Forge.ink2)
                                Spacer(minLength: 12)
                                Text(r.value).font(ThermoFont.mono(10, weight: .bold)).foregroundColor(Forge.ink0).multilineTextAlignment(.trailing)
                            }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Forge.surface)
        .cornerRadius(14)
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(color.opacity(0.3), lineWidth: 1))
    }

    private func load() async {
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

/** A run's highlights as the server words them: the first one prominent, the others smaller. */
struct HighlightLines: View {
    let lines: [Highlight]
    var alignment: HorizontalAlignment = .center
    var firstSize: CGFloat = 12

    var body: some View {
        VStack(alignment: alignment, spacing: 4) {
            ForEach(Array(lines.prefix(3).enumerated()), id: \.offset) { i, h in
                Text(h.text)
                    .font(ThermoFont.mono(i == 0 ? firstSize : 9, weight: i == 0 ? .black : .regular))
                    .foregroundColor(i == 0 ? Forge.phaseMeasured : Forge.ink2)
                    .multilineTextAlignment(alignment == .leading ? .leading : .center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: alignment == .leading ? .leading : .center)
    }
}
