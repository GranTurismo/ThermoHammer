import SwiftUI

struct EntryWithStability: Identifiable {
    let id: Int
    let entry: HammerDto
    let stability: Double
    let rank: Int
}

/**
 The heat test board (Rankings › Stays fast): every submitted heat test, ranked by how much speed it kept. A row opens the run;
 while two runs are being picked for a comparison, it picks it.
 */
struct LeaderboardView: View {
    @Binding var platform: LeaderboardPlatform
    @Binding var search: String
    var filtersOpen = false
    /// Rankings' title and switch, scrolling with the list.
    var header = AnyView(EmptyView())
    /// A run's details are open (no tab bar over them).
    var onCovering: (Bool) -> Void = { _ in }
    /// Screenshot tests hand the board over; the app loads it.
    var preloaded: [HammerDto]? = nil
    @State private var entries: [HammerDto] = []
    @State private var isLoading = false
    @State private var errorMessage: String? = nil
    @State private var selectedEntry: HammerDto? = nil
    
    // Lazy stamps loading states
    @State private var detailedStamps: [DeviceHammerStamp] = []
    @State private var isStampsLoading = false
    @State private var stampsErrorMessage: String? = nil
    
    @StateObject private var networkMonitor = NetworkMonitor.shared
    @ObservedObject private var pendingStore = PendingResultStore.shared
    @State private var uploadingId: UUID? = nil
    @State private var uploadError: String? = nil
    @State private var failedUploadId: UUID? = nil
    
    // Client-side Filters
    @State private var showOnlyMyDevice = false
    @State private var showOnlyMyOSVersion = false
    @State private var selectedDurationFilter: Int? = nil // nil = All, 0 = 5 Min, 1 = 15 Min, 2 = 30 Min

    @State private var showAll = false

    // Multi-select comparison system
    @State var picking = false                   // these two not private: screenshot tests start it
    @State var selectedCompareRuns: [PendingTestResult] = []
    @State private var showAutoCompareSheet = false
    @State private var comparisonMismatchAlert: String? = nil
    
    /// Ranked within the chosen platform (the other filters below leave the rank as it is).
    var rankedEntries: [EntryWithStability] {
        let mapped = entries.filter { platform.includes($0.os) }.map { entry in
            EntryWithStability(
                id: entry.id,
                entry: entry,
                stability: Double(entry.stabilityPercentage),
                rank: 0
            )
        }
        
        let sorted = mapped.sorted { $0.stability > $1.stability }
        
        return sorted.enumerated().map { index, element in
            EntryWithStability(
                id: element.id,
                entry: element.entry,
                stability: element.stability,
                rank: index + 1
            )
        }
    }
    
    var filteredEntries: [EntryWithStability] {
        let ranked = rankedEntries
        let myDeviceModel = LeaderboardService.shared.getDeviceModelName()
        let myOSVersion = UIDevice.current.systemVersion
        
        return ranked.filter { item in
            let matchesSearch: Bool
            if search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                matchesSearch = true
            } else {
                let query = search.lowercased()
                let modelMatch = item.entry.deviceModel.lowercased().contains(query)
                let vendorMatch = item.entry.deviceManufacturer.lowercased().contains(query)
                let osMatch = item.entry.osVersion.lowercased().contains(query)
                matchesSearch = modelMatch || vendorMatch || osMatch
            }
            
            let matchesDevice = showOnlyMyDevice ? item.entry.deviceModel.caseInsensitiveCompare(myDeviceModel) == .orderedSame : true
            let matchesOS = showOnlyMyOSVersion ? item.entry.osVersion.contains(myOSVersion) : true
            
            let matchesDuration: Bool
            switch selectedDurationFilter {
            case 0: matchesDuration = item.entry.type == 0
            case 1: matchesDuration = item.entry.type == 1
            case 2: matchesDuration = item.entry.type == 2
            default: matchesDuration = true
            }
            
            return matchesSearch && matchesDevice && matchesOS && matchesDuration
        }
    }

    private func toggleCompareRun(_ run: PendingTestResult) {
        if let idx = selectedCompareRuns.firstIndex(where: { ($0.sessionId > 0 && run.sessionId > 0) ? $0.sessionId == run.sessionId : $0.id == run.id }) {
            selectedCompareRuns.remove(at: idx)
        } else {
            if let firstRun = selectedCompareRuns.first {
                let firstTT = firstRun.testThreadingType ?? 1
                let nextTT = run.testThreadingType ?? 1
                if firstTT != nextTT {
                    let modeA = firstTT == 0 ? "a one-thread run" : "an all-core run"
                    let modeB = nextTT == 0 ? "a one-thread run" : "an all-core run"
                    comparisonMismatchAlert = "This is \(modeB) and the first is \(modeA). Pick two runs of the same kind."
                    return
                }
            }
            selectedCompareRuns.append(run)
            if selectedCompareRuns.count >= 2 {
                selectedCompareRuns = Array(selectedCompareRuns.prefix(2))
                showAutoCompareSheet = true
            }
        }
    }
    
    private var comparing: Bool { picking || !selectedCompareRuns.isEmpty }
    private func stopComparing() { withAnimation(.easeOut(duration: 0.2)) { picking = false; selectedCompareRuns.removeAll() } }

    var body: some View {
        mainContentView
            .overlay(alignment: .bottom) { if !selectedCompareRuns.isEmpty { compareBar } }
            .overlay {
                if let entry = selectedEntry {
                    HeatRunDetail(entry: entry, rank: rankedEntries.first { $0.entry.id == entry.id }?.rank, card: stressCard(entry, detailedStamps),
                                  stamps: detailedStamps, loading: isStampsLoading, error: stampsErrorMessage,
                                  onReload: { loadStamps(entry.id) },
                                  onCompare: {
                                      closeDetail()
                                      picking = true
                                      toggleCompareRun(entry.toPendingTestResult(stampsList: detailedStamps))
                                  },
                                  onClose: closeDetail)
                        .transition(.opacity)
                }
            }
            .onChange(of: selectedEntry?.id) { id in onCovering(id != nil) }
            .sheet(isPresented: $showAutoCompareSheet, onDismiss: { picking = false; selectedCompareRuns.removeAll() }) {
                if selectedCompareRuns.count >= 2 {
                    ComparisonView(preselectedRunA: selectedCompareRuns[0], preselectedRunB: selectedCompareRuns[1])
                }
            }
            .alert(item: Binding<AlertItem?>(
                get: { comparisonMismatchAlert != nil ? AlertItem(message: comparisonMismatchAlert!) : nil },
                set: { _ in comparisonMismatchAlert = nil }
            )) { alert in
                Alert(title: Text("Different kinds of run"), message: Text(alert.message), dismissButton: .default(Text("OK")))
            }
            .onAppear {
                Task { await loadData() }
            }
    }

    struct AlertItem: Identifiable {
        let id = UUID()
        let message: String
    }

    /// The runs picked for comparing, over the tab bar: how many, what to pick next, and Clear.
    private var compareBar: some View {
        let oneThread = (selectedCompareRuns.first?.testThreadingType ?? 1) == 0
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text("\(selectedCompareRuns.count) of 2 picked · \(oneThread ? "one core" : "all cores")").font(ThermoFont.display(16, weight: .semibold))
                Text(selectedCompareRuns.count == 1 ? "Pick one more \(oneThread ? "one-core" : "all-core") run" : "Tap to compare them").font(ThermoFont.body(15))
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            Button { stopComparing() } label: {
                Text("Clear").font(ThermoFont.display(15, weight: .semibold)).fixedSize()
                    .padding(.horizontal, 18).frame(minHeight: 44).background(Capsule().fill(Forge.ink0.opacity(0.22)))
            }
            .buttonStyle(.plain)
        }
        .foregroundColor(DS.onTeal)
        .padding(.leading, 22).padding(.trailing, 10).padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 32, style: .continuous).fill(DS.teal).shadow(color: Forge.ink0.opacity(0.18), radius: 14, y: 8))
        .frame(maxWidth: 460)
        .padding(.horizontal, DS.pad).padding(.bottom, DS.tabBarSpace)
        .contentShape(Rectangle())
        .onTapGesture { if selectedCompareRuns.count >= 2 { showAutoCompareSheet = true } }
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private var plain: Bool {      // nothing narrows the list
        search.trimmingCharacters(in: .whitespaces).isEmpty && !showOnlyMyDevice && !showOnlyMyOSVersion && selectedDurationFilter == nil
    }

    /// This device far down the full list: the top five, "···", its best run and that one's neighbours.
    private var skipsTo: Int? {
        guard !showAll, !comparing, plain, let i = filteredEntries.firstIndex(where: isMine), i >= 6 else { return nil }
        return i
    }

    private var rowsToShow: [(item: EntryWithStability, gap: Bool)] {
        let all = filteredEntries
        guard let i = skipsTo else { return all.map { ($0, false) } }
        let from = max(5, i - 1), to = min(all.count - 1, i + 1)
        return all.prefix(5).map { ($0, false) } + (from...to).map { (all[$0], $0 == from && from > 5) }
    }

    /// Which side a board run was picked as while comparing: 0 A, 1 B, −1 not picked.
    private func pickSlot(_ item: EntryWithStability) -> Int { selectedCompareRuns.firstIndex { $0.sessionId == item.entry.id } ?? -1 }

    // Main scroll list
    private var mainContentView: some View {
        ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(spacing: 14) {
                header
                if filtersOpen {
                    RankingsFilterPanel(search: $search, platform: $platform) {
                        WrapLayout {
                            FilterChip(text: "My model", on: showOnlyMyDevice) { showOnlyMyDevice.toggle() }
                            FilterChip(text: "My OS version", on: showOnlyMyOSVersion) { showOnlyMyOSVersion.toggle() }
                            ForEach([(0, "5 min"), (1, "15 min"), (2, "30 min")], id: \.0) { type, label in
                                FilterChip(text: label, on: selectedDurationFilter == type) {
                                    selectedDurationFilter = selectedDurationFilter == type ? nil : type
                                }
                            }
                        }
                        Button(comparing ? "Cancel comparing" : "Compare two heat tests") {
                            if comparing { stopComparing() } else { withAnimation(.easeOut(duration: 0.2)) { picking = true } }
                        }
                        .buttonStyle(SecondaryButtonStyle(height: 52, fontSize: 16))
                        Button("Reload the rankings") { Task { await loadData() } }
                            .buttonStyle(QuietButtonStyle(height: 44, fontSize: 16))
                            .disabled(isLoading)
                    }
                    .transition(.opacity)
                }

                if picking && selectedCompareRuns.isEmpty {
                    PickingNote(text: "Tap two heat tests to compare them.", count: 0, onCancel: stopComparing)
                }

                pendingSection

                if isLoading && entries.isEmpty {
                    VStack(spacing: 12) {
                        ProgressView().tint(DS.mint)
                        Text("Loading the rankings…").dsBody(15)
                    }
                    .padding(40)
                } else if let msg = errorMessage {
                    VStack(spacing: 12) {
                        IconCircle(systemName: "wifi.exclamationmark", color: DS.amber, size: 56)
                        Text("Couldn't load the rankings").dsTitle(18)
                        Text(msg).dsBody(15).multilineTextAlignment(.center)
                        Button("Try again") { Task { await loadData() } }.buttonStyle(SmallButtonStyle())
                    }
                    .padding(30)
                } else {
                    board
                }
            }
            .padding(.horizontal, DS.pad)
            .padding(.bottom, DS.tabBarSpace + (selectedCompareRuns.isEmpty ? 0 : 84))
            .frame(maxWidth: Forge.columnWidth)
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder private var board: some View {
        let ranked = rankedEntries
        let mineIdx = ranked.firstIndex(where: { isMine($0) })
        if !ranked.isEmpty, mineIdx != nil || platform == .all || platform.rawValue == LeaderboardService.osPlatform {
            YourRankCard(name: DeviceTitle.shown(LeaderboardService.shared.getDeviceModelName()).title,
                         rank: mineIdx.map { ranked[$0].rank }, total: ranked.count, unit: "heat tests",
                         missing: "Finish a heat test to add it.")
        }

        if filteredEntries.isEmpty {
            Text(rankedEntries.isEmpty && platform != .all ? "No \(platform.name) heat tests yet." : "No heat tests match.")
                .dsBody(16)
                .padding(30)
        } else {
            BoardCard {
                ForEach(rowsToShow, id: \.item.id) { row in
                    if row.gap { BoardGap() }
                    let item = row.item
                    Button {
                        if comparing { toggleCompareRun(item.entry.toPendingTestResult()) } else { open(item.entry) }
                    } label: {
                        BoardRow(rank: item.rank, name: item.entry.name, note: "\(item.entry.minutes) min",
                                 value: "\(Int(item.stability.rounded()))%", mine: isMine(item), pick: comparing ? pickSlot(item) : nil)
                    }
                    .buttonStyle(BoardRowPress())
                    .accessibilityElement(children: .combine)
                    .accessibilityHint(comparing ? "Picks it for comparing" : "Shows its details")
                }
            }
            if skipsTo != nil {
                Button("Show all \(filteredEntries.count) heat tests") { withAnimation(.easeInOut(duration: 0.2)) { showAll = true } }
                    .buttonStyle(QuietButtonStyle(height: 48))
            } else if showAll, plain, filteredEntries.firstIndex(where: isMine).map({ $0 >= 6 }) ?? false {
                Button("Show only the top and mine") { withAnimation(.easeInOut(duration: 0.2)) { showAll = false } }
                    .buttonStyle(QuietButtonStyle(height: 48))
            }
        }
        BoardFootnote(text: "Every heat test sent in, steadiest first. Open one to see its speed over time.")
    }

    private func open(_ entry: HammerDto) {
        detailedStamps = []
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { selectedEntry = entry }
        loadStamps(entry.id)
    }

    private func isMine(_ item: EntryWithStability) -> Bool {
        item.entry.deviceModel.caseInsensitiveCompare(LeaderboardService.shared.getDeviceModelName()) == .orderedSame
    }

    private func loadData() async {
        if let preloaded { entries = preloaded; return }
        isLoading = true
        errorMessage = nil
        do {
            let items = try await LeaderboardService.shared.fetchLeaderboard()
            await MainActor.run {
                self.entries = items
                self.isLoading = false
            }
        } catch {
            await MainActor.run {
                self.errorMessage = error.localizedDescription
                self.isLoading = false
            }
        }
    }

    private func submitPendingRun(_ pending: PendingTestResult) {
        uploadingId = pending.id
        uploadError = nil
        Task {
            do {
                let session = try await LeaderboardService.shared.createSession()
                let hmacHash = ThermoHasher.computeHash(
                    encryptionKey: session.encryptionKey,
                    stamps: pending.stamps
                )
                // v2 metadata hash — matches Android metaCanonical byte-for-byte
                let metaCanonical = "v2|\(pending.testDurationType)|\(pending.testThreadingType ?? 1)|\(pending.deviceManufacturer)|\(pending.deviceModel)|\(pending.osVersion)|\(pending.baselineScore ?? 0)|\(String(format: "%.4f", pending.deliveredCapacity ?? 0))|\(pending.validityFlags ?? 0)"
                let hashV2 = ThermoHasher.computeHashV2(
                    encryptionKey: session.encryptionKey,
                    metaCanonical: metaCanonical,
                    stamps: pending.stamps
                )
                let payload = HammerPayload(
                    stamps: pending.stamps,
                    type: pending.testDurationType,
                    testThreadingType: pending.testThreadingType ?? 1,
                    deviceManufacturer: pending.deviceManufacturer,
                    deviceModel: pending.deviceModel,
                    os: LeaderboardService.osPlatform,
                    osVersion: pending.osVersion,
                    sessionId: session.id,
                    hash: hmacHash,
                    schemaVersion: pending.baselineScore != nil ? 2 : nil,
                    baselineScore: pending.baselineScore,
                    deliveredCapacity: pending.deliveredCapacity,
                    sustainedRatio: pending.sustainedRatio,
                    throttleOnsetSec: pending.throttleOnsetSec,
                    confidence: pending.confidence,
                    validityFlags: pending.validityFlags,
                    socModel: pending.socModel,
                    clusterTopology: pending.clusterTopology,
                    governor: nil,
                    hashV2: pending.baselineScore != nil ? hashV2 : nil,
                    osBuild: pending.osBuild,   // what was recorded at test time, never today's build
                    specs: pending.specs        // likewise: what the device was made of when the run was made
                )
                let runId = try await LeaderboardService.shared.submitScore(payload: payload)
                await MainActor.run {
                    PendingResultStore.shared.deleteResult(id: pending.id)
                    // the pending run and its local history entry share an id: link the history to the leaderboard
                    if let runId { RunHistoryStore.shared.setServerId(pending.id, runId) }
                    uploadingId = nil
                }
            } catch {
                await MainActor.run {
                    uploadError = error.localizedDescription
                    uploadingId = nil
                }
            }
        }
    }
    
    private func closeDetail() {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.9)) { selectedEntry = nil }
    }

    private func loadStamps(_ entryId: Int) {
        stampsErrorMessage = nil
        isStampsLoading = true
        Task {
            do {
                let fetchedStamps = try await LeaderboardService.shared.fetchStamps(for: entryId)
                await MainActor.run {
                    detailedStamps = fetchedStamps
                    isStampsLoading = false
                }
            } catch {
                await MainActor.run {
                    stampsErrorMessage = error.localizedDescription
                    isStampsLoading = false
                }
            }
        }
    }

    /// A leaderboard run as its share card and presentation show it: the curve from its stamps, as % of the median
    /// of its first five seconds (the server keeps no baseline). The board only lists runs that passed its checks.
    private func stressCard(_ entry: HammerDto, _ stamps: [DeviceHammerStamp]) -> StressCard {
        let ms = stamps.map(\.elapsedMs)
        let pct = StressCurve.fromScores(elapsedMs: ms, scores: stamps.map(\.score))
        let onset: Int? = {
            switch StressSlowdown.first(elapsedMs: ms, speed: stamps.map { Double($0.score) }) {
            case .at(let s)?: return s
            case .never?: return nil
            case nil: return StressCurve.onsetSec(elapsedMs: ms, percent: pct)
            }
        }()
        return StressCard(device: entry.name, os: LeaderboardService.osLabel(entry.os, entry.osVersion), date: entry.date,
                          chip: entry.socModel, capacity: entry.stabilityPercentage, minutes: entry.minutes, load: entry.loadLabel,
                          threads: (entry.testThreadingType ?? 1) == 0 ? "1 THREAD" : "MULTI THREAD",
                          curve: StressCurve.downsample(pct), durationS: Double(ms.last ?? 0) / 1000,
                          onsetSec: onset, verified: true, serverId: entry.id, mine: false)
    }

    /// This device's heat tests that aren't on the board yet: compare, send or delete each.
    @ViewBuilder
    private var pendingSection: some View {
        if !pendingStore.results.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Your heat tests not in the rankings yet").dsTitle(17).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
                    .accessibilityAddTraits(.isHeader)
                ForEach(pendingStore.results) { pending in
                    pendingRow(pending)
                }
                if let uploadError {
                    Text(uploadError).dsBody(15, color: DS.emberText).padding(.horizontal, 4)
                }
            }
        }
    }

    private func pendingRow(_ pending: PendingTestResult) -> some View {
        let isSelected = selectedCompareRuns.contains(where: { $0.id == pending.id })
        let kind = (pending.testThreadingType ?? 1) == 0 ? "one core" : "all cores"
        let verified = ValidityFlag.submittable(pending.validityFlags ?? 0)
        let date = Date(timeIntervalSince1970: pending.timestamp).formatted(.dateTime.day().month(.abbreviated))
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(StressRunFacts(pending, appleHeat: false).name).dsTitle(17).fixedSize(horizontal: false, vertical: true)
                    Text("\(durationName(for: pending.testDurationType)) · \(kind) · \(date)").dsBody(15)
                    Text("\(Int(pending.finalStability.rounded()))% of its speed").dsBody(15, color: Forge.ink0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Button(action: { toggleCompareRun(pending) }) {
                    Image(systemName: isSelected ? "checkmark" : "square.on.square")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(isSelected ? DS.onTeal : Forge.ink1)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(isSelected ? DS.teal : Forge.interact))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isSelected ? "Picked for comparing" : "Compare this run")
            }
            WrapLayout(spacing: 12, lineSpacing: 8) {
                if !verified {
                    Text("Not verified, so it can't be ranked").dsBody(15, color: DS.amber).frame(minHeight: 44)
                } else if uploadingId == pending.id {
                    HStack(spacing: 8) { ProgressView().tint(DS.mint); Text("Sending…").dsBody(15) }.frame(minHeight: 44)
                } else if networkMonitor.isConnected {
                    Button("Send to rankings") { submitPendingRun(pending) }.buttonStyle(SmallButtonStyle())
                } else {
                    Text("Send it when you're online").dsBody(15).frame(minHeight: 44)
                }
                Button { PendingResultStore.shared.deleteResult(id: pending.id) } label: {
                    Text("Delete").dsTitle(15, color: DS.emberText).padding(.horizontal, 6).frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .dsCard(padding: 16, radius: DS.tileRadius)
    }

    private func durationName(for type: Int) -> String {
        switch type {
        case 1: return "15 min"
        case 2: return "30 min"
        default: return "5 min"
        }
    }
}

/** One heat test from the board, opened: how much speed it kept, its curve, its numbers, then compare, share, present and export. */
struct HeatRunDetail: View {
    let entry: HammerDto
    let rank: Int?
    let card: StressCard
    let stamps: [DeviceHammerStamp]
    var loading = false
    var error: String? = nil
    var onReload: () -> Void = {}
    let onCompare: () -> Void
    let onClose: () -> Void

    private var kind: String { (entry.testThreadingType ?? 1) == 0 ? "one core" : "all cores" }
    private var kept: Int { Int(entry.stabilityPercentage.rounded()) }

    var body: some View {
        KitScreen(title: entry.name, closes: true, onClose: onClose) {
            ButtonPair {
                AnchoredButton(action: {
                    ShareService.shareCSV(CsvExport.leaderboardStress(stamps),
                                          name: ShareLinks.csvFileName(stress: true, device: entry.name, date: entry.date ?? Date()), from: $0)
                }) { Text("Export CSV") }
                    .buttonStyle(SecondaryButtonStyle(height: 60, fills: true))
            } second: {
                AnchoredButton(action: { ShareService.share(.stress(card), from: $0) }) { Text("Share") }
                    .buttonStyle(PrimaryButtonStyle(fills: true))
            }
            .disabled(stamps.isEmpty)
        } content: {
            VStack(alignment: .leading, spacing: 6) {
                Eyebrow([rank.map { "#\($0) in the rankings" }, "\(entry.minutes) min", kind].compactMap { $0 }.joined(separator: " · "))
                ScreenTitle("Keeps \(kept)% of its speed after \(entry.minutes) minutes", size: 28)
                Text([entry.socModel, LeaderboardService.osLabel(entry.os, entry.osVersion), entry.date?.formatted(date: .abbreviated, time: .omitted)]
                        .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")).dsBody(15)
            }
            .padding(.horizontal, 4)
            if loading {
                VStack(spacing: 12) {
                    ProgressView().tint(DS.mint)
                    Text("Loading the run's seconds…").dsBody(15)
                }
                .frame(maxWidth: .infinity, minHeight: 240)
            } else if let error {
                VStack(spacing: 12) {
                    IconCircle(systemName: "exclamationmark", color: DS.amber, size: 56)
                    Text("Couldn't load this run's seconds").dsTitle(17)
                    Text(error).dsBody(15).multilineTextAlignment(.center)
                    Button("Try again", action: onReload).buttonStyle(SmallButtonStyle())
                }
                .frame(maxWidth: .infinity, minHeight: 240)
            } else {
                numbers
            }
            VStack(spacing: 0) {
                ListRow(symbol: "square.on.square", color: Forge.ink1, title: "Compare", sub: "Pick another heat test to put next to it", action: onCompare)
                RowDivider()
                ListRow(symbol: "play.rectangle", color: Forge.ink1, title: "Present", sub: "Full screen, for a camera or a reviewer") {
                    AppOverlays.shared.present = .stress(card)
                }
                .disabled(stamps.isEmpty)
                .opacity(stamps.isEmpty ? 0.5 : 1)
            }
            .clipShape(RoundedRectangle(cornerRadius: DS.cardRadius, style: .continuous))
            .softCard()
        }
    }

    @ViewBuilder private var numbers: some View {
        let ms = stamps.map(\.elapsedMs)
        let pct = StressCurve.fromScores(elapsedMs: ms, scores: stamps.map(\.score))
        let recorded = (ms.last ?? 0) / 1000
        let span = Double(max(entry.minutes * 60, recorded))
        // heat levels are Apple's 0…3 only on runs from iPhones, iPads and Macs
        let appleHeat = entry.os == 1 || entry.os == 3
        let heat: [(t: Double, level: Int)] = appleHeat ? stamps.map { (Double($0.elapsedMs) / 1000, $0.thermalState) } : []
        let hasHeat = heat.contains { $0.level > 0 }
        VStack(alignment: .leading, spacing: 12) {
            WrapLayout(spacing: 12, lineSpacing: 2) {
                Text("Speed over time").dsTitle(17).accessibilityAddTraits(.isHeader)
                Text("Higher is better").dsBody(15)
            }
            SpeedChart(series: [SpeedSeries.of(elapsedMs: ms, percent: pct, color: DS.mint)], durationS: span, heat: heat, markerSec: card.onsetSec)
                .frame(height: 200)
                .accessibilityElement()
                .accessibilityLabel("Speed over the run: kept \(kept)% of its start speed")
            if hasHeat {
                WrapLayout(spacing: 16, lineSpacing: 6) {
                    LegendItem(color: DS.mint, label: "Speed")
                    LegendItem(color: DS.ember, label: "Heat level", dashed: true)
                }
            }
            if !ms.isEmpty, recorded < entry.minutes * 54 {
                Text("Only the first \(StressCurve.mmss(recorded)) of this \(entry.minutes)-minute run was recorded.").dsBody(14)
            }
        }
        .dsCard()
        TileRow {
            StatTile(label: "Stays at", value: "\(kept)%")
            StatTile(label: "Slows from", value: stamps.isEmpty ? "—" : card.onsetSec.map(StressCurve.mmss) ?? "Never",
                     color: card.onsetSec == nil ? DS.teal : DS.emberText)
            if appleHeat, let hot = stamps.map(\.thermalState).max() {
                StatTile(label: "Hottest", value: HeatLevel.word(hot), color: HeatLevel.color(hot))
            }
        }
        if let fast = pct.max(), let slow = pct.min() {
            VStack(spacing: 0) {
                FactRow(label: "Fastest second", value: "\(Int(fast.rounded()))% of the start", minHeight: 44)
                RowDivider(inset: 0)
                FactRow(label: "Slowest second", value: "\(Int(slow.rounded()))% of the start", minHeight: 44)
                RowDivider(inset: 0)
                FactRow(label: "Samples", value: "\(stamps.count), one a second", minHeight: 44)
            }
            .padding(.vertical, -8)
            .dsCard()
        }
    }
}
