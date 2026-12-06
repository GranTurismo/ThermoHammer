import XCTest
@testable import CpuThrottlingTest

/** Auto-send: when a finished run goes to the rankings on its own, the stored answer, and the words of the question — the
 *  same rules and cases as the Android and Windows apps. Pure functions and fakes only: nothing here sends anything. */
final class AutoSendTests: XCTestCase {

    private func decide(_ state: AutoSendState, eligible: Bool = true, sent: Bool = false, release: Bool = true) -> AutoSendAction {
        AutoSend.decide(state: state, eligible: eligible, alreadySent: sent, releaseBuild: release)
    }

    // MARK: decide

    func testAsksOnceWhenNothingWasAnswered() { XCTAssertEqual(decide(.unset), .ask) }
    func testSendsWhenOn() { XCTAssertEqual(decide(.on), .send) }
    func testLeavesTheButtonWhenOff() { XCTAssertEqual(decide(.off), .none) }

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
                        let expected: AutoSendAction
                        if release && eligible && !sent {
                            expected = s == .unset ? .ask : s == .on ? .send : .none
                        } else {
                            expected = .none
                        }
                        XCTAssertEqual(decide(s, eligible: eligible, sent: sent, release: release), expected,
                                       "state \(s), eligible \(eligible), sent \(sent), release \(release)")
                    }
                }
            }
        }
    }

    /// Unit tests run in a debug build and under XCTest: this process is never a release build a person runs.
    func testATestProcessIsNeverAReleaseBuild() { XCTAssertFalse(AutoSend.releaseBuild) }

    // MARK: the stored answer

    private func defaults() throws -> (UserDefaults, () -> Void) {
        let name = "autosend-tests-\(UUID().uuidString)"
        let d = try XCTUnwrap(UserDefaults(suiteName: name))
        return (d, { d.removePersistentDomain(forName: name) })
    }

    func testNoKeyMeansNotAskedYet() throws {
        let (d, clean) = try defaults()
        defer { clean() }
        XCTAssertEqual(AutoSendStore.read(d), .unset)
        XCTAssertEqual(AutoSendStore(defaults: d).state, .unset)
        XCTAssertNil(d.object(forKey: "autoSend.state"))
    }

    func testTheAnswerSurvivesARestart() throws {
        let (d, clean) = try defaults()
        defer { clean() }
        let store = AutoSendStore(defaults: d)
        store.set(.on)
        XCTAssertEqual(store.state, .on)
        XCTAssertEqual(AutoSendStore(defaults: d).state, .on)              // a new launch reads it back
        store.set(.off)
        XCTAssertEqual(AutoSendStore(defaults: d).state, .off)
        XCTAssertEqual(d.object(forKey: "autoSend.state") as? Bool, false)   // off is stored, not forgotten
        store.set(.on)
        XCTAssertEqual(AutoSendStore.read(d), .on)
        store.set(.unset)
        XCTAssertEqual(AutoSendStore(defaults: d).state, .unset)
        XCTAssertNil(d.object(forKey: "autoSend.state"))
    }

    /// The question's answers drive decide the way the screens use them: ask until answered, then never again.
    func testAnswersDecideWhatComesNext() throws {
        let (d, clean) = try defaults()
        defer { clean() }
        let store = AutoSendStore(defaults: d)
        XCTAssertEqual(decide(store.state), .ask)
        store.set(.off)                          // NOT NOW
        XCTAssertEqual(decide(store.state), .none)
        store.set(.on)                           // the switch on My phone, later
        XCTAssertEqual(decide(store.state), .send)
    }

    // MARK: words

    func testTheQuestionsWords() {
        XCTAssertEqual(AutoSend.askTitle, "Add your score to the public rankings?")
        XCTAssertEqual(AutoSend.askAdd, "Add it")
        XCTAssertEqual(AutoSend.askNotNow, "Not now")
        XCTAssertEqual(AutoSend.askMessage(noun: "phone"),
                       "Your phone's model, its scores and the test numbers are added to the public rankings, so you can see how it compares. "
                       + "No name, account or personal data is sent. Later runs are added automatically. You can change this any time in My phone.")
        XCTAssertTrue(AutoSend.askMessage(noun: "Mac").hasSuffix("in My Mac."))
        XCTAssertTrue(AutoSend.askMessage(noun: "iPad").hasSuffix("in My iPad."))
        XCTAssertEqual(AutoSend.settingLabel, "Add my results to the rankings automatically")
        XCTAssertEqual(AutoSend.settingHelp, "Your device's model and scores. No name or account.")
    }

    /// App Store guideline 2.3.10: nothing in the app names another platform, a PC, or another company's store.
    func testNoPlatformOrStoreNames() {
        let all = [AutoSend.askTitle, AutoSend.askAdd, AutoSend.askNotNow, AutoSend.settingLabel, AutoSend.settingHelp]
            + ["phone", "iPad", "Mac"].map { AutoSend.askMessage(noun: $0) }
        for text in all {
            for word in ["Android", "Windows", "Google", "Microsoft", "PC", "Pixel", "Galaxy"] {
                XCTAssertFalse(text.contains(word), "\(word) in: \(text)")
            }
        }
    }
}
