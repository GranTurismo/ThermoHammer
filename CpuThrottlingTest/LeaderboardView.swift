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
                    let modeA = firstTT == 0 ? "Single Thread" : "Multi Thread"
                    let modeB = nextTT == 0 ? "Single Thread" : "Multi Thread"
                    comparisonMismatchAlert = "Cannot compare \(modeA) with \(modeB) test! Please select matching test types."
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

            // Floating Sticky Comparison Selection Bar at Bottom
            if !selectedCompareRuns.isEmpty {
                let reqMode = (selectedCompareRuns.first?.testThreadingType ?? 1) == 0 ? "1 THREAD" : "MULTI THREAD"
                VStack {
                    Spacer()
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(selectedCompareRuns.count) / 2 TESTS SELECTED (\(reqMode))")
                                .font(ThermoFont.mono(10, weight: .black))
                                .foregroundColor(.black)
                            Text(selectedCompareRuns.count == 1 ? "Tap 1 more \(reqMode) test to compare!" : "Tap to view detailed side-by-side analysis")
                                .font(ThermoFont.mono(9))
                                .foregroundColor(.black.opacity(0.7))
                        }
                        Spacer()
                        Button(action: { selectedCompareRuns.removeAll() }) {
                            Text("CLEAR")
                                .font(ThermoFont.mono(9, weight: .bold))
                                .foregroundColor(.black)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(Color.black.opacity(0.2))
                                .cornerRadius(12)
                        }
                    }
                    .padding(14)
                    .background(Forge.phaseMeasured)
                    .cornerRadius(16)
                    .shadow(color: .black.opacity(0.4), radius: 10)
                    .padding(16)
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
            Alert(title: Text("Comparison Mismatch"), message: Text(alert.message), dismissButton: .default(Text("OK")))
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
    
    // Loading View
    private var loadingView: some View {
        VStack(spacing: 12) {
            Spacer()
            ProgressView()
                .progressViewStyle(CircularProgressViewStyle(tint: .blue))
                .scaleEffect(1.2)
            Text("LOADING LEADERBOARD...")
                .font(ThermoFont.mono(11, weight: .bold))
                .foregroundColor(.secondary)
            Spacer()
        }
    }
    
    // Error View
    private func errorView(msg: String) -> some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 32))
                .foregroundColor(.red.opacity(0.8))
            
            Text("COULD NOT LOAD LEADERBOARD")
                .font(ThermoFont.mono(12, weight: .bold))
                .foregroundColor(.white)
            
            Text(msg)
                .font(.system(size: 10))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            
            Button(action: {
                Task { await loadData() }
            }) {
                Text("RETRY")
                    .font(ThermoFont.mono(11, weight: .bold))
                    .foregroundColor(.black)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 8)
                    .background(Color.white)
                    .cornerRadius(8)
            }
            Spacer()
        }
    }
    
    // Main scroll list
    private var mainContentView: some View {
        VStack(spacing: 12) {
            // Search field
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.secondary)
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
                stampsErrorMessage = nil
                isStampsLoading = true
                
                let entryId = item.entry.id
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
                    osBuild: pending.osBuild   // what was recorded at test time, never today's build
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
    
    private func detailSheet(entry: HammerDto) -> some View {
        let stabilityVal = Double(entry.stabilityPercentage)
        
        return ZStack {
            Color.black.opacity(0.85)
                .ignoresSafeArea()
                .onTapGesture {
                    withAnimation(.spring()) {
                        selectedEntry = nil
                    }
                }
            
            VStack(spacing: 16) {
                // Header title
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(entry.deviceManufacturer) \(entry.deviceModel)")
                            .font(ThermoFont.mono(16, weight: .black))
                            .foregroundColor(.white)
                        Text("\(entry.deviceManufacturer) • \(LeaderboardService.osLabel(entry.os, entry.osVersion))")
                            .font(ThermoFont.mono(10))
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Button(action: {
                        withAnimation(.spring()) {
                            selectedEntry = nil
                        }
                    }) {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 32, height: 32)
                            .background(Color.white.opacity(0.08))
                            .clipShape(Circle())
                    }
                }
                
                Divider()
                    .background(Color.white.opacity(0.1))
                
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 16) {
                        if isStampsLoading {
                            VStack(spacing: 12) {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .blue))
                                Text("LOADING STAMP DATA...")
                                    .font(ThermoFont.mono(10, weight: .bold))
                                    .foregroundColor(.secondary)
                            }
                            .frame(height: 320)
                            .frame(maxWidth: .infinity)
                        } else if let errorMsg = stampsErrorMessage {
                            VStack(spacing: 16) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(.system(size: 32))
                                    .foregroundColor(.orange)
                                Text("FAILED TO LOAD STAMPS")
                                    .font(ThermoFont.mono(11, weight: .bold))
                                    .foregroundColor(.white)
                                Text(errorMsg)
                                    .font(.system(size: 9))
                                    .foregroundColor(.secondary)
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal)
                                
                                Button(action: {
                                    stampsErrorMessage = nil
                                    isStampsLoading = true
                                    let entryId = entry.id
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
                                }) {
                                    Text("RETRY")
                                        .font(ThermoFont.mono(10, weight: .bold))
                                        .foregroundColor(.black)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 6)
                                        .background(Color.white)
                                        .cornerRadius(6)
                                }
                            }
                            .frame(height: 320)
                            .frame(maxWidth: .infinity)
                        } else {
                            stampsDetailCard(entry: entry, stamps: detailedStamps, stabilityVal: stabilityVal)
                        }
                    }
                }
            }
            .padding(24)
            .frame(width: UIScreen.main.bounds.width * 0.92, height: UIScreen.main.bounds.height * 0.92)
            .background(
                RoundedRectangle(cornerRadius: 24)
                    .fill(Color(white: 0.1))
                    .overlay(
                        RoundedRectangle(cornerRadius: 24)
                            .stroke(Color.white.opacity(0.1), lineWidth: 1)
                    )
            )
            .shadow(color: .black, radius: 15)
        }
    }
    
    private func getChartPoints(from stamps: [DeviceHammerStamp], maxScore: Double) -> [StabilityPoint] {
        return stamps.map { stamp in
            StabilityPoint(
                time: TimeInterval(stamp.elapsedMs) / 1000.0,
                score: (Double(stamp.score) / maxScore) * 100.0
            )
        }
    }
    
    private func getThermalEvents(from stamps: [DeviceHammerStamp]) -> [ThermalEvent] {
        var chartEvents: [ThermalEvent] = []
        var lastState: Int? = nil
        for stamp in stamps {
            if stamp.thermalState != lastState {
                let state: ProcessInfo.ThermalState
                switch stamp.thermalState {
                case 0: state = .nominal
                case 1: state = .fair
                case 2: state = .serious
                case 3: state = .critical
                default: state = .nominal
                }
                chartEvents.append(ThermalEvent(time: TimeInterval(stamp.elapsedMs) / 1000.0, state: state))
                lastState = stamp.thermalState
            }
        }
        return chartEvents
    }
    
    /// A leaderboard run as its share card and presentation show it: the curve from its stamps, as % of the median
    /// of its first five seconds (the server keeps no baseline). The board only lists runs that passed its checks.
    private func stressCard(_ entry: HammerDto, _ stamps: [DeviceHammerStamp]) -> StressCard {
        let ms = stamps.map(\.elapsedMs)
        let pct = StressCurve.fromScores(elapsedMs: ms, scores: stamps.map(\.score))
        return StressCard(device: entry.name, os: LeaderboardService.osLabel(entry.os, entry.osVersion), date: entry.date,
                          chip: entry.socModel, capacity: entry.stabilityPercentage, minutes: entry.minutes, load: entry.loadLabel,
                          threads: (entry.testThreadingType ?? 1) == 0 ? "1 THREAD" : "MULTI THREAD",
                          curve: StressCurve.downsample(pct), durationS: Double(ms.last ?? 0) / 1000,
                          onsetSec: StressCurve.onsetSec(elapsedMs: ms, percent: pct), verified: true, serverId: entry.id, mine: false)
    }

    private func stampsDetailCard(entry: HammerDto, stamps: [DeviceHammerStamp], stabilityVal: Double) -> some View {
        let scores = stamps.map { Double($0.score) }
        let maxScore = scores.max() ?? 1.0
        let minScore = scores.min() ?? 0.0
        
        let calculatedStability = stabilityVal
        
        let chartPoints = getChartPoints(from: stamps, maxScore: maxScore)
        let chartEvents = getThermalEvents(from: stamps)
        
        return VStack(spacing: 20) {
            VStack(spacing: 12) {
                detailRow(label: "TEST TYPE", value: durationName(for: entry.type))
                detailRow(label: "STABILITY", value: String(format: "%.1f%%", calculatedStability), valColor: stabilityColor(for: calculatedStability))
                detailRow(label: "PEAK SCORE (IPS)", value: formatInteger(Int(maxScore)))
                detailRow(label: "MIN SCORE (IPS)", value: formatInteger(Int(minScore)))
                detailRow(label: "SAMPLES RECORDED", value: String(stamps.count))
            }
            .padding(14)
            .background(Color.white.opacity(0.03))
            .cornerRadius(16)
            
            Divider()
                .background(Color.white.opacity(0.1))
            
            VStack(alignment: .leading, spacing: 8) {
                Text("PERFORMANCE CURVE")
                    .font(ThermoFont.mono(10, weight: .black))
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 4)
                
                StabilityChart(points: chartPoints, events: chartEvents)
                    .frame(height: 280)
                    .padding(8)
                    .background(Color.black.opacity(0.2))
                    .cornerRadius(16)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(Color.white.opacity(0.04), lineWidth: 1)
                    )
                
                Button(action: {
                    toggleCompareRun(entry.toPendingTestResult(stampsList: stamps))
                }) {
                    HStack {
                        Spacer()
                        Text("⚖️ ADD TO COMPARISON")
                            .font(ThermoFont.mono(11, weight: .bold))
                            .foregroundColor(Forge.phaseMeasured)
                        Spacer()
                    }
                    .padding(.vertical, 12)
                    .background(Forge.phaseMeasured.opacity(0.12))
                    .cornerRadius(14)
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Forge.phaseMeasured.opacity(0.3), lineWidth: 1))
                }

                HStack(spacing: 8) {
                    AnchoredButton(action: { ShareService.share(.stress(stressCard(entry, stamps)), from: $0) }) {
                        RunActionLabel(text: "SHARE", size: 10)
                    }
                    Button { AppOverlays.shared.present = .stress(stressCard(entry, stamps)) } label: { RunActionLabel(text: "PRESENT", size: 10) }
                    AnchoredButton(action: {
                        ShareService.shareCSV(CsvExport.leaderboardStress(stamps),
                                              name: ShareLinks.csvFileName(stress: true, device: entry.name, date: entry.date ?? Date()), from: $0)
                    }) { RunActionLabel(text: "EXPORT CSV", size: 10) }
                }
                .disabled(stamps.isEmpty)
            }
        }
    }
    
    @ViewBuilder
    private var pendingSection: some View {
        if !pendingStore.results.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("PENDING OFFLINE RUNS (\(pendingStore.results.count))")
                    .font(ThermoFont.mono(11, weight: .black))
                    .foregroundColor(Color(red: 0.95, green: 0.7, blue: 0.1))
                    .padding(.vertical, 4)
                
                ForEach(pendingStore.results) { pending in
                    let isSelected = selectedCompareRuns.contains(where: { $0.id == pending.id })
                    let threadText = (pending.testThreadingType ?? 1) == 0 ? "1 THREAD" : "MULTI"
                    let threadColor = (pending.testThreadingType ?? 1) == 0 ? Color.orange : Color.green
                    
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text("OFFLINE RUN")
                                        .font(ThermoFont.mono(9, weight: .black))
                                        .foregroundColor(Color(red: 0.95, green: 0.7, blue: 0.1))
                                    Text("•")
                                        .font(.system(size: 9))
                                        .foregroundColor(.secondary)
                                    Text(durationName(for: pending.testDurationType))
                                        .font(ThermoFont.mono(9, weight: .bold))
                                        .foregroundColor(.secondary)
                                    Text("•")
                                        .font(.system(size: 9))
                                        .foregroundColor(.secondary)
                                    Text(threadText)
                                        .font(ThermoFont.mono(9, weight: .bold))
                                        .foregroundColor(threadColor)
                                }
                                Text("\(pending.deviceManufacturer) \(pending.deviceModel)")
                                    .font(ThermoFont.mono(13, weight: .bold))
                                    .foregroundColor(.white)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(String(format: "%.1f%%", pending.finalStability))
                                    .font(ThermoFont.mono(14, weight: .black))
                                    .foregroundColor(stabilityColor(for: pending.finalStability))
                                Text("STABILITY")
                                    .font(ThermoFont.mono(7, weight: .bold))
                                    .foregroundColor(.secondary)
                            }
                        }
                        
                        HStack(spacing: 8) {
                            // Compare button toggle (ICON ONLY, NO TEXT)
                            Button(action: { toggleCompareRun(pending) }) {
                                Text(isSelected ? "✓" : "⚖️")
                                    .font(ThermoFont.mono(11, weight: .bold))
                                    .foregroundColor(isSelected ? .black : Forge.phaseMeasured)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(isSelected ? Forge.phaseMeasured : Color.white.opacity(0.08))
                                    .cornerRadius(8)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8)
                                            .stroke(isSelected ? Forge.phaseMeasured : Color.white.opacity(0.15), lineWidth: 1)
                                    )
                            }
                            
                            if !ValidityFlag.submittable(pending.validityFlags ?? 0) {
                                Text("NOT VERIFIED")
                                    .font(ThermoFont.mono(9, weight: .bold))
                                    .foregroundColor(Ramp.at(0.5))
                            } else if networkMonitor.isConnected {
                                Button(action: { submitPendingRun(pending) }) {
                                    Text("SUBMIT")
                                        .font(ThermoFont.mono(9, weight: .bold))
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(Color.blue)
                                        .cornerRadius(8)
                                }
                            }
                            
                            Spacer()
                            
                            Button(action: {
                                PendingResultStore.shared.deleteResult(id: pending.id)
                            }) {
                                Text("DELETE")
                                    .font(ThermoFont.mono(9, weight: .bold))
                                    .foregroundColor(.red)
                            }
                        }
                    }
                    .padding(14)
                    .background(Color(red: 0.95, green: 0.7, blue: 0.1).opacity(0.06))
                    .cornerRadius(16)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(Color(red: 0.95, green: 0.7, blue: 0.1).opacity(0.2), lineWidth: 1)
                    )
                }
                
                Divider()
                    .background(Color.white.opacity(0.08))
                    .padding(.vertical, 8)
            }
        }
    }
    
    private func durationName(for type: Int) -> String {
        switch type {
        case 0: return "5 MIN"
        case 1: return "15 MIN"
        case 2: return "30 MIN"
        default: return "5 MIN"
        }
    }
    
    private func detailRow(label: String, value: String, valColor: Color = .white) -> some View {
        HStack {
            Text(label)
                .font(ThermoFont.mono(10, weight: .bold))
                .foregroundColor(.secondary)
            Spacer()
            Text(value)
                .font(ThermoFont.mono(12, weight: .bold))
                .foregroundColor(valColor)
        }
    }
    
    private func stabilityColor(for score: Double) -> Color {
        if score >= 90 {
            return Color(red: 0.2, green: 0.8, blue: 0.4)
        } else if score >= 75 {
            return Color(red: 0.95, green: 0.7, blue: 0.1)
        } else {
            return Color(red: 0.9, green: 0.35, blue: 0.1)
        }
    }
    
    private func formatInteger(_ number: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        return formatter.string(from: NSNumber(value: number)) ?? "\(number)"
    }
    
    private func customFilterChip(selected: Bool, label: String, action: @escaping () -> Void) -> some View {
        FilterChip(text: label, on: selected, action: action)
    }
}
