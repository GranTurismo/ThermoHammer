import Foundation

// ─────────────────────────────────────────────────────────────────────────────
// AUTO-SEND — a finished, verified run goes to the public rankings on its own once the user has agreed (once, in a
// dialog on the result; switchable later on My phone). Only 1 run in 4 was ever sent by hand, so 3 in 4 never got the
// server's "Faster than X%" line, a challenge link or a page. What is sent doesn't change: it is the same submit the
// button makes. Pure logic and the stored answer, Foundation only; the same rules as Android and Windows.
// ─────────────────────────────────────────────────────────────────────────────

/** The user's answer: not asked yet, yes (runs are sent as they finish) or no. */
enum AutoSendState: Equatable { case unset, on, off }

/** What to do as a result is shown: ask the question, send now, or leave the manual Send as it is. */
enum AutoSendAction: Equatable { case ask, send, none }

enum AutoSend {
    /**
     - Parameters:
       - eligible: exactly what the manual Send needs: a verified run, every section scored, online.
       - alreadySent: the run is on the rankings (or its send is under way): never the same run twice.
       - releaseBuild: not a debug build and no automation launch argument (`releaseBuild`).
     */
    static func decide(state: AutoSendState, eligible: Bool, alreadySent: Bool, releaseBuild: Bool) -> AutoSendAction {
        guard releaseBuild, eligible, !alreadySent else { return .none }
        switch state {
        case .unset: return .ask
        case .on: return .send
        case .off: return .none
        }
    }

    /// A release build a person runs: never a debug build, a unit test or a screenshot / simulator check (the launch
    /// arguments AppTelemetry already skips telemetry for), which must not put a run on the live leaderboard.
    static var releaseBuild: Bool {
        #if DEBUG
        return false
        #else
        return !AppTelemetry.isAutomatedOrTestLaunch
        #endif
    }

    // MARK: words (no platform, store or company names: App Store guideline 2.3.10)

    static let askTitle = "Add your score to the public rankings?"
    static let askAdd = "Add it"
    static let askNotNow = "Not now"

    /// `noun`: DS.deviceNoun (phone, iPad, Mac), also the name of the My … tab where the setting is.
    static func askMessage(noun: String) -> String {
        "Your \(noun)'s model, its scores and the test numbers are added to the public rankings, so you can see how it compares. "
            + "No name, account or personal data is sent. Later runs are added automatically. You can change this any time in My \(noun)."
    }

    static let settingLabel = "Add my results to the rankings automatically"
    static let settingHelp = "Your device's model and scores. No name or account."
}

/** The stored answer (UserDefaults; no key = not asked yet). Published, so the dialog and My phone's switch agree. */
final class AutoSendStore: ObservableObject {
    static let shared = AutoSendStore()
    private static let key = "autoSend.state"

    @Published private(set) var state: AutoSendState
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        state = Self.read(defaults)
    }

    /// Stores the answer; `.unset` forgets it (the dialog would ask again).
    func set(_ new: AutoSendState) {
        switch new {
        case .unset: defaults.removeObject(forKey: Self.key)
        case .on: defaults.set(true, forKey: Self.key)
        case .off: defaults.set(false, forKey: Self.key)
        }
        state = new
    }

    static func read(_ defaults: UserDefaults) -> AutoSendState {
        guard let on = defaults.object(forKey: key) as? Bool else { return .unset }
        return on ? .on : .off
    }
}
