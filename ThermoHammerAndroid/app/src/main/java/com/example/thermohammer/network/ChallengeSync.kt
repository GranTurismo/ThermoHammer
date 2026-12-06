package com.example.thermohammer.network

import android.content.Context
import com.example.thermohammer.data.BenchmarkHistoryStore
import com.example.thermohammer.data.ChallengeOpponent
import com.example.thermohammer.data.ChallengeStore
import com.example.thermohammer.data.Challenges
import com.example.thermohammer.data.PendingChallenge
import com.example.thermohammer.telemetry.AppTelemetry
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

/**
 * Challenges between the app and the server, for the whole process: the activity hands it links and the install
 * referrer, the start screen shows what it holds (the pending challenge, the answers to this app's own challenges) and
 * the result screen reports the duel. State lives in [ChallengeStore]; the flows mirror it for Compose.
 */
object ChallengeSync {
    private val _pending = MutableStateFlow<PendingChallenge?>(null)
    /** The challenge the next benchmark answers; null for none. */
    val pending: StateFlow<PendingChallenge?> = _pending.asStateFlow()

    private val _opened = MutableStateFlow(0)
    /** Counts challenges opened since the app started — the start screen comes forward for each. */
    val opened: StateFlow<Int> = _opened.asStateFlow()

    private val _answers = MutableStateFlow<List<ChallengeAnswerDto>>(emptyList())
    /** Who took this app's challenges and wasn't shown yet, newest first. */
    val answers: StateFlow<List<ChallengeAnswerDto>> = _answers.asStateFlow()

    @Volatile private var lastAnswersCheck = 0L
    private val fetching = Mutex()

    /** Reads the stored challenge (an expired one is dropped). */
    fun load(context: Context) {
        _pending.value = ChallengeStore(context).pending()
    }

    /**
     * [runId]'s challenge is now pending, replacing any other: from a link, the install referrer or the board ([source]).
     * [opponent] when the caller already has the run (the board); otherwise the start screen fetches it.
     * [receivedAt] the referrer passes the install's time, so an old install can't bring back a lapsed challenge.
     */
    fun open(context: Context, runId: Int, source: String, opponent: ChallengeOpponent? = null,
             receivedAt: Long = System.currentTimeMillis()) {
        if (runId <= 0 || Challenges.isExpired(receivedAt, System.currentTimeMillis())) return
        val c = PendingChallenge(runId, receivedAt, opponent)
        ChallengeStore(context).set(c)
        _pending.value = c
        _opened.value = _opened.value + 1
        AppTelemetry.logChallengeOpened(source)
        AppTelemetry.logChallengeReceived(source)
    }

    /** NOT NOW, or a run that no longer exists: the challenge is gone. */
    fun dismiss(context: Context) {
        ChallengeStore(context).clear()
        _pending.value = null
    }

    /**
     * The challengeOf of a run that finished at [recordTimestamp]: the pending challenge's run id when that run was made
     * after the challenge arrived ([Challenges.answers]); null when nothing is pending or the run is older.
     */
    fun challengeOf(context: Context, recordTimestamp: Long): Int? {
        val c = ChallengeStore(context).pending()
        if (c == null) _pending.value = null
        return c?.takeIf { Challenges.answers(recordTimestamp, it.receivedAt) }?.runId
    }

    /** A submit came back with its duel: the challenge is answered. */
    fun answered(context: Context, duel: DuelDto) {
        dismiss(context)
        AppTelemetry.logChallengeAnswered(duel.won, Challenges.marginPct(duel.margin))
    }

    /**
     * Fetches the pending challenge's run (GET /benchmark/{id}) if it isn't known yet. A 404 — the run isn't on the board —
     * clears the challenge silently; any other failure (offline) keeps it for the next try.
     */
    suspend fun fetchOpponent(context: Context) {
        fetching.withLock { fetchOpponentNow(context) }
    }

    private suspend fun fetchOpponentNow(context: Context) {
        val store = ChallengeStore(context)
        val c = store.pending()
        if (c == null || c.opponent != null) { _pending.value = c; return }
        try {
            val d = ApiClient.api.fetchBenchmarkDetail(c.runId)
            fun section(key: String) = d.sections.firstOrNull { it.key == key }?.score ?: 0
            val opponent = ChallengeOpponent(d.deviceModel.trim(), d.os, d.totalScore,
                section("cpu"), section("mem"), section("gpu"), section("ux"), section("ai"))
            // a new challenge may have replaced this one while the request ran
            val now = store.pending()
            if (now?.runId == c.runId) now.copy(opponent = opponent).let { store.set(it); _pending.value = it }
        } catch (e: CancellationException) {
            throw e
        } catch (e: retrofit2.HttpException) {
            if (e.code() == 404 && store.pending()?.runId == c.runId) dismiss(context)
        } catch (_: Exception) {
            // offline or the server away: keep the id, fetch later
        }
    }

    /**
     * Asks who took this app's challenges — at start, then at most every [Challenges.ANSWERS_EVERY_MS] — and keeps the
     * ones not shown yet. Call when online. No own runs on the board: nothing to ask.
     */
    suspend fun checkAnswers(context: Context) {
        val now = System.currentTimeMillis()
        if (!Challenges.shouldCheckAnswers(lastAnswersCheck, now)) return
        lastAnswersCheck = now
        val (ids, seen) = withContext(Dispatchers.IO) {
            Challenges.ownRunIds(BenchmarkHistoryStore(context).all()) to ChallengeStore(context).seenAnswers()
        }
        if (ids.isEmpty()) return
        try {
            val list = ApiClient.api.fetchChallengeAnswers(ids.joinToString(","))
            _answers.value = Challenges.unseen(list, seen) { it.answer?.id }.filter { !it.text.isNullOrBlank() }
        } catch (e: CancellationException) {
            lastAnswersCheck = 0L                       // left the screen mid-request: ask again next time
            throw e
        } catch (_: Exception) {
            lastAnswersCheck = 0L                       // failed: the next return to the start screen asks again
        }
    }

    /** OK on the answered card: never shown again; the next unseen one (if any) takes its place. */
    fun markSeen(context: Context, answer: ChallengeAnswerDto) {
        val id = answer.answer?.id ?: return
        ChallengeStore(context).markSeen(id)
        _answers.value = _answers.value.filter { it.answer?.id != id }
        AppTelemetry.logChallengeAnswerSeen(answer.challengerWon)
    }
}
