import XCTest
@testable import CpuThrottlingTest

/** Auto-send: when a finished run goes to the rankings on its own (on by default, only an explicit off stops it), the stored
 *  switch, and the words of its row on My phone — the same rules and cases as the Android and Windows apps. Pure functions
 *  and fakes only: nothing here sends anything. */
final class AutoSendTests: XCTestCase {

    private let key = "autoSend.state"

    private func decide(_ state: AutoSendState, eligible: Bool = true, sent: Bool = false, release: Bool = true) -> AutoSendAction {
        AutoSend.decide(state: state, eligible: eligible, alreadySent: sent, releaseBuild: release)
    }

    // MARK: decide

    func testASwitchNeverTouchedSendsLikeOn() { XCTAssertEqual(decide(.unset), .send) }
    func testSendsWhenOn() { XCTAssertEqual(decide(.on), .send) }
    func testLeavesTheButtonWhenExplicitlyOff() { XCTAssertEqual(decide(.off), .none) }

    func testNothingForARunThatCantBeSentToday() {
        for s in [AutoSendState.unset, .on, .off] { XCTAssertEqual(decide(s, eligible: false), .none, "\(s)") }
    }

    func testNothingForARunAlreadySent() {
        for s in [AutoSendState.unset, .on, .off] { XCTAssertEqual(decide(s, sent: true), .none, "\(s)") }
    }

    func testNothingInADebugBuildOrAnAutomationLaunch() {
        for s in [AutoSendState.unset, .on, .off] { XCTAssertEqual(decide(s, release: false), .none, "\(s)") }
    }

    /// Every one of the 3 × 2 × 2 × 2 combinations against the rule written out the other way round.
    func testTheWholeTable() {
        for s in [AutoSendState.unset, .on, .off] {
            for eligible in [false, true] {
                for sent in [false, true] {
                    for release in [false, true] {
                        let expected: AutoSendAction = release && eligible && !sent && s != .off ? .send : .none
                        XCTAssertEqual(decide(s, eligible: eligible, sent: sent, release: release), expected,
                                       "state \(s), eligible \(eligible), sent \(sent), release \(release)")
                    }
                }
            }
        }
    }

    func testOnlyAnExplicitOffIsOff() {
        XCTAssertTrue(AutoSendState.unset.isOn)
        XCTAssertTrue(AutoSendState.on.isOn)
        XCTAssertFalse(AutoSendState.off.isOn)
    }

    /// Unit tests run in a debug build and under XCTest: this process is never a release build a person runs.
    func testATestProcessIsNeverAReleaseBuild() { XCTAssertFalse(AutoSend.releaseBuild) }

    // MARK: the stored switch

    private func defaults() throws -> (UserDefaults, () -> Void) {
        let name = "autosend-tests-\(UUID().uuidString)"
        let d = try XCTUnwrap(UserDefaults(suiteName: name))
        return (d, { d.removePersistentDomain(forName: name) })
    }

    func testNoKeyMeansNeverTouchedWhichIsOn() throws {
        let (d, clean) = try defaults()
        defer { clean() }
        XCTAssertEqual(AutoSendStore.read(d), .unset)
        XCTAssertEqual(AutoSendStore(defaults: d).state, .unset)
        XCTAssertNil(d.object(forKey: key))
        XCTAssertEqual(decide(AutoSendStore(defaults: d).state), .send)     // a fresh install sends
        XCTAssertTrue(AutoSendStore(defaults: d).state.isOn)                // and My phone's switch shows on
    }

    func testTheChoiceSurvivesARestart() throws {
        let (d, clean) = try defaults()
        defer { clean() }
        let store = AutoSendStore(defaults: d)
        store.set(.on)
        XCTAssertEqual(store.state, .on)
        XCTAssertEqual(AutoSendStore(defaults: d).state, .on)              // a new launch reads it back
        XCTAssertEqual(d.object(forKey: key) as? Bool, true)               // on is written out, not left to the default
        store.set(.off)
        XCTAssertEqual(AutoSendStore(defaults: d).state, .off)
        XCTAssertEqual(d.object(forKey: key) as? Bool, false)              // off is stored, not forgotten
        store.set(.on)
        XCTAssertEqual(AutoSendStore.read(d), .on)
        store.set(.unset)
        XCTAssertEqual(AutoSendStore(defaults: d).state, .unset)
        XCTAssertNil(d.object(forKey: key))
    }

    /// A value that isn't the on/off the switch writes is no "off": the device keeps the default, on.
    func testAnUnreadableValueIsTheDefaultOn() throws {
        let (d, clean) = try defaults()
        defer { clean() }
        for garbage: Any in ["off", "garbage", "", 7, 2.5, [1, 2], Data([0, 1])] {
            d.set(garbage, forKey: key)
            XCTAssertEqual(AutoSendStore.read(d), .unset, "\(garbage)")
            XCTAssertEqual(AutoSendStore(defaults: d).state, .unset, "\(garbage)")
            XCTAssertEqual(decide(AutoSendStore(defaults: d).state), .send, "\(garbage)")
        }
    }

    /// An answer from the one-time question of 2.3.1 (stored the same way) still counts: an earlier "Not now" stays off.
    func testAnEarlierAnswerIsKept() throws {
        let (d, clean) = try defaults()
        defer { clean() }
        d.set(false, forKey: key)
        XCTAssertEqual(AutoSendStore(defaults: d).state, .off)
        XCTAssertEqual(decide(AutoSendStore(defaults: d).state), .none)
        d.set(true, forKey: key)
        XCTAssertEqual(AutoSendStore(defaults: d).state, .on)
        XCTAssertEqual(decide(AutoSendStore(defaults: d).state), .send)
    }

    /// The switch on My phone drives decide the way the screens use it: sends from the start, stops only once turned off.
    func testTheSwitchDecidesWhatComesNext() throws {
        let (d, clean) = try defaults()
        defer { clean() }
        let store = AutoSendStore(defaults: d)
        XCTAssertEqual(decide(store.state), .send)
        store.set(.off)                          // the switch turned off on My phone
        XCTAssertEqual(decide(store.state), .none)
        store.set(.on)                           // and back on
        XCTAssertEqual(decide(store.state), .send)
    }

    // MARK: words

    func testTheSwitchsWords() {
        XCTAssertEqual(AutoSend.settingLabel, "Share results with the rankings")   // the simple design's wording
        XCTAssertEqual(AutoSend.settingHelp, "Your device's model, specs and scores. No name or account.")
        XCTAssertEqual(AutoSend.settingHelp(on: true, noun: "iPhone"), "Your iPhone's model, specs and scores. No name or account.")
        XCTAssertEqual(AutoSend.settingHelp(on: false, noun: "Mac"), "Results stay on this Mac.")
    }

    /// App Store guideline 2.3.10: nothing in the app names another platform, a PC, or another company's store.
    func testNoPlatformOrStoreNames() {
        for text in [AutoSend.settingLabel, AutoSend.settingHelp, AutoSend.settingHelp(on: true, noun: "iPad"), AutoSend.settingHelp(on: false, noun: "iPhone")] {
            for word in ["Android", "Windows", "Google", "Microsoft", "PC", "Pixel", "Galaxy"] {
                XCTAssertFalse(text.contains(word), "\(word) in: \(text)")
            }
        }
    }
}
