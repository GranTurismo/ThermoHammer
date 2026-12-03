package com.example.thermohammer.data

import com.example.thermohammer.engine.BenchmarkTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class RunFactsTest {

    @Test fun benchmarkLengthFollowsThePlan() {
        val all = RunFacts.benchmarkSeconds()
        val noRt = RunFacts.benchmarkSeconds(BenchmarkTest.entries.filter { !it.rayTracing })
        assertEquals(BenchmarkTest.NEON_CITY_RT.seconds, all - noRt)
        assertTrue(all > 0)
        assertEquals(RunFacts.minutes(all), (all + 59) / 60)
    }

    @Test fun minutesRoundUp() {
        assertEquals(1, RunFacts.minutes(0))
        assertEquals(1, RunFacts.minutes(60))
        assertEquals(2, RunFacts.minutes(61))
    }

    // the same cases as iOS's StressSlowdownTests: one sample a second
    private fun run(speeds: List<Double>) = RunFacts.firstSlowdown(speeds.indices.map { it * 1000 }, speeds)

    @Test fun steadyRunNeverSlows() {
        assertEquals(RunFacts.Slowdown(null), run(List(300) { 100.0 }))
    }

    @Test fun slowdownAfterTwoMinutes() {
        assertEquals(RunFacts.Slowdown(130), run(List(300) { if (it < 130) 100.0 else 80.0 }))
        assertEquals("2:10", RunFacts.clock(130))
    }

    @Test fun shortDipsDoNotCount() {
        val speeds = MutableList(300) { 100.0 }
        for (i in 100 until 109) speeds[i] = 70.0                 // 9 s below, then back: not a slowdown
        assertEquals(RunFacts.Slowdown(null), run(speeds))
        for (i in 200 until 210) speeds[i] = 70.0                 // ten in a row is
        assertEquals(RunFacts.Slowdown(200), run(speeds))
    }

    @Test fun baselineIsTheFirstMinutesMedian() {
        val speeds = MutableList(300) { 100.0 }
        speeds[0] = 300.0                                         // a fast first second doesn't move the baseline
        for (i in 120 until 300) speeds[i] = 91.0                 // 91 % of it is not a slowdown
        assertEquals(RunFacts.Slowdown(null), run(speeds))
    }

    @Test fun tooFewSamplesSayNothing() {
        assertNull(run(emptyList()))
        assertNull(run(List(65) { 100.0 }))                       // shorter than 70 s
        assertNull(RunFacts.firstSlowdown(listOf(0, 30_000, 61_000, 90_000), listOf(100.0, 100.0, 100.0, 100.0)))
        assertNull(run(List(100) { if (it < 95) 100.0 else 50.0 }))   // slowing in the last seconds: can't tell
    }

    @Test fun aHoleInTheSamplesIsNotHeld() {
        val ms = MutableList(200) { it * 1000 }
        val speeds = MutableList(200) { 100.0 }
        for (i in 120 until 130) speeds[i] = 50.0
        for (i in 125 until 200) ms[i] += 6_000                   // 6 s without a sample inside the slow stretch
        assertEquals(RunFacts.Slowdown(null), RunFacts.firstSlowdown(ms, speeds))
    }
}
