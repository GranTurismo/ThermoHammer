import XCTest
@testable import CpuThrottlingTest

/** The share card's links, texts and file names — the same on Android and Windows. */
final class ShareLinksTests: XCTestCase {

    func testLinks() {
        XCTAssertEqual(ShareLinks.run(123), "https://thermohammer.gtgroup.dev/run/123/")
        XCTAssertEqual(ShareLinks.stress(45), "https://thermohammer.gtgroup.dev/stress/45/")
        XCTAssertEqual(ShareLinks.certificate(9), "https://thermohammer.gtgroup.dev/cert/9/")
        // not submitted: the site, never a broken link
        XCTAssertEqual(ShareLinks.run(nil), "https://thermohammer.gtgroup.dev/")
        XCTAssertEqual(ShareLinks.stress(nil), "https://thermohammer.gtgroup.dev/")
    }

    func testDisplayLink() {
        XCTAssertEqual(ShareLinks.display("https://thermohammer.gtgroup.dev/run/123/"), "thermohammer.gtgroup.dev/run/123")
        XCTAssertEqual(ShareLinks.display("https://thermohammer.gtgroup.dev/"), "thermohammer.gtgroup.dev")
    }

    func testBenchmarkTexts() {
        XCTAssertEqual(ShareLinks.benchmarkText(device: "iPhone 17 Pro", total: "31,245", url: "U", mine: true, noun: "phone"),
                       "My iPhone 17 Pro scored 31,245 on the ThermoHammer benchmark. Can your phone beat it? U")
        XCTAssertEqual(ShareLinks.benchmarkText(device: "HONOR 600 Pro", total: "28,001", url: "U", mine: false, noun: "phone"),
                       "HONOR 600 Pro scored 28,001 on ThermoHammer. Can your phone beat it? U")
    }

    func testBenchmarkTextWithItsRank() {
        XCTAssertEqual(ShareLinks.benchmarkText(device: "Mac (M5)", total: "98,795", url: "U", mine: true, noun: "Mac", rank: 3),
                       "My Mac (M5) scored 98,795 on the ThermoHammer benchmark — #3 on the leaderboard. Can your Mac beat it? U")
        XCTAssertEqual(ShareLinks.benchmarkText(device: "X", total: "1", url: "U", mine: true, noun: "phone", rank: 0),
                       ShareLinks.benchmarkText(device: "X", total: "1", url: "U", mine: true, noun: "phone"))
        // a card with a rank but no leaderboard id (not submitted after all) says nothing about a rank
        let card = BenchmarkCard(device: "X", os: "iOS 26", date: nil, chip: nil, total: 1, sections: [], verified: true,
                                 serverId: nil, mine: true, rank: 4)
        XCTAssertFalse(ShareCard.benchmark(card).text.contains("#4"))
    }

    /// A just-submitted run with highlights: the best one's inline form takes the rank's place.
    func testBenchmarkTextWithItsHighlight() {
        XCTAssertEqual(ShareLinks.benchmarkText(device: "Xiaomi 17T Pro", total: "32,366", url: "U", mine: true, noun: "phone", rank: 6,
                                                highlight: "the 3rd fastest Android phone tested"),
                       "My Xiaomi 17T Pro scored 32,366 on the ThermoHammer benchmark — the 3rd fastest Android phone tested. Can your phone beat it? U")
        // no highlight: today's texts, with or without the rank
        XCTAssertEqual(ShareLinks.benchmarkText(device: "Mac (M5)", total: "98,795", url: "U", mine: true, noun: "Mac", rank: 3, highlight: nil),
                       "My Mac (M5) scored 98,795 on the ThermoHammer benchmark — #3 on the leaderboard. Can your Mac beat it? U")
        XCTAssertEqual(ShareLinks.benchmarkText(device: "X", total: "1", url: "U", mine: true, noun: "phone", highlight: nil),
                       ShareLinks.benchmarkText(device: "X", total: "1", url: "U", mine: true, noun: "phone"))
        // someone else's run never gets one
        XCTAssertEqual(ShareLinks.benchmarkText(device: "HONOR 600 Pro", total: "28,001", url: "U", mine: false, noun: "phone", rank: 2, highlight: "h"),
                       "HONOR 600 Pro scored 28,001 on ThermoHammer. Can your phone beat it? U")
        // a card without a leaderboard id mentions neither its rank nor its highlight
        let card = BenchmarkCard(device: "X", os: "iOS 26", date: nil, chip: nil, total: 1, sections: [], verified: true,
                                 serverId: nil, mine: true, rank: 4, highlight: "the fastest phone tested")
        XCTAssertFalse(ShareCard.benchmark(card).text.contains("fastest"))
        XCTAssertFalse(ShareCard.benchmark(card).text.contains("#4"))
        let onBoard = BenchmarkCard(device: "X", os: "iOS 26", date: nil, chip: nil, total: 1, sections: [], verified: true,
                                    serverId: 77, mine: true, rank: 4, highlight: "the fastest phone tested")
        XCTAssertTrue(ShareCard.benchmark(onBoard).text.contains(" — the fastest phone tested. "))
        XCTAssertFalse(ShareCard.benchmark(onBoard).text.contains("#4"))
    }

    /// SEND IT BACK after a duel: won, lost, tied.
    func testDuelTexts() {
        XCTAssertEqual(ShareLinks.duelText(device: "iPhone 17 Pro", opponent: "Pixel 9", mine: "31,245", theirs: "28,001", won: true, url: "U", noun: "phone"),
                       "My iPhone 17 Pro beat the Pixel 9 on ThermoHammer: 31,245 to 28,001. Can your phone beat it? U")
        XCTAssertEqual(ShareLinks.duelText(device: "iPhone 14", opponent: "Mac (M5)", mine: "64,732", theirs: "82,380", won: false, url: "U", noun: "phone"),
                       "My iPhone 14 took on the Mac (M5) on ThermoHammer: 64,732 to 82,380. Can your phone beat us both? U")
        XCTAssertEqual(ShareLinks.duelText(device: "Mac (M4)", opponent: "Mac (M5)", mine: "81,900", theirs: "82,380", won: nil, url: "U", noun: "Mac"),
                       "My Mac (M4) tied with the Mac (M5) on ThermoHammer: 81,900 to 82,380. Can your Mac beat us both? U")
    }

    func testStressTexts() {
        XCTAssertEqual(ShareLinks.stressText(device: "iPhone 17 Pro", capacity: 86.6, minutes: 15, url: "U", mine: true, noun: "phone"),
                       "My iPhone 17 Pro kept 87% of its speed through a 15-minute ThermoHammer stress test. Can your phone do better? U")
        XCTAssertEqual(ShareLinks.stressText(device: "Pixel 9", capacity: 71.2, minutes: 5, url: "U", mine: false, noun: "phone"),
                       "Pixel 9 kept 71% of its speed through a 5-minute ThermoHammer stress test. U")
        XCTAssertEqual(ShareLinks.challengeLine(noun: "phone", total: "82,380"), "Can your phone beat 82,380?")
        XCTAssertEqual(ShareLinks.challengeLine(noun: "Mac", total: nil), "Can your Mac do better?")
        XCTAssertEqual(ShareLinks.certificateText(device: "iPhone 15", url: "U"), "Health certificate for my iPhone 15: U")
    }

    func testFileNames() {
        var c = DateComponents()
        c.year = 2026; c.month = 11; c.day = 12; c.hour = 15; c.minute = 7
        let date = Calendar(identifier: .gregorian).date(from: c)!
        XCTAssertEqual(ShareLinks.slug("Mac (M5)"), "mac-m5")
        XCTAssertEqual(ShareLinks.slug("iPhone 17 Pro Max"), "iphone-17-pro-max")
        XCTAssertEqual(ShareLinks.slug("  ***  "), "device")
        XCTAssertEqual(ShareLinks.csvFileName(stress: true, device: "iPhone 17 Pro", date: date), "thermohammer-stress-iphone-17-pro-20261112-1507.csv")
        XCTAssertEqual(ShareLinks.csvFileName(stress: false, device: "Mac (M5)", date: date), "thermohammer-benchmark-mac-m5-20261112-1507.csv")
        XCTAssertEqual(ShareLinks.imageFileName(stress: false, serverId: 123, date: date), "thermohammer-run-123.png")
        XCTAssertEqual(ShareLinks.imageFileName(stress: true, serverId: nil, date: Date(timeIntervalSince1970: 1_762_000_000)),
                       "thermohammer-stress-1762000000.png")
        XCTAssertEqual(ShareLinks.cardDate(date), "12 Nov 2026")
    }
}
