package com.example.thermohammer.data

import com.example.thermohammer.engine.ThermalState

/** One point of a compared stress curve: [min] minutes into the run, the speed as [pct] % of the run's own start. */
data class CurvePoint(val min: Float, val pct: Float)

/**
 * One side of a stress comparison (polish B2), in numbers without units only. Runs from different platforms, stress modes
 * or app versions count "work" in units that can't be put side by side (the board holds iPhone runs at ~2 billion a
 * second, Android CPU runs from ~0.4 to ~4.4 billion and graphics runs at ~1,000), so nothing here is in work units.
 */
data class StressSide(
    val name: String,
    /** The run's own stability %, as ranked (the board's figure, or this phone's delivered capacity). */
    val stability: Float,
    /** The whole run, as recorded: each sample against the median of the run's first minute = 100 %. */
    val curve: List<CurvePoint>,
    /** How long the run lasted: its last sample, else (no samples) the length of the test it was. */
    val lengthSec: Int,
    /** The first slowdown (RunFacts' rule); null when the samples can't tell. */
    val slowdown: RunFacts.Slowdown?,
    /** The highest battery (else CPU) temperature: only this phone's own runs have one. */
    val hottestC: Float?,
    /** The hottest thermal state the phone reported; null without samples. */
    val heat: ThermalState?
)

object StressComparison {
    /** At most this many points per curve: plenty for a phone-wide chart. */
    const val MAX_POINTS = 240

    private const val FIRST_MINUTE_MS = 60_000

    fun side(run: PendingTestResult): StressSide {
        val stamps = run.stamps.sortedBy { it.tNs }
        val ms = stamps.map { it.elapsedMs }
        val speed = stamps.map { it.ipsTotal.toDouble() }
        val batt = stamps.map { it.battTempMilliC }.filter { it > 0 }
        val cpu = stamps.map { it.cpuTempMilliC }.filter { it > 0 }
        val temps = batt.ifEmpty { cpu }
        return StressSide(
            name = deviceDisplayName(run.deviceManufacturer, run.deviceModel),
            stability = run.finalStability,
            curve = curve(ms, speed),
            lengthSec = lengthSec(ms, run.durationSeconds),
            slowdown = RunFacts.firstSlowdown(ms, speed),
            hottestC = temps.maxOrNull()?.let { it / 1000f },
            heat = stamps.maxOfOrNull { it.thermalStatus }?.let { ThermalState.entries[it.coerceIn(0, ThermalState.entries.size - 1)] }
        )
    }

    /** The recorded length: the last sample's time, rounded; [fallbackSec] when there are no samples. */
    fun lengthSec(elapsedMs: List<Int>, fallbackSec: Int): Int =
        elapsedMs.maxOrNull()?.let { Math.round(it / 1000.0).toInt() } ?: fallbackSec

    /**
     * The whole run as a curve: every sample as % of the median of the first minute (the reference the first slowdown is
     * measured against, and the Rankings' run detail draws), over minutes. Runs longer than [max] samples are cut into
     * [max] equal slices, each its mean time and speed, so the curve still runs to the end of the run. Empty when there
     * is no positive start to divide by.
     */
    fun curve(elapsedMs: List<Int>, speed: List<Double>, max: Int = MAX_POINTS): List<CurvePoint> {
        val n = minOf(elapsedMs.size, speed.size)
        if (n == 0) return emptyList()
        val t0 = elapsedMs[0]
        val early = (0 until n).filter { elapsedMs[it] - t0 < FIRST_MINUTE_MS }.map { speed[it] }.ifEmpty { speed.take(5) }
        val base = StressCurve.median(early)
        if (base <= 0) return emptyList()
        fun point(from: Int, to: Int): CurvePoint {
            var t = 0.0
            var s = 0.0
            for (i in from until to) { t += elapsedMs[i]; s += speed[i] }
            val k = to - from
            return CurvePoint((t / k / 60_000.0).toFloat(), (s / k / base * 100.0).toFloat())
        }
        if (n <= max) return List(n) { point(it, it + 1) }
        return List(max) { i ->
            val from = (i.toLong() * n / max).toInt()
            val to = ((i + 1).toLong() * n / max).toInt().coerceAtLeast(from + 1)
            point(from, to)
        }
    }

    /** The headline: "{A} keeps 91% of its speed, {B} keeps 78%" ("This run" / "that run" for one model). */
    fun headline(a: StressSide, b: StressSide): String = CompareWords.keeps(a.name, a.stability, b.name, b.stability)

    /** When one run is more than twice as long as the other: the chart's curves end far apart, so say why. */
    fun lengthsDiffer(a: StressSide, b: StressSide): Boolean {
        val lo = minOf(a.lengthSec, b.lengthSec)
        val hi = maxOf(a.lengthSec, b.lengthSec)
        return lo > 0 && hi > lo * 2
    }
}
