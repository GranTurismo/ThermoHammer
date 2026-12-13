import XCTest
@testable import CpuThrottlingTest

/** Challenges and highlights: the link, the pending challenge's expiry, the answers' rules and the server's shapes — the
 *  same rules as the Android and Windows apps. */
final class ChallengeTests: XCTestCase {

    func testParsesChallengeLinks() {
        XCTAssertEqual(ChallengeLink.parse("thermohammer://challenge/123"), 123)
        XCTAssertEqual(ChallengeLink.parse("thermohammer://challenge/123/"), 123)
        XCTAssertEqual(ChallengeLink.parse("thermohammer:challenge/123"), 123)          // the Windows form
        XCTAssertEqual(ChallengeLink.parse("THERMOHAMMER://Challenge/2028"), 2028)
        XCTAssertEqual(ChallengeLink.parse("thermohammer://challenge/2028?utm_source=site#x"), 2028)
        XCTAssertEqual(ChallengeLink.parse(URL(string: "thermohammer://challenge/2036")!), 2036)
        XCTAssertEqual(ChallengeLink.parse("thermohammer://challenge/2147483647"), 2_147_483_647)
    }

    func testRejectsAnythingElse() {
        for link in ["thermohammer://run/123", "thermohammer://challenges/123", "thermohammer://challenge/",
                     "thermohammer://challenge", "thermohammer://challenge/abc", "thermohammer://challenge/12a",
                     "thermohammer://challenge/0", "thermohammer://challenge/-5", "thermohammer://challenge/+5",
                     "thermohammer://challenge/ 5", "thermohammer://challenge/1.5", "thermohammer://challenge/123/456",
                     "thermohammer://challenge/2147483648", "thermohammer://challenge/99999999999999999999",
                     "https://thermohammer.gtgroup.dev/run/123/", "otherapp://challenge/123", "", "thermohammer:"] {
            XCTAssertNil(ChallengeLink.parse(link), link)
        }
    }

    func testAPendingChallengeExpiresAfter14Days() {
        let received = Date(timeIntervalSince1970: 1_764_600_000)
        let c = PendingChallenge(runId: 2028, receivedAt: received, opponent: nil)
        XCTAssertFalse(Challenge.isExpired(c, now: received))
        XCTAssertFalse(Challenge.isExpired(c, now: received.addingTimeInterval(14 * 86_400 - 1)))
        XCTAssertTrue(Challenge.isExpired(c, now: received.addingTimeInterval(14 * 86_400)))
        XCTAssertTrue(Challenge.isExpired(c, now: received.addingTimeInterval(30 * 86_400)))
    }

    /// Only a run that finished after the challenge came in answers it; an older one submitted later doesn't.
    func testOnlyARunFinishedAfterTheChallengeAnswersIt() {
        let received = Date(timeIntervalSince1970: 1_764_600_000)
        let c = PendingChallenge(runId: 2028, receivedAt: received, opponent: nil)
        XCTAssertEqual(Challenge.answeredBy(runFinished: received.addingTimeInterval(600), pending: c, now: received.addingTimeInterval(700)), 2028)
        XCTAssertEqual(Challenge.answeredBy(runFinished: received, pending: c, now: received), 2028)
        XCTAssertNil(Challenge.answeredBy(runFinished: received.addingTimeInterval(-1), pending: c, now: received.addingTimeInterval(700)))
        XCTAssertNil(Challenge.answeredBy(runFinished: received.addingTimeInterval(-86_400), pending: c, now: received.addingTimeInterval(700)))
        XCTAssertNil(Challenge.answeredBy(runFinished: received.addingTimeInterval(600), pending: nil, now: received.addingTimeInterval(700)))
        // expired: nothing to answer, even with a run made in time
        XCTAssertNil(Challenge.answeredBy(runFinished: received.addingTimeInterval(600), pending: c, now: received.addingTimeInterval(15 * 86_400)))
    }

    /// Kept in UserDefaults as JSON: it comes back the same, opponent and all.
    func testAPendingChallengeSurvivesSaving() throws {
        let c = PendingChallenge(runId: 2028, receivedAt: Date(timeIntervalSince1970: 1_764_600_000),
                                 opponent: ChallengeOpponent(deviceModel: "Mac (M5)", os: 3, totalScore: 82_380,
                                                             sections: ["cpu": 13_069, "mem": 9_000, "gpu": 30_000, "ux": 20_000, "ai": 10_311]))
        XCTAssertEqual(try JSONDecoder().decode(PendingChallenge.self, from: JSONEncoder().encode(c)), c)
    }

    func testAnswersAreAskedForAtMostEvery10Minutes() {
        let t = Date(timeIntervalSince1970: 1_764_600_000)
        XCTAssertTrue(Challenge.answersDue(last: nil, now: t))                       // on start
        XCTAssertFalse(Challenge.answersDue(last: t, now: t.addingTimeInterval(9 * 60 + 59)))
        XCTAssertTrue(Challenge.answersDue(last: t, now: t.addingTimeInterval(10 * 60)))
        XCTAssertTrue(Challenge.answersDue(last: t, now: t.addingTimeInterval(-60)))  // the clock went back
    }

    func testAnswersQueryNamesOwnRunsNewestFirst() {
        XCTAssertNil(Challenge.answersQuery([]))
        XCTAssertNil(Challenge.answersQuery([0, -3]))
        XCTAssertEqual(Challenge.answersQuery([2028, 2031, 2028, 0, 2036]), "2036,2028,2031")
        let many = Array(1...250)
        let ids = Challenge.answersQuery(many)!.split(separator: ",")
        XCTAssertEqual(ids.count, 200)
        XCTAssertEqual(ids.first, "250")
        XCTAssertEqual(ids.last, "51")
    }

    func testUnseenAnswersKeepTheServersOrder() {
        func answer(_ id: Int) -> ChallengeAnswer {
            ChallengeAnswer(answer: ChallengeRunRef(id: id, deviceModel: "Pixel 9", os: 2, totalScore: 31_245),
                            challenge: ChallengeRunRef(id: 2036, deviceModel: "iPhone 17 Pro", os: 1, totalScore: 28_001),
                            challengerWon: false, text: "t\(id)")
        }
        let list = [answer(2045), answer(2041), answer(2040), answer(2041)]
        XCTAssertEqual(Challenge.unseen(list, seen: []).map(\.id), [2045, 2041, 2040])
        XCTAssertEqual(Challenge.unseen(list, seen: [2045, 2040]).map(\.id), [2041])
        XCTAssertTrue(Challenge.unseen(list, seen: [2045, 2041, 2040]).isEmpty)
    }

    func testCardTextsAndAnalytics() {
        XCTAssertEqual(Challenge.cardText(opponent: "Mac (M5)", total: "82,380", noun: "phone"),
                       "Mac (M5) scored 82,380. Can your phone beat it?")
        XCTAssertEqual(Challenge.friendText, "A friend challenged you. Take the speed test to answer.")
        XCTAssertEqual(Challenge.marginPct(-0.214), -21)
        XCTAssertEqual(Challenge.marginPct(0.125), 13)
        XCTAssertEqual(Challenge.marginPct(0.004), 0)
        XCTAssertEqual(Challenge.challengerWonCode(true), 1)
        XCTAssertEqual(Challenge.challengerWonCode(false), 0)
        XCTAssertEqual(Challenge.challengerWonCode(nil), -1)
    }

    // MARK: the server's shapes

    private let duelJson = """
        {"opponent": {"id": 2028, "deviceModel": "Mac (M5)", "os": 3, "totalScore": 82380, "createdAt": "2026-12-01T15:55:00Z"},
         "won": false, "margin": -0.214,
         "sections": [{"key": "cpu", "title": "CPU", "mine": 4702, "theirs": 13069},
                      {"key": "mem", "title": "MEMORY", "mine": 9000, "theirs": 9100},
                      {"key": "gpu", "title": "GPU", "mine": 20000, "theirs": 30000},
                      {"key": "ux", "title": "EVERYDAY UX", "mine": 19000, "theirs": 20000},
                      {"key": "ai", "title": "AI", "mine": 12030, "theirs": 10211}],
         "headline": "You beat the Mac (M5) in AI by 12%", "detail": "Overall the Mac (M5) leads, 82,380 to 64,732."}
        """

    func testDecodesTheSubmitAnswer() throws {
        let json = """
            {"id": 2036, "score": 32366, "rank": 6,
             "highlights": [{"text": "The 3rd fastest Android phone tested", "inline": "the 3rd fastest Android phone tested", "kind": "platform"},
                            {"text": "Faster than 78% of phones tested", "inline": "faster than 78% of phones tested", "kind": "board"}],
             "duel": \(duelJson)}
            """
        let r = try JSONDecoder().decode(BenchmarkSubmitResponse.self, from: Data(json.utf8))
        XCTAssertEqual(r.id, 2036)
        XCTAssertEqual(r.rank, 6)
        XCTAssertEqual(r.highlights.map(\.inline), ["the 3rd fastest Android phone tested", "faster than 78% of phones tested"])
        XCTAssertEqual(r.duel?.won, false)
        XCTAssertEqual(r.duel?.opponent.id, 2028)
        XCTAssertEqual(r.duel?.sections.map(\.key), ["cpu", "mem", "gpu", "ux", "ai"])
        XCTAssertEqual(r.duel?.headline, "You beat the Mac (M5) in AI by 12%")

        // no duel, a tie, an older server, and extras it can't read — the submit itself always decodes
        let noDuel = try JSONDecoder().decode(BenchmarkSubmitResponse.self, from: Data(#"{"id": 1, "score": 2, "rank": 3, "highlights": [], "duel": null}"#.utf8))
        XCTAssertNil(noDuel.duel)
        XCTAssertTrue(noDuel.highlights.isEmpty)
        let tie = try JSONDecoder().decode(BenchmarkSubmitResponse.self,
                                           from: Data(#"{"id": 1, "score": 2, "rank": 3, "duel": \#(duelJson.replacingOccurrences(of: "\"won\": false", with: "\"won\": null"))}"#.utf8))
        XCTAssertNotNil(tie.duel)
        XCTAssertNil(tie.duel?.won)
        let old = try JSONDecoder().decode(BenchmarkSubmitResponse.self, from: Data(#"{"id": 1, "score": 2, "rank": 3}"#.utf8))
        XCTAssertEqual(old.rank, 3)
        XCTAssertNil(old.duel)
        let odd = try JSONDecoder().decode(BenchmarkSubmitResponse.self, from: Data(#"{"id": 1, "score": 2, "rank": 3, "highlights": "x", "duel": {"won": 1}}"#.utf8))
        XCTAssertEqual(odd.id, 1)
        XCTAssertTrue(odd.highlights.isEmpty)
        XCTAssertNil(odd.duel)
    }

    func testDecodesARunsPageWithAndWithoutTheNewFields() throws {
        let base = """
            "id": 2036, "createdAt": "2026-12-02T01:15:02.7791714Z", "deviceManufacturer": "Xiaomi", "deviceModel": "Xiaomi 17T Pro",
            "socModel": null, "gpuName": "Mali", "os": 2, "osVersion": "16", "osBuild": null, "appVersion": "2.2.5", "totalScore": 32366,
            "sections": [{"key": "cpu", "title": "CPU", "score": 4702, "groups": []}, {"key": "ai", "title": "AI", "score": 3662, "groups": []}]
            """
        let old = try JSONDecoder().decode(BenchmarkDetail.self, from: Data("{\(base)}".utf8))
        XCTAssertTrue(old.highlights.isEmpty)
        XCTAssertNil(old.challenge)
        XCTAssertTrue(old.answers.isEmpty)
        XCTAssertEqual(ChallengeOpponent(old), ChallengeOpponent(deviceModel: "Xiaomi 17T Pro", os: 2, totalScore: 32_366,
                                                                 sections: ["cpu": 4702, "ai": 3662]))

        let json = """
            {\(base),
             "highlights": [{"text": "Faster than the iPhone XS Max", "inline": "faster than the iPhone XS Max", "kind": "giant"}],
             "challenge": \(duelJson),
             "answers": [{"answer": {"id": 2040, "deviceModel": "Pixel 9", "os": 2, "totalScore": 31245, "createdAt": "2026-12-02T10:00:00Z"},
                          "challenge": {"id": 2036, "deviceModel": "Xiaomi 17T Pro", "os": 2, "totalScore": 28001, "createdAt": "2026-12-01T10:00:00Z"},
                          "challengerWon": false,
                          "text": "The Pixel 9 took your challenge and won: 31,245 to your 28,001. Rematch?"}]}
            """
        let d = try JSONDecoder().decode(BenchmarkDetail.self, from: Data(json.utf8))
        XCTAssertEqual(d.highlights.first?.text, "Faster than the iPhone XS Max")
        XCTAssertEqual(d.challenge?.opponent.deviceModel, "Mac (M5)")
        XCTAssertEqual(d.answers.first?.id, 2040)
        XCTAssertEqual(d.answers.first?.challengerWon, false)
        XCTAssertEqual(d.answers.first?.text, "The Pixel 9 took your challenge and won: 31,245 to your 28,001. Rematch?")
    }

    func testDecodesTheAnswersList() throws {
        let json = """
            [{"answer": {"id": 2040, "deviceModel": "Pixel 9", "os": 2, "totalScore": 31245, "createdAt": "2026-12-02T10:00:00Z"},
              "challenge": {"id": 2036, "deviceModel": "Galaxy A55", "os": 2, "totalScore": 28001, "createdAt": "2026-12-01T10:00:00Z"},
              "challengerWon": null, "text": "The Pixel 9 took your challenge: 31,245 to your 28,001. Dead even."}]
            """
        let list = try JSONDecoder().decode([ChallengeAnswer].self, from: Data(json.utf8))
        XCTAssertEqual(list.count, 1)
        XCTAssertNil(list[0].challengerWon)
        XCTAssertEqual(list[0].challenge.id, 2036)
        XCTAssertEqual(try JSONDecoder().decode([ChallengeAnswer].self, from: Data("[]".utf8)), [])
    }
}
