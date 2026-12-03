import XCTest
import SwiftUI
@testable import CpuThrottlingTest

/** The polish round's pure parts: the thin grouping gap (A3), Home's device title (A2), the comparison words (B1, B2). */
final class PolishTests: XCTestCase {

    // MARK: A3

    func testCommaLocalesAreUnchanged() {
        XCTAssertEqual(ThermoNumber.grouped(13_800, locale: Locale(identifier: "en_US")), "13,800")
        XCTAssertEqual(ThermoNumber.grouped(1_234_567, locale: Locale(identifier: "en_US")), "1,234,567")
        XCTAssertEqual(ThermoNumber.grouped(12_818, locale: Locale(identifier: "de_DE")), "12.818")
        XCTAssertEqual(ThermoNumber.grouped(980, locale: Locale(identifier: "fr_FR")), "980")
    }

    func testSpaceLocalesGetOneNarrowSpace() {
        for id in ["fr_FR", "ru_RU", "ka_GE", "nb_NO", "cs_CZ"] {
            let s = ThermoNumber.grouped(13_800, locale: Locale(identifier: id))
            XCTAssertEqual(s, "13\u{202F}800", id)
            XCTAssertFalse(s.contains(" "), id)
            XCTAssertFalse(s.contains("\u{00A0}"), id)
        }
        XCTAssertEqual(ThermoNumber.grouped(1_234_567, locale: Locale(identifier: "fr_FR")), "1\u{202F}234\u{202F}567")
    }

    func testOtherSeparatorsStay() {
        // Swiss German groups with an apostrophe: not a space, left alone
        let ch = ThermoNumber.grouped(13_800, locale: Locale(identifier: "de_CH"))
        XCTAssertFalse(ch.contains("\u{202F}"))
        XCTAssertEqual(ch.filter(\.isNumber), "13800")
    }

    func testNormalizedOnlyTouchesSpaces() {
        XCTAssertEqual(ThermoNumber.normalized("13 800"), "13\u{202F}800")
        XCTAssertEqual(ThermoNumber.normalized("13\u{00A0}800"), "13\u{202F}800")
        XCTAssertEqual(ThermoNumber.normalized("13\u{2009}800"), "13\u{202F}800")
        XCTAssertEqual(ThermoNumber.normalized("13,800"), "13,800")
        XCTAssertEqual(ThermoNumber.normalized("12 818 points"), "12\u{202F}818 points")   // word spaces stay
        XCTAssertEqual(ThermoNumber.normalized("5 min"), "5 min")
        XCTAssertEqual(SpeedChart.timeLabel(300), "5 min")
        XCTAssertEqual(SpeedChart.timeLabel(150), "2:30")
        XCTAssertEqual(ThermoNumber.grouped(12.5, fraction: 1, locale: Locale(identifier: "en_US")), "12.5")
        XCTAssertEqual(ThermoNumber.grouped(1234.5, fraction: 1, locale: Locale(identifier: "fr_FR")), "1\u{202F}234,5")
    }

    func testMonoCutsOnlyAtTheGap() {
        XCTAssertEqual(ThermoNumber.segments("12\u{202F}818 points"), ["12", "818 points"])
        XCTAssertEqual(ThermoNumber.segments("1 234 567"), ["1", "234", "567"])
        XCTAssertEqual(ThermoNumber.segments("12,818"), ["12,818"])
        XCTAssertEqual(ThermoNumber.segments("5 min"), ["5 min"])
    }

    func testDSPointsUsesTheThinGap() {
        // DS.points follows the device's locale; whatever it is, no full space is left in a score
        let s = DS.points(1_234_567)
        XCTAssertFalse(s.contains(" "))
        XCTAssertFalse(s.contains("\u{00A0}"))
    }

    // MARK: A2

    func testDeviceTitle() {
        XCTAssertEqual(DeviceTitle.shown("iPhone 17 Pro"), .init(title: "iPhone 17 Pro", code: nil))
        XCTAssertEqual(DeviceTitle.shown("iPad Pro 13-inch (M4) Wi-Fi + Cellular"),
                       .init(title: "iPad Pro 13-inch (M4) Wi-Fi + Cellular", code: nil))
        XCTAssertEqual(DeviceTitle.shown("Mac (M5)"), .init(title: "Mac (M5)", code: nil))
        XCTAssertEqual(DeviceTitle.shown("iPhone (iPhone19,7)"), .init(title: "iPhone", code: "iPhone19,7"))
        XCTAssertEqual(DeviceTitle.shown("iPad (iPad17,3)"), .init(title: "iPad", code: "iPad17,3"))
        XCTAssertEqual(DeviceTitle.shown("iPhone19,7"), .init(title: "iPhone", code: "iPhone19,7"))
        XCTAssertEqual(DeviceTitle.shown("Mac16,10"), .init(title: "Mac", code: "Mac16,10"))
        // the shared rule for a code: "_", or one token of letters and digits with 4+ digits
        XCTAssertEqual(DeviceTitle.shown("SM_S938B"), .init(title: "Apple", code: "SM_S938B"))
        XCTAssertEqual(DeviceTitle.shown("A3101"), .init(title: "Apple", code: "A3101"))
        XCTAssertTrue(DeviceTitle.isCode("PLR-AL00"))
        XCTAssertFalse(DeviceTitle.isCode("Pixel 9"))
        XCTAssertFalse(DeviceTitle.isCode("M5"))
        XCTAssertFalse(DeviceTitle.isCode("iPhone 17"))
    }

    // MARK: B1

    func testBenchmarkVerdict() {
        XCTAssertEqual(CompareWords.benchmarkVerdict(totalA: 112_000, totalB: 100_000, nameA: "iPhone 17 Pro", nameB: "iPhone 16",
                                                     sameModel: false), "iPhone 17 Pro is 12% faster overall")
        XCTAssertEqual(CompareWords.benchmarkVerdict(totalA: 80_000, totalB: 100_000, nameA: "iPhone 15", nameB: "Mac (M5)",
                                                     sameModel: false), "Mac (M5) is 25% faster overall")
        // within ±3 %
        XCTAssertEqual(CompareWords.benchmarkVerdict(totalA: 103_000, totalB: 100_000, nameA: "A", nameB: "B", sameModel: false),
                       "About the same overall")
        XCTAssertEqual(CompareWords.benchmarkVerdict(totalA: 100_000, totalB: 103_400, nameA: "A", nameB: "B", sameModel: false),
                       "About the same overall")
        XCTAssertEqual(CompareWords.benchmarkVerdict(totalA: 100_000, totalB: 103_600, nameA: "A", nameB: "B", sameModel: false),
                       "B is 4% faster overall")
        // the same model on both sides
        XCTAssertEqual(CompareWords.benchmarkVerdict(totalA: 90_000, totalB: 100_000, nameA: "iPhone 16", nameB: "iPhone 16",
                                                     sameModel: true), "That run is 11% faster overall")
        XCTAssertEqual(CompareWords.benchmarkVerdict(totalA: 110_000, totalB: 100_000, nameA: "iPhone 16", nameB: "iPhone 16",
                                                     sameModel: true), "This run is 10% faster overall")
    }

    func testSectionLead() {
        XCTAssertEqual(CompareWords.lead(12_000, 10_000)?.side, .a)
        XCTAssertEqual(CompareWords.lead(12_000, 10_000)?.pct, 20)
        XCTAssertEqual(CompareWords.lead(9_000, 10_000)?.side, .b)
        XCTAssertEqual(CompareWords.lead(9_000, 10_000)?.pct, 11)
        XCTAssertNil(CompareWords.lead(nil, 10_000))
        XCTAssertNil(CompareWords.lead(9_000, 0))
        XCTAssertEqual(CompareWords.lead(5_000, 5_000)?.side, .even)
    }

    // MARK: B2

    func testStressHeadline() {
        XCTAssertEqual(CompareWords.stressHeadline(nameA: "iPhone 17 Pro", keptA: 91.6, nameB: "iPhone 15", keptB: 74.2, sameModel: false),
                       "iPhone 17 Pro keeps 92% of its speed, iPhone 15 keeps 74%")
        XCTAssertEqual(CompareWords.stressHeadline(nameA: "iPhone 15", keptA: 80, nameB: "iPhone 15", keptB: 77, sameModel: true),
                       "This run keeps 80% of its speed, that run keeps 77%")
    }

    /// No raw work counts: each curve is against its own start, so two runs with very different units both start near 100 %.
    func testStressFactsAreUnitFree() {
        func run(_ scale: Int, model: String) -> PendingTestResult {
            let stamps = (0..<300).map { i in DeviceHammerStamp(elapsedMs: i * 1000, score: scale - i * scale / 1000, thermalState: i > 200 ? 2 : 1) }
            return PendingTestResult(id: UUID(), timestamp: 0, durationSeconds: 300, testDurationType: 0, testThreadingType: 1,
                                     minStability: 80, finalStability: 85, worstThermalState: 2, stamps: stamps,
                                     deviceModel: model, deviceManufacturer: "Apple", osVersion: "26.1", sessionId: 0, encryptionKey: "")
        }
        let a = StressRunFacts(run(40_000, model: "iPhone 15"), appleHeat: true)
        let b = StressRunFacts(run(9, model: "Mac (M5)"), appleHeat: false)
        XCTAssertEqual(a.percent.first ?? 0, 100, accuracy: 1)
        XCTAssertEqual(b.percent.first ?? 0, 100, accuracy: 12)
        XCTAssertEqual(a.hottest, 2)
        XCTAssertNil(b.hottest)
        XCTAssertEqual(a.lengthS, 300)
        XCTAssertFalse(a.partial)
        XCTAssertEqual(a.name, "Apple iPhone 15")
    }

    func testSpeedSeriesKeepsTheWholeRun() {
        let ms = (0..<1800).map { $0 * 1000 }
        let pct = ms.map { 100 - Double($0) / 60_000 }
        let s = SpeedSeries.of(elapsedMs: ms, percent: pct, color: .white, max: 120)
        XCTAssertLessThanOrEqual(s.points.count, 120)
        XCTAssertEqual(s.points.last?.t ?? 0, 1799, accuracy: 0.5)    // drawn to the run's own end
    }

    // MARK: B4

    func testShareCardFactsNameNoOtherPlatform() {
        let card = BenchmarkCard(device: "iPhone 17 Pro", os: "iOS 26.1", date: Date(timeIntervalSince1970: 1_790_000_000), chip: "A19 Pro",
                                 total: 82_380, sections: [], verified: true, serverId: 12, mine: true)
        for word in ["Android", "Windows", "PC", "Google", "Microsoft"] {
            XCTAssertFalse(card.facts.contains(word), word)
        }
        XCTAssertTrue(card.facts.contains("Verified"))
        XCTAssertTrue(card.facts.contains("Scoring v"))
        let stress = StressCard(device: "iPhone 17 Pro", os: "iOS 26.1", date: nil, chip: nil, capacity: 81.4, minutes: 5, load: "CPU",
                                threads: "MULTI THREAD", curve: [100, 95, 90], durationS: 300, onsetSec: nil, verified: true,
                                serverId: nil, mine: true)
        XCTAssertEqual(stress.headline, "Keeps 81% of its speed over 5 minutes")
        XCTAssertEqual(stress.slowdownText, "None")
        XCTAssertEqual(stress.series.points.last?.t ?? 0, 300, accuracy: 0.01)
    }
}
