import Foundation

// ─────────────────────────────────────────────────────────────────────────────
// AUTO-SEND — a finished, verified run goes to the public rankings on its own, ON BY DEFAULT: no question, no warning.
// Only 1 run in 4 was ever sent by hand, so 3 in 4 never got the server's "Faster than X%" line, a challenge link or a
// page; the rankings should hold every run that can be sent. Whoever wants it off turns the switch on My phone off, and
// only that explicit "off" stops it. What is sent doesn't change: it is the same submit the button makes. Pure logic and
// the stored switch, Foundation only; the same rules as Android and Windows.
// ─────────────────────────────────────────────────────────────────────────────

/**
 What the My phone switch says: never touched (`unset`: nothing stored, or something unreadable), or explicitly on or off.
 `unset` behaves as on; only `off` (written by turning the switch off) stops auto-send.
 */
enum AutoSendState: Equatable {
    case unset, on, off

    /// Whether runs are sent as they finish: everything but an explicit off, so a phone that never answered sends.
    var isOn: Bool { self != .off }
}

/** What to do as a result is shown: send it now, or leave the manual Send as it is. */
enum AutoSendAction: Equatable { case send, none }

enum AutoSend {
    /**
     - Parameters:
       - eligible: exactly what the manual Send needs: a verified run, every section scored, online.
       - alreadySent: the run is on the rankings (or its send is under way): never the same run twice.
       - releaseBuild: not a debug build and no automation launch argument (`releaseBuild`).
     */
    static func decide(state: AutoSendState, eligible: Bool, alreadySent: Bool, releaseBuild: Bool) -> AutoSendAction {
        guard releaseBuild, eligible, !alreadySent else { return .none }
        return state.isOn ? .send : .none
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

    static let settingLabel = "Share results with the rankings"
    static let settingHelp = "Your device's model, specs and scores. No name or account."

    /// The line under the switch, for this device's own noun ("iPhone", "iPad", "Mac"); off, where the results stay.
    static func settingHelp(on: Bool, noun: String) -> String {
        on ? "Your \(noun)'s model, specs and scores. No name or account." : "Results stay on this \(noun)."
    }
}

/**
 The stored switch (UserDefaults; no key, or a value that isn't a Bool, = never touched = on). Published, so My phone's
 switch follows it.
 */
final class AutoSendStore: ObservableObject {
    static let shared = AutoSendStore()
    private static let key = "autoSend.state"

    @Published private(set) var state: AutoSendState
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        state = Self.read(defaults)
    }

    /// Stores the choice; `.unset` forgets it (back to the default, on). The switch always writes an explicit on or off.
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
