package com.example.thermohammer.telemetry

import android.app.ActivityManager
import android.content.Context
import android.os.Build
import android.os.Bundle
import com.google.firebase.analytics.FirebaseAnalytics
import com.google.firebase.crashlytics.FirebaseCrashlytics
import kotlin.math.roundToInt

/**
 * Production-only Firebase Analytics and Crashlytics wrapper.
 * Never called from worker loops or measured ticks — only at run boundaries and uploads.
 */
object AppTelemetry {
    @Volatile
    private var analytics: FirebaseAnalytics? = null

    private fun clipParam(value: String, maxLen: Int = 100): String =
        if (value.length <= maxLen) value else value.take(maxLen)

    private fun logEvent(name: String, block: Bundle.() -> Unit) {
        val fa = analytics ?: return
        try {
            fa.logEvent(name, Bundle().apply(block))
        } catch (_: Exception) {
        }
    }

    fun init(context: Context, deviceModel: String, socModel: String) {
        if (analytics != null) return
        try {
            val appCtx = context.applicationContext
            val fa = FirebaseAnalytics.getInstance(appCtx)
            analytics = fa

            val version = appCtx.packageManager.getPackageInfo(appCtx.packageName, 0).versionName ?: "?"
            val memInfo = ActivityManager.MemoryInfo()
            (appCtx.getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager)?.getMemoryInfo(memInfo)
            val ramGb = (memInfo.totalMem / 1e9).roundToInt()

            fa.setUserProperty("app_platform", "android")
            fa.setUserProperty("device_model", clipParam(deviceModel, 36))
            if (socModel.isNotBlank()) fa.setUserProperty("soc_or_cpu", clipParam(socModel, 36))
            fa.setUserProperty("ram_gb", ramGb.toString())
            fa.setUserProperty("os_version", clipParam("Android ${Build.VERSION.RELEASE}", 36))
            fa.setUserProperty("app_version", clipParam(version, 36))

            val crash = FirebaseCrashlytics.getInstance()
            crash.setCustomKey("app_platform", "android")
            crash.setCustomKey("device_model", deviceModel)
            if (socModel.isNotBlank()) crash.setCustomKey("soc_or_cpu", socModel)
            crash.setCustomKey("active_mode", "idle")
            crash.setCustomKey("active_section", "none")
        } catch (_: Exception) {
        }
    }

    fun setPhaseContext(mode: String, section: String) {
        try {
            val crash = FirebaseCrashlytics.getInstance()
            crash.setCustomKey("active_mode", mode)
            crash.setCustomKey("active_section", section)
        } catch (_: Exception) {
        }
    }

    fun clearPhaseContext() = setPhaseContext("idle", "none")

    fun logStressStarted(mode: String, durationMin: Int, threading: String) {
        setPhaseContext("stress", "stress_$mode")
        logEvent("stress_started") {
            putString("mode", clipParam(mode))
            putLong("duration_min", durationMin.toLong())
            putString("threads", clipParam(threading))
        }
    }

    fun logStressFinished(mode: String, durationMin: Int, status: String, verified: Boolean, capacity: Double) {
        clearPhaseContext()
        logEvent("stress_finished") {
            putString("mode", clipParam(mode))
            putLong("duration_min", durationMin.toLong())
            putString("status", clipParam(status))
            putLong("verified", if (verified) 1L else 0L)
            putDouble("delivered_capacity", capacity)
        }
    }

    fun logBenchmarkStarted(partial: Boolean) {
        setPhaseContext("benchmark", "preparing")
        logEvent("benchmark_started") {
            putString("mode", if (partial) "partial" else "full")
        }
    }

    fun logBenchmarkFinished(status: String, totalScore: Int, verified: Boolean, durationSec: Int) {
        clearPhaseContext()
        logEvent("benchmark_finished") {
            putString("status", clipParam(status))
            putLong("total_score", totalScore.toLong())
            putLong("verified", if (verified) 1L else 0L)
            putLong("duration_s", durationSec.toLong())
        }
    }

    fun logResultUploaded(kind: String, success: Boolean) {
        logEvent("result_uploaded") {
            putString("kind", clipParam(kind))
            putLong("success", if (success) 1L else 0L)
        }
    }

    /**
     * The share sheet opened for a run: [kind] benchmark, stress or certificate; [onBoard] the run is on the leaderboard,
     * so the text links to its own page (otherwise to the site's front page).
     */
    fun logResultShared(kind: String, onBoard: Boolean) {
        logEvent("result_shared") {
            putString("kind", clipParam(kind))
            putLong("on_board", if (onBoard) 1L else 0L)
        }
    }

    /** A challenge became pending: [source] link (thermohammer://challenge/…), referrer (install from it) or board. */
    fun logChallengeOpened(source: String) {
        logEvent("challenge_opened") { putString("source", clipParam(source)) }
    }

    /**
     * A challenge came in, as [logChallengeOpened] (same [source]) under the name the three apps share for measuring the
     * feature: received, then answered, then the challenger seeing the answer.
     */
    fun logChallengeReceived(source: String) {
        logEvent("challenge_received") { putString("source", clipParam(source)) }
    }

    /** A run answered a challenge: [won] null is a tie (logged as 0); [marginPct] = this total / theirs − 1, in %. */
    fun logChallengeAnswered(won: Boolean?, marginPct: Int) {
        logEvent("challenge_answered") {
            putLong("won", if (won == true) 1L else 0L)
            putLong("margin_pct", marginPct.toLong())
        }
    }

    /** The challenger saw who took a challenge: 1 they (the challenger) won, 0 lost, −1 a tie. */
    fun logChallengeAnswerSeen(challengerWon: Boolean?) {
        logEvent("challenge_answer_seen") {
            putLong("challenger_won", when (challengerWon) { true -> 1L; false -> 0L; null -> -1L })
        }
    }

    /** A challenge went out: [where] result ("Challenge a friend" on a run on the board) or duel ("Send it back" after answering one). */
    fun logChallengeSent(where: String) {
        logEvent("challenge_sent") { putString("where", clipParam(where)) }
    }

    /** The one-time "Add your score to the public rankings?" question was answered: [choice] add or not_now. */
    fun logAutoSendChoice(choice: String) {
        logEvent("auto_send_choice") { putString("choice", clipParam(choice)) }
    }

    /** My phone's "add my results automatically" switch was changed: [on] 1 turned on, 0 turned off. */
    fun logAutoSendSetting(on: Boolean) {
        logEvent("auto_send_setting") { putLong("on", if (on) 1L else 0L) }
    }

    /** The "Android updated" notification was posted after a reboot onto a new OS. */
    fun logUpdateNotified() {
        logEvent("update_notified") {}
    }
}
