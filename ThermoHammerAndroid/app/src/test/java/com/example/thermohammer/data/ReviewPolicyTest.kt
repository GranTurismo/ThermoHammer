package com.example.thermohammer.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ReviewPolicyTest {
    private val day = 24L * 60 * 60 * 1000
    private val now = 1_800_000_000_000L

    private fun ask(lastAskedAt: Long = 0L, asks: Int = 0, verified: Boolean = true, complete: Boolean = true,
                    pleased: Boolean = true, at: Long = now) =
        ReviewPolicy.shouldAsk(at, lastAskedAt, asks, verified, complete, pleased)

    private fun pleased(verdict: Verdict.State, fasterThan: Int? = null, duelWon: Boolean? = null) =
        ReviewPolicy.pleased(verdict, fasterThan, duelWon)

    @Test fun asksAfterTheFirstGoodRun() = assertTrue(ask())

    @Test fun neverAfterAnUnverifiedRun() = assertFalse(ask(verified = false))

    @Test fun neverAfterARunWithAPartMissing() = assertFalse(ask(complete = false))

    @Test fun waitsOutTheGap() {
        assertFalse(ask(lastAskedAt = now - 1 * day, asks = 1))
        assertFalse(ask(lastAskedAt = now - 119 * day, asks = 1))
        assertFalse(ask(lastAskedAt = now - ReviewPolicy.MIN_GAP_MS + 1, asks = 1))
    }

    @Test fun asksAgainOnceTheGapIsOver() {
        assertTrue(ask(lastAskedAt = now - ReviewPolicy.MIN_GAP_MS, asks = 1))
        assertTrue(ask(lastAskedAt = now - 200 * day, asks = 2))
    }

    @Test fun stopsAfterThreeAsks() {
        assertFalse(ask(lastAskedAt = now - 400 * day, asks = ReviewPolicy.MAX_ASKS))
        assertFalse(ask(lastAskedAt = now - 400 * day, asks = ReviewPolicy.MAX_ASKS + 1))
    }

    @Test fun aClockSetBackCountsAsTooSoon() = assertFalse(ask(lastAskedAt = now + 5 * day, asks = 1))

    // ── a happy moment only (the same cases run on iOS and Windows) ──

    @Test fun pleased1_normalWithNothingElse() = assertTrue(pleased(Verdict.State.NORMAL))

    @Test fun pleased2_fastest() = assertTrue(pleased(Verdict.State.FASTEST))

    @Test fun pleased3_belowTypicalWithNothingElseIsNot() = assertFalse(pleased(Verdict.State.BELOW))

    @Test fun pleased4_aWonDuelPleasesEvenBelowTypical() = assertTrue(pleased(Verdict.State.BELOW, duelWon = true))

    @Test fun pleased5_firstOfItsModelFasterThan70() = assertTrue(pleased(Verdict.State.FIRST, fasterThan = 70))

    @Test fun pleased6_fasterThan49AndALostDuelIsNot() = assertFalse(pleased(Verdict.State.FIRST, fasterThan = 49, duelWon = false))

    @Test fun pleased7_fasterThan50Counts() = assertTrue(pleased(Verdict.State.FEW, fasterThan = 50))

    @Test fun pleased8_fewRunsAndNothingElseIsNot() = assertFalse(pleased(Verdict.State.FEW, fasterThan = null, duelWon = null))

    @Test fun aTieOrNoComparisonIsNotPleasing() {
        assertFalse(pleased(Verdict.State.NONE))
        assertFalse(pleased(Verdict.State.BELOW, fasterThan = 10, duelWon = null))
        assertFalse(pleased(Verdict.State.FEW, duelWon = false))
    }

    @Test fun shouldAsk9_needsPleasedToo() {
        assertFalse(ask(pleased = true, verified = false))
        assertFalse(ask(pleased = false))
        assertTrue(ask())                                                       // everything fine, never asked
        assertFalse(ask(lastAskedAt = now - 10 * day, asks = 1))
        assertTrue(ask(lastAskedAt = now - 121 * day, asks = 1))
        assertFalse(ask(lastAskedAt = now - 121 * day, asks = 3))
    }

    @Test fun pleasedDoesNotLiftTheOtherLimits() {
        assertFalse(ask(pleased = true, complete = false))
        assertFalse(ask(pleased = true, lastAskedAt = now - 1 * day, asks = 1))
        assertFalse(ask(pleased = true, asks = ReviewPolicy.MAX_ASKS))
    }

    // ── "Faster than N%" in the server's highlight texts ──

    @Test fun readsThePercentageOfAFasterThanLine() {
        assertEquals(82, ReviewPolicy.parseFasterThan(listOf("Faster than 82% of phones tested")))
        assertEquals(90, ReviewPolicy.parseFasterThan(listOf("Faster than 90% of phones tested in graphics")))
        assertEquals(50, ReviewPolicy.parseFasterThan(listOf("faster than 50 % of phones tested")))
    }

    @Test fun takesTheBestPercentageOfSeveralLines() {
        assertEquals(88, ReviewPolicy.parseFasterThan(listOf("The 3rd fastest Android phone tested", "Faster than 61% of phones tested",
            null, "Faster than 88% of Xiaomi phones tested")))
    }

    @Test fun otherLinesGiveNoPercentage() {
        assertNull(ReviewPolicy.parseFasterThan(emptyList()))
        assertNull(ReviewPolicy.parseFasterThan(listOf(null, "", "Faster than most phones tested")))
        assertNull(ReviewPolicy.parseFasterThan(listOf("The fastest Android phone tested", "Faster than the iPhone XS Max")))
        assertNull(ReviewPolicy.parseFasterThan(listOf("Not faster than 80% of anything", "Faster than 1234% of phones")))
    }

    @Test fun aPercentageIsCappedAt100() = assertEquals(100, ReviewPolicy.parseFasterThan(listOf("Faster than 999% of phones tested")))

    @Test fun theGapIsFourMonths() = assertTrue(ReviewPolicy.MIN_GAP_MS == 120 * day)
}
