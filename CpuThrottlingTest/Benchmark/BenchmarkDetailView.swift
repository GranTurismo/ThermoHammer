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
            Forge.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        ScreenHeader(title: "Run details", leadingSymbol: "xmark", leadingLabel: "Close", onLeading: onClose) {
                            AnchoredButton(action: { ShareService.share(.benchmark(card), from: $0) }) {
                                Image(systemName: "square.and.arrow.up").font(.system(size: 17, weight: .semibold)).foregroundColor(Forge.ink0)
                                    .frame(width: 44, height: 44).background(Circle().fill(Forge.surface))
                                    .overlay(Circle().stroke(DS.hair, lineWidth: 1))
                            }
                            .accessibilityLabel("Share")
                        }
                        header
                        if let lines = detail?.highlights, !lines.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                ForEach(Array(lines.prefix(3).enumerated()), id: \.offset) { i, h in
                                    HStack(alignment: .top, spacing: 10) {
                                        Image(systemName: i == 0 ? "star.fill" : "arrow.up.right").font(.system(size: 13, weight: .bold))
                                            .foregroundColor(DS.teal).frame(width: 18).padding(.top, 2).accessibilityHidden(true)
                                        Text(h.text).dsBody(15, color: Forge.ink0)
                                    }
                                }
                            }
                        }
                        if isLoading {
                            ProgressView().tint(DS.teal).frame(maxWidth: .infinity).padding(40)
                        } else if gone {
                            Text("This run is no longer on the rankings.").dsBody(14).padding(.vertical, 20)
                        } else if let errorMessage {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(errorMessage).dsBody(14, color: DS.emberText)
                                Button("Try again") { Task { await load() } }
                                    .buttonStyle(SecondaryButtonStyle(height: 44, radius: 12, fontSize: 14)).frame(width: 160)
                            }
                        } else if let detail {
                            ForEach(detail.sections) { sectionCard($0) }
                            HardwareCard(rows: detail.hardware)
                        }
                        Button { AppOverlays.shared.present = .benchmark(card) } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "play.rectangle").font(.system(size: 13, weight: .semibold))
                                Text("Present").font(ThermoFont.display(13, weight: .bold))
                            }
                            .foregroundColor(Forge.ink0).frame(maxWidth: .infinity, minHeight: 44)
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(DS.hair2, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, DS.pad).padding(.top, 8).padding(.bottom, 20)
                }
                if onCompare != nil || canChallenge {
                    HStack(spacing: 10) {
                        if let onCompare { Button("Compare", action: onCompare).buttonStyle(SecondaryButtonStyle(height: 56)) }
                        // this run becomes the challenge the next benchmark answers; Home shows it
                        if canChallenge {
                            Button("Take the challenge") {
                                ChallengeStore.shared.receive(entry.id, source: "board",
                                                              opponent: detail.map(ChallengeOpponent.init) ?? ChallengeOpponent(entry))
                                onClose()
                            }
                            .buttonStyle(PrimaryButtonStyle(height: 56, color: CompareColor.b))
                        }
                    }
                    .padding(.horizontal, DS.pad).padding(.bottom, 12).padding(.top, 8)
                }
            }
            .frame(maxWidth: Forge.columnWidth)
        }
        .task { await load() }
    }

    private var header: some View {
        let d = detail
        let os = LeaderboardService.osLabel(d?.os ?? entry.os, d?.osVersion ?? entry.osVersion)
        return VStack(alignment: .leading, spacing: 8) {
            ScreenTitle(entry.name, size: 28)
            Text([d?.socModel ?? entry.socModel, d?.gpuName ?? entry.gpuName, os, d?.appVersion.map { "app \($0)" }, d?.date]
                    .compactMap { $0 }.joined(separator: " · "))
                .font(ThermoFont.mono(12)).foregroundColor(Forge.ink1).fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .lastTextBaseline, spacing: 8) {
                ThermoNumber.mono(d?.totalScore ?? entry.totalScore, size: 40).foregroundColor(Forge.ink0)
                Text("points").font(ThermoFont.display(15)).foregroundColor(Forge.ink1)
            }
            .accessibilityElement(children: .combine)
            ConditionChip(text: "Verified", kind: .good)
        }
    }

    private func sectionCard(_ s: BenchmarkDetail.Section) -> some View {
        let color = accent(s.key)
        let open = expanded.contains(s.key)
        return VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.easeOut(duration: 0.2)) { if open { expanded.remove(s.key) } else { expanded.insert(s.key) } }
            } label: {
                HStack {
                    Circle().fill(color).frame(width: 8, height: 8)
                    Text(s.title).font(ThermoFont.display(15, weight: .bold)).foregroundColor(Forge.ink0)
                    Spacer()
                    ThermoNumber.mono(s.score, size: 16).foregroundColor(Forge.ink0)
                    Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).foregroundColor(Forge.ink2)
                        .rotationEffect(.degrees(open ? 180 : 0))
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open {
                ForEach(Array(s.groups.enumerated()), id: \.offset) { _, g in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(g.title).font(ThermoFont.display(13, weight: .bold)).foregroundColor(Forge.ink1)
                            Spacer()
                            if let p = g.points { ThermoNumber.mono("\(DS.points(p)) points", size: 11).foregroundColor(color) }
                        }
                        ForEach(Array(g.rows.enumerated()), id: \.offset) { _, r in
                            HStack(alignment: .top) {
                                Text(r.label).font(ThermoFont.mono(11)).foregroundColor(Forge.ink2)
                                Spacer(minLength: 12)
                                Text(r.value).font(ThermoFont.mono(11, weight: .bold)).foregroundColor(Forge.ink0).multilineTextAlignment(.trailing)
                            }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18).fill(Forge.surface))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(DS.hair, lineWidth: 1))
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
