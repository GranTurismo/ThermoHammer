import Foundation

// ─────────────────────────────────────────────────────────────────────────────
// CHALLENGES — a shared run link is a challenge. Whoever opens it with the app
// gets a pending challenge; their next benchmark answers it (POST /benchmark's
// challengeOf) and comes back with a duel; the challenger's app later hears who
// took it (GET /challenge/answers). Highlights are the server's best true lines
// about a run. The server's shapes and the rules, Foundation only — the same as
// the Android and Windows apps:
//  · a link is thermohammer://challenge/{run id} (thermohammer:challenge/{id} too)
//  · one pending challenge at a time: a new one replaces it; it expires 14 days
//    after it came; a run the server doesn't have (404) clears it
//  · only a run that finished after the challenge came in answers it, wherever
//    it's submitted from; an older run submitted later leaves it pending
//  · answers are asked for at most every 10 minutes, for up to 200 of this
//    device's own run ids; each is shown until OK marks it seen
// Everything the server words (highlights, headlines, answers) is shown as given.
// ─────────────────────────────────────────────────────────────────────────────

/** One line worth telling about a run ("The 3rd fastest iPhone tested"). */
struct Highlight: Codable, Equatable {
    let text: String            // the line on its own
    let inline: String          // the same line inside a sentence: "the 3rd fastest iPhone tested"
    var kind: String? = nil     // what it's about (platform, board, …): informational only
}

/** A run as a challenge names it. */
struct ChallengeRunRef: Codable, Equatable {
    let id: Int
    let deviceModel: String
    let os: Int                 // OsPlatform: 1 iOS · 2 Android · 3 macOS · 4 Windows
    let totalScore: Int
    var createdAt: String? = nil
}

/** One section of a duel; `title` as the server labels it (CPU, MEMORY, GPU, EVERYDAY UX, AI). */
struct DuelSection: Codable, Equatable {
    let key: String
    let title: String
    let mine: Int
    let theirs: Int
}

/** A run that answered a challenge, against the run that set it — told to whoever answered. */
struct ChallengeDuel: Codable, Equatable {
    let opponent: ChallengeRunRef
    let won: Bool?              // true: this run won · false: the opponent did · nil: a tie (within 1 %)
    let margin: Double          // this total ÷ the opponent's − 1
    let sections: [DuelSection]
    let headline: String        // "You beat the Mac (M5) in AI by 12%"
    let detail: String          // "Overall the Mac (M5) leads, 82,380 to 64,732."
}

/** Someone took one of this device's challenges — told to whoever set it. */
struct ChallengeAnswer: Codable, Equatable, Identifiable {
    let answer: ChallengeRunRef     // their run
    let challenge: ChallengeRunRef  // this device's run that they answered
    let challengerWon: Bool?        // true: this device's run won · false: theirs did · nil: a tie
    let text: String                // "The Pixel 9 took your challenge and won: 31,245 to your 28,001. Rematch?"
    var id: Int { answer.id }
}

/** Who set a pending challenge: their device and scores, from GET /benchmark/{id}. */
struct ChallengeOpponent: Codable, Equatable {
    let deviceModel: String
    let os: Int
    let totalScore: Int
    let sections: [String: Int]     // cpu, mem, gpu, ux, ai
}

/** The challenge this device's next benchmark answers. */
struct PendingChallenge: Codable, Equatable {
    let runId: Int
    let receivedAt: Date
    var opponent: ChallengeOpponent?    // nil until fetched (the link came in offline)
}

/** thermohammer://challenge/{run id}: the site's "open in the app" link to a run's challenge. */
enum ChallengeLink {
    static let scheme = "thermohammer"

    /// The run id in a challenge link; nil for anything else. Takes `thermohammer://challenge/123`, with a trailing slash
    /// or without, and `thermohammer:challenge/123`; a query or fragment is ignored. The id is digits only, positive and
    /// no bigger than the server's ids (32-bit): never a sign, a space or a number that would overflow.
    static func parse(_ link: String) -> Int? {
        var s = Substring(link.trimmingCharacters(in: .whitespacesAndNewlines))
        if let end = s.firstIndex(where: { $0 == "?" || $0 == "#" }) { s = s[..<end] }
        let prefix = "\(scheme):", host = "challenge/"
        guard s.lowercased().hasPrefix(prefix) else { return nil }
        s = s.dropFirst(prefix.count)
        if s.hasPrefix("//") { s = s.dropFirst(2) }
        guard s.lowercased().hasPrefix(host) else { return nil }
        s = s.dropFirst(host.count)
        if s.hasSuffix("/") { s = s.dropLast() }
        guard (1...10).contains(s.count), s.allSatisfy({ $0.isASCII && $0.isNumber }), let id = Int32(s), id > 0 else { return nil }
        return Int(id)
    }

    static func parse(_ url: URL) -> Int? { parse(url.absoluteString) }
}

enum Challenge {
    /// A pending challenge lasts this long after it came in: 14 days.
    static let lifetime: TimeInterval = 14 * 24 * 3600
    /// Answers are asked for on start, then when the start screen comes back — at most this often: 10 minutes.
    static let answersInterval: TimeInterval = 10 * 60
    /// How many of this device's run ids one answers request names.
    static let maxIds = 200

    /// The home card's line once the challenge's run is known.
    static func cardText(opponent: String, total: String, noun: String) -> String {
        "\(opponent) scored \(total). Can your \(noun) beat it?"
    }
    /// The home card's line while the challenge's run isn't fetched yet.
    static let friendText = "A friend challenged you. Take the speed test to answer."

    static func isExpired(_ c: PendingChallenge, now: Date = Date()) -> Bool { now.timeIntervalSince(c.receivedAt) >= lifetime }

    /// The challenge a submitted run answers (its `challengeOf`): the pending one, unless it expired or the run finished
    /// before it came in — a run made earlier (submitted later from MY RUNS, the board or its certificate) answers nothing.
    static func answeredBy(runFinished: Date, pending: PendingChallenge?, now: Date = Date()) -> Int? {
        guard let p = pending, !isExpired(p, now: now), runFinished >= p.receivedAt else { return nil }
        return p.runId
    }

    /// Whether to ask for answers again: never asked this launch, 10 minutes since, or the clock went back.
    static func answersDue(last: Date?, now: Date) -> Bool {
        guard let last else { return true }
        let since = now.timeIntervalSince(last)
        return since >= answersInterval || since < 0
    }

    /// `ids` for GET /challenge/answers: this device's leaderboard run ids (oldest first, as the history keeps them) →
    /// "2036,2034,…", newest first, each once, positive only, at most 200; nil when there are none (no request at all).
    static func answersQuery(_ ids: [Int]) -> String? {
        var taken = Set<Int>(), out: [Int] = []
        for id in ids.reversed() where id > 0 && out.count < maxIds && taken.insert(id).inserted { out.append(id) }
        return out.isEmpty ? nil : out.map(String.init).joined(separator: ",")
    }

    /// The answers not shown yet, in the server's order (newest first), each once.
    static func unseen(_ answers: [ChallengeAnswer], seen: Set<Int>) -> [ChallengeAnswer] {
        var shown = seen
        return answers.filter { shown.insert($0.id).inserted }
    }

    /// challenge_answered's `margin_pct`: the margin in whole percent (−0.214 → −21).
    static func marginPct(_ margin: Double) -> Int { Int((margin * 100).rounded()) }
    /// challenge_answer_seen's `challenger_won`: 1 won, 0 lost, −1 a tie.
    static func challengerWonCode(_ won: Bool?) -> Int { won.map { $0 ? 1 : 0 } ?? -1 }
}
