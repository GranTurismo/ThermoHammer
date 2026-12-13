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
 Rankings (Rankings.dc.html): a title and one line, the two-way switch Speed | Stays fast (the benchmark board and the heat
 test board), where this device stands, and the list with a score bar per row. The filters the app always had (platform,
 "Same chip as mine", search, compare, reload) sit behind one quiet "Filter" button.
 */
struct RankingsScreen: View {
    @Binding var board: Int               // 0 speed (the benchmark) · 1 stays fast (the heat test)
    @State private var platform = LeaderboardPlatform.all
    @State private var sameChip = false
    @State private var search = ""
    @State private var filtersOpen = false
    @State private var showHow = false
    @State private var covered = false     // a run's details or a comparison fill the tab

    private var subtitle: String {
        board == 0 ? "Each device's best score from real tests." : "How much speed each heat test kept."
    }
    private var filtering: Bool { platform != .all || sameChip || !search.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        VStack(spacing: 0) {
            if !covered {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline) {
                            ScreenTitle("Rankings", size: 32)
                            Spacer()
                            Button {
                                withAnimation(.easeInOut(duration: 0.2)) { filtersOpen.toggle() }
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "line.3.horizontal.decrease").font(.system(size: 14, weight: .semibold))
                                    Text("Filter").bodyFont(15, weight: .semibold)
                                    if filtering { Circle().fill(DS.teal).frame(width: 7, height: 7) }
                                }
                                .foregroundColor(filtersOpen || filtering ? DS.teal : Forge.ink1)
                                .padding(.horizontal, 6).frame(minHeight: 44)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint(filtersOpen ? "Hides the filters, the search and compare" : "Shows the filters, the search and compare")
                        }
                        Text(subtitle).bodyFont(14).foregroundColor(Forge.ink1).fixedSize(horizontal: false, vertical: true)
                    }
                    SegmentedPicker(options: [(0, "Speed"), (1, "Stays fast")], selection: $board)
                }
                .padding(.horizontal, DS.pad).padding(.top, 8).padding(.bottom, 8)
            }
            if board == 0 {
                BenchmarkBoardView(platform: $platform, sameChip: $sameChip, search: $search, filtersOpen: filtersOpen,
                                   onHow: { showHow = true }, onCovering: { covered = $0 })
            } else {
                LeaderboardView(platform: $platform, search: $search, filtersOpen: filtersOpen, onHow: { showHow = true })
            }
        }
        .frame(maxWidth: 760)
        .frame(maxWidth: .infinity)
        .background(Forge.bg.ignoresSafeArea())
        .alert("How we rank", isPresented: $showHow) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(board == 0
                 ? "Every run is scored on our server from its raw results. Only verified runs count: cool, unplugged, nothing else running. The list shows each model's best verified run; its section scores are one tap away."
                 : "The heat test runs the processor flat out for 5 to 30 minutes. A run's number is how much of its starting speed it keeps on average. Only verified runs are listed.")
        }
    }
}

/** The filters behind "Filter": search, the platform, and whatever the board adds (same chip, compare, reload …). */
struct RankingsFilterPanel<Extra: View>: View {
    @Binding var search: String
    @Binding var platform: LeaderboardPlatform
    @ViewBuilder var extra: () -> Extra

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundColor(Forge.ink2)
                TextField("", text: $search, prompt: Text("Search model, maker or OS").foregroundColor(Forge.ink2))
                    .bodyFont(15).foregroundColor(Forge.ink0)
                    .autocorrectionDisabled().textInputAutocapitalization(.never)
            }
            .padding(.horizontal, 14).frame(minHeight: 44)
            .background(RoundedRectangle(cornerRadius: 14).fill(Forge.bg))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(DS.hair, lineWidth: 1))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(LeaderboardPlatform.allCases, id: \.self) { p in
                        FilterChip(text: p.name, on: platform == p) { withAnimation(.easeOut(duration: 0.15)) { platform = p } }
                    }
                }
                .padding(.vertical, 1)
            }
            extra()
        }
        .dsCard(padding: 14)
    }
}

/** One board row: the rank, the name over a score bar, the value in a column of fixed width so the bars line up. */
struct BoardRow: View {
    let rank: Int
    let name: String
    let value: String
    /// 0…1: how long the bar is.
    let fraction: Double
    var mine = false
    var pick: Int? = nil

    var body: some View {
        let pickColor: Color? = pick == 0 ? CompareColor.a : pick == 1 ? CompareColor.b : nil
        HStack(spacing: 4) {
            Text("\(rank)").font(ThermoFont.display(16, weight: .bold)).foregroundColor(mine ? DS.teal : Forge.ink2)
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(width: 38, alignment: .leading)
            VStack(alignment: .leading, spacing: 6) {
                Text(name).bodyFont(16, weight: mine ? .bold : .medium).foregroundColor(Forge.ink0).lineLimit(1)
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(DS.track)
                        Capsule().fill(mine ? DS.teal : Forge.ink1.opacity(0.5))
                            .frame(width: max(4, g.size.width * CGFloat(min(1, max(0, fraction)))))
                    }
                }
                .frame(height: 4)
            }
            .padding(.trailing, 14)
            Text(value).font(ThermoFont.display(17, weight: .bold)).foregroundColor(mine ? DS.teal : Forge.ink0)
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(width: 76, alignment: .trailing)
            if let pick { PickMark(slot: pick) }
        }
        .padding(.leading, 14).padding(.trailing, 16)
        .frame(minHeight: 56)
        .background(mine ? DS.teal.opacity(0.10) : Color.clear)
        .overlay { if let pickColor { Rectangle().stroke(pickColor, lineWidth: 2) } }
        .contentShape(Rectangle())
    }
}

/** "···": the list skips ahead to this device. */
struct BoardGap: View {
    var body: some View {
        Text("\u{00B7}\u{00B7}\u{00B7}").font(.system(size: 16, weight: .bold)).tracking(5).foregroundColor(Forge.ink2)
            .frame(maxWidth: .infinity, minHeight: 22)
            .background(DS.tabBar)
            .accessibilityHidden(true)
    }
}

/** The rows in one rounded card, a hairline between them. */
struct BoardCard<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        LazyVStack(spacing: 0) { content() }
            .background(RoundedRectangle(cornerRadius: 20).fill(Forge.surface))
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(DS.hair, lineWidth: 1))
    }
}

/** "Your iPhone 17 Pro · #14 of 86 devices · Top 16%": where this device stands, or one honest line when it isn't listed. */
struct YourRankCard: View {
    let name: String
    let rank: Int?
    let total: Int
    let unit: String
    var missing = "Finish a speed test to add it."

    /// "Top 16%": the share of the board at or above this rank, 1…100, and only on a board big enough for it to mean something.
    static func topPercent(rank: Int, total: Int) -> Int? {
        guard total >= 10, rank >= 1, rank <= total else { return nil }
        return max(1, Int((Double(rank) / Double(total) * 100).rounded()))
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Your \(name)").bodyFont(13, weight: .medium).foregroundColor(Forge.ink2).lineLimit(2)
                if let rank {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("#\(rank)").font(ThermoFont.display(34, weight: .bold)).foregroundColor(DS.teal).lineLimit(1).minimumScaleFactor(0.7)
                        Text("of \(total) \(unit)").bodyFont(15).foregroundColor(Forge.ink1)
                    }
                } else {
                    Text("Not in the rankings yet").font(ThermoFont.display(20, weight: .bold)).foregroundColor(Forge.ink0)
                    Text(missing).bodyFont(14).foregroundColor(Forge.ink1)
                }
            }
            Spacer(minLength: 4)
            if let rank, let top = Self.topPercent(rank: rank, total: total) {
                Text("Top \(top)%")
                    .bodyFont(14, weight: .bold).foregroundColor(DS.teal)
                    .padding(.horizontal, 14).padding(.vertical, 7)
                    .background(Capsule().fill(DS.mintTint))
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20).fill(Forge.surface))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(rank != nil ? DS.teal.opacity(0.28) : DS.hair, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}

/** Best benchmark score per device model, highest first. */
struct BenchmarkBoardView: View {
    @Binding var platform: LeaderboardPlatform
    @Binding var sameChip: Bool
    @Binding var search: String
    var filtersOpen = false
    var onHow: () -> Void = {}
    /// A run's details or a comparison is open (Rankings hides its header under them).
    var onCovering: (Bool) -> Void = { _ in }
    @State private var entries: [BenchmarkDto] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var showAll = false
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

    /// The chosen platform's devices, highest first: ranks and the score bars are relative to these.
    private var onPlatform: [BenchmarkDto] { entries.filter { platform.includes($0.os) } }

    /// "Same chip as mine": the rows whose chip is this device's (client-side, from the board's own data).
    private func chipMatches(_ e: BenchmarkDto) -> Bool {
        guard sameChip, let mine = BenchmarkUpload.chipName() else { return true }
        return e.socModel?.caseInsensitiveCompare(mine) == .orderedSame
    }

    private var query: String { search.trimmingCharacters(in: .whitespaces).lowercased() }

    private var shown: [(Int, BenchmarkDto)] {
        let q = query
        return onPlatform.enumerated().map { ($0.offset + 1, $0.element) }.filter { _, e in
            chipMatches(e) && (q.isEmpty || e.deviceModel.lowercased().contains(q) || e.deviceManufacturer.lowercased().contains(q)
                || (e.gpuName?.lowercased().contains(q) ?? false))
        }
    }

    private var myModel: String { LeaderboardService.shared.getDeviceModelName() }
    private func isMine(_ e: BenchmarkDto) -> Bool { e.deviceModel.caseInsensitiveCompare(myModel) == .orderedSame }

    /// The list as first shown when this device is far down: the top five, "···", this device and its neighbours. Every
    /// other case (a search, a filter, comparing, "Show the full list") shows all the rows.
    private enum Slice { case all, around(Int) }   // `around`: the index in `shown` of this device
    private var slice: Slice {
        guard !showAll, !picking, query.isEmpty, !sameChip, let i = shown.firstIndex(where: { isMine($0.1) }), i >= 6 else { return .all }
        return .around(i)
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            LazyVStack(spacing: 14) {
                if filtersOpen {
                    RankingsFilterPanel(search: $search, platform: $platform) {
                        if BenchmarkUpload.chipName() != nil {
                            FilterChip(text: "Same chip as mine", on: sameChip) { withAnimation(.easeOut(duration: 0.15)) { sameChip.toggle() } }
                        }
                        HStack(spacing: 8) {
                            Button {
                                withAnimation(.easeOut(duration: 0.2)) { if picking { stopComparing() } else { picking = true; picked = [] } }
                            } label: {
                                Label(picking ? "Cancel comparing" : "Compare two devices", systemImage: "scalemass")
                            }
                            .buttonStyle(SecondaryButtonStyle(height: 44, color: picking ? DS.teal : Forge.ink0, radius: 14, fontSize: 14))
                            Button { Task { await load() } } label: { Label("Reload", systemImage: "arrow.clockwise") }
                                .buttonStyle(SecondaryButtonStyle(height: 44, radius: 14, fontSize: 14))
                                .disabled(isLoading)
                        }
                    }
                    .transition(.opacity)
                }
                if picking {
                    HStack {
                        Text(picked.first.map { "Now tap the one to compare with \($0.entry.name)" } ?? "Tap two devices to compare them")
                            .bodyFont(14, weight: .semibold).foregroundColor(Forge.ink0)
                        Spacer()
                        Text("\(picked.count)/2").bodyFont(13, weight: .bold).foregroundColor(DS.teal)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 16).fill(DS.mintTint))
                }
                if !unsubmitted.isEmpty { unsubmittedSection }
                if isLoading {
                    ProgressView().tint(DS.teal).padding(40)
                } else if let errorMessage {
                    VStack(spacing: 8) {
                        Text(errorMessage == "Offline" ? "You're offline. The rankings load when you're back online." : errorMessage)
                            .bodyFont(14).foregroundColor(Forge.ink1).multilineTextAlignment(.center)
                        Button("Try again") { Task { await load() } }
                            .buttonStyle(SecondaryButtonStyle(height: 44, radius: 12, fontSize: 14))
                            .frame(width: 160)
                    }
                    .padding(30)
                } else if shown.isEmpty {
                    Text(!onPlatform.isEmpty ? (sameChip ? "No other devices with this chip yet." : "No devices match.")
                         : platform == .all ? "No speed tests yet. Be the first." : "No \(platform.name) devices yet.")
                        .bodyFont(14).foregroundColor(Forge.ink1).padding(30)
                } else {
                    content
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

    @ViewBuilder private var content: some View {
        let top = max(onPlatform.first?.totalScore ?? 1, 1)
        let mineIdx = onPlatform.firstIndex(where: isMine)
        // a platform other than this device's has no row for it: no card to say it is missing
        if mineIdx != nil || platform == .all || platform.rawValue == LeaderboardService.osPlatform {
            YourRankCard(name: DeviceTitle.shown(myModel).title, rank: mineIdx.map { $0 + 1 }, total: onPlatform.count, unit: "devices")
        }
        BoardCard {
            let rows = rowsToShow
            ForEach(Array(rows.enumerated()), id: \.element.1.id) { n, item in
                if item.gap { BoardGap() }
                if n > 0 && !item.gap { Rectangle().fill(DS.divider).frame(height: 1) }
                let (rank, e) = (item.0, item.1)
                BoardRow(rank: rank, name: e.name, value: DS.points(e.totalScore), fraction: Double(e.totalScore) / Double(top), mine: isMine(e),
                         pick: picking ? (picked.firstIndex { $0.entry.id == e.id } ?? -1) : nil)
                    .onTapGesture { if picking { pick(e, rank: rank) } else { withAnimation(.spring()) { selected = e } } }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityHint(picking ? "Picks it for comparing" : "Shows its details")
            }
        }
        if case .around = slice {
            Button("Show the full list (\(shown.count))") { withAnimation(.easeInOut(duration: 0.2)) { showAll = true } }
                .buttonStyle(SecondaryButtonStyle(height: 48, radius: 16, fontSize: 15))
        } else if showAll, shown.firstIndex(where: { isMine($0.1) }).map({ $0 >= 6 }) ?? false {
            Button("Show only the top and mine") { withAnimation(.easeInOut(duration: 0.2)) { showAll = false } }
                .buttonStyle(SecondaryButtonStyle(height: 48, radius: 16, fontSize: 15))
        }
        HStack(spacing: 4) {
            Text("Only verified runs count.").bodyFont(12).foregroundColor(Forge.ink2)
            Button("How we rank", action: onHow).bodyFont(12, weight: .semibold).foregroundColor(DS.teal).buttonStyle(.plain)
                .frame(minHeight: 44)
            Spacer()
        }
    }

    /// The rows to draw: every one, or the top five, a gap and this device with its neighbours.
    private var rowsToShow: [(Int, BenchmarkDto, gap: Bool)] {
        switch slice {
        case .all: return shown.map { ($0.0, $0.1, false) }
        case .around(let i):
            let head = shown.prefix(5).map { ($0.0, $0.1, false) }
            let from = max(5, i - 1), to = min(shown.count - 1, i + 1)
            let near = (from...to).map { (shown[$0].0, shown[$0].1, $0 == from && from > 5) }
            return Array(head) + near
        }
    }

    private var unsubmittedSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Your runs not in the rankings yet (\(unsubmitted.count))").bodyFont(14, weight: .semibold).foregroundColor(DS.amber)
                .accessibilityAddTraits(.isHeader)
            ForEach(unsubmitted) { r in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(DS.points(r.score)).font(ThermoFont.display(20, weight: .bold)).foregroundColor(Forge.ink0)
                        Text(r.timestamp.formatted(date: .abbreviated, time: .shortened)).bodyFont(13).foregroundColor(Forge.ink2)
                    }
                    Spacer()
                    if submittingId == r.id {
                        ProgressView().tint(DS.amber)
                    } else if networkMonitor.isConnected {
                        Button {
                            submittingId = r.id
                            Task {
                                do {
                                    let res = try await BenchmarkUpload.submitAndRemember(r)
                                    // the board reloads on the submit (onChange); a run that answered a challenge adds the duel's headline
                                    submitNote = "Submitted · \(DS.points(res.score)) points · rank #\(res.rank)"
                                        + (res.duel.map { " · \($0.headline)" } ?? "")
                                } catch { submitNote = error.localizedDescription }
                                submittingId = nil
                            }
                        } label: {
                            Text("Add").bodyFont(15, weight: .bold).foregroundColor(DS.onMint)
                                .padding(.horizontal, 20).frame(minHeight: 44).background(RoundedRectangle(cornerRadius: 14).fill(DS.teal))
                        }
                    } else {
                        Text("Go online\nto add it").bodyFont(13, weight: .semibold).foregroundColor(DS.amber)
                            .multilineTextAlignment(.trailing)
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 12).background(RoundedRectangle(cornerRadius: 20).fill(DS.amber.opacity(0.06)))
                .overlay(RoundedRectangle(cornerRadius: 20).stroke(DS.amber.opacity(0.3), lineWidth: 1))
            }
            if let submitNote { Text(submitNote).bodyFont(13).foregroundColor(Forge.ink1) }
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
