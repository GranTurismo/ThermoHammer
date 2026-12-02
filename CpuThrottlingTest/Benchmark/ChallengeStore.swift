import Foundation

/**
 The pending challenge (kept in UserDefaults with the app's other small state until it's answered, dismissed or expired)
 and the answers to this device's own challenges that haven't been shown yet. The rules are Challenge's.
 */
@MainActor
final class ChallengeStore: ObservableObject {
    static let shared = ChallengeStore()

    @Published private(set) var pending: PendingChallenge?
    /// Answers to this device's challenges not shown yet, newest first: the start screen shows the first.
    @Published private(set) var answers: [ChallengeAnswer] = []

    private static let pendingKey = "challenge.pending"
    private static let seenKey = "challenge.answersSeen"
    private var seen: Set<Int>
    private var answersAsked: Date?        // this launch's last answers request
    private var fetching: Int?             // the challenge whose run is being fetched

    private init() {
        let defaults = UserDefaults.standard
        pending = defaults.data(forKey: Self.pendingKey).flatMap { try? JSONDecoder().decode(PendingChallenge.self, from: $0) }
        seen = Set(defaults.array(forKey: Self.seenKey) as? [Int] ?? [])
        if let p = pending, Challenge.isExpired(p) { clear() }
    }

    /// The challenge the next benchmark answers: the pending one, unless it expired.
    var active: PendingChallenge? {
        guard let p = pending, !Challenge.isExpired(p) else { return nil }
        return p
    }

    /**
     A challenge came in — `source` link (a thermohammer:// link) or board (TAKE THE CHALLENGE on a run): it replaces any
     other. `opponent`: already known (the board has the run); otherwise it's fetched now, or later if offline.
     */
    func receive(_ runId: Int, source: String, opponent: ChallengeOpponent? = nil) {
        let known = opponent ?? (pending?.runId == runId ? pending?.opponent : nil)
        pending = PendingChallenge(runId: runId, receivedAt: Date(), opponent: known)
        save()
        AppTelemetry.logChallengeOpened(source: source)
        if known == nil { Task { await loadOpponent() } }
    }

    /// NOT NOW: the challenge is dropped.
    func dismiss() { clear() }

    /// The pending challenge's run, when it isn't known yet. A run the server doesn't have (404: unknown, or not verified)
    /// clears the challenge without a word; offline or any other failure leaves it for the next try.
    func loadOpponent() async {
        guard let p = active, p.opponent == nil, fetching != p.runId else { return }
        fetching = p.runId
        defer { fetching = nil }
        do {
            let detail = try await BenchmarkUpload.fetchDetail(id: p.runId)
            guard pending?.runId == p.runId else { return }        // another challenge came in meanwhile
            if let detail { pending?.opponent = ChallengeOpponent(detail); save() } else { clear() }
        } catch {}
    }

    /// A submit sent as the answer to challenge `runId` came back with its duel: that challenge is done.
    func answered(_ runId: Int, duel: ChallengeDuel) {
        if pending?.runId == runId { clear() }
        AppTelemetry.logChallengeAnswered(won: duel.won == true, marginPct: Challenge.marginPct(duel.margin))
    }

    /// Who took this device's challenges (`ownIds`: its submitted runs' leaderboard ids, oldest first). Asked on start
    /// and when the start screen comes back, at most every 10 minutes; failures are silent.
    func checkAnswers(ownIds: [Int], now: Date = Date()) async {
        guard Challenge.answersDue(last: answersAsked, now: now), let ids = Challenge.answersQuery(ownIds) else { return }
        answersAsked = now
        guard let list = try? await BenchmarkUpload.fetchChallengeAnswers(ids: ids) else { return }
        answers = Challenge.unseen(list, seen: seen)
    }

    /// OK on an answer: it's not shown again, and the next one (if any) takes its place.
    func markSeen(_ answer: ChallengeAnswer) {
        seen.insert(answer.id)
        // run ids only grow: the newest 500 are plenty to never show one twice
        UserDefaults.standard.set(Array(seen.sorted().suffix(500)), forKey: Self.seenKey)
        answers.removeAll { $0.id == answer.id }
        AppTelemetry.logChallengeAnswerSeen(challengerWon: Challenge.challengerWonCode(answer.challengerWon))
    }

    private func clear() {
        pending = nil
        save()
    }

    private func save() {
        if let p = pending, let data = try? JSONEncoder().encode(p) {
            UserDefaults.standard.set(data, forKey: Self.pendingKey)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.pendingKey)
        }
    }
}

extension ChallengeOpponent {
    /// From the run's page (GET /benchmark/{id}).
    init(_ d: BenchmarkDetail) {
        self.init(deviceModel: d.deviceModel.trimmingCharacters(in: .whitespaces), os: d.os, totalScore: d.totalScore,
                  sections: Dictionary(d.sections.map { ($0.key, $0.score) }, uniquingKeysWith: { first, _ in first }))
    }

    /// From a leaderboard row, whose sections are named by their scores' fields (`score` is the GPU's).
    init(_ e: BenchmarkDto) {
        self.init(deviceModel: e.deviceModel.trimmingCharacters(in: .whitespaces), os: e.os, totalScore: e.totalScore,
                  sections: ["cpu": e.cpuScore, "mem": e.memScore, "gpu": e.score, "ux": e.uxScore, "ai": e.aiScore])
    }
}

extension BenchmarkUpload {
    /// GET /challenge/answers?ids=… — the runs that took these runs' challenges, newest first (at most 30).
    static func fetchChallengeAnswers(ids: String) async throws -> [ChallengeAnswer] {
        var url = URLComponents(url: baseURL.appendingPathComponent("challenge/answers"), resolvingAgainstBaseURL: false)!
        url.queryItems = [URLQueryItem(name: "ids", value: ids)]
        let (data, response) = try await URLSession.shared.data(from: url.url!)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(status) else {
            throw NSError(domain: "BenchmarkUpload", code: status, userInfo: [NSLocalizedDescriptionKey: "Answers unavailable (HTTP \(status))"])
        }
        return try JSONDecoder().decode([ChallengeAnswer].self, from: data)
    }
}
