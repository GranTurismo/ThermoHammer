package com.example.thermohammer.data

import com.example.thermohammer.engine.StampV2
import com.example.thermohammer.engine.ThermalState
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The compare screens' words and numbers (polish B1/B2). */
class CompareWordsTest {

    @Test fun `the faster run's model leads the verdict, by round((hi ÷ lo − 1) × 100)`() {
        assertEquals("Galaxy S25 is 12% faster overall", CompareWords.overall(56_000, 50_000, "Galaxy S25", "Pixel 9"))
        assertEquals("Pixel 9 is 12% faster overall", CompareWords.overall(50_000, 56_000, "Galaxy S25", "Pixel 9"))
        assertEquals("Galaxy S25 is 100% faster overall", CompareWords.overall(80_000, 40_000, "Galaxy S25", "Pixel 9"))
    }

    @Test fun `within 3 percent it is about the same`() {
        assertEquals("About the same overall", CompareWords.overall(50_000, 50_000, "A", "B"))
        assertEquals("About the same overall", CompareWords.overall(51_500, 50_000, "A", "B"))      // 3 %
        assertEquals("About the same overall", CompareWords.overall(50_000, 51_740, "A", "B"))      // 3.48 % rounds to 3
        assertEquals("A is 4% faster overall", CompareWords.overall(52_000, 50_000, "A", "B"))
    }

    @Test fun `one model on both sides is this run and that run`() {
        assertEquals("This run" to "That run", CompareWords.sides("Xiaomi 11T", "xiaomi 11t "))
        assertEquals("That run is 25% faster overall", CompareWords.overall(40_000, 50_000, "Xiaomi 11T", "Xiaomi 11T"))
        assertEquals("This run keeps 91% of its speed, that run keeps 78%", CompareWords.keeps("Xiaomi 11T", 90.6f, "Xiaomi 11T", 78.2f))
    }

    @Test fun `the stress headline names both models`() {
        assertEquals("iPhone 13 keeps 97% of its speed, Samsung Galaxy F15 5G keeps 84%",
            CompareWords.keeps("iPhone 13", 96.67f, "Samsung Galaxy F15 5G", 84.4f))
    }

    @Test fun `a missing total says so instead of a percentage`() {
        assertEquals("Only A has a total score", CompareWords.overall(40_000, 0, "A", "B"))
        assertEquals("Neither run has a total score", CompareWords.overall(0, 0, "A", "B"))
    }

    @Test fun `a section bar needs both scores`() {
        assertEquals(CompareWords.SectionLead(Lead.NONE), CompareWords.sectionLead(null, 9000))
        assertEquals(CompareWords.SectionLead(Lead.NONE), CompareWords.sectionLead(0, 9000))   // the test didn't run there
        assertEquals(CompareWords.SectionLead(Lead.EVEN, 0), CompareWords.sectionLead(9000, 9030))
        assertEquals(CompareWords.SectionLead(Lead.B, 50), CompareWords.sectionLead(6000, 9000))
        assertEquals("+50%", CompareWords.sectionLead(6000, 9000).text)
        assertNull(CompareWords.sectionLead(9000, 9030).text)
    }

    @Test fun `a measurement's lead is whole percent`() {
        assertEquals("+23%", CompareWords.advantage(23.4))
        assertEquals("+1%", CompareWords.advantage(1.2))
        assertNull(CompareWords.advantage(null))
    }

    // ── stress compare ──

    private fun stamps(seconds: Int, thermal: Int = 0, battC: Int = 0, speed: (Int) -> Long) =
        List(seconds) { i -> StampV2(tNs = (i + 1) * 1_000_000_000L, ipsTotal = speed(i + 1), thermalStatus = thermal, battTempMilliC = battC * 1000) }

    private fun run(stamps: List<StampV2>, stability: Float = 90f, model: String = "Pixel 9", durationSec: Int = 300, online: Boolean = true) =
        PendingTestResult(
            id = if (online) "online_1" else "local", timestamp = 0, durationSeconds = durationSec, testDurationType = 0,
            minStability = stability, finalStability = stability, worstThermalState = 0, stamps = stamps, deviceModel = model,
            deviceManufacturer = "Google", osVersion = "16", sessionId = 1, encryptionKey = ""
        )

    @Test fun `a curve is the whole run against its first minute, in minutes`() {
        // 12 s recorded of a "5 min" test (the board's #1 iPhone run, id 3221, has exactly that): all of it is drawn
        val short = StressComparison.side(run(stamps(12) { 2_000_000_000L }))
        assertEquals(12, short.lengthSec)
        assertEquals(12, short.curve.size)
        assertEquals(0.2f, short.curve.last().min, 1e-4f)
        assertTrue(short.curve.all { it.pct == 100f })
        // iPhone units (~2e9/s) and Android units (~4e8/s) both start at 100 %
        val android = StressComparison.side(run(stamps(300) { if (it <= 150) 400_000_000L else 300_000_000L }))
        assertEquals(100f, android.curve.first().pct, 1e-3f)
        assertEquals(75f, android.curve.last().pct, 1e-3f)
        assertEquals(5f, android.curve.last().min, 0.01f)              // the last slice's mean time: 4:59.5
    }

    @Test fun `a long run is cut into even slices that still end at its end`() {
        val side = StressComparison.side(run(stamps(4221) { 1_000L }))       // the board's 70-minute iPhone run, id 3226
        assertEquals(StressComparison.MAX_POINTS, side.curve.size)
        assertEquals(4221, side.lengthSec)
        assertTrue(side.curve.last().min > 70f)
        assertTrue(side.curve.zipWithNext().all { (p, q) -> q.min > p.min })
    }

    @Test fun `without samples the length is the test's and there is no curve`() {
        val side = StressComparison.side(run(emptyList(), durationSec = 900))
        assertEquals(900, side.lengthSec)
        assertTrue(side.curve.isEmpty())
        assertNull(side.slowdown)
        assertNull(side.heat)
        assertNull(side.hottestC)
    }

    @Test fun `heat and temperature come from the samples`() {
        val board = StressComparison.side(run(stamps(90, thermal = 2) { 100L }))
        assertEquals(ThermalState.SERIOUS, board.heat)
        assertNull(board.hottestC)
        val own = StressComparison.side(run(stamps(90, battC = 41) { 100L }, online = false))
        assertEquals(41f, own.hottestC!!, 1e-3f)
    }

    @Test fun `lengths that differ more than twice are pointed out`() {
        val a = StressComparison.side(run(stamps(12) { 100L }))
        val b = StressComparison.side(run(stamps(300) { 100L }))
        assertTrue(StressComparison.lengthsDiffer(a, b))
        assertFalse(StressComparison.lengthsDiffer(b, StressComparison.side(run(stamps(299) { 100L }))))
        assertEquals("This run keeps 90% of its speed, that run keeps 90%", StressComparison.headline(a, b))   // one model
    }
}
