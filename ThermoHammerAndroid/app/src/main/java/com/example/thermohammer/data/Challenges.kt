package com.example.thermohammer.data

import android.content.Context
import com.google.gson.Gson
import java.util.Locale
import kotlin.math.roundToInt

/** The run a pending challenge was set with, as GET /benchmark/{id} (or the board) gave it. [os]: the server's OsPlatform. */
data class ChallengeOpponent(
    val deviceModel: String,
    val os: Int,
    val totalScore: Int,
    val cpu: Int = 0,
    val mem: Int = 0,
    val gpu: Int = 0,
    val ux: Int = 0,
    val ai: Int = 0
)

/** A challenge waiting for this phone's next benchmark: [runId] on the leaderboard, [opponent] null until it is fetched. */
data class PendingChallenge(val runId: Int, val receivedAt: Long, val opponent: ChallengeOpponent? = null)

/**
 * Challenges: a shared run link is a challenge. Opening it makes it pending; the next submitted benchmark answers it
 * (challengeOf) and the server sends back the duel; the challenger's app later hears who took it. The rules every app
 * follows — pure logic, no Android, no I/O; [ChallengeStore] keeps the state.
 */
object Challenges {
    /** A pending challenge lapses this long after it was received. */
    const val EXPIRY_MS = 14L * 24 * 60 * 60 * 1000
    /** Who took this app's challenges is asked at start, then at most this often when the start screen comes back. */
    const val ANSWERS_EVERY_MS = 10L * 60 * 1000
    /** At most this many own run ids go to GET /challenge/answers. */
    const val MAX_OWN_IDS = 200

    const val SOURCE_LINK = "link"
    const val SOURCE_REFERRER = "referrer"
    const val SOURCE_BOARD = "board"

    /**
     * Does a run that finished at [recordTimestamp] answer a challenge received at [receivedAt]? Only a run made since:
     * an older one (MY RUNS, the home card's submit of an earlier run) goes up without challengeOf and leaves it pending.
     */
    fun answers(recordTimestamp: Long, receivedAt: Long): Boolean = recordTimestamp >= receivedAt

    /** Expired 14 days after it was received. A clock set back (received "in the future") doesn't expire it. */
    fun isExpired(receivedAt: Long, now: Long): Boolean = now - receivedAt >= EXPIRY_MS

    /** The challenge card's text: the opponent and its score once known, otherwise that a friend sent one. */
    fun cardText(opponent: ChallengeOpponent?, locale: Locale = Locale.getDefault()): String =
        if (opponent == null) "A friend challenged you. Run the benchmark to answer."
        else "${opponent.deviceModel} scored ${ShareLinks.points(opponent.totalScore, locale)}. Can your phone beat it?"

    /** Ask again? Always at start ([lastCheck] 0), then every [ANSWERS_EVERY_MS]; a clock set back asks again. */
    fun shouldCheckAnswers(lastCheck: Long, now: Long): Boolean =
        lastCheck <= 0L || now < lastCheck || now - lastCheck >= ANSWERS_EVERY_MS

    /** This app's own leaderboard run ids, newest run first, each once, at most [MAX_OWN_IDS]. */
    fun ownRunIds(records: List<BenchmarkRecord>): List<Int> =
        records.sortedByDescending { it.timestamp }.mapNotNull { it.serverId?.takeIf { id -> id > 0 } }.distinct().take(MAX_OWN_IDS)

    /** The answers not shown yet, in the server's order (newest first); [seen] holds answer run ids. */
    fun <T> unseen(answers: List<T>, seen: Set<Int>, answerId: (T) -> Int?): List<T> =
        answers.filter { a -> answerId(a)?.let { it > 0 && it !in seen } == true }

    /** The card's "+N more" — the unseen answers after the one showing; null when it is the only one. */
    fun moreText(unseen: Int): String? = if (unseen > 1) "+${unseen - 1} more" else null

    /** challenge_answered's margin_pct: the margin (this total / theirs − 1) as a whole percentage. */
    fun marginPct(margin: Double): Int = (margin * 100).roundToInt()
}

/**
 * The pending challenge and the answers already shown, in the app's preferences. A new challenge replaces the old one;
 * an expired one reads as none (and is cleared). Unreadable data reads as no challenge.
 */
class ChallengeStore(context: Context) {
    private val prefs = context.applicationContext.getSharedPreferences("challenge", Context.MODE_PRIVATE)
    private val gson = Gson()

    /** The pending challenge, or null — an expired one is cleared on the way. */
    fun pending(now: Long = System.currentTimeMillis()): PendingChallenge? {
        val id = prefs.getInt(KEY_RUN, 0)
        if (id <= 0) return null
        val at = prefs.getLong(KEY_AT, 0L)
        if (Challenges.isExpired(at, now)) { clear(); return null }
        val opponent = try {
            prefs.getString(KEY_OPPONENT, null)?.let { gson.fromJson(it, ChallengeOpponent::class.java) }
                // Gson bypasses Kotlin null-safety: a row without its name is no opponent
                ?.takeIf { (it.deviceModel as String?) != null }
        } catch (_: Exception) { null }
        return PendingChallenge(id, at, opponent)
    }

    fun set(c: PendingChallenge) {
        prefs.edit().putInt(KEY_RUN, c.runId).putLong(KEY_AT, c.receivedAt)
            .putString(KEY_OPPONENT, c.opponent?.let { gson.toJson(it) }).apply()
    }

    fun clear() {
        prefs.edit().remove(KEY_RUN).remove(KEY_AT).remove(KEY_OPPONENT).apply()
    }

    /** The install referrer is read once per install: whether that has happened. */
    var referrerRead: Boolean
        get() = prefs.getBoolean(KEY_REFERRER, false)
        set(v) { prefs.edit().putBoolean(KEY_REFERRER, v).apply() }

    /** Answer run ids already shown (OK pressed), so a card never comes back. */
    fun seenAnswers(): Set<Int> =
        prefs.getStringSet(KEY_SEEN, emptySet())?.mapNotNull { it.toIntOrNull() }?.toSet() ?: emptySet()

    fun markSeen(answerId: Int) {
        // getStringSet's result must not be mutated in place — copy first; the newest 500 are plenty
        val next = (prefs.getStringSet(KEY_SEEN, emptySet()) ?: emptySet()).toMutableList()
        if (answerId.toString() !in next) next.add(answerId.toString())
        prefs.edit().putStringSet(KEY_SEEN, next.takeLast(500).toSet()).apply()
    }

    private companion object {
        const val KEY_RUN = "run_id"
        const val KEY_AT = "received_at"
        const val KEY_OPPONENT = "opponent"
        const val KEY_REFERRER = "referrer_read"
        const val KEY_SEEN = "seen_answers"
    }
}
