import Foundation
import UIKit
#if !DEBUG
import FirebaseAnalytics
import FirebaseCore
import FirebaseCrashlytics
import MetricKit
#endif

/// Production-only Firebase Analytics and Crashlytics wrapper.
/// Never called from worker loops or measured ticks — only at run boundaries and uploads.
enum AppTelemetry {
    private static var configured = false

    /// A unit test or a simulator / screenshot check (`simctl launch … -flag`): no telemetry, and no auto-send (AutoSend).
    static var isAutomatedOrTestLaunch: Bool {
        let env = ProcessInfo.processInfo.environment
        if env["XCTestConfigurationFilePath"] != nil { return true }
        let args = ProcessInfo.processInfo.arguments
        let flags = ["-autoBenchmark", "-benchFrom", "-welcomePage", "-welcomeTour", "-lostSpeed", "-lostSpeedStart",
                     "-askForRating", "-myRuns", "-benchmarkPicked", "-tab", "-screen", "-npuReport", "-tfliteRealGpuName"]
        return flags.contains { args.contains($0) }
    }

    private static func clip(_ s: String, maxLen: Int = 100) -> String {
        s.count <= maxLen ? s : String(s.prefix(maxLen))
    }

    static func configureIfProduction() {
        #if !DEBUG
        guard !configured, !isAutomatedOrTestLaunch else { return }
        guard Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil else { return }
        FirebaseApp.configure()
        configured = true

        #if targetEnvironment(macCatalyst)
        let platform = "macos_catalyst"
        #else
        let platform = LeaderboardService.isMac ? "ipados_on_mac" : "ios"
        #endif
        let model = LeaderboardService.shared.getDeviceModelName()
        let soc = StressEngine.socModel()
        let ramGb = Int((Double(ProcessInfo.processInfo.physicalMemory) / 1e9).rounded())
        let osVer = "\(LeaderboardService.isMac ? "macOS/iPadOS" : "iOS") \(UIDevice.current.systemVersion)"
        let appVer = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"

        Analytics.setUserProperty(platform, forName: "app_platform")
        Analytics.setUserProperty(clip(model, maxLen: 36), forName: "device_model")
        if !soc.isEmpty { Analytics.setUserProperty(clip(soc, maxLen: 36), forName: "soc_or_cpu") }
        Analytics.setUserProperty("\(ramGb)", forName: "ram_gb")
        Analytics.setUserProperty(clip(osVer, maxLen: 36), forName: "os_version")
        Analytics.setUserProperty(clip(appVer, maxLen: 36), forName: "app_version")

        let crash = Crashlytics.crashlytics()
        crash.setCustomValue(platform, forKey: "app_platform")
        crash.setCustomValue(model, forKey: "device_model")
        if !soc.isEmpty { crash.setCustomValue(soc, forKey: "soc_or_cpu") }
        setPhaseContext(mode: "idle", section: "none")
        MXMetricManager.shared.add(ExitReports.shared)   // iOS's own word on how the app ended (exits, crashes, hangs)
        #endif
    }

    /**
     * A benchmark the app went away in the middle of, last launch (RunTrace): where it was, in which state, and how
     * near iOS's memory limit. Sent to Analytics (`benchmark_interrupted`) and to Crashlytics as a non-fatal, grouped by
     * the app's state at the end (1 active, 2 inactive, 3 background), which shows the device and its free memory.
     * Called at every launch: a trace is always removed, sent only where telemetry runs.
     */
    static func reportInterruptedRun() {
        guard let t = RunTrace.takeLeftover() else { return }
        #if !DEBUG
        guard configured else { return }
        func int(_ k: String) -> Int { (t[k] as? NSNumber)?.intValue ?? -1 }
        func str(_ k: String) -> String { clip(t[k] as? String ?? "?") }
        let started = t["started"] as? Double ?? 0, at = t["at"] as? Double ?? started
        let secondsIn = Int(max(0, at - started))
        let state = str("state"), test = str("test")
        let params: [String: Any] = [
            "section": str("section"), "test": test, "state": state,
            "left_front": t["leftFront"] as? Bool == true ? 1 : 0,
            "terminated": t["terminated"] as? Bool == true ? 1 : 0,
            "seconds_in": secondsIn,
            "avail_min_mb": int("availMinMb"), "footprint_max_mb": int("footMaxMb"), "limit_mb": int("limitMb"),
            "thermal_max": int("thermalMax"),
            "run_version": str("version"),
        ]
        Analytics.logEvent("benchmark_interrupted", parameters: params)
        let code = ["active": 1, "inactive": 2, "background": 3][state] ?? 0
        let what = "The app went away during \(test), \(secondsIn) s into the benchmark, \(state)"
            + (int("availMinMb") >= 0 ? "; lowest free memory \(int("availMinMb")) MB of a \(int("limitMb")) MB limit" : "")
        Crashlytics.crashlytics().record(error: NSError(domain: "BenchmarkInterrupted", code: code,
                                                        userInfo: params.merging([NSLocalizedDescriptionKey: what]) { a, _ in a }))
        #endif
    }

    static func setPhaseContext(mode: String, section: String) {
        #if !DEBUG
        guard configured else { return }
        let crash = Crashlytics.crashlytics()
        crash.setCustomValue(mode, forKey: "active_mode")
        crash.setCustomValue(section, forKey: "active_section")
        #endif
    }

    static func clearPhaseContext() {
        setPhaseContext(mode: "idle", section: "none")
    }

    static func logStressStarted(mode: String, durationMin: Int, threading: String) {
        setPhaseContext(mode: "stress", section: "stress_\(mode)")
        #if !DEBUG
        guard configured else { return }
        Analytics.logEvent("stress_started", parameters: [
            "mode": clip(mode),
            "duration_min": durationMin,
            "threads": clip(threading),
        ])
        #endif
    }

    static func logStressFinished(mode: String, durationMin: Int, status: String, verified: Bool, capacity: Double) {
        clearPhaseContext()
        #if !DEBUG
        guard configured else { return }
        Analytics.logEvent("stress_finished", parameters: [
            "mode": clip(mode),
            "duration_min": durationMin,
            "status": clip(status),
            "verified": verified ? 1 : 0,
            "delivered_capacity": capacity,
        ])
        #endif
    }

    static func logBenchmarkStarted(partial: Bool) {
        setPhaseContext(mode: "benchmark", section: "preparing")
        #if !DEBUG
        guard configured else { return }
        Analytics.logEvent("benchmark_started", parameters: [
            "mode": partial ? "partial" : "full",
        ])
        #endif
    }

    static func logBenchmarkFinished(status: String, totalScore: Int, verified: Bool, durationSec: Int) {
        clearPhaseContext()
        #if !DEBUG
        guard configured else { return }
        Analytics.logEvent("benchmark_finished", parameters: [
            "status": clip(status),
            "total_score": totalScore,
            "verified": verified ? 1 : 0,
            "duration_s": durationSec,
        ])
        #endif
    }

    static func logResultUploaded(kind: String, success: Bool) {
        #if !DEBUG
        guard configured else { return }
        Analytics.logEvent("result_uploaded", parameters: [
            "kind": clip(kind),
            "success": success ? 1 : 0,
        ])
        #endif
    }

    /// The share sheet opened for one of this device's runs: `kind` benchmark, stress or certificate; `onBoard` the run is
    /// on the leaderboard, so the text links to its own page (otherwise to the site's front page).
    static func logResultShared(kind: String, onBoard: Bool) {
        #if !DEBUG
        guard configured else { return }
        Analytics.logEvent("result_shared", parameters: [
            "kind": clip(kind),
            "on_board": onBoard ? 1 : 0,
        ])
        #endif
    }

    /// A challenge came in: `source` link (a thermohammer:// link) or board (TAKE THE CHALLENGE on a leaderboard run).
    static func logChallengeOpened(source: String) {
        #if !DEBUG
        guard configured else { return }
        Analytics.logEvent("challenge_opened", parameters: ["source": clip(source)])
        #endif
    }

    /// A benchmark answered the pending challenge: `won` this run won (a tie is 0); `marginPct` its total against the
    /// challenger's, in whole percent (−21 = 21 % behind).
    static func logChallengeAnswered(won: Bool, marginPct: Int) {
        #if !DEBUG
        guard configured else { return }
        Analytics.logEvent("challenge_answered", parameters: [
            "won": won ? 1 : 0,
            "margin_pct": marginPct,
        ])
        #endif
    }

    /// CHALLENGE ANSWERED seen (OK): `challengerWon` 1 this device's run won, 0 it lost, −1 a tie.
    static func logChallengeAnswerSeen(challengerWon: Int) {
        #if !DEBUG
        guard configured else { return }
        Analytics.logEvent("challenge_answer_seen", parameters: ["challenger_won": challengerWon])
        #endif
    }

    /// The share sheet opened with a challenge: `place` result ("Challenge a friend" on a run on the rankings) or duel
    /// ("Send it back" after answering one).
    static func logChallengeSent(place: String) {
        #if !DEBUG
        guard configured else { return }
        Analytics.logEvent("challenge_sent", parameters: ["where": clip(place)])
        #endif
    }

    /// The one-time question before auto-send: `add` ADD IT, otherwise NOT NOW.
    static func logAutoSendChoice(add: Bool) {
        #if !DEBUG
        guard configured else { return }
        Analytics.logEvent("auto_send_choice", parameters: ["choice": add ? "add" : "not_now"])
        #endif
    }

    /// The switch on My phone was turned `on` or off.
    static func logAutoSendSetting(on: Bool) {
        #if !DEBUG
        guard configured else { return }
        Analytics.logEvent("auto_send_setting", parameters: ["on": on ? 1 : 0])
        #endif
    }
}

#if !DEBUG
/**
 * MetricKit: iOS's own account of how the app ended, which Crashlytics can't see — memory-limit and watchdog exits, and
 * (iOS 15+) crash diagnostics the next launch after. Exit counts come once a day. Everything goes to Analytics; a day
 * with an abnormal exit, and each crash diagnostic, also goes to Crashlytics as a non-fatal (domains "AppExits" and
 * "MetricKitCrash"), where it shows with the device.
 */
final class ExitReports: NSObject, MXMetricManagerSubscriber {
    static let shared = ExitReports()

    private func clip(_ s: String) -> String { s.count <= 100 ? s : String(s.prefix(100)) }

    func didReceive(_ payloads: [MXMetricPayload]) {
        for p in payloads {
            guard let exits = p.applicationExitMetrics else { continue }
            let fg = exits.foregroundExitData, bg = exits.backgroundExitData
            let counts: [String: Int] = [
                "fg_normal": fg.cumulativeNormalAppExitCount,
                "fg_memory_limit": fg.cumulativeMemoryResourceLimitExitCount,
                "fg_watchdog": fg.cumulativeAppWatchdogExitCount,
                "fg_bad_access": fg.cumulativeBadAccessExitCount,
                "fg_illegal_instruction": fg.cumulativeIllegalInstructionExitCount,
                "fg_abnormal": fg.cumulativeAbnormalExitCount,
                "bg_normal": bg.cumulativeNormalAppExitCount,
                "bg_memory_pressure": bg.cumulativeMemoryPressureExitCount,
                "bg_memory_limit": bg.cumulativeMemoryResourceLimitExitCount,
                "bg_cpu_limit": bg.cumulativeCPUResourceLimitExitCount,
                "bg_watchdog": bg.cumulativeAppWatchdogExitCount,
                "bg_task_timeout": bg.cumulativeBackgroundTaskAssertionTimeoutExitCount,
                "bg_suspended_locked_file": bg.cumulativeSuspendedWithLockedFileExitCount,
                "bg_bad_access": bg.cumulativeBadAccessExitCount,
                "bg_abnormal": bg.cumulativeAbnormalExitCount,
            ]
            var params: [String: Any] = counts
            params["app_version"] = clip(p.latestApplicationVersion)
            Analytics.logEvent("app_exits", parameters: params)
            let abnormal = ["fg_memory_limit", "fg_watchdog", "fg_bad_access", "fg_illegal_instruction", "fg_abnormal"]
                .reduce(0) { $0 + (counts[$1] ?? 0) }
            if abnormal > 0 {
                let what = "iOS ended the app in front \(abnormal) time(s) in a day: memory limit \(counts["fg_memory_limit"] ?? 0), "
                    + "watchdog \(counts["fg_watchdog"] ?? 0), bad access \(counts["fg_bad_access"] ?? 0), other \(counts["fg_abnormal"] ?? 0)"
                Crashlytics.crashlytics().record(error: NSError(domain: "AppExits", code: 0,
                                                                userInfo: params.merging([NSLocalizedDescriptionKey: what]) { a, _ in a }))
            }
        }
    }

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        for p in payloads {
            for c in p.crashDiagnostics ?? [] {
                let params: [String: Any] = [
                    "app_version": clip(c.applicationVersion),
                    "exception_type": c.exceptionType?.intValue ?? -1,
                    "signal": c.signal?.intValue ?? -1,
                    "termination": clip(c.terminationReason ?? ""),
                ]
                Analytics.logEvent("app_crash_diag", parameters: params)
                let what = "MetricKit crash: exception \(c.exceptionType?.intValue ?? -1), signal \(c.signal?.intValue ?? -1)"
                    + (c.terminationReason.map { ", \($0)" } ?? "")
                Crashlytics.crashlytics().record(error: NSError(domain: "MetricKitCrash", code: c.signal?.intValue ?? 0,
                                                                userInfo: params.merging([NSLocalizedDescriptionKey: what]) { a, _ in a }))
            }
            for h in p.hangDiagnostics ?? [] {
                Analytics.logEvent("app_hang_diag", parameters: [
                    "app_version": clip(h.applicationVersion),
                    "hang_s": Int(h.hangDuration.converted(to: .seconds).value.rounded()),
                ])
            }
        }
    }
}
#endif
