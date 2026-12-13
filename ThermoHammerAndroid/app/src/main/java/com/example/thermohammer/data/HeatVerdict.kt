package com.example.thermohammer.data

/**
 * The heat test's verdict in three plain words, from the number the result already shows: the share of its starting speed the
 * phone kept (average speed ÷ starting speed, the scorecard's delivered capacity). The same 90 % line the "starts slowing" rule
 * uses (RunFacts: below 90 % of the first minute's speed for ten seconds), and 75 % where a slowdown stops being a little.
 * Pure: no Android.
 */
object HeatVerdict {
    enum class Level { WELL, LITTLE, LOT }

    /** At or above this share kept: "Holds up well". */
    const val WELL_AT = 90.0
    /** At or above this (and under [WELL_AT]): "Slows a little"; below: "Slows a lot". */
    const val LITTLE_AT = 75.0

    fun of(keptPercent: Double): Level = when {
        keptPercent >= WELL_AT -> Level.WELL
        keptPercent >= LITTLE_AT -> Level.LITTLE
        else -> Level.LOT
    }

    fun pill(level: Level): String = when (level) {
        Level.WELL -> "Holds up well"
        Level.LITTLE -> "Slows a little"
        Level.LOT -> "Slows a lot"
    }

    /** "Starts slowing at 8 min" / "at 45 s": the slowdown's time as a short phrase. */
    fun startsAt(sec: Int): String = if (sec < 120) "${sec.coerceAtLeast(0)} s" else "${(sec + 30) / 60} min"
}
