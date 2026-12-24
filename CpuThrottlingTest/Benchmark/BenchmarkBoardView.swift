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

/** Rankings' title, the round buttons and the switch: the first thing in each board's scrolling page. */
struct RankingsHeader: View {
    @Binding var board: Int
    @Binding var filtersOpen: Bool
    let filtering: Bool
    let onHow: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 10) {
                    // one word: at a large text size it gets smaller beside the buttons, never broken in two
                    Text("Rankings").font(ThermoFont.display(34, weight: .semibold)).tracking(-1.2).foregroundColor(Forge.ink0)
                        .lineLimit(1).minimumScaleFactor(0.5).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    IconButton(systemName: filtersOpen ? "xmark" : "magnifyingglass", label: filtersOpen ? "Close the search" : "Search and filter") {
                        withAnimation(.easeInOut(duration: 0.2)) { filtersOpen.toggle() }
                    }
                    .overlay(alignment: .topTrailing) {       // a filter is on while its panel is closed
                        if filtering && !filtersOpen { Circle().fill(DS.mint).frame(width: 12, height: 12).overlay(Circle().stroke(Forge.bg, lineWidth: 2)) }
                    }
                    IconButton(systemName: "questionmark", label: "How we rank", action: onHow)
                }
                Text(board == 0 ? "The fastest devices, from real tests" : "Devices that keep their speed when hot").dsBody(17)
            }
            .padding(.horizontal, 4)
            SegmentedPicker(options: [(0, "Speed"), (1, "Stays fast")], selection: $board)
        }
        .padding(.top, 8)
    }
}

/**
 Rankings: a title and one line, the two-way switch Speed | Stays fast (the benchmark board and the heat test board), where
 this device stands, and the list. The search button opens what the app always had: the search, the platforms, "Same chip as
 mine", compare and reload.
 */
struct RankingsScreen: View {
    @Binding var board: Int               // 0 speed (the benchmark) · 1 stays fast (the heat test)
    /// A run's details or a comparison fill the tab: no header and no tab bar over them.
    @Binding var covered: Bool
    @State private var platform = LeaderboardPlatform.all
    @State private var sameChip = false
    @State private var search = ""
    @State private var filtersOpen = false
    @State private var showHow = false

    private var filtering: Bool { platform != .all || sameChip || !search.trimmingCharacters(in: .whitespaces).isEmpty }

    private var header: some View {
        RankingsHeader(board: $board, filtersOpen: $filtersOpen, filtering: filtering) { showHow = true }
    }

    var body: some View {
        Group {
            if board == 0 {
                BenchmarkBoardView(platform: $platform, sameChip: $sameChip, search: $search, filtersOpen: filtersOpen,
                                   header: AnyView(header), onCovering: { covered = $0 })
            } else {
                LeaderboardView(platform: $platform, search: $search, filtersOpen: filtersOpen,
                                header: AnyView(header), onCovering: { covered = $0 })
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Forge.bg.ignoresSafeArea())
        .onDisappear { covered = false }
        .alert("How we rank", isPresented: $showHow) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(board == 0
                 ? "Every run is scored on our server from its raw results. Only verified runs count: cool, unplugged, nothing else running. The list shows each model's best verified run; its section scores are one tap away."
                 : "The heat test runs the processor flat out for 5 to 30 minutes. A run's number is how much of its starting speed it keeps on average. Only verified runs are listed.")
        }
    }
}

/** What the search button opens: the search, the platform, and whatever the board adds (same chip, compare, reload …). */
struct RankingsFilterPanel<Extra: View>: View {
    @Binding var search: String
    @Binding var platform: LeaderboardPlatform
    @ViewBuilder var extra: () -> Extra

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .medium)).foregroundColor(Forge.ink1).accessibilityHidden(true)
                TextField("", text: $search, prompt: Text("Search model, maker or OS").foregroundColor(Forge.ink2))
                    .bodyFont(16).foregroundColor(Forge.ink0).tint(DS.teal)
                    .autocorrectionDisabled().textInputAutocapitalization(.never).submitLabel(.search)
                if !search.isEmpty {
                    Button { search = "" } label: {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 17)).foregroundColor(Forge.ink2).frame(width: 32, height: 44)
                    }
                    .buttonStyle(.plain).accessibilityLabel("Clear the search")
                }
            }
            .padding(.leading, 18).padding(.trailing, 10).frame(minHeight: 50)
            .background(Capsule().fill(Forge.interact))
            WrapLayout {
                ForEach(LeaderboardPlatform.allCases, id: \.self) { p in
                    FilterChip(text: p.name, on: platform == p) { withAnimation(.easeOut(duration: 0.15)) { platform = p } }
                }
            }
            extra()
        }
        .dsCard()
    }
}

/** One row of a board: the place, the device (this one on green), its value, and the ring to pick it with while comparing. */
struct BoardRow: View {
    let rank: Int
    let name: String
    /// A quiet word after the name ("5 min").
    var note: String? = nil
    let value: String
    var mine = false
    var pick: Int? = nil
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        HStack(spacing: 10) {
            Text("\(rank)").font(ThermoFont.number(16, weight: mine ? .semibold : .medium)).foregroundColor(mine ? DS.teal : Forge.ink1)
                .lineLimit(1).fixedSize().frame(minWidth: 28, alignment: .leading)
            Group {
                if type.isLarge {
                    VStack(alignment: .leading, spacing: 2) { title; if let note { Text(note).dsBody(14) } }
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) { title; if let note { Text(note).dsBody(14).fixedSize() } }
                        VStack(alignment: .leading, spacing: 1) { title; if let note { Text(note).dsBody(14) } }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(value).font(ThermoFont.number(17, weight: .semibold)).foregroundColor(mine ? DS.teal : Forge.ink0).lineLimit(1).fixedSize()
            if let pick { PickMark(slot: pick) }
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .frame(minHeight: 56)
        .background {
            if let pick, pick >= 0 {
                RoundedRectangle(cornerRadius: DS.tileRadius, style: .continuous).strokeBorder(pick == 0 ? CompareColor.a : CompareColor.b, lineWidth: 2)
            }
        }
        .background(RoundedRectangle(cornerRadius: DS.tileRadius, style: .continuous).fill(mine ? DS.mint.opacity(0.12) : .clear))
        .contentShape(Rectangle())
    }

    private var title: some View {
        Text(name).font(ThermoFont.display(17, weight: mine ? .semibold : .medium)).tracking(-0.17).foregroundColor(Forge.ink0)
            .lineLimit(type.isLarge ? nil : 2).fixedSize(horizontal: false, vertical: true)
    }
}

/** "···": the list skips ahead to this device. */
struct BoardGap: View {
    var body: some View {
        Text("\u{00B7}\u{00B7}\u{00B7}").font(.system(size: 18, weight: .bold)).tracking(5).foregroundColor(Forge.ink2)
            .frame(maxWidth: .infinity, minHeight: 30)
            .accessibilityHidden(true)
    }
}

/** A board's rows in one white card. */
struct BoardCard<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        LazyVStack(spacing: 2) { content() }
            .padding(6)
            .softCard()
    }
}

/** The note over the list while two runs are picked: what to tap, how many are picked, and Cancel. */
struct PickingNote: View {
    let text: String
    let count: Int
    let onCancel: () -> Void
    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(text).dsTitle(16).fixedSize(horizontal: false, vertical: true)
                Text("\(count) of 2 picked").dsBody(15)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button("Cancel", action: onCancel).buttonStyle(SmallButtonStyle(color: Forge.ink0)).fixedSize()
        }
        .dsCard(padding: 16)
    }
}

/** The quiet line under a list: what it shows, and how it is ranked. */
struct BoardFootnote: View {
    let text: String
    var body: some View {
        Text(text).dsBody(14).multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.horizontal, 12)
    }
}

/** "Your iPhone 17 Pro · #14 of 86 devices · Top 16%" on green: where this device stands, or one honest line when it isn't listed. */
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

    private var place: some View { Text("#\(rank ?? 0)").font(ThermoFont.display(38, weight: .semibold)).tracking(-1.2) }
    private var field: some View { Text("of \(total) \(unit)").font(ThermoFont.body(17)) }

    var body: some View {
        if let rank {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Your \(name)").font(ThermoFont.display(16, weight: .medium)).fixedSize(horizontal: false, vertical: true)
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline, spacing: 10) { place; field }
                        VStack(alignment: .leading, spacing: 0) { place; field }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let top = Self.topPercent(rank: rank, total: total) {
                    Text("Top \(top)%").font(ThermoFont.display(16, weight: .semibold)).foregroundColor(Forge.placeBottom).fixedSize()
                        .padding(.horizontal, 16).padding(.vertical, 9)
                        .background(Capsule().fill(Color.white))
                }
            }
            .foregroundColor(.white)
            .padding(DS.pad)
            .background(
                RoundedRectangle(cornerRadius: DS.cardRadius, style: .continuous)
                    .fill(LinearGradient(colors: [Forge.placeTop, Forge.placeBottom], startPoint: .top, endPoint: .bottom))
                    .shadow(color: Forge.placeBottom.opacity(0.22), radius: 14, y: 10)
            )
            .accessibilityElement(children: .combine)
        } else {
            VStack(alignment: .leading, spacing: 3) {
                Text("Your \(name)").dsTitle(17).fixedSize(horizontal: false, vertical: true)
                Text("Not in the rankings yet. \(missing)").dsBody(15)
            }
            .dsCard()
            .accessibilityElement(children: .combine)
        }
    }
}

/** Best benchmark score per device model, highest first. */
struct BenchmarkBoardView: View {
    @Binding var platform: LeaderboardPlatform
    @Binding var sameChip: Bool
    @Binding var search: String
    var filtersOpen = false
    /// Rankings' title and switch, scrolling with the list.
    var header = AnyView(EmptyView())
    /// A run's details or a comparison is open (no tab bar over them).
    var onCovering: (Bool) -> Void = { _ in }
    /// Screenshot tests hand the board over; the app loads it.
    var preloaded: [BenchmarkDto]? = nil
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
    @State var picking = false                   // not private: screenshot tests start it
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
                header
                if filtersOpen {
                    RankingsFilterPanel(search: $search, platform: $platform) {
                        if BenchmarkUpload.chipName() != nil {
                            FilterChip(text: "Same chip as mine", on: sameChip) { withAnimation(.easeOut(duration: 0.15)) { sameChip.toggle() } }
                        }
                        Button(picking ? "Cancel comparing" : "Compare two devices") {
                            withAnimation(.easeOut(duration: 0.2)) { if picking { stopComparing() } else { picking = true; picked = [] } }
                        }
                        .buttonStyle(SecondaryButtonStyle(height: 52, fontSize: 16))
                        Button("Reload the rankings") { Task { await load() } }
                            .buttonStyle(QuietButtonStyle(height: 44, fontSize: 16))
                            .disabled(isLoading)
                    }
                    .transition(.opacity)
                }
                if picking {
                    PickingNote(text: picked.first.map { "Now tap the one to compare with \($0.entry.name)." } ?? "Tap two devices to compare them.",
                                count: picked.count) { withAnimation(.easeOut(duration: 0.2)) { stopComparing() } }
                }
                if !unsubmitted.isEmpty { unsubmittedSection }
                if isLoading && entries.isEmpty {
                    ProgressView().tint(DS.mint).padding(40)
                } else if let errorMessage {
                    VStack(spacing: 12) {
                        Text(errorMessage == "Offline" ? "You're offline. The rankings load when you're back online." : errorMessage)
                            .dsBody(16).multilineTextAlignment(.center)
                        Button("Try again") { Task { await load() } }.buttonStyle(SmallButtonStyle())
                    }
                    .padding(30)
                } else if shown.isEmpty {
                    Text(!onPlatform.isEmpty ? (sameChip ? "No other devices with this chip yet." : "No devices match.")
                         : platform == .all ? "No speed tests yet. Be the first." : "No \(platform.name) devices yet.")
                        .dsBody(16).multilineTextAlignment(.center).padding(30)
                } else {
                    content
                }
            }
            .padding(.horizontal, DS.pad).padding(.bottom, DS.tabBarSpace)
            .frame(maxWidth: Forge.columnWidth)
            .frame(maxWidth: .infinity)
        }
        .task(id: networkMonitor.isConnected) { await load() }
        .onChange(of: selected?.id) { _ in onCovering(selected != nil || comparePair != nil) }
        .onChange(of: comparePair != nil) { _ in onCovering(selected != nil || comparePair != nil) }
        // a run submitted from MY RUNS (or this board) can change the board: fetch it again
        .onChange(of: history.records.filter(\.submitted).count) { _ in Task { await load() } }
        .overlay {
            if let e = selected {
                // no challenge from this device's own runs (the ones it submitted)
                let rank = (onPlatform.firstIndex { $0.id == e.id } ?? -1) + 1
                BenchmarkDetailOverlay(entry: e, rank: rank > 0 ? rank : nil, onCompare: {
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
        let mineIdx = onPlatform.firstIndex(where: isMine)
        // a platform other than this device's has no row for it: no card to say it is missing
        if mineIdx != nil || platform == .all || platform.rawValue == LeaderboardService.osPlatform {
            YourRankCard(name: DeviceTitle.shown(myModel).title, rank: mineIdx.map { $0 + 1 }, total: onPlatform.count, unit: "devices")
        }
        BoardCard {
            ForEach(rowsToShow, id: \.1.id) { item in
                if item.gap { BoardGap() }
                let (rank, e) = (item.0, item.1)
                Button {
                    if picking { pick(e, rank: rank) } else { withAnimation(.spring()) { selected = e } }
                } label: {
                    BoardRow(rank: rank, name: e.name, value: DS.points(e.totalScore), mine: isMine(e),
                             pick: picking ? (picked.firstIndex { $0.entry.id == e.id } ?? -1) : nil)
                }
                .buttonStyle(BoardRowPress())
                .accessibilityElement(children: .combine)
                .accessibilityHint(picking ? "Picks it for comparing" : "Shows its details")
            }
        }
        if case .around = slice {
            Button("Show all \(shown.count) devices") { withAnimation(.easeInOut(duration: 0.2)) { showAll = true } }
                .buttonStyle(QuietButtonStyle(height: 48))
        } else if showAll, shown.firstIndex(where: { isMine($0.1) }).map({ $0 >= 6 }) ?? false {
            Button("Show only the top and mine") { withAnimation(.easeInOut(duration: 0.2)) { showAll = false } }
                .buttonStyle(QuietButtonStyle(height: 48))
        }
        BoardFootnote(text: "Each device's best result. Open one to see its tests.")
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
        VStack(alignment: .leading, spacing: 4) {
            Text("Your runs not in the rankings yet").dsTitle(17).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            ForEach(Array(unsubmitted.enumerated()), id: \.element.id) { i, r in
                if i > 0 { RowDivider(inset: 0) }
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(DS.points(r.score)).font(ThermoFont.number(18, weight: .semibold)).foregroundColor(Forge.ink0)
                        Text(r.timestamp.formatted(date: .abbreviated, time: .shortened)).dsBody(14)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if submittingId == r.id {
                        ProgressView().tint(DS.mint).padding(.horizontal, 20)
                    } else if networkMonitor.isConnected {
                        Button("Add") {
                            submittingId = r.id
                            Task {
                                do {
                                    let res = try await BenchmarkUpload.submitAndRemember(r)
                                    // the board reloads on the submit (onChange); a run that answered a challenge adds the duel's headline
                                    submitNote = "Added · \(DS.points(res.score)) points · rank #\(res.rank)"
                                        + (res.duel.map { " · \($0.headline)" } ?? "")
                                } catch { submitNote = error.localizedDescription }
                                submittingId = nil
                            }
                        }
                        .buttonStyle(SmallButtonStyle()).fixedSize()
                    } else {
                        Text("Go online to add it").dsBody(14, color: DS.amber).multilineTextAlignment(.trailing).frame(maxWidth: 110, alignment: .trailing)
                    }
                }
                .frame(minHeight: 60)
            }
            if let submitNote { Text(submitNote).dsBody(15) }
        }
        .dsCard()
    }

    private func load() async {
        if let preloaded { entries = preloaded.sorted { $0.totalScore > $1.totalScore }; return }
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

/** A board row's press: a little grey under it. */
struct BoardRowPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(RoundedRectangle(cornerRadius: DS.tileRadius, style: .continuous).fill(configuration.isPressed ? Forge.inset : .clear))
    }
}

/** While picking runs to compare: an empty ring, or the A / B the run was picked as. */
struct PickMark: View {
    let slot: Int

    var body: some View {
        let color: Color? = slot == 0 ? CompareColor.a : slot == 1 ? CompareColor.b : nil
        ZStack {
            if let color {
                Circle().fill(color)
                Text(slot == 0 ? "A" : "B").font(ThermoFont.fixed(14, weight: .semibold)).foregroundColor(DS.onTeal)
            } else {
                Circle().strokeBorder(DS.hair2, lineWidth: 2)
            }
        }
        .frame(width: 26, height: 26)
        .accessibilityLabel(slot == 0 ? "Picked as A" : slot == 1 ? "Picked as B" : "Not picked")
    }
}
