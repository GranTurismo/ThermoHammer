import XCTest
@testable import CpuThrottlingTest

/** The store-rating ask: only after a verified, complete run with good news on the screen, with a gap between asks and a
 *  cap — Android's and Windows' rule, with the same cases. */
final class ReviewPolicyTests: XCTestCase {
    private let day: TimeInterval = 24 * 60 * 60
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func ask(last: TimeInterval? = nil, asks: Int = 0, verified: Bool = true, complete: Bool = true,
                     pleased: Bool = true) -> Bool {
        ReviewPolicy.shouldAsk(now: now, lastAskedAt: last.map { now.addingTimeInterval(-$0) }, asks: asks,
                               verified: verified, complete: complete, pleased: pleased)
    }

    // MARK: pleased — the shared cases (Android and Windows test the same)

    private func pleased(_ v: ResultVerdict.State, faster: Int? = nil, duelWon: Bool? = nil) -> Bool {
        ReviewPolicy.pleased(verdict: v, fasterThanPercent: faster, duelWon: duelWon)
    }

    func testPleasedCase1NormalWithNothingElse() { XCTAssertTrue(pleased(.normal)) }
    func testPleasedCase2Fastest() { XCTAssertTrue(pleased(.fastest)) }
    func testPleasedCase3BelowWithNothingElseIsNot() { XCTAssertFalse(pleased(.below)) }
    func testPleasedCase4BelowButADuelWon() { XCTAssertTrue(pleased(.below, duelWon: true)) }
    func testPleasedCase5FirstOfItsModelFasterThan70() { XCTAssertTrue(pleased(.first, faster: 70)) }
    func testPleasedCase6FirstFasterThan49AndADuelLostIsNot() { XCTAssertFalse(pleased(.first, faster: 49, duelWon: false)) }
    func testPleasedCase7FewFasterThan50() { XCTAssertTrue(pleased(.few, faster: 50)) }
    func testPleasedCase8FewWithNothingKnownIsNot() { XCTAssertFalse(pleased(.few, faster: nil, duelWon: nil)) }

    /// Beyond the shared cases: a tie (nil) and a lost duel are not wins; without statistics only a line or a duel counts.
    func testPleasedOtherEdges() {
        XCTAssertFalse(pleased(.below, faster: 49, duelWon: nil))
        XCTAssertTrue(pleased(.below, faster: 50))
        XCTAssertFalse(pleased(.none))
        XCTAssertTrue(pleased(.none, faster: 90))
        XCTAssertTrue(pleased(.none, duelWon: true))
        XCTAssertFalse(pleased(.first))
        XCTAssertTrue(pleased(.normal, faster: 3, duelWon: false))
    }

    /// The server's lines: the N of "Faster than N% of …", the best one; lines that say no number give none.
    func testFasterThanPercentReadsTheServersLines() {
        XCTAssertEqual(ReviewPolicy.fasterThanPercent(in: ["Faster than 66% of phones tested"]), 66)
        XCTAssertEqual(ReviewPolicy.fasterThanPercent(in: ["The 3rd fastest iPhone 15 tested", "Faster than 58% of phones tested", "Faster than 90% of phones tested in graphics"]), 90)
        XCTAssertEqual(ReviewPolicy.fasterThanPercent(in: ["  Faster than 7% of Macs tested "]), 7)
        XCTAssertNil(ReviewPolicy.fasterThanPercent(in: []))
        XCTAssertNil(ReviewPolicy.fasterThanPercent(in: ["Faster than most phones tested", "Faster than the iPhone XS Max", "The fastest iPhone 15 tested",
                                                         "The first iPhone 15 on the leaderboard", "Faster than 66 of phones", "Faster than %", "Faster than 1234% of x"]))
    }

    // MARK: shouldAsk

    func testAsksAfterTheFirstGoodRun() { XCTAssertTrue(ask()) }

    func testNeverAfterAnUnverifiedRun() { XCTAssertFalse(ask(verified: false)) }

    func testNeverAfterARunWithAPartMissing() { XCTAssertFalse(ask(complete: false)) }

    // case 9 of the shared list
    func testNeverWithoutGoodNews() {
        XCTAssertFalse(ask(pleased: false))
        XCTAssertFalse(ask(verified: false, pleased: true))
        XCTAssertFalse(ask(last: 400 * day, asks: 1, pleased: false))
    }

    func testCase9AskedTenDaysAgoNo121DaysAgoYesThreeAsksNo() {
        XCTAssertTrue(ask())
        XCTAssertFalse(ask(last: 10 * day, asks: 1))
        XCTAssertTrue(ask(last: 121 * day, asks: 1))
        XCTAssertFalse(ask(last: 121 * day, asks: 3))
    }

    func testWaitsOutTheGap() {
        XCTAssertFalse(ask(last: 1 * day, asks: 1))
        XCTAssertFalse(ask(last: 119 * day, asks: 1))
        XCTAssertFalse(ask(last: ReviewPolicy.minGap - 1, asks: 1))
    }

    func testAsksAgainOnceTheGapIsOver() {
        XCTAssertTrue(ask(last: ReviewPolicy.minGap, asks: 1))
        XCTAssertTrue(ask(last: 200 * day, asks: 2))
    }

    func testStopsAfterThreeAsks() {
        XCTAssertFalse(ask(last: 400 * day, asks: ReviewPolicy.maxAsks))
        XCTAssertFalse(ask(last: 400 * day, asks: ReviewPolicy.maxAsks + 1))
    }

    func testAClockSetBackCountsAsTooSoon() { XCTAssertFalse(ask(last: -5 * day, asks: 1)) }

    func testTheGapIsFourMonths() { XCTAssertEqual(ReviewPolicy.minGap, 120 * day) }

    /// The prompt itself: asks once, counts it, and stays quiet until the gap is over.
    func testThePromptCountsItsAsks() throws {
        let name = "review-tests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        var requests = 0

        XCTAssertFalse(ReviewPrompt.onResultClosed(verified: false, complete: true, pleased: true, now: now, defaults: defaults) { requests += 1 })
        XCTAssertEqual(requests, 0)
        XCTAssertNil(ReviewPrompt.lastAskedAt(defaults))

        XCTAssertTrue(ReviewPrompt.onResultClosed(verified: true, complete: true, pleased: true, now: now, defaults: defaults) { requests += 1 })
        XCTAssertEqual(requests, 1)
        XCTAssertEqual(ReviewPrompt.asks(defaults), 1)
        XCTAssertEqual(ReviewPrompt.lastAskedAt(defaults), now)

        // not pleased: no ask, and nothing counted
        let tomorrow = now.addingTimeInterval(day)
        XCTAssertFalse(ReviewPrompt.onResultClosed(verified: true, complete: true, pleased: false, now: tomorrow.addingTimeInterval(ReviewPolicy.minGap),
                                                   defaults: defaults) { requests += 1 })
        XCTAssertEqual(requests, 1)
        XCTAssertEqual(ReviewPrompt.asks(defaults), 1)

        let nextDay = now.addingTimeInterval(day)
        XCTAssertFalse(ReviewPrompt.onResultClosed(verified: true, complete: true, pleased: true, now: nextDay, defaults: defaults) { requests += 1 })
        XCTAssertEqual(requests, 1)

        let later = now.addingTimeInterval(ReviewPolicy.minGap)
        XCTAssertTrue(ReviewPrompt.onResultClosed(verified: true, complete: true, pleased: true, now: later, defaults: defaults) { requests += 1 })
        XCTAssertEqual(requests, 2)
        XCTAssertEqual(ReviewPrompt.asks(defaults), 2)
    }
}
