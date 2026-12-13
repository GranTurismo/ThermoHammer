import Foundation

/**
 The result's verdict: where a run stands among other units of its model, in plain words. One pure function, the same
 rules on every platform (the redesign spec's "Verdict rules"): Android's and Windows's copies are tested with the same
 cases as ResultVerdictTests.

 `others` counts the model's verified runs other than this one: the server's statistics already include this run once
 it has been submitted and verified.
 */
enum ResultVerdict {

    enum State: Equatable { case first, few, fastest, normal, below, none }

    /** The model's spread of verified totals, as `GET /benchmark/model` returns it. */
    struct Stats: Equatable {
        let runs: Int
        let median, p25, p75, best: Int

        init(runs: Int, median: Int, p25: Int, p75: Int, best: Int) {
            self.runs = runs; self.median = median; self.p25 = p25; self.p75 = p75; self.best = best
        }

        /// nil when the server has no spread for the model yet (no verified run at all).
        init?(_ m: ModelStats?) {
            guard let m else { return nil }
            if let t = m.total {
                self.init(runs: m.runs, median: t.median, p25: t.p25, p75: t.p75, best: t.best)
            } else if m.runs == 0 {
                self.init(runs: 0, median: 0, p25: 0, p75: 0, best: 0)
            } else {
                return nil
            }
        }
    }

    enum Tone: Equatable { case good, neutral, attention }

    struct Verdict: Equatable {
        let state: State
        /// Verified runs of the model other than this one (0 when the statistics are missing).
        let others: Int
        /// "about N% better" — only in the below state, 1…99.
        let better: Int?
        /// The pill's words; nil when the statistics are missing.
        let pill: String?
        let tone: Tone
        let headline: String
        /// Shown under the headline when the statistics couldn't be loaded.
        let note: String?

        /// The typical-range bar: the middle-half band only with five or more other runs.
        var showsBand: Bool { others >= 5 }
        /// Any bar at all: a median to compare with.
        var showsBar: Bool { others >= 1 && state != .none }
    }

    static let minForSpread = 5

    static func others(runs: Int, submittedAndVerified: Bool) -> Int {
        max(0, runs - (submittedAndVerified ? 1 : 0))
    }

    /** about N% better: how far the median is above this run, clamped to 1…99. */
    static func better(total: Int, median: Int) -> Int {
        guard total > 0 else { return 99 }
        let pct = Int(((Double(median) / Double(total) - 1) * 100).rounded())
        return min(99, max(1, pct))
    }

    /// The state alone, for screens that word it differently (the phone check).
    static func state(total: Int, stats: Stats?, submittedAndVerified: Bool) -> State {
        guard let stats else { return .none }
        let others = others(runs: stats.runs, submittedAndVerified: submittedAndVerified)
        if others == 0 { return .first }
        if others < minForSpread { return .few }
        if total > stats.p75 { return .fastest }
        if total < stats.p25 { return .below }
        return .normal
    }

    /**
     - Parameters:
       - total: the run's total score.
       - model: the model's name as the app shows it.
       - stats: the model's statistics; nil when offline or the request failed.
       - submittedAndVerified: this run is on the board (so it is one of `stats.runs`).
       - highlight: the first server highlight's text, if the submit answer had any.
       - scoreLine: the headline when there is nothing to compare with and no highlight.
     */
    static func make(total: Int, model: String, stats: Stats?, submittedAndVerified: Bool,
                     highlight: String?, scoreLine: String) -> Verdict {
        let highlight = highlight.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
        guard let stats else {
            return Verdict(state: .none, others: 0, better: nil, pill: nil, tone: .neutral,
                           headline: highlight ?? scoreLine, note: "Compare with other \(model)s when you're online.")
        }
        let state = state(total: total, stats: stats, submittedAndVerified: submittedAndVerified)
        let others = others(runs: stats.runs, submittedAndVerified: submittedAndVerified)
        func versusMedian() -> String {
            total > stats.median ? "Faster than a typical \(model)" : "Close to a typical \(model)"
        }
        switch state {
        case .first:
            // "first on the board" is only true once this run is on it (submitted and verified). The pill never names
            // the model (long names wrapped it): the title above it already does.
            return Verdict(state: .first, others: 0, better: nil,
                           pill: submittedAndVerified ? "First of its model on the board" : "No others of this model yet",
                           tone: .good, headline: highlight ?? scoreLine, note: nil)
        case .few:
            // with 1–4 other runs, only the median is a fair comparison (the same wording as fastest/normal)
            return Verdict(state: .few, others: others, better: nil,
                           pill: others == 1 ? "1 other run of this model" : "\(others) other runs of this model", tone: .neutral,
                           headline: highlight ?? versusMedian(), note: nil)
        case .fastest:
            return Verdict(state: .fastest, others: others, better: nil, pill: "Among the fastest of this model", tone: .good,
                           headline: highlight ?? versusMedian(), note: nil)
        case .normal:
            return Verdict(state: .normal, others: others, better: nil, pill: "Normal for this model", tone: .good,
                           headline: highlight ?? versusMedian(), note: nil)
        case .below:
            let b = better(total: total, median: stats.median)
            return Verdict(state: .below, others: others, better: b, pill: "Below typical for this model", tone: .attention,
                           headline: "Your \(model) can do about \(b)% better", note: nil)
        case .none:
            return Verdict(state: .none, others: 0, better: nil, pill: nil, tone: .neutral, headline: highlight ?? scoreLine,
                           note: "Compare with other \(model)s when you're online.")
        }
    }

    /// The result screen's pill: the same states in plainer words (the share card keeps `Verdict.pill`).
    static func screenPill(_ v: Verdict) -> String? {
        switch v.state {
        case .normal: return "Running normally"
        case .fastest: return "Among the fastest"
        case .below: return "Slower than usual"
        default: return v.pill
        }
    }

    /// The one plain sentence under the score. `noun`: "iPhone", "iPad", "Mac"; `model`: the model's name.
    static func sentence(_ state: State, noun: String, model: String) -> String? {
        switch state {
        case .normal: return "Nothing is wrong. Your \(noun) scores like most \(model) devices."
        case .fastest: return "Your \(noun) is faster than most \(model) devices."
        case .below: return "Your \(noun) scores lower than most \(model) devices. What may be slowing it is below."
        case .first, .few: return "Not enough \(model) devices have been tested yet to compare."
        case .none: return nil
        }
    }

    /// The phone check's verdict line (BuyCheck): typical / below typical / not enough runs.
    static func phoneCheckLine(_ state: State, model: String) -> String {
        switch state {
        case .fastest, .normal: return "Performs like a typical \(model)"
        case .below: return "Below a typical \(model)"
        case .first, .few: return "Not enough \(model)s tested yet to compare"
        case .none: return "Compare with other \(model)s when you're online."
        }
    }
}

/** The typical-range bar's scale: from min(total, p25)×0.9 to max(total, best)×1.02, positions 0…1. */
struct TypicalRangeScale: Equatable {
    let lo, hi: Double

    init(total: Int, p25: Int, best: Int) {
        let lo = Double(min(total, p25)) * 0.9
        let hi = Double(max(total, best)) * 1.02
        self.lo = lo
        self.hi = hi > lo ? hi : lo + 1
    }

    func position(_ v: Int) -> Double { max(0, min(1, (Double(v) - lo) / (hi - lo))) }
}

/** A section against the model's median for it: "+4%" / "−2%", and the bar's signed share. */
struct SectionDiff: Equatable {
    let key: String
    let label: String
    let points: Int
    let median: Int?

    /// Signed percent vs the median, rounded; nil without a median.
    var percent: Int? {
        guard let m = median, m > 0 else { return nil }
        return Int(((Double(points) / Double(m) - 1) * 100).rounded())
    }

    var percentText: String {
        guard let p = percent else { return "—" }
        return p > 0 ? "+\(p)%" : p < 0 ? "\u{2212}\(abs(p))%" : "0%"
    }

    /// Bar length for a diverging row: |percent| over `scale` (the largest |percent| shown, at least 10), 0…1.
    func share(scale: Int) -> Double {
        guard let p = percent else { return 0 }
        return min(1, Double(abs(p)) / Double(max(10, scale)))
    }
}

/**
 Where "You" sits on the Slower | Typical | Faster bar: 0…1, the model's typical score (its median) always at the middle.
 Below it the left half runs from the bottom of the scale (the lower quarter's score or this run, less 10 %) to the typical
 score; above it the right half runs to the best (or this run, plus 2 %). A straight line within each half, so a run at the
 typical score is at the middle and a better run is further right.
 */
enum SpeedPosition {
    static func at(total: Int, median: Int, p25: Int, best: Int) -> Double {
        guard median > 0 else { return 0.5 }
        let lo = Double(min(total, p25, median)) * 0.9
        let hi = Double(max(total, best, median)) * 1.02
        let t = Double(total), m = Double(median)
        if t <= m { return m > lo ? 0.5 * max(0, (t - lo) / (m - lo)) : 0.5 }
        return hi > m ? 0.5 + 0.5 * min(1, (t - m) / (hi - m)) : 0.5
    }
}
