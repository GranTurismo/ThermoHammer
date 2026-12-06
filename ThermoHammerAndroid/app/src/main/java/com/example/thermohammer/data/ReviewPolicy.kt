package com.example.thermohammer.data

import android.content.Context

/**
 * When to ask for a store rating. The app asks as the result of a run that just finished is closed, and only after a
 * run worth being pleased with: verified, with every part scored, and one the user has a reason to like (a good place
 * among the model's runs, a faster-than line from the server, or a won duel) — a rating asked after a disappointing
 * result is a bad rating. Google Play decides whether its rating card really appears and tells the app nothing about
 * it, so the limits are the app's own: a gap between asks and a cap on them.
 * The iOS app (ReviewPrompt.swift) and the Windows app (Engine/ReviewPolicy.cs) follow the same rule.
 */
object ReviewPolicy {
    const val MIN_GAP_MS = 120L * 24 * 60 * 60 * 1000
    const val MAX_ASKS = 3

    /**
     * [lastAskedAt] is 0 when the app never asked. A clock set back (now earlier than the last ask) counts as too soon.
     * [pleased]: see [pleased].
     */
    fun shouldAsk(now: Long, lastAskedAt: Long, asks: Int, verified: Boolean, complete: Boolean, pleased: Boolean): Boolean =
        verified && complete && pleased && asks < MAX_ASKS && (lastAskedAt <= 0L || now - lastAskedAt >= MIN_GAP_MS)

    /**
     * Is the user likely pleased with what the result screen showed: a won duel, a "Faster than N%" line with N of 50 or
     * more, or a verdict of fastest / normal for the model. First, few runs, below typical and no comparison are not enough.
     * [fasterThanPercent] comes from [parseFasterThan]; [duelWon] is null for no duel or a tie.
     */
    fun pleased(verdict: Verdict.State, fasterThanPercent: Int?, duelWon: Boolean?): Boolean =
        duelWon == true ||
            (fasterThanPercent != null && fasterThanPercent >= 50) ||
            verdict == Verdict.State.FASTEST || verdict == Verdict.State.NORMAL

    private val FASTER_THAN = Regex("""^\s*faster than (\d{1,3})\s*%""", RegexOption.IGNORE_CASE)

    /**
     * The best "Faster than 82% of phones tested" in the server's highlight texts (its own words, as shown); null when
     * none says a percentage ("Faster than most…", "The 3rd fastest…" and "Faster than the iPhone XS Max" do not).
     */
    fun parseFasterThan(highlights: List<String?>): Int? =
        highlights.mapNotNull { text -> text?.let { FASTER_THAN.find(it)?.groupValues?.get(1)?.toIntOrNull() } }
            .maxOrNull()?.coerceAtMost(100)
}

/** When the app last asked for a rating, and how many times so far. */
class ReviewPromptStore(context: Context) {
    private val prefs = context.getSharedPreferences("review_prompt", Context.MODE_PRIVATE)

    val lastAskedAt: Long get() = prefs.getLong(KEY_LAST, 0L)
    val asks: Int get() = prefs.getInt(KEY_ASKS, 0)

    fun recordAsk(now: Long) = prefs.edit().putLong(KEY_LAST, now).putInt(KEY_ASKS, asks + 1).apply()

    private companion object {
        const val KEY_LAST = "last_asked_at"
        const val KEY_ASKS = "asks"
    }
}
