import SwiftUI

struct EntryWithStability: Identifiable {
    let id: Int
    let entry: HammerDto
    let stability: Double
    let rank: Int
}

struct LeaderboardView: View {
    let platform: LeaderboardPlatform
    @State private var entries: [HammerDto] = []
    @State private var isLoading = false
    @State private var errorMessage: String? = nil
    @State private var selectedEntry: HammerDto? = nil
    @State private var searchText = ""
    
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

    // Multi-select comparison system
    @State private var selectedCompareRuns: [PendingTestResult] = []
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
            if searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                matchesSearch = true
            } else {
                let query = searchText.lowercased()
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
    
    var body: some View {
        ZStack {
            Forge.bg.ignoresSafeArea()
            
            VStack(spacing: 0) {
                // Header Bar
                headerView
                
                // Main Content Body
                if isLoading {
                    loadingView
                } else if let msg = errorMessage {
                    errorView(msg: msg)
                } else {
                    mainContentView
                }
            }

            // the runs chosen for comparing, at the bottom
            if !selectedCompareRuns.isEmpty {
                let kind = (selectedCompareRuns.first?.testThreadingType ?? 1) == 0 ? "one-thread" : "all-core"
                VStack {
                    Spacer()
                    HStack(spacing: 12) {
                        IconCircle(systemName: "scalemass", color: DS.teal, size: 34)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(selectedCompareRuns.count) of 2 runs chosen")
                                .font(ThermoFont.display(15, weight: .bold)).foregroundColor(Forge.ink0)
                            Text(selectedCompareRuns.count == 1 ? "Pick one more \(kind) run" : "Tap to compare them")
                                .font(ThermoFont.display(13)).foregroundColor(Forge.ink1)
                        }
                        Spacer()
                        Button("Clear") { selectedCompareRuns.removeAll() }
                            .buttonStyle(SecondaryButtonStyle(height: 36, radius: 10, fontSize: 13)).frame(width: 76)
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 18).fill(Forge.raised))
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(DS.teal.opacity(0.5), lineWidth: 1))
                    .shadow(color: .black.opacity(0.5), radius: 12)
                    .padding(16)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if selectedCompareRuns.count >= 2 {
                            showAutoCompareSheet = true
                        }
                    }
                }
            }
            
            // Detail Modal Popup
            if let entry = selectedEntry {
                detailSheet(entry: entry)
            }
        }
        .sheet(isPresented: $showAutoCompareSheet, onDismiss: { selectedCompareRuns.removeAll() }) {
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
    
    // Header section view
    private var headerView: some View {
        HStack(spacing: 8) {
            Text("Tap the scales on two runs to compare them.")
                .font(ThermoFont.display(13)).foregroundColor(Forge.ink1)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            IconButton(systemName: "arrow.clockwise", label: "Reload") { Task { await loadData() } }
        }
        .padding(.horizontal, DS.pad)
        .padding(.top, 4)
        .padding(.bottom, 8)
    }
    
    private var loadingView: some View {
        VStack(spacing: 12) {
            Spacer()
            ProgressView().tint(DS.teal)
            Text("Loading the rankings…").dsBody(14)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
    
    private func errorView(msg: String) -> some View {
        VStack(spacing: 12) {
            Spacer()
            IconCircle(systemName: "wifi.exclamationmark", color: DS.amber, size: 48)
            Text("Couldn't load the rankings").font(ThermoFont.display(18, weight: .bold)).foregroundColor(Forge.ink0)
            Text(msg).dsBody(13, color: Forge.ink2).multilineTextAlignment(.center).padding(.horizontal, 32)
            Button("Try again") { Task { await loadData() } }
                .buttonStyle(SecondaryButtonStyle(height: 44, radius: 12, fontSize: 15)).frame(width: 160)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
    
    // Main scroll list
    private var mainContentView: some View {
        VStack(spacing: 12) {
            // Search field
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(Forge.ink2)
                    .font(.system(size: 14))
                
                TextField("", text: $searchText, prompt: Text("Search model, maker or OS").foregroundColor(Forge.ink2))
                    .font(ThermoFont.display(15))
                    .foregroundColor(Forge.ink0)
                    .disableAutocorrection(true)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(RoundedRectangle(cornerRadius: 14).fill(Forge.surface))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(DS.hair, lineWidth: 1))
            .padding(.horizontal, DS.pad)
            
            // Client-Side Filters Scroll Row
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    let myDeviceModel = LeaderboardService.shared.getDeviceModelName()
                    let myOSVersion = UIDevice.current.systemVersion
                    
                    customFilterChip(selected: showOnlyMyDevice, label: "My model: \(myDeviceModel)") {
                        showOnlyMyDevice.toggle()
                    }
                    
                    customFilterChip(selected: showOnlyMyOSVersion, label: "My OS version: \(myOSVersion)") {
                        showOnlyMyOSVersion.toggle()
                    }
                    
                    customFilterChip(
                        selected: selectedDurationFilter != nil,
                        label: {
                            switch selectedDurationFilter {
                            case 0: return "5 min runs"
                            case 1: return "15 min runs"
                            case 2: return "30 min runs"
                            default: return "Any duration"
                            }
                        }()
                    ) {
                        selectedDurationFilter = {
                            switch selectedDurationFilter {
                            case .none: return 0
                            case 0: return 1
                            case 1: return 2
                            default: return nil
                            }
                        }()
                    }
                }
                .padding(.horizontal, DS.pad)
            }
            .padding(.bottom, 4)
            
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 10) {
                    pendingSection
                    
                    HStack {
                        Eyebrow("Online rankings")
                        Spacer()
                    }
                    .padding(.vertical, 4)
                    
                    if filteredEntries.isEmpty {
                        VStack(spacing: 10) {
                            Text(rankedEntries.isEmpty && platform != .all ? "No \(platform.name) runs yet." : "No runs match.")
                                .font(ThermoFont.display(14))
                                .foregroundColor(Forge.ink1)
                                .padding(.top, 40)
                        }
                    } else {
                        ForEach(filteredEntries) { entryWithStability in
                            leaderboardRow(entryWithStability)
                        }
                    }
                }
                .padding(.horizontal, DS.pad)
                .padding(.bottom, 24)
            }
        }
    }
    
    // Row Item View
    private func leaderboardRow(_ item: EntryWithStability) -> some View {
        let itemRun = item.entry.toPendingTestResult()
        let isSelected = selectedCompareRuns.contains(where: { ($0.sessionId > 0 && itemRun.sessionId > 0) ? $0.sessionId == itemRun.sessionId : $0.id == itemRun.id })
        let threadText = (item.entry.testThreadingType ?? 1) == 0 ? "1 THREAD" : "MULTI"
        
        return HStack(spacing: 10) {
            // Compare button toggle (ICON ONLY, NO TEXT)
            Button(action: { toggleCompareRun(itemRun) }) {
                Image(systemName: isSelected ? "checkmark" : "scalemass")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(isSelected ? Forge.bg : DS.teal)
                    .frame(width: 40, height: 40)
                    .background(RoundedRectangle(cornerRadius: 10).fill(isSelected ? DS.teal : Color.clear))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(isSelected ? DS.teal : DS.hair2, lineWidth: 1))
            }
            .buttonStyle(PlainButtonStyle())
            .accessibilityLabel(isSelected ? "Selected for comparing" : "Compare this run")

            Button(action: {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                    selectedEntry = item.entry
                }
                detailedStamps = []
                loadStamps(item.entry.id)
            }) {
                HStack(spacing: 10) {
                    Text("\(item.rank)")
                        .font(ThermoFont.mono(13, weight: .bold))
                        .foregroundColor(item.rank <= 3 ? Forge.ink0 : Forge.ink2)
                        .frame(width: 28, alignment: .leading)
                    
                    // Device info & Thread Badge
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text("\(item.entry.deviceManufacturer) \(item.entry.deviceModel)")
                                .font(ThermoFont.display(15, weight: .bold))
                                .foregroundColor(Forge.ink0)
                                .lineLimit(1)
                            if item.entry.deviceModel.caseInsensitiveCompare(LeaderboardService.shared.getDeviceModelName()) == .orderedSame {
                                Text("YOU").font(ThermoFont.mono(10, weight: .bold)).foregroundColor(DS.teal)
                            }
                        }
                        
                        HStack(spacing: 4) {
                            Text(LeaderboardService.osLabel(item.entry.os, item.entry.osVersion))
                                .font(ThermoFont.mono(11))
                                .foregroundColor(Forge.ink2)
                            Text("·")
                                .font(ThermoFont.mono(11))
                                .foregroundColor(Forge.ink2)
                            Text(threadText == "MULTI" ? "all cores" : "1 thread")
                                .font(ThermoFont.mono(11))
                                .foregroundColor(Forge.ink2)
                        }
                    }
                    
                    Spacer()
                    
                    // Stability score
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(String(format: "%.1f%%", item.stability))
                            .font(ThermoFont.mono(15, weight: .bold))
                            .foregroundColor(Forge.ink0)
                        Text("kept")
                            .font(ThermoFont.mono(11))
                            .foregroundColor(Forge.ink2)
                    }
                }
            }
            .buttonStyle(PlainButtonStyle())
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .frame(minHeight: 52)
        .background(RoundedRectangle(cornerRadius: 14).fill(isMine(item) ? DS.teal.opacity(0.08) : Forge.surface))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(isSelected ? Forge.phaseMeasured : isMine(item) ? DS.teal.opacity(0.45) : DS.hair, lineWidth: 1)
        )
    }

    private func isMine(_ item: EntryWithStability) -> Bool {
        item.entry.deviceModel.caseInsensitiveCompare(LeaderboardService.shared.getDeviceModelName()) == .orderedSame
    }

    private func loadData() async {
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

    /// One board run over the board: its curve, its numbers, compare, share, present and export.
    private func detailSheet(entry: HammerDto) -> some View {
        ZStack {
            Color.black.opacity(0.7).ignoresSafeArea().onTapGesture { closeDetail() }
            VStack(spacing: 0) {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(entry.name).font(ThermoFont.display(22, weight: .bold)).foregroundColor(Forge.ink0)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        Text([LeaderboardService.osLabel(entry.os, entry.osVersion), "\(entry.minutes) min",
                              (entry.testThreadingType ?? 1) == 0 ? "one thread" : "all cores"].joined(separator: " · "))
                            .font(ThermoFont.mono(12)).foregroundColor(Forge.ink1)
                    }
                    Spacer()
                    IconButton(systemName: "xmark", label: "Close") { closeDetail() }
                }
                .padding(20)
                ScrollView(.vertical, showsIndicators: false) {
                    Group {
                        if isStampsLoading {
                            HStack(spacing: 10) {
                                ProgressView().tint(DS.teal)
                                Text("Loading the run's samples…").dsBody(14)
                            }
                            .frame(maxWidth: .infinity, minHeight: 280)
                        } else if let errorMsg = stampsErrorMessage {
                            VStack(spacing: 12) {
                                IconCircle(systemName: "exclamationmark.triangle", color: DS.amber, size: 44)
                                Text("Couldn't load this run's samples").font(ThermoFont.display(16, weight: .bold)).foregroundColor(Forge.ink0)
                                Text(errorMsg).dsBody(13, color: Forge.ink2).multilineTextAlignment(.center)
                                Button("Try again") { loadStamps(entry.id) }
                                    .buttonStyle(SecondaryButtonStyle(height: 44, radius: 12, fontSize: 15)).frame(width: 160)
                            }
                            .frame(maxWidth: .infinity, minHeight: 280)
                        } else {
                            stampsDetailCard(entry: entry, stamps: detailedStamps)
                        }
                    }
                    .padding(.horizontal, 20).padding(.bottom, 20)
                }
            }
            .frame(maxWidth: 560)
            .background(RoundedRectangle(cornerRadius: 24).fill(Forge.raised))
            .overlay(RoundedRectangle(cornerRadius: 24).stroke(DS.hair, lineWidth: 1))
            .padding(.horizontal, 12).padding(.vertical, 24)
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

    private func stampsDetailCard(entry: HammerDto, stamps: [DeviceHammerStamp]) -> some View {
        let card = stressCard(entry, stamps)
        let ms = stamps.map(\.elapsedMs)
        let pct = StressCurve.fromScores(elapsedMs: ms, scores: stamps.map(\.score))
        let recorded = (ms.last ?? 0) / 1000
        let span = Double(max(entry.minutes * 60, recorded))
        // heat levels are Apple's 0…3 only on runs from iPhones, iPads and Macs
        let appleHeat = entry.os == 1 || entry.os == 3
        let heat: [(t: Double, level: Int)] = appleHeat ? stamps.map { (Double($0.elapsedMs) / 1000, $0.thermalState) } : []

        return VStack(alignment: .leading, spacing: 16) {
            Text(card.headline).font(ThermoFont.display(20, weight: .bold)).foregroundColor(Forge.ink0)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 10) {
                SpeedChart(series: [SpeedSeries.of(elapsedMs: ms, percent: pct, color: DS.teal)], durationS: span,
                           heat: heat, markerSec: card.onsetSec)
                    .frame(height: 200)
                    .accessibilityElement()
                    .accessibilityLabel("Speed over the run: kept \(entry.stabilityPercentage)% of its start speed")
                HStack(spacing: 14) {
                    LegendItem(color: DS.teal, label: "speed vs start")
                    if heat.contains(where: { $0.level > 0 }) { LegendItem(color: DS.ember, label: "heat", dashed: true) }
                    Spacer(minLength: 0)
                }
                if !ms.isEmpty, recorded < entry.minutes * 54 {
                    Text("Only the first \(StressCurve.mmss(recorded)) of this \(entry.minutes)-minute run was recorded.")
                        .dsBody(12, color: Forge.ink2)
                }
            }
            .dsCard(padding: 14, fill: Forge.surface)
            HStack(spacing: 10) {
                StatTile(label: "Stability", value: "\(entry.stabilityPercentage)%", sub: "average ÷ start speed", valueSize: 22)
                StatTile(label: "First slowdown", value: stamps.isEmpty ? "—" : card.slowdownText,
                         color: card.onsetSec == nil ? DS.teal : DS.amber, valueSize: 22)
            }
            HStack(spacing: 10) {
                if appleHeat, let hot = stamps.map(\.thermalState).max() {
                    StatTile(label: "Hottest", value: HeatLevel.word(hot), color: HeatLevel.color(hot), valueSize: 22)
                }
                StatTile(label: "Samples", value: "\(stamps.count)", sub: "one a second", valueSize: 22)
            }
            Button {
                toggleCompareRun(entry.toPendingTestResult(stampsList: stamps))
            } label: { Label("Add to compare", systemImage: "scalemass") }
                .buttonStyle(SecondaryButtonStyle(height: 48, color: DS.teal, radius: 14, fontSize: 15))
            HStack(spacing: 8) {
                AnchoredButton(action: { ShareService.share(.stress(card), from: $0) }) { actionTile("Share", "square.and.arrow.up") }
                Button { AppOverlays.shared.present = .stress(card) } label: { actionTile("Present", "play.rectangle") }
                AnchoredButton(action: {
                    ShareService.shareCSV(CsvExport.leaderboardStress(stamps),
                                          name: ShareLinks.csvFileName(stress: true, device: entry.name, date: entry.date ?? Date()), from: $0)
                }) { actionTile("Export CSV", "tablecells") }
            }
            .buttonStyle(.plain)
            .disabled(stamps.isEmpty)
            .opacity(stamps.isEmpty ? 0.5 : 1)
        }
    }

    private func actionTile(_ title: String, _ symbol: String) -> some View {
        VStack(spacing: 5) {
            Image(systemName: symbol).font(.system(size: 15, weight: .semibold)).frame(height: 18)
            Text(title).font(ThermoFont.display(12, weight: .bold)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundColor(Forge.ink0)
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, minHeight: 58)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(DS.hair2, lineWidth: 1))
        .contentShape(Rectangle())
    }
    
    @ViewBuilder
    private var pendingSection: some View {
        if !pendingStore.results.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Eyebrow("Not on the rankings yet · \(pendingStore.results.count)")
                    Spacer()
                }
                .padding(.vertical, 4)
                ForEach(pendingStore.results) { pending in
                    pendingRow(pending)
                }
                if let uploadError {
                    Text(uploadError).dsBody(13, color: DS.emberText)
                }
            }
            .padding(.bottom, 8)
        }
    }

    private func pendingRow(_ pending: PendingTestResult) -> some View {
        let isSelected = selectedCompareRuns.contains(where: { $0.id == pending.id })
        let kind = (pending.testThreadingType ?? 1) == 0 ? "one thread" : "all cores"
        let verified = ValidityFlag.submittable(pending.validityFlags ?? 0)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(pending.deviceManufacturer) \(pending.deviceModel)")
                        .font(ThermoFont.display(15, weight: .bold)).foregroundColor(Forge.ink0).lineLimit(1)
                    Text("\(durationName(for: pending.testDurationType)) · \(kind)")
                        .font(ThermoFont.mono(11)).foregroundColor(Forge.ink2)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(Int(pending.finalStability.rounded()))%").font(ThermoFont.mono(15, weight: .bold)).foregroundColor(Forge.ink0)
                    Text("kept").font(ThermoFont.mono(11)).foregroundColor(Forge.ink2)
                }
            }
            HStack(spacing: 8) {
                Button(action: { toggleCompareRun(pending) }) {
                    Image(systemName: isSelected ? "checkmark" : "scalemass")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(isSelected ? Forge.bg : DS.teal)
                        .frame(width: 40, height: 36)
                        .background(RoundedRectangle(cornerRadius: 10).fill(isSelected ? DS.teal : Color.clear))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(isSelected ? DS.teal : DS.hair2, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isSelected ? "Selected for comparing" : "Compare this run")
                if !verified {
                    ConditionChip(text: "Not verified", kind: .attention)
                } else if uploadingId == pending.id {
                    ProgressView().tint(DS.teal).frame(width: 90)
                } else if networkMonitor.isConnected {
                    Button("Submit") { submitPendingRun(pending) }
                        .buttonStyle(PrimaryButtonStyle(height: 36))
                        .frame(width: 100)
                }
                Spacer()
                Button("Delete") { PendingResultStore.shared.deleteResult(id: pending.id) }
                    .font(ThermoFont.display(14, weight: .bold)).foregroundColor(DS.emberText)
                    .frame(minHeight: 36)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 14).fill(Forge.surface))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(isSelected ? DS.teal : DS.hair, lineWidth: 1))
    }
    
    private func durationName(for type: Int) -> String {
        switch type {
        case 1: return "15 min"
        case 2: return "30 min"
        default: return "5 min"
        }
    }
    
    private func customFilterChip(selected: Bool, label: String, action: @escaping () -> Void) -> some View {
        FilterChip(text: label, on: selected, action: action)
    }
}
