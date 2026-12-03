import Foundation

/**
 The stress result's "First slowdown" tile (the redesign spec): the first time the speed stays below 90 % of the first
 minute's median for at least 10 seconds. Pure, Foundation only.

 It answers nil when the samples can't say it truthfully: fewer than 5 samples in the first minute, a run shorter than
 70 s, or a slowdown still under way when the samples end. A stretch with a hole of more than 5 s doesn't count as held.
 */
enum StressSlowdown {
    static let ratio = 0.9
    static let holdMs = 10_000
    static let baselineMs = 60_000
    private static let minBaselineSamples = 5
    private static let maxGapMs = 5_000

    enum Answer: Equatable {
        case at(sec: Int)        // the first slowdown, in seconds from the start of the measured run
        case never               // the samples cover the run and it never slowed that much
    }

    /// `elapsedMs` ascending, one speed per sample (any unit: iterations/s or % of baseline).
    static func first(elapsedMs: [Int], speed: [Double]) -> Answer? {
        let n = min(elapsedMs.count, speed.count)
        guard n > 0 else { return nil }
        let early = (0..<n).filter { elapsedMs[$0] < baselineMs }.map { speed[$0] }
        guard early.count >= minBaselineSamples, let last = elapsedMs[..<n].last, last >= baselineMs + holdMs else { return nil }
        let base = StressCurve.median(early)
        guard base > 0 else { return nil }
        let limit = base * ratio
        var i = 0
        while i < n {
            guard speed[i] < limit else { i += 1; continue }
            // from here: does it stay below for 10 s, without a hole in the samples?
            let start = elapsedMs[i]
            var j = i, prev = start, broken = false
            while j < n, elapsedMs[j] - start < holdMs {
                if speed[j] >= limit || elapsedMs[j] - prev > maxGapMs { broken = true; break }
                prev = elapsedMs[j]
                j += 1
            }
            if !broken {
                // the run ended inside the window: it can't be told
                guard j < n else { return nil }
                // 1-s samples: ten slow ones in a row (the last one 9 s after the first)
                if prev - start >= holdMs - 1_000 { return .at(sec: start / 1000) }
            }
            i = max(i + 1, j)
        }
        return .never
    }
}
