package com.example.thermohammer.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Locale

/** The redesign's verdict rules — the same cases run on iOS and Windows. */
class VerdictTest {

    // p25 13,900 · median 14,410 · p75 15,300 · 20 other runs (not submitted yet, so runs = others)
    private val stats = Verdict.Stats(runs = 20, median = 14410, p25 = 13900, p75 = 15300, best = 16800)
    private fun state(total: Int) = Verdict.state(total, stats, submittedAndVerified = false)

    @Test fun specCases() {
        assertEquals(Verdict.State.FASTEST, state(15400))
        assertEquals(Verdict.State.NORMAL, state(15300))
        assertEquals(Verdict.State.NORMAL, state(14000))
        assertEquals(Verdict.State.NORMAL, state(13900))
        assertEquals(Verdict.State.BELOW, state(11240))
        assertEquals(28, Verdict.better(11240, 14410))
        assertEquals(Verdict.State.FIRST, Verdict.state(14000, stats.copy(runs = 0), false))
        assertEquals(Verdict.State.FEW, Verdict.state(14000, stats.copy(runs = 4), false))
        assertEquals(Verdict.State.NONE, Verdict.state(14000, null, false))
    }

    @Test fun aSubmittedVerifiedRunIsNotItsOwnCompetition() {
        assertEquals(20, Verdict.others(21, submittedAndVerified = true))
        assertEquals(21, Verdict.others(21, submittedAndVerified = false))
        assertEquals(0, Verdict.others(0, submittedAndVerified = true))
        // the only run of its model, already on the board
        assertEquals(Verdict.State.FIRST, Verdict.state(14000, stats.copy(runs = 1), submittedAndVerified = true))
        // five runs counting this one: four others
        assertEquals(Verdict.State.FEW, Verdict.state(14000, stats.copy(runs = 5), submittedAndVerified = true))
        assertEquals(Verdict.State.NORMAL, Verdict.state(14000, stats.copy(runs = 6), submittedAndVerified = true))
    }

    @Test fun betterIsClamped() {
        assertEquals(1, Verdict.better(14400, 14410))
        assertEquals(99, Verdict.better(1000, 14410))
        assertEquals(99, Verdict.better(0, 14410))
    }

    @Test fun pillsAndHeadlines() {
        val us = Locale.US
        val m = "Galaxy A55 5G"
        Verdict.of(15400, m, stats, false, locale = us).let {
            assertEquals("Among the fastest of this model", it.pill)
            assertEquals(Verdict.Tone.TEAL, it.tone)
            assertEquals("Faster than the median Galaxy A55 5G", it.headline)
        }
        Verdict.of(14000, m, stats, false, locale = us).let {
            assertEquals("Normal for this model", it.pill)
            assertEquals("Close to a typical Galaxy A55 5G", it.headline)
        }
        Verdict.of(14000, m, stats, false, firstHighlight = "Beats the Pixel 7a in everyday use", locale = us).let {
            assertEquals("Beats the Pixel 7a in everyday use", it.headline)
        }
        Verdict.of(11240, m, stats, false, firstHighlight = "ignored below typical", locale = us).let {
            assertEquals("Below typical for this model", it.pill)
            assertEquals(Verdict.Tone.AMBER, it.tone)
            assertEquals("Your Galaxy A55 5G can do about 28% better", it.headline)
            assertEquals(28, it.better)
        }
        assertEquals("Faster than the median Galaxy A55 5G",
            Verdict.of(15000, m, stats.copy(runs = 3), false, locale = us).headline)
        Verdict.of(14000, m, stats.copy(runs = 4), false, locale = us).let {
            assertEquals("4 other runs of this model", it.pill)
            assertEquals(Verdict.Tone.NEUTRAL, it.tone)
            // the same fallback as fastest/normal on every platform: never "slower than the median"
            assertEquals("Close to a typical Galaxy A55 5G", it.headline)
        }
        assertEquals("1 other run of this model", Verdict.of(14000, m, stats.copy(runs = 1), false, locale = us).pill)
        Verdict.of(14000, m, null, false, locale = us).let {
            assertNull(it.pill)
            assertEquals("14,000 points", it.headline)
            assertEquals("Compare with other Galaxy A55 5Gs when you're online.", it.note)
        }
        assertEquals("Top", Verdict.of(14000, m, null, false, firstHighlight = "Top", locale = us).headline)
        // a blank highlight is no highlight
        assertEquals("Close to a typical Galaxy A55 5G", Verdict.of(14000, m, stats, false, firstHighlight = "  ", locale = us).headline)
    }

    // "First of its model on the board" only once this run is on it; before that (not submitted, or not verified): no others yet
    @Test fun firstPillSaysOnTheBoardOnlyWhenSubmittedAndVerified() {
        val us = Locale.US
        val m = "Galaxy A55 5G"
        Verdict.of(14000, m, stats.copy(runs = 0), false, locale = us).let {
            assertEquals(Verdict.State.FIRST, it.state)
            assertEquals("No others of this model yet", it.pill)
            assertEquals(Verdict.Tone.TEAL, it.tone)
            assertEquals("14,000 points", it.headline)
        }
        // after the submit the server's statistics hold this run: 1 run, 0 others
        Verdict.of(14000, m, stats.copy(runs = 1), true, locale = us).let {
            assertEquals(Verdict.State.FIRST, it.state)
            assertEquals("First of its model on the board", it.pill)
            assertEquals(Verdict.Tone.TEAL, it.tone)
        }
    }

    // the pill never carries the model name (polish A1): it stays one line whatever the model is called
    @Test fun pillsNeverNameTheModel() {
        val long = "Samsung Galaxy Z Fold7 Enterprise Edition"
        val pills = listOf(
            Verdict.of(15400, long, stats, false, locale = Locale.US),
            Verdict.of(14000, long, stats, false, locale = Locale.US),
            Verdict.of(11240, long, stats, false, locale = Locale.US),
            Verdict.of(14000, long, stats.copy(runs = 0), false, locale = Locale.US),
            Verdict.of(14000, long, stats.copy(runs = 1), true, locale = Locale.US),
            Verdict.of(14000, long, stats.copy(runs = 2), false, locale = Locale.US),
        ).mapNotNull { it.pill }
        assertEquals(listOf("Among the fastest of this model", "Normal for this model", "Below typical for this model",
            "No others of this model yet", "First of its model on the board", "2 other runs of this model"), pills)
        // the headline still names it
        assertEquals("Faster than the median $long", Verdict.of(15400, long, stats, false, locale = Locale.US).headline)
    }

    @Test fun theOnlyOtherRunIsNotThisOne() {
        // one verified run of the model that isn't this one (this run not sent): a few, not the first
        val one = Verdict.Stats(runs = 1, median = 14000, p25 = 14000, p75 = 14000, best = 14000)
        assertEquals(Verdict.State.FEW, Verdict.state(14000, one, submittedAndVerified = false))
        assertEquals(Verdict.State.FIRST, Verdict.state(14000, one, submittedAndVerified = true))
        // five runs counting this one = four others; not counting it = five
        val five = stats.copy(runs = 5)
        assertEquals(Verdict.State.FEW, Verdict.state(14000, five, submittedAndVerified = true))
        assertEquals(Verdict.State.NORMAL, Verdict.state(14000, five, submittedAndVerified = false))
    }

    @Test fun noSpreadFromTheServerComparesWithNothing() {
        val bare = Verdict.Stats(runs = 12, median = null, p25 = null, p75 = null, best = null)
        assertEquals(Verdict.State.FEW, Verdict.state(14000, bare, false))
        assertEquals("14,000 points", Verdict.of(14000, "X", bare, false, locale = Locale.US).headline)
    }

    @Test fun rangeBarScale() {
        val (lo, hi) = Verdict.scale(15400, 13900, 16800)
        assertEquals(13900 * 0.9, lo, 1e-9)
        assertEquals(16800 * 1.02, hi, 1e-9)
        val (lo2, hi2) = Verdict.scale(11240, 13900, 16800)
        assertEquals(11240 * 0.9, lo2, 1e-9)
        assertEquals(16800 * 1.02, hi2, 1e-9)
        assertEquals(0f, Verdict.position(0, lo to hi), 0f)
        assertEquals(1f, Verdict.position(99999, lo to hi), 0f)
        assertTrue(Verdict.position(14410, lo to hi) in 0.2f..0.6f)
    }

    @Test fun sectionDiffs() {
        assertEquals(4, Verdict.sectionDiff(9360, 9000))
        assertEquals(-12, Verdict.sectionDiff(7920, 9000))
        assertNull(Verdict.sectionDiff(9000, null))
        assertNull(Verdict.sectionDiff(0, 9000))
        assertEquals("+4%", Verdict.diffText(4))
        assertEquals("−12%", Verdict.diffText(-12))
        assertEquals("0%", Verdict.diffText(0))
        assertEquals(-2, Verdict.sectionDiff(8820, 9000))
    }

    @Test fun phoneCheckWords() {
        assertEquals("Performs like a typical X", Verdict.phoneCheckLine(Verdict.State.NORMAL, "X"))
        assertEquals("Performs like a typical X", Verdict.phoneCheckLine(Verdict.State.FASTEST, "X"))
        assertEquals("Below a typical X", Verdict.phoneCheckLine(Verdict.State.BELOW, "X"))
        assertEquals("Not enough Xs tested yet to compare", Verdict.phoneCheckLine(Verdict.State.FEW, "X"))
        assertEquals("Not enough Xs tested yet to compare", Verdict.phoneCheckLine(Verdict.State.FIRST, "X"))
        assertEquals("Compare with other Xs when you're online.", Verdict.phoneCheckLine(Verdict.State.NONE, "X"))
    }
}
