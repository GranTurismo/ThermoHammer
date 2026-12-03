import XCTest
@testable import CpuThrottlingTest

/** The verdict rules — the same cases as on Android and Windows (redesign spec, "Verdict rules"). */
final class ResultVerdictTests: XCTestCase {

    private let model = "iPhone 17e"
    /// p25 13900, median 14410, p75 15300; 20 other runs (the run isn't on the board, so runs = others).
    private let stats = ResultVerdict.Stats(runs: 20, median: 14_410, p25: 13_900, p75: 15_300, best: 16_800)

    private func verdict(_ total: Int, _ stats: ResultVerdict.Stats?, submitted: Bool = false, highlight: String? = nil) -> ResultVerdict.Verdict {
        ResultVerdict.make(total: total, model: model, stats: stats, submittedAndVerified: submitted,
                           highlight: highlight, scoreLine: "\(total) points")
    }

    /// "First of its model on the board" only once this run is on it; before that (not submitted, or not verified), none.
    /// No pill names the model (polish spec A1): the title already does.
    func testFirstPillSaysOnTheBoardOnlyWhenSubmitted() {
        let none = ResultVerdict.Stats(runs: 0, median: 0, p25: 0, p75: 0, best: 0)
        let notOnBoard = verdict(14_000, none, submitted: false)
        XCTAssertEqual(notOnBoard.state, .first)
        XCTAssertEqual(notOnBoard.pill, "No others of this model yet")
        // after the submit the server's stats include this run: 1 run, 0 others
        let onlyThis = ResultVerdict.Stats(runs: 1, median: 14_000, p25: 14_000, p75: 14_000, best: 14_000)
        let onBoard = verdict(14_000, onlyThis, submitted: true)
        XCTAssertEqual(onBoard.state, .first)
        XCTAssertEqual(onBoard.pill, "First of its model on the board")
    }

    /// The pill words of the polish spec (A1), identical on all platforms; none names the model, the headline still does.
    func testPillWordsNeverNameTheModel() {
        let name = "Galaxy S25 Ultra Enterprise Edition"
        func v(_ total: Int, _ st: ResultVerdict.Stats?, _ submitted: Bool = false) -> ResultVerdict.Verdict {
            ResultVerdict.make(total: total, model: name, stats: st, submittedAndVerified: submitted, highlight: nil, scoreLine: "x")
        }
        let none = ResultVerdict.Stats(runs: 0, median: 0, p25: 0, p75: 0, best: 0)
        let one = ResultVerdict.Stats(runs: 1, median: 14_410, p25: 14_410, p75: 14_410, best: 14_410)
        let three = ResultVerdict.Stats(runs: 3, median: 14_410, p25: 13_900, p75: 15_300, best: 16_800)
        let pills = [v(14_000, none).pill, v(14_000, ResultVerdict.Stats(runs: 1, median: 14_000, p25: 14_000, p75: 14_000, best: 14_000), true).pill,
                     v(14_000, one).pill, v(14_000, three).pill, v(15_400, stats).pill, v(14_000, stats).pill, v(11_240, stats).pill]
        XCTAssertEqual(pills, ["No others of this model yet", "First of its model on the board", "1 other run of this model",
                               "3 other runs of this model", "Among the fastest of this model", "Normal for this model",
                               "Below typical for this model"])
        XCTAssertTrue(pills.allSatisfy { !($0 ?? "").contains(name) })
        XCTAssertNil(v(14_000, nil).pill)
        XCTAssertEqual(v(15_400, stats).headline, "Faster than the median \(name)")
        XCTAssertEqual(v(11_240, stats).headline, "Your \(name) can do about 28% better")
    }

    func testSpecCases() {
        XCTAssertEqual(verdict(15_400, stats).state, .fastest)
        XCTAssertEqual(verdict(15_300, stats).state, .normal)
        XCTAssertEqual(verdict(14_000, stats).state, .normal)
        XCTAssertEqual(verdict(13_900, stats).state, .normal)
        let below = verdict(11_240, stats)
        XCTAssertEqual(below.state, .below)
        XCTAssertEqual(below.better, 28)
        XCTAssertEqual(verdict(14_000, ResultVerdict.Stats(runs: 0, median: 0, p25: 0, p75: 0, best: 0)).state, .first)
        XCTAssertEqual(verdict(14_000, ResultVerdict.Stats(runs: 4, median: 14_410, p25: 13_900, p75: 15_300, best: 16_800)).state, .few)
        XCTAssertEqual(verdict(14_000, nil).state, .none)
    }

    func testOthersLeaveOutThisRunOnceItIsOnTheBoard() {
        XCTAssertEqual(ResultVerdict.others(runs: 20, submittedAndVerified: true), 19)
        XCTAssertEqual(ResultVerdict.others(runs: 20, submittedAndVerified: false), 20)
        XCTAssertEqual(ResultVerdict.others(runs: 0, submittedAndVerified: true), 0)
        // the first verified run of a model: the statistics hold only this run
        let one = ResultVerdict.Stats(runs: 1, median: 14_000, p25: 14_000, p75: 14_000, best: 14_000)
        XCTAssertEqual(verdict(14_000, one, submitted: true).state, .first)
        XCTAssertEqual(verdict(14_000, one, submitted: false).state, .few)
        // five runs including this one = four others
        let five = ResultVerdict.Stats(runs: 5, median: 14_410, p25: 13_900, p75: 15_300, best: 16_800)
        XCTAssertEqual(verdict(14_000, five, submitted: true).state, .few)
        XCTAssertEqual(verdict(14_000, five, submitted: false).state, .normal)
    }

    func testWords() {
        XCTAssertEqual(verdict(15_400, stats).pill, "Among the fastest of this model")
        XCTAssertEqual(verdict(15_400, stats).headline, "Faster than the median iPhone 17e")
        XCTAssertEqual(verdict(14_000, stats).pill, "Normal for this model")
        XCTAssertEqual(verdict(14_000, stats).headline, "Close to a typical iPhone 17e")
        XCTAssertEqual(verdict(11_240, stats).pill, "Below typical for this model")
        XCTAssertEqual(verdict(11_240, stats).headline, "Your iPhone 17e can do about 28% better")
        XCTAssertEqual(verdict(11_240, stats).tone, .attention)
        XCTAssertEqual(verdict(14_000, ResultVerdict.Stats(runs: 0, median: 0, p25: 0, p75: 0, best: 0)).state, .first)
        let one = ResultVerdict.Stats(runs: 1, median: 14_410, p25: 14_410, p75: 14_410, best: 14_410)
        XCTAssertEqual(verdict(14_000, one).pill, "1 other run of this model")
        XCTAssertEqual(verdict(14_000, ResultVerdict.Stats(runs: 4, median: 14_410, p25: 13_900, p75: 15_300, best: 16_800)).pill,
                       "4 other runs of this model")
        let offline = verdict(14_000, nil)
        XCTAssertNil(offline.pill)
        XCTAssertEqual(offline.headline, "14000 points")
        XCTAssertEqual(offline.note, "Compare with other iPhone 17es when you're online.")
    }

    func testFirstHighlightIsTheHeadlineExceptWhenBelow() {
        XCTAssertEqual(verdict(15_400, stats, highlight: "Faster than 92% of iPhone 17e runs").headline, "Faster than 92% of iPhone 17e runs")
        XCTAssertEqual(verdict(14_000, nil, highlight: "Top 10 on the board").headline, "Top 10 on the board")
        XCTAssertEqual(verdict(11_240, stats, highlight: "Faster than 3% of runs").headline, "Your iPhone 17e can do about 28% better")
        XCTAssertEqual(verdict(14_000, stats, highlight: "  ").headline, "Close to a typical iPhone 17e")
    }

    func testBetterIsClamped() {
        XCTAssertEqual(ResultVerdict.better(total: 13_899, median: 13_900), 1)
        XCTAssertEqual(ResultVerdict.better(total: 1_000, median: 14_410), 99)
        XCTAssertEqual(ResultVerdict.better(total: 11_240, median: 14_410), 28)
    }

    func testBandOnlyWithFiveOtherRuns() {
        XCTAssertTrue(verdict(14_000, stats).showsBand)
        let few = verdict(14_000, ResultVerdict.Stats(runs: 4, median: 14_410, p25: 13_900, p75: 15_300, best: 16_800))
        XCTAssertFalse(few.showsBand)
        XCTAssertTrue(few.showsBar)
        XCTAssertEqual(few.headline, "Close to a typical iPhone 17e")      // few: only the median, the same words as normal
        XCTAssertFalse(verdict(14_000, nil).showsBar)
        XCTAssertFalse(verdict(14_000, ResultVerdict.Stats(runs: 0, median: 0, p25: 0, p75: 0, best: 0)).showsBar)
    }

    func testPhoneCheckWording() {
        XCTAssertEqual(ResultVerdict.phoneCheckLine(.fastest, model: model), "Performs like a typical iPhone 17e")
        XCTAssertEqual(ResultVerdict.phoneCheckLine(.normal, model: model), "Performs like a typical iPhone 17e")
        XCTAssertEqual(ResultVerdict.phoneCheckLine(.below, model: model), "Below a typical iPhone 17e")
        XCTAssertEqual(ResultVerdict.phoneCheckLine(.few, model: model), "Not enough iPhone 17es tested yet to compare")
        XCTAssertEqual(ResultVerdict.phoneCheckLine(.first, model: model), "Not enough iPhone 17es tested yet to compare")
    }

    func testTypicalRangeScale() {
        let s = TypicalRangeScale(total: 11_240, p25: 13_900, best: 16_800)
        XCTAssertEqual(s.lo, 10_116, accuracy: 0.001)
        XCTAssertEqual(s.hi, 17_136, accuracy: 0.001)
        XCTAssertEqual(s.position(10_000), 0)
        XCTAssertEqual(s.position(20_000), 1)
        XCTAssertGreaterThan(s.position(14_410), s.position(13_900))
    }

    func testSectionDiff() {
        XCTAssertEqual(SectionDiff(key: "cpu", label: "CPU", points: 9_360, median: 9_000).percentText, "+4%")
        XCTAssertEqual(SectionDiff(key: "cpu", label: "CPU", points: 8_820, median: 9_000).percentText, "\u{2212}2%")
        XCTAssertEqual(SectionDiff(key: "cpu", label: "CPU", points: 9_000, median: 9_000).percentText, "0%")
        XCTAssertEqual(SectionDiff(key: "cpu", label: "CPU", points: 9_000, median: nil).percentText, "—")
        XCTAssertEqual(SectionDiff(key: "cpu", label: "CPU", points: 9_360, median: 9_000).share(scale: 8), 0.4, accuracy: 0.0001)
    }

    func testModelStatsWithoutASpread() throws {
        let none = try JSONDecoder().decode(ModelStats.self, from: Data(#"{"deviceModel":"X","runs":0}"#.utf8))
        XCTAssertEqual(ResultVerdict.Stats(none)?.runs, 0)
        let odd = try JSONDecoder().decode(ModelStats.self, from: Data(#"{"deviceModel":"X","runs":3}"#.utf8))
        XCTAssertNil(ResultVerdict.Stats(odd))
        XCTAssertNil(ResultVerdict.Stats(nil))
    }
}

/** The stress result's first slowdown: below 90 % of the first minute's median for 10 s. */
final class StressSlowdownTests: XCTestCase {

    private func run(_ speeds: [Double]) -> StressSlowdown.Answer? {
        StressSlowdown.first(elapsedMs: speeds.indices.map { $0 * 1000 }, speed: speeds)
    }

    func testSteadyRunNeverSlows() {
        XCTAssertEqual(run(Array(repeating: 100, count: 300)), .never)
    }

    func testSlowdownAfterTwoMinutes() {
        let speeds = (0..<300).map { $0 < 130 ? 100.0 : 80.0 }
        XCTAssertEqual(run(speeds), .at(sec: 130))
    }

    func testShortDipsDoNotCount() {
        // 9 s below, then back: not a slowdown
        var speeds = Array(repeating: 100.0, count: 300)
        for i in 100..<109 { speeds[i] = 70 }
        XCTAssertEqual(run(speeds), .never)
        // ten in a row is
        for i in 200..<210 { speeds[i] = 70 }
        XCTAssertEqual(run(speeds), .at(sec: 200))
    }

    func testBaselineIsTheFirstMinutesMedian() {
        // a fast first second doesn't move the baseline; 91 % of it is not a slowdown
        var speeds = Array(repeating: 100.0, count: 300)
        speeds[0] = 300
        for i in 120..<300 { speeds[i] = 91 }
        XCTAssertEqual(run(speeds), .never)
    }

    func testTooFewSamplesSayNothing() {
        XCTAssertNil(run([]))
        XCTAssertNil(run(Array(repeating: 100, count: 65)))         // shorter than 70 s
        XCTAssertNil(StressSlowdown.first(elapsedMs: [0, 30_000, 61_000, 90_000], speed: [100, 100, 100, 100]))
        // slowing in the last seconds: can't tell whether it held
        let speeds = (0..<100).map { $0 < 95 ? 100.0 : 50.0 }
        XCTAssertNil(run(speeds))
    }

    func testAHoleInTheSamplesIsNotHeld() {
        var ms = Array(0..<200).map { $0 * 1000 }
        var speeds = Array(repeating: 100.0, count: 200)
        for i in 120..<130 { speeds[i] = 50 }
        // 6 s without a sample inside the slow stretch
        for i in 125..<200 { ms[i] += 6_000 }
        XCTAssertEqual(StressSlowdown.first(elapsedMs: ms, speed: speeds), .never)
    }
}
