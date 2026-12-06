import Foundation

/**
 When to ask for an App Store rating. The app asks as the result of a run that just finished is closed, and only after
 a run worth being pleased with: verified, with every part scored, and good news on the screen (`pleased`). Apple shows
 its rating sheet at most three times a year and tells the app nothing about it, so the app keeps its own gap between
 asks and a cap on them. The same rule as Android's ReviewPolicy.kt and Windows' Engine/ReviewPolicy.cs.
 */
enum ReviewPolicy {
    static let minGap: TimeInterval = 120 * 24 * 60 * 60
    static let maxAsks = 3

    /// `lastAskedAt` is nil when the app never asked. A clock set back (now earlier than the last ask) counts as too soon.
    static func shouldAsk(now: Date, lastAskedAt: Date?, asks: Int, verified: Bool, complete: Bool, pleased: Bool) -> Bool {
        guard verified, complete, pleased, asks < maxAsks else { return false }
        guard let last = lastAskedAt else { return true }
        return now.timeIntervalSince(last) >= minGap
    }

    /**
     Whether the result on screen is good news, so a rating is welcome: the run won its duel, or the server said it is
     faster than half or more of something, or it is among the fastest or normal for its model. Anything else (below
     typical, the first or one of a few of its model with no good line, no statistics) is not a moment to ask.
     */
    static func pleased(verdict: ResultVerdict.State, fasterThanPercent: Int?, duelWon: Bool?) -> Bool {
        if duelWon == true { return true }
        if let p = fasterThanPercent, p >= 50 { return true }
        return verdict == .fastest || verdict == .normal
    }

    /// The N of the best "Faster than N% of …" line among the server's highlights; nil when none says it ("Faster than most
    /// phones tested", "The 3rd fastest …" and "Faster than the iPhone XS Max" give no number).
    static func fasterThanPercent(in lines: [String]) -> Int? {
        let prefix = "Faster than "
        let found = lines.compactMap { line -> Int? in
            let t = line.trimmingCharacters(in: .whitespaces)
            guard t.hasPrefix(prefix) else { return nil }
            let digits = t.dropFirst(prefix.count).prefix { $0.isASCII && $0.isNumber }
            guard !digits.isEmpty, digits.count <= 3, t.dropFirst(prefix.count + digits.count).first == "%" else { return nil }
            return Int(digits)
        }
        return found.max()
    }
}

/** When the app last asked for a rating and how many times so far, and the one call that asks. */
enum ReviewPrompt {
    private static let lastKey = "review.lastAskedAt"
    private static let asksKey = "review.asks"

    static func lastAskedAt(_ defaults: UserDefaults = .standard) -> Date? {
        let t = defaults.double(forKey: lastKey)
        return t > 0 ? Date(timeIntervalSince1970: t) : nil
    }

    static func asks(_ defaults: UserDefaults = .standard) -> Int { defaults.integer(forKey: asksKey) }

    /**
     Call as the result of a run that just finished is closed. `request` is SwiftUI's `requestReview`: it is called,
     and the ask counted, only when `ReviewPolicy` allows it. Returns whether it asked.
     */
    @discardableResult
    static func onResultClosed(verified: Bool, complete: Bool, pleased: Bool, now: Date = Date(),
                               defaults: UserDefaults = .standard, request: () -> Void) -> Bool {
        guard ReviewPolicy.shouldAsk(now: now, lastAskedAt: lastAskedAt(defaults), asks: asks(defaults),
                                     verified: verified, complete: complete, pleased: pleased) else { return false }
        defaults.set(now.timeIntervalSince1970, forKey: lastKey)
        defaults.set(asks(defaults) + 1, forKey: asksKey)
        request()
        return true
    }
}
