package com.example.thermohammer.data

import com.example.thermohammer.network.ChallengeAnswerDto
import com.example.thermohammer.network.RunRefDto
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Locale

/** Challenges (highlights-challenges spec §3): the link and referrer forms, expiry, the card and the answers' rules. */
class ChallengesTest {

    // ── thermohammer://challenge/{runId} ──

    @Test fun linkFormsGiveTheRunId() {
        assertEquals(123, ChallengeLink.parse("thermohammer://challenge/123"))
        assertEquals(123, ChallengeLink.parse("thermohammer://challenge/123/"))
        assertEquals(123, ChallengeLink.parse("thermohammer:challenge/123"))          // the form Windows hands over
        assertEquals(2028, ChallengeLink.parse("THERMOHAMMER://Challenge/2028"))
        assertEquals(2028, ChallengeLink.parse("thermohammer://challenge/2028?utm_source=site"))
    }

    @Test fun linkRejectsOtherHostsAndBadIds() {
        assertNull(ChallengeLink.parse("thermohammer://run/123"))
        assertNull(ChallengeLink.parse("https://thermohammer.gtgroup.dev/run/123/"))
        assertNull(ChallengeLink.parse("otherapp://challenge/123"))
        assertNull(ChallengeLink.parse("thermohammer://challenge/abc"))
        assertNull(ChallengeLink.parse("thermohammer://challenge/12a"))
        assertNull(ChallengeLink.parse("thermohammer://challenge/0"))
        assertNull(ChallengeLink.parse("thermohammer://challenge/-5"))
        assertNull(ChallengeLink.parse("thermohammer://challenge/99999999999"))             // 11 digits
        assertNull(ChallengeLink.parse("thermohammer://challenge/3000000000"))              // past Int
        assertNull(ChallengeLink.parse("thermohammer://challenge/123456789012345678901234567890"))
        assertNull(ChallengeLink.parse("thermohammer://challenge/"))
        assertNull(ChallengeLink.parse("thermohammer://challenge/1/2"))
        assertNull(ChallengeLink.parse(""))
        assertNull(ChallengeLink.parse(null))
    }

    // ── Play install referrer ──

    @Test fun referrerWithAChallenge() {
        assertEquals(2028, ChallengeLink.fromReferrer(
            "utm_source=thermohammer.gtgroup.dev&utm_medium=challenge&utm_content=challenge_2028"))
        // the whole string URL-encoded
        assertEquals(2028, ChallengeLink.fromReferrer(
            "utm_source%3Dthermohammer.gtgroup.dev%26utm_medium%3Dchallenge%26utm_content%3Dchallenge_2028"))
        // a value encoded on its own
        assertEquals(77, ChallengeLink.fromReferrer("utm_content=challenge%5F77&utm_source=x"))
    }

    @Test fun referrerWithoutAChallenge() {
        assertNull(ChallengeLink.fromReferrer("utm_content=challenge_abc"))
        assertNull(ChallengeLink.fromReferrer("utm_source=thermohammer.gtgroup.dev&utm_medium=challenge"))
        assertNull(ChallengeLink.fromReferrer("utm_source=google-play&utm_medium=organic"))
        assertNull(ChallengeLink.fromReferrer("utm_content=challenge_0"))
        assertNull(ChallengeLink.fromReferrer("utm_content=summer_sale"))
        assertNull(ChallengeLink.fromReferrer(""))
        assertNull(ChallengeLink.fromReferrer(null))
    }

    // ── the pending challenge ──

    @Test fun aChallengeLapsesFourteenDaysAfterItArrived() {
        val day = 24L * 60 * 60 * 1000
        val at = 1_000_000_000_000L
        assertFalse(Challenges.isExpired(at, at))
        assertFalse(Challenges.isExpired(at, at + 14 * day - 1))
        assertTrue(Challenges.isExpired(at, at + 14 * day))
        assertFalse(Challenges.isExpired(at, at - day))                // a clock set back doesn't drop it
    }

    @Test fun onlyARunMadeSinceTheChallengeArrivedAnswersIt() {
        val received = 1_000_000_000_000L
        assertTrue(Challenges.answers(received + 60_000, received))      // run after it arrived
        assertTrue(Challenges.answers(received, received))
        assertFalse(Challenges.answers(received - 1, received))          // an older run (MY RUNS, the home card's submit)
    }

    @Test fun cardTextNamesTheOpponentOnceItIsKnown() {
        assertEquals("Mac (M5) scored 82,380. Can your phone beat it?",
            Challenges.cardText(ChallengeOpponent("Mac (M5)", 3, 82380), Locale.US))
        assertEquals("A friend challenged you. Run the benchmark to answer.", Challenges.cardText(null))
    }

    // ── who took this phone's challenges ──

    @Test fun answersAreAskedAtStartThenEveryTenMinutes() {
        val t = 5_000_000L
        assertTrue(Challenges.shouldCheckAnswers(0L, t))
        assertFalse(Challenges.shouldCheckAnswers(t, t + 9 * 60_000))
        assertTrue(Challenges.shouldCheckAnswers(t, t + 10 * 60_000))
        assertTrue(Challenges.shouldCheckAnswers(t, t - 1))            // clock set back
    }

    @Test fun ownRunIdsNewestFirstOncePerRunCapped() {
        fun rec(i: Int, serverId: Int?) = BenchmarkRecord(id = "r$i", timestamp = i * 1000L, version = 5, score = 1,
            test1Fps = 0.0, test1LowFps = 0.0, test1Points = 0, test2Fps = 0.0, test2LowFps = 0.0, test2Points = 0,
            gpuName = "", validityFlags = 0, submitted = serverId != null, serverId = serverId)
        assertEquals(listOf(30, 20, 10), Challenges.ownRunIds(listOf(rec(1, 10), rec(2, null), rec(3, 20), rec(4, 30), rec(5, 0))))
        assertEquals(Challenges.MAX_OWN_IDS, Challenges.ownRunIds((1..250).map { rec(it, it) }).size)
        assertEquals(250, Challenges.ownRunIds((1..250).map { rec(it, it) }).first())
        assertTrue(Challenges.ownRunIds(emptyList()).isEmpty())
    }

    @Test fun unseenAnswersKeepTheServersOrder() {
        fun answer(id: Int) = ChallengeAnswerDto(RunRefDto(id, "Pixel 9", 2, 31245), RunRefDto(1, "Galaxy A55", 2, 28001), false, "t$id")
        val list = listOf(answer(40), answer(39), answer(38))
        assertEquals(listOf(40, 38), Challenges.unseen(list, setOf(39)) { it.answer?.id }.map { it.answer?.id })
        assertTrue(Challenges.unseen(list, setOf(38, 39, 40)) { it.answer?.id }.isEmpty())
        assertEquals("+2 more", Challenges.moreText(3))
        assertNull(Challenges.moreText(1))
    }

    @Test fun marginIsAWholePercentage() {
        assertEquals(-21, Challenges.marginPct(-0.214))
        assertEquals(12, Challenges.marginPct(0.1153))
        assertEquals(0, Challenges.marginPct(0.004))
    }
}
