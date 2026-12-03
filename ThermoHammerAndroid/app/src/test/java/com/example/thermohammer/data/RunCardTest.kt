package com.example.thermohammer.data

import com.example.thermohammer.ui.share.RunCard
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** What Present and the share image say about a run (polish B3/B4): pure, no drawing. */
class RunCardTest {

    private fun bench(pill: String? = null, highlight: String? = null, verified: Boolean = true, serverId: Int? = 1234) =
        RunCard.Benchmark(device = "HONOR 600 Pro", os = "Android 16", date = "12 Nov 2026", chip = "SM8750",
            verified = verified, url = ShareLinks.runUrl(serverId), mine = true, total = 31480,
            sections = RunCard.sections(cpu = 7120, mem = 5980, gpu = 6240, ux = 6610, ai = 5530),
            highlight = highlight, pill = pill, pillTone = pill?.let { Verdict.Tone.TEAL })

    private fun stress(lengthSec: Int?, hottest: Double? = null, slowdown: RunFacts.Slowdown? = null, minutes: Int = 15) =
        RunCard.Stress(device = "Google Pixel 9 Pro", os = "Android 16", date = "12 Nov 2026", chip = "Tensor G4",
            verified = true, url = ShareLinks.stressUrl(567), mine = true, capacity = 83.4, minutes = minutes, load = "CPU",
            threads = "MULTI THREAD", curve = listOf(100.0, 90.0, 80.0), onsetSec = 205, slowdown = slowdown,
            hottestC = hottest, hottestSource = hottest?.let { "battery sensor" }, lengthSec = lengthSec)

    @Test fun sectionsUsePlainNames() {
        assertEquals(listOf("Processor", "Memory", "Graphics", "Everyday", "AI"), bench().sections.map { it.label })
    }

    @Test fun benchmarkFacts() {
        assertEquals("Android 16 · 12 Nov 2026 · Verified · Scoring v5", bench().facts)
        assertEquals("Android 16 · 12 Nov 2026 · Not verified · Scoring v5", bench(verified = false).facts)
    }

    @Test fun badgeIsThePillElseTheHighlightAsASentence() {
        assertEquals("Normal for this model", bench(pill = "Normal for this model", highlight = "the 3rd fastest phone tested").badge)
        assertEquals("The 3rd fastest phone tested", bench(highlight = "the 3rd fastest phone tested").badge)
        assertNull(bench(highlight = "  ").badge)
        assertNull(bench().badge)
    }

    @Test fun onBoardOnlyWithItsOwnPage() {
        assertTrue(bench().onBoard)
        assertFalse(bench(serverId = null).onBoard)
    }

    @Test fun stressHeadlineAndFacts() {
        val s = stress(lengthSec = 900)
        assertEquals("Keeps 83% of its speed over 15 minutes", s.headline)
        assertEquals("Android 16 · 12 Nov 2026 · Verified · 15-min CPU load, all cores", s.facts)
    }

    @Test fun stressTilesFollowTheResultScreen() {
        val s = stress(lengthSec = 900, hottest = 46.6, slowdown = RunFacts.Slowdown(205))
        assertEquals(listOf("Stability" to "83%", "First slowdown" to "3:25", "Hottest" to "47 °C"), s.tiles.map { it.label to it.value })
        assertTrue(s.tiles.last().heat)
        assertEquals("None", stress(900, slowdown = RunFacts.Slowdown(null)).tiles[1].value)
    }

    @Test fun withoutTemperaturesTheThirdTileIsTheLength() {
        val s = stress(lengthSec = 11, minutes = 5)
        assertEquals(listOf("Stability", "Length"), s.tiles.map { it.label })
        assertEquals("0:11", s.tiles.last().value)
        assertEquals("of a 5-min test", s.tiles.last().caption)
    }

    @Test fun timeAxisEndsWhereTheSamplesDo() {
        assertEquals("15 min", stress(lengthSec = 899).endLabel)
        assertEquals("15 min", stress(lengthSec = null).endLabel)
        assertEquals("0:11", stress(lengthSec = 11, minutes = 5).endLabel)
        assertEquals(0.5f, stress(lengthSec = 600, slowdown = RunFacts.Slowdown(300)).slowdownAt!!, 0.001f)
        assertNull(stress(lengthSec = 600, slowdown = RunFacts.Slowdown(null)).slowdownAt)
    }
}
