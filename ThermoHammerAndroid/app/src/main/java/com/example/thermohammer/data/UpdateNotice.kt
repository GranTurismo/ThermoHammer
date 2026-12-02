package com.example.thermohammer.data

import android.content.Context

/**
 * After a system update the phone reboots; the "UPDATE DETECTED" card ([BenchmarkUpdateImpact]) then waits on the start
 * screen, but only people who open the app see it. On boot one notification says so — once per OS transition, and not
 * for a transition the card was already dismissed for. Pure logic, no Android; [UpdateNoticeStore] keeps the keys.
 */
object UpdateNotice {
    const val CHANNEL_ID = "system_updates"
    const val CHANNEL_NAME = "System updates"
    const val TITLE = "Android updated"
    const val TEXT = "Did the update change your phone's speed? Run the benchmark again to compare."

    /**
     * The prompt to notify about, or null: this phone's benchmark [history] has a run on another OS than the one now
     * ([osVersion] / [osBuild]) and none since — and that transition was neither notified ([lastNotifiedKey]) nor
     * dismissed on the card ([dismissed] holds the card's dismiss keys).
     */
    fun decide(history: List<BenchmarkRecord>, deviceModel: String, osVersion: String, osBuild: String?,
               lastNotifiedKey: String?, dismissed: Set<String>): BenchmarkUpdateImpact.Insight.Prompt? {
        if (history.none { BenchmarkUpdateImpact.eligible(it, deviceModel) }) return null
        val prompt = BenchmarkUpdateImpact.insight(history, deviceModel, osVersion, osBuild)
            as? BenchmarkUpdateImpact.Insight.Prompt ?: return null
        if (prompt.key == lastNotifiedKey || prompt.dismissKey in dismissed) return null
        return prompt
    }

    /** The expanded text: "Android 15 → 16. Did the update change …" — the card's OS labels (builds for a monthly update). */
    fun bigText(p: BenchmarkUpdateImpact.Insight.Prompt): String =
        "Android ${BenchmarkUpdateImpact.osLabel(p.before, p.now)} → ${BenchmarkUpdateImpact.osLabel(p.now, p.before)}. $TEXT"
}

/** The last OS transition notified, and whether the result screen already asked for the notification permission. */
class UpdateNoticeStore(context: Context) {
    private val prefs = context.applicationContext.getSharedPreferences("update_notice", Context.MODE_PRIVATE)

    var lastNotifiedKey: String?
        get() = prefs.getString(KEY_LAST, null)
        set(v) { prefs.edit().putString(KEY_LAST, v).apply() }

    /** "Get a heads-up after system updates" is offered once: true after its TURN ON was tapped. */
    var permissionAsked: Boolean
        get() = prefs.getBoolean(KEY_ASKED, false)
        set(v) { prefs.edit().putBoolean(KEY_ASKED, v).apply() }

    private companion object {
        const val KEY_LAST = "last_notified_key"
        const val KEY_ASKED = "permission_asked"
    }
}
