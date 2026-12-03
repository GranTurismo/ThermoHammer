import SwiftUI

/** One phone's best benchmark run, as GET /benchmark/leaderboard returns it. */
struct BenchmarkDto: Decodable, Identifiable {
    let id: Int
    let deviceManufacturer: String
    let deviceModel: String
    let socModel: String?
    let gpuName: String?
    let os: Int                 // 1 iOS · 2 Android · 3 macOS · 4 Windows
    let osVersion: String
    let score: Int              // GPU
    let uxScore: Int
    let cpuScore: Int
    var aiScore: Int = 0
    var memScore: Int = 0
    let totalScore: Int
    let test3Fps: Double
    let rayTracing: Bool
    let runs: Int

    private enum CodingKeys: String, CodingKey {
        case id, deviceManufacturer, deviceModel, socModel, gpuName, os, osVersion, score, uxScore, cpuScore, aiScore, memScore
        case totalScore, test3Fps, rayTracing, runs
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        deviceManufacturer = try c.decode(String.self, forKey: .deviceManufacturer)
        deviceModel = try c.decode(String.self, forKey: .deviceModel)
        socModel = try c.decodeIfPresent(String.self, forKey: .socModel)
        gpuName = try c.decodeIfPresent(String.self, forKey: .gpuName)
        os = try c.decode(Int.self, forKey: .os)
        osVersion = try c.decode(String.self, forKey: .osVersion)
        score = try c.decode(Int.self, forKey: .score)
        uxScore = try c.decode(Int.self, forKey: .uxScore)
        cpuScore = try c.decode(Int.self, forKey: .cpuScore)
        aiScore = try c.decodeIfPresent(Int.self, forKey: .aiScore) ?? 0
        memScore = try c.decodeIfPresent(Int.self, forKey: .memScore) ?? 0
        totalScore = try c.decode(Int.self, forKey: .totalScore)
        test3Fps = try c.decode(Double.self, forKey: .test3Fps)
        rayTracing = try c.decode(Bool.self, forKey: .rayTracing)
        runs = try c.decode(Int.self, forKey: .runs)
    }

    var name: String {
        deviceModel.lowercased().hasPrefix(deviceManufacturer.lowercased()) ? deviceModel : "\(deviceManufacturer) \(deviceModel)"
    }
}

extension BenchmarkUpload {
    static func fetchLeaderboard() async throws -> [BenchmarkDto] {
        let (data, response) = try await URLSession.shared.data(from: baseURL.appendingPathComponent("benchmark/leaderboard"))
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw NSError(domain: "BenchmarkUpload", code: (response as? HTTPURLResponse)?.statusCode ?? 0,
                          userInfo: [NSLocalizedDescriptionKey: "Leaderboard unavailable (HTTP \((response as? HTTPURLResponse)?.statusCode ?? 0))"])
        }
        return try JSONDecoder().decode([BenchmarkDto].self, from: data)
    }
}

/** The platform tabs under the board toggle; `rawValue` is the server's OsPlatform (0 = every platform). */
enum LeaderboardPlatform: Int, CaseIterable {
    case all = 0, windows = 4, macOS = 3, android = 2, iOS = 1

    var tab: String { self == .all ? "ALL" : name.uppercased() }
    var name: String {
        switch self {
        case .all: return "All"
        case .windows: return "Windows"
        case .macOS: return "macOS"
        case .android: return "Android"
        case .iOS: return "iOS"
        }
    }
    func includes(_ os: Int) -> Bool { self == .all || os == rawValue }
}

/**
 Rankings (Rankings.dc.html): the full benchmark board or the stress board, the platform tabs the app always had (as
 filter chips, the same labels), "Same chip as mine", and one line saying what the list is.
 */
struct RankingsScreen: View {
    @Binding var board: Int               // 0 benchmark · 1 stress
    @State private var platform = LeaderboardPlatform.all
    @State private var sameChip = false
    @State private var showHow = false
    @State private var covered = false     // a run's details or a comparison fill the tab

    private var note: String {
        board == 0 ? "Each model's best verified run, all five sections. Tap one for its details."
            : "Every submitted stress run, ranked by how much of its speed it keeps."
    }

    var body: some View {
        VStack(spacing: 0) {
            if !covered {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    ScreenTitle("Rankings", size: 28)
                    Spacer()
                    Button("How we rank") { showHow = true }
                        .font(ThermoFont.display(14, weight: .bold)).foregroundColor(DS.teal)
                        .frame(minHeight: 44)
                }
                SegmentedPicker(options: [(0, "Full benchmark"), (1, "Stress test")], selection: $board)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(LeaderboardPlatform.allCases, id: \.self) { p in
                            FilterChip(text: p.tab, on: platform == p) { withAnimation(.easeOut(duration: 0.15)) { platform = p } }
                        }
                        if board == 0, BenchmarkUpload.chipName() != nil {
                            FilterChip(text: "Same chip as mine", on: sameChip) { withAnimation(.easeOut(duration: 0.15)) { sameChip.toggle() } }
                        }
                    }
                    .padding(.vertical, 1)
                }
                Text(note).font(ThermoFont.display(12)).foregroundColor(Forge.ink1).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, DS.pad).padding(.top, 12).padding(.bottom, 6)
            }
            if board == 0 { BenchmarkBoardView(platform: platform, sameChip: sameChip, onCovering: { covered = $0 }) }
            else { LeaderboardView(platform: platform) }
        }
        .frame(maxWidth: 760)
        .frame(maxWidth: .infinity)
        .background(Forge.bg.ignoresSafeArea())
        .alert("How we rank", isPresented: $showHow) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(board == 0
                 ? "Every run is scored on our server from its raw results. Only verified runs count: cool, unplugged, nothing else running. The list shows each model's best verified run; its section scores are one tap away."
                 : "The stress test runs the processor flat out for 5 to 30 minutes. A run's number is how much of its starting speed it keeps on average. Only verified runs are listed.")
        }
    }
}

/** Best benchmark score per phone model, highest first. */
struct BenchmarkBoardView: View {
    let platform: LeaderboardPlatform
    var sameChip = false
    /// A run's details or a comparison is open (Rankings hides its header under them).
    var onCovering: (Bool) -> Void = { _ in }
    @State private var entries: [BenchmarkDto] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var searchText = ""
    @StateObject private var networkMonitor = NetworkMonitor.shared
    @ObservedObject private var history = BenchmarkHistoryStore.shared
    @State private var submittingId: UUID?
    @State private var submitNote: String?
    @State private var selected: BenchmarkDto?
    // comparing two runs: tap two rows (A, then B), or start from a run's details
    @State private var picking = false
    @State private var picked: [PickedRun] = []
    @State private var comparePair: (PickedRun, PickedRun)?

    private struct PickedRun { let entry: BenchmarkDto; let rank: Int }

    private func pick(_ e: BenchmarkDto, rank: Int) {
        if picked.contains(where: { $0.entry.id == e.id }) { picked.removeAll { $0.entry.id == e.id } } else { picked.append(PickedRun(entry: e, rank: rank)) }
        if picked.count == 2 { withAnimation(.spring()) { comparePair = (picked[0], picked[1]) } }
    }

    private func stopComparing() { comparePair = nil; picking = false; picked = [] }

    /// This device's verified, complete runs that haven't reached the leaderboard yet (made offline, or not submitted), newest
    /// first — the ones MY RUNS offers to submit: never a run restored from another model, which would go up under this one's name.
    private var unsubmitted: [BenchmarkRecord] {
        MyRuns.build(history.records, deviceModel: LeaderboardService.shared.getDeviceModelName()).rows.filter(\.canSubmit).map(\.record)
    }

    /// The chosen platform's phones, highest first: ranks and the score bars are relative to these.
    private var onPlatform: [BenchmarkDto] { entries.filter { platform.includes($0.os) } }

    /// "Same chip as mine": the rows whose chip is this device's (client-side, from the board's own data).
    private func chipMatches(_ e: BenchmarkDto) -> Bool {
        guard sameChip, let mine = BenchmarkUpload.chipName() else { return true }
        return e.socModel?.caseInsensitiveCompare(mine) == .orderedSame
    }

    private var shown: [(Int, BenchmarkDto)] {
        let q = searchText.trimmingCharacters(in: .whitespaces).lowercased()
        return onPlatform.enumerated().map { ($0.offset + 1, $0.element) }.filter { _, e in
            chipMatches(e) && (q.isEmpty || e.deviceModel.lowercased().contains(q) || e.deviceManufacturer.lowercased().contains(q)
                || (e.gpuName?.lowercased().contains(q) ?? false))
        }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            LazyVStack(spacing: 8) {
                HStack(spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").foregroundColor(Forge.ink2)
                        TextField("", text: $searchText, prompt: Text("Search").foregroundColor(Forge.ink2))
                            .font(ThermoFont.display(15)).foregroundColor(Forge.ink0)
                            .autocorrectionDisabled().textInputAutocapitalization(.never)
                    }
                    .padding(.horizontal, 14).frame(minHeight: 44)
                    .background(RoundedRectangle(cornerRadius: 14).fill(Forge.surface))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(DS.hair, lineWidth: 1))
                    Button {
                        withAnimation(.easeOut(duration: 0.2)) { if picking { stopComparing() } else { picking = true; picked = [] } }
                    } label: {
                        Text(picking ? "Cancel" : "Compare").font(ThermoFont.display(14, weight: .bold))
                            .foregroundColor(picking ? Forge.bg : DS.teal)
                            .padding(.horizontal, 14).frame(minHeight: 44)
                            .background(RoundedRectangle(cornerRadius: 14).fill(picking ? DS.teal : Color.clear))
                            .overlay(RoundedRectangle(cornerRadius: 14).stroke(DS.teal.opacity(0.5), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    IconButton(systemName: "arrow.clockwise", label: "Reload") { Task { await load() } }
                        .disabled(isLoading)
                }
                if picking {
                    HStack {
                        Text(picked.first.map { "Now tap the one to compare with \($0.entry.name)" } ?? "Tap two devices to compare them")
                            .font(ThermoFont.display(14, weight: .bold)).foregroundColor(Forge.ink0)
                        Spacer()
                        Text("\(picked.count)/2").font(ThermoFont.mono(11, weight: .black)).foregroundColor(Forge.phaseMeasured)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 10)
                    .background(Forge.phaseMeasured.opacity(0.08)).cornerRadius(12)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Forge.phaseMeasured.opacity(0.3), lineWidth: 1))
                }
                if !unsubmitted.isEmpty { unsubmittedSection }
                if isLoading {
                    ProgressView().tint(Forge.phasePreFlight).padding(40)
                } else if let errorMessage {
                    VStack(spacing: 8) {
                        Text(errorMessage == "Offline" ? "You're offline. The rankings load when you're back online." : errorMessage)
                            .font(ThermoFont.display(14)).foregroundColor(Forge.ink1).multilineTextAlignment(.center)
                        Button("Try again") { Task { await load() } }
                            .buttonStyle(SecondaryButtonStyle(height: 44, radius: 12, fontSize: 14))
                            .frame(width: 160)
                    }
                    .padding(30)
                } else if shown.isEmpty {
                    Text(!onPlatform.isEmpty ? (sameChip ? "No other devices with this chip yet." : "No devices match.")
                         : platform == .all ? "No benchmark runs yet — be the first." : "No \(platform.name) runs yet.")
                        .font(ThermoFont.display(14)).foregroundColor(Forge.ink1).padding(30)
                } else {
                    let top = max(onPlatform.first?.totalScore ?? 1, 1)
                    let mine = LeaderboardService.shared.getDeviceModelName()
                    ForEach(shown, id: \.1.id) { rank, e in
                        row(rank, e, fraction: Double(e.totalScore) / Double(top), mine: e.deviceModel.caseInsensitiveCompare(mine) == .orderedSame,
                            pick: picking ? (picked.firstIndex { $0.entry.id == e.id } ?? -1) : nil)
                            .contentShape(Rectangle())
                            .onTapGesture { if picking { pick(e, rank: rank) } else { withAnimation(.spring()) { selected = e } } }
                    }
                }
            }
            .padding(.horizontal, DS.pad).padding(.vertical, 8)
        }
        .task(id: networkMonitor.isConnected) { await load() }
        .onChange(of: selected?.id) { _ in onCovering(selected != nil || comparePair != nil) }
        .onChange(of: comparePair != nil) { _ in onCovering(selected != nil || comparePair != nil) }
        // a run submitted from MY RUNS (or this board) can change the board: fetch it again
        .onChange(of: history.records.filter(\.submitted).count) { _ in Task { await load() } }
        .overlay {
            if let e = selected {
                // no challenge from this device's own runs (the ones it submitted)
                BenchmarkDetailOverlay(entry: e, onCompare: {
                    let rank = (onPlatform.firstIndex { $0.id == e.id } ?? -1) + 1
                    withAnimation(.spring()) { selected = nil; picking = true; picked = [PickedRun(entry: e, rank: rank)] }
                }, canChallenge: !history.records.contains { $0.serverId == e.id }) { withAnimation(.spring()) { selected = nil } }
                .transition(.opacity)
            }
        }
        .overlay {
            if let pair = comparePair {
                BenchmarkCompareOverlay(a: pair.0.entry, rankA: pair.0.rank, b: pair.1.entry, rankB: pair.1.rank) {
                    withAnimation(.spring()) { stopComparing() }
                }
                .transition(.opacity)
            }
        }
    }

    private var unsubmittedSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Eyebrow("Your runs not on the rankings yet (\(unsubmitted.count))", color: DS.amber)
            ForEach(unsubmitted) { r in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(r.score.formatted()).font(ThermoFont.mono(15, weight: .black)).foregroundColor(Forge.ink0)
                        Text(r.timestamp.formatted(date: .abbreviated, time: .shortened)).font(ThermoFont.mono(8)).foregroundColor(Forge.ink2)
                    }
                    Spacer()
                    if submittingId == r.id {
                        ProgressView().tint(Forge.phasePreFlight)
                    } else if networkMonitor.isConnected {
                        Button {
                            submittingId = r.id
                            Task {
                                do {
                                    let res = try await BenchmarkUpload.submitAndRemember(r)
                                    // the board reloads on the submit (onChange); a run that answered a challenge adds the duel's headline
                                    submitNote = "Submitted · \(res.score.formatted()) points · rank #\(res.rank)"
                                        + (res.duel.map { " · \($0.headline)" } ?? "")
                                } catch { submitNote = error.localizedDescription }
                                submittingId = nil
                            }
                        } label: {
                            Text("Add").font(ThermoFont.display(14, weight: .bold)).foregroundColor(Forge.bg)
                                .padding(.horizontal, 16).frame(minHeight: 44).background(RoundedRectangle(cornerRadius: 12).fill(DS.teal))
                        }
                    } else {
                        Text("Go online\nto add it").font(ThermoFont.display(12, weight: .bold)).foregroundColor(DS.amber)
                            .multilineTextAlignment(.trailing)
                    }
                }
                .padding(12).background(RoundedRectangle(cornerRadius: 14).fill(DS.amber.opacity(0.06)))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(DS.amber.opacity(0.3), lineWidth: 1))
            }
            if let submitNote { Text(submitNote).font(ThermoFont.mono(9)).foregroundColor(Forge.ink1) }
        }
    }

    private func load() async {
        guard networkMonitor.isConnected else { errorMessage = "Offline"; return }
        isLoading = true
        errorMessage = nil
        do {
            entries = try await BenchmarkUpload.fetchLeaderboard().sorted { $0.totalScore > $1.totalScore }
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    private func row(_ rank: Int, _ e: BenchmarkDto, fraction: Double, mine: Bool, pick: Int? = nil) -> some View {
        let pickColor: Color? = pick == 0 ? CompareColor.a : pick == 1 ? CompareColor.b : nil
        return HStack(spacing: 10) {
            Text("\(rank)").font(ThermoFont.mono(13, weight: .bold))
                .foregroundColor(rank <= 3 ? Forge.ink0 : Forge.ink2)
                .frame(width: 28, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(e.name).font(ThermoFont.display(15, weight: .bold)).foregroundColor(Forge.ink0).lineLimit(2)
                    if mine { Text("YOU").font(ThermoFont.mono(10, weight: .bold)).foregroundColor(DS.teal) }
                }
                Text([e.socModel ?? e.gpuName, LeaderboardService.osLabel(e.os, e.osVersion)].compactMap { $0 }.joined(separator: " · "))
                    .font(ThermoFont.mono(11)).foregroundColor(Forge.ink2).lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(e.totalScore.formatted()).font(ThermoFont.mono(15, weight: .bold)).foregroundColor(Forge.ink0)
                if e.runs > 0 {
                    Text("\(e.runs) \(e.runs == 1 ? "run" : "runs")").font(ThermoFont.mono(11)).foregroundColor(Forge.ink2)
                }
            }
            if let pick { PickMark(slot: pick) }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .frame(minHeight: 52)
        .background(RoundedRectangle(cornerRadius: 14).fill(mine ? DS.teal.opacity(0.08) : Forge.surface))
        .overlay(RoundedRectangle(cornerRadius: 14)
            .stroke(pickColor ?? (mine ? DS.teal.opacity(0.45) : DS.hair), lineWidth: pickColor != nil ? 1.5 : 1))
        .accessibilityElement(children: .combine)
        .accessibilityHint(picking ? "Picks it for comparing" : "Shows its details")
    }
}

/** While picking runs to compare: an empty ring, or the A / B the run was picked as. */
private struct PickMark: View {
    let slot: Int

    var body: some View {
        let color: Color? = slot == 0 ? CompareColor.a : slot == 1 ? CompareColor.b : nil
        ZStack {
            if let color {
                Circle().fill(color)
                Text(slot == 0 ? "A" : "B").font(ThermoFont.mono(10, weight: .black)).foregroundColor(Forge.bg)
            } else {
                Circle().stroke(Forge.ink0.opacity(0.3), lineWidth: 1.5)
            }
        }
        .frame(width: 22, height: 22)
        .padding(.leading, 6)
    }
}
