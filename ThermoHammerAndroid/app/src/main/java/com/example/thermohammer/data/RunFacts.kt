package com.example.thermohammer.data

import com.example.thermohammer.engine.AiTest
import com.example.thermohammer.engine.BenchmarkTest
import com.example.thermohammer.engine.MemTest
import com.example.thermohammer.engine.UxTest
import com.example.thermohammer.engine.cpu.CpuTest
import kotlin.math.ceil

/** Small facts the redesigned screens show, from data the app already has. Pure: no Android. */
object RunFacts {

    /** The benchmark's timed tests, in seconds: every CPU, MEM, GPU ([gpuPlan]), UX and AI test. */
    fun benchmarkSeconds(gpuPlan: List<BenchmarkTest> = BenchmarkTest.entries): Int =
        CpuTest.entries.sumOf { it.seconds } + MemTest.entries.sumOf { it.seconds } + gpuPlan.sumOf { it.seconds } +
            UxTest.entries.sumOf { it.seconds } + AiTest.entries.sumOf { it.seconds }

    /** Whole minutes, rounded up ("About 8 min"). */
    fun minutes(seconds: Int): Int = ceil(seconds / 60.0).toInt().coerceAtLeast(1)

    /** The five sections' order on the testing strip, 1-based: CPU, MEM, GPU, UX, AI. */
    val SECTIONS = listOf("CPU", "MEM", "GPU", "UX", "AI")

    /** The stress result's "First slowdown": [sec] seconds into the run, or null when the speed never dropped that far. */
    data class Slowdown(val sec: Int?)

    private const val SLOW_RATIO = 0.9
    private const val HOLD_MS = 10_000
    private const val BASELINE_MS = 60_000
    private const val MIN_BASELINE_SAMPLES = 5
    private const val MAX_GAP_MS = 5_000

    /**
     * The first time the speed stays below 90 % of the first minute's median for at least 10 seconds (the same rule and
     * test cases as iOS's StressSlowdown). [elapsedMs] ascending, one [speed] per sample, any unit. Null when the samples
     * can't say it truthfully: fewer than 5 in the first minute, a run shorter than 70 s, or a slowdown still under way when
     * the samples end. A stretch with a hole of more than 5 s in it doesn't count as held.
     */
    fun firstSlowdown(elapsedMs: List<Int>, speed: List<Double>): Slowdown? {
        val n = minOf(elapsedMs.size, speed.size)
        if (n == 0) return null
        val early = (0 until n).filter { elapsedMs[it] < BASELINE_MS }.map { speed[it] }
        if (early.size < MIN_BASELINE_SAMPLES || elapsedMs[n - 1] < BASELINE_MS + HOLD_MS) return null
        val base = StressCurve.median(early)
        if (base <= 0) return null
        val limit = base * SLOW_RATIO
        var i = 0
        while (i < n) {
            if (speed[i] >= limit) { i++; continue }
            // from here: does it stay below for 10 s, without a hole in the samples?
            val start = elapsedMs[i]
            var j = i
            var prev = start
            var broken = false
            while (j < n && elapsedMs[j] - start < HOLD_MS) {
                if (speed[j] >= limit || elapsedMs[j] - prev > MAX_GAP_MS) { broken = true; break }
                prev = elapsedMs[j]
                j++
            }
            if (!broken) {
                if (j >= n) return null                                 // the run ended inside the window: can't be told
                if (prev - start >= HOLD_MS - 1_000) return Slowdown(start / 1000)   // 1-s samples: ten slow ones in a row
            }
            i = maxOf(i + 1, j)
        }
        return Slowdown(null)
    }

    /** "6:40" — minutes and seconds into the run. */
    fun clock(sec: Int): String = "%d:%02d".format(sec / 60, sec % 60)
}
