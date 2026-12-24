import SwiftUI

extension HammerDto {
    func toPendingTestResult(stampsList: [DeviceHammerStamp] = []) -> PendingTestResult {
        let durSec = type == 0 ? 300 : (type == 1 ? 900 : 1800)
        return PendingTestResult(
            id: UUID(),
            timestamp: Date().timeIntervalSince1970,
            durationSeconds: durSec,
            testDurationType: type,
            testThreadingType: testThreadingType,
            minStability: Double(stabilityPercentage),
            finalStability: Double(stabilityPercentage),
            worstThermalState: 0,
            stamps: stampsList.isEmpty ? (stamps ?? []) : stampsList,
            deviceModel: deviceModel,
            deviceManufacturer: deviceManufacturer,
            osVersion: osVersion,
            sessionId: id,
            encryptionKey: ""
        )
    }
}

/**
 What a stress comparison may show of one run (polish spec B2): only numbers without units, so runs from different
 kinds of device compare honestly — never the raw work counts, whose units differ between apps.
 */
struct StressRunFacts {
    let name: String
    let kept: Double                 // the stability % the run was scored with
    let percent: [Double]            // each sample against the run's own start speed
    let elapsedMs: [Int]
    let slowdown: StressSlowdown.Answer?
    let hottest: Int?                // a heat level 0…3, only for runs whose heat levels are Apple's
    let lengthS: Int                 // the test's length
    let recordedS: Int               // how much of it the samples cover

    init(_ r: PendingTestResult, appleHeat: Bool) {
        let maker = r.deviceManufacturer
        name = r.deviceModel.lowercased().hasPrefix(maker.lowercased()) || maker.isEmpty ? r.deviceModel : "\(maker) \(r.deviceModel)"
        kept = r.finalStability
        elapsedMs = r.stamps.map(\.elapsedMs)
        percent = StressCurve.fromScores(elapsedMs: elapsedMs, scores: r.stamps.map(\.score))
        slowdown = StressSlowdown.first(elapsedMs: elapsedMs, speed: r.stamps.map { Double($0.score) })
        hottest = appleHeat && !r.stamps.isEmpty ? r.stamps.map(\.thermalState).max() : nil
        lengthS = r.durationSeconds
        recordedS = (r.stamps.last?.elapsedMs ?? 0) / 1000
    }

    /// The samples cover less than 90 % of the test.
    var partial: Bool { !elapsedMs.isEmpty && Double(recordedS) < Double(lengthS) * 0.9 }

    var slowdownText: String {
        switch slowdown {
        case .at(let s)?: return StressCurve.mmss(s)
        case .never?: return "None"
        case nil: return "—"
        }
    }
}

// MARK: - ComparisonView

/**
 Two heat tests side by side: "{A} keeps a% of its speed, {B} keeps b%", both curves against their own start speed over each
 run's full length, and stability · first slowdown · hottest · length as tiles. Runs of the same kind only (all cores with all
 cores, one core with one core).
 */
struct ComparisonView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store = PendingResultStore.shared

    var preselectedRunA: PendingTestResult? = nil
    var preselectedRunB: PendingTestResult? = nil

    @State private var onlineResults: [PendingTestResult] = []
    @State private var osById: [Int: Int] = [:]
    @State private var indexA: Int = 0
    @State private var indexB: Int = 1
    @State private var stampsMap: [Int: [DeviceHammerStamp]] = [:]

    var targetThreadingType: Int {
        (preselectedRunA?.testThreadingType ?? preselectedRunB?.testThreadingType) ?? 1
    }

    var allComparableRuns: [PendingTestResult] {
        let tt = targetThreadingType
        var list = (store.results + onlineResults).filter { ($0.testThreadingType ?? 1) == tt }
        if let preA = preselectedRunA, !list.contains(where: { (preA.sessionId > 0 && $0.sessionId == preA.sessionId) || $0.id == preA.id }) {
            list.insert(preA, at: 0)
        }
        if let preB = preselectedRunB, !list.contains(where: { (preB.sessionId > 0 && $0.sessionId == preB.sessionId) || $0.id == preB.id }) {
            list.insert(preB, at: 0)
        }
        return list
    }

    private func updateIndices() {
        let runs = allComparableRuns
        if let preA = preselectedRunA,
           let idxA = runs.firstIndex(where: { (preA.sessionId > 0 && $0.sessionId == preA.sessionId) || $0.id == preA.id }) {
            indexA = idxA
        }
        if let preB = preselectedRunB,
           let idxB = runs.firstIndex(where: { (preB.sessionId > 0 && $0.sessionId == preB.sessionId) || $0.id == preB.id }) {
            indexB = idxB
        }
    }

    /// Heat levels are Apple's 0…3 only on this device's own runs and on board runs from iPhones, iPads and Macs.
    private func appleHeat(_ r: PendingTestResult) -> Bool {
        guard r.sessionId > 0, let os = osById[r.sessionId] else { return store.results.contains { $0.id == r.id } }
        return os == 1 || os == 3
    }

    var body: some View {
        Group {
            if allComparableRuns.count < 2 {
                emptyState
            } else {
                mainContent
            }
        }
        .onAppear { updateIndices() }
        .onChange(of: onlineResults.count) { _ in updateIndices() }
        .task {
            do {
                let items = try await LeaderboardService.shared.fetchLeaderboard()
                self.osById = Dictionary(items.map { ($0.id, $0.os) }, uniquingKeysWith: { a, _ in a })
                self.onlineResults = items.map { $0.toPendingTestResult() }
                updateIndices()
            } catch {}
        }
    }

    // MARK: - Empty state
    private var emptyState: some View {
        KitScreen(title: "Compare", closes: true, onClose: { dismiss() }) {
            VStack(spacing: 10) {
                IconCircle(systemName: "square.on.square", color: Forge.ink1, size: 72).padding(.bottom, 6)
                ScreenTitle("Nothing to compare yet", size: 28)
                Text("Heat tests compare with tests of the same kind: all cores with all cores, one core with one core.").dsBody(17)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.top, 40)
        }
    }

    // MARK: - Main content
    private var mainContent: some View {
        let runs = allComparableRuns
        let rawA = runs[min(indexA, runs.count - 1)]
        let rawB = runs[min(indexB, runs.count - 1)]
        let stA = stampsMap[rawA.sessionId] ?? rawA.stamps
        let stB = stampsMap[rawB.sessionId] ?? rawB.stamps
        let a = StressRunFacts(rawA.withStamps(stA), appleHeat: appleHeat(rawA))
        let b = StressRunFacts(rawB.withStamps(stB), appleHeat: appleHeat(rawB))
        let same = CompareWords.sameModel(a.name, b.name)
        let loadingA = stA.isEmpty && rawA.sessionId > 0
        let loadingB = stB.isEmpty && rawB.sessionId > 0

        return KitScreen(title: "Compare", closes: true, onClose: { dismiss() }) {
            ButtonPair {
                Button("Swap") { withAnimation(.easeInOut(duration: 0.25)) { let t = indexA; indexA = indexB; indexB = t } }
                    .buttonStyle(SecondaryButtonStyle(height: 60, fills: true))
            } second: {
                Button("Close") { dismiss() }.buttonStyle(PrimaryButtonStyle(fills: true))
                    .keyboardShortcut(.cancelAction)
            }
        } content: {
            VStack(alignment: .leading, spacing: 6) {
                Eyebrow("Heat test · \(targetThreadingType == 0 ? "one core" : "all cores")")
                ScreenTitle(CompareWords.stressHeadline(nameA: a.name, keptA: a.kept, nameB: b.name, keptB: b.kept, sameModel: same), size: 26)
            }
            .padding(.horizontal, 4)
            VStack(spacing: 10) {
                picker("Run A", CompareColor.a, runs: runs, selection: $indexA, facts: a, loading: loadingA)
                picker("Run B", CompareColor.b, runs: runs, selection: $indexB, facts: b, loading: loadingB)
            }
            chart(a, b, same: same)
                .task(id: rawA.sessionId) { await loadStamps(rawA, have: stA) }
                .task(id: rawB.sessionId) { await loadStamps(rawB, have: stB) }
            ForEach([(a, same ? "This run" : a.name), (b, same ? "That run" : b.name)], id: \.1) { f, label in
                if f.partial {
                    Text("Only the first \(StressCurve.mmss(f.recordedS)) of \(label)'s \(f.lengthS / 60)-minute run was recorded.")
                        .dsBody(14, color: Forge.ink1).padding(.horizontal, 4)
                }
            }
            tiles(a, b)
        }
    }

    private func loadStamps(_ raw: PendingTestResult, have: [DeviceHammerStamp]) async {
        guard have.isEmpty, raw.sessionId > 0 else { return }
        if let fetched = try? await LeaderboardService.shared.fetchStamps(for: raw.sessionId) {
            await MainActor.run { stampsMap[raw.sessionId] = fetched }
        }
    }

    private func picker(_ title: String, _ color: Color, runs: [PendingTestResult], selection: Binding<Int>,
                        facts: StressRunFacts, loading: Bool) -> some View {
        Menu {
            Picker(title, selection: selection) {
                ForEach(0..<runs.count, id: \.self) { idx in
                    let r = runs[idx]
                    Text("\(StressRunFacts(r, appleHeat: false).name) · \(Int(r.finalStability.rounded()))%").tag(idx)
                }
            }
        } label: {
            HStack(spacing: 14) {
                SectionDot(color: color, size: 10)
                VStack(alignment: .leading, spacing: 2) {
                    Text(facts.name).dsTitle(17).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    Text("\(title) · kept \(Int(facts.kept.rounded()))%").dsBody(15)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if loading { ProgressView().tint(DS.mint) }
                Image(systemName: "chevron.down").font(.system(size: 14, weight: .semibold)).foregroundColor(Forge.ink2)
            }
            .padding(.horizontal, 18).padding(.vertical, 12)
            .frame(minHeight: 68)
            .softCard(radius: DS.tileRadius)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("\(title): \(facts.name), \(Int(facts.kept.rounded()))% kept. Choose another run")
    }

    private func chart(_ a: StressRunFacts, _ b: StressRunFacts, same: Bool) -> some View {
        let span = Double(max(a.lengthS, b.lengthS, a.recordedS, b.recordedS))
        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Speed over time").dsTitle(17).accessibilityAddTraits(.isHeader)
                Text("Each run against its own start = 100%, so different devices compare fairly").dsBody(15)
            }
            SpeedChart(series: [SpeedSeries.of(elapsedMs: b.elapsedMs, percent: b.percent, color: CompareColor.b),
                                SpeedSeries.of(elapsedMs: a.elapsedMs, percent: a.percent, color: CompareColor.a)],
                       durationS: span)
                .frame(height: 210)
                .accessibilityElement()
                .accessibilityLabel("Speed over time, each against its own start: \(a.name) keeps \(Int(a.kept.rounded()))%, \(b.name) keeps \(Int(b.kept.rounded()))%.")
            // one line each: two long names side by side would be cut
            VStack(alignment: .leading, spacing: 6) {
                LegendItem(color: CompareColor.a, label: (same ? "This run" : a.name) + " · \(a.lengthS / 60) min")
                LegendItem(color: CompareColor.b, label: (same ? "That run" : b.name) + " · \(b.lengthS / 60) min")
            }
        }
        .dsCard()
    }

    private func tiles(_ a: StressRunFacts, _ b: StressRunFacts) -> some View {
        var rows: [(String, String, String, Color, Color)] = [
            ("Stability", "\(Int(a.kept.rounded()))%", "\(Int(b.kept.rounded()))%", Forge.ink0, Forge.ink0),
            ("First slowdown", a.slowdownText, b.slowdownText, Forge.ink0, Forge.ink0),
        ]
        if let ha = a.hottest, let hb = b.hottest {
            rows.append(("Hottest", HeatLevel.word(ha), HeatLevel.word(hb), HeatLevel.color(ha), HeatLevel.color(hb)))
        }
        rows.append(("Length", "\(a.lengthS / 60) min", "\(b.lengthS / 60) min", Forge.ink0, Forge.ink0))
        return VStack(spacing: 10) {
            ForEach(rows, id: \.0) { label, va, vb, ca, cb in
                TileRow {
                    StatTile(label: label, value: va, color: ca, marker: CompareColor.a)
                    StatTile(label: label, value: vb, color: cb, marker: CompareColor.b)
                }
            }
        }
    }
}

// MARK: - PendingTestResult helpers
extension PendingTestResult {
    func withStamps(_ newStamps: [DeviceHammerStamp]) -> PendingTestResult {
        return PendingTestResult(
            id: id,
            timestamp: timestamp,
            durationSeconds: durationSeconds,
            testDurationType: testDurationType,
            testThreadingType: testThreadingType,
            minStability: minStability,
            finalStability: finalStability,
            worstThermalState: worstThermalState,
            stamps: newStamps.isEmpty ? stamps : newStamps,
            deviceModel: deviceModel,
            deviceManufacturer: deviceManufacturer,
            osVersion: osVersion,
            sessionId: sessionId,
            encryptionKey: encryptionKey
        )
    }
}
