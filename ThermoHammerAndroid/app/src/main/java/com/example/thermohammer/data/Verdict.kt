package com.example.thermohammer.data

import java.util.Locale

/**
 * The result screen's plain-language answer (redesign spec, "Verdict rules"): where one run stands among the verified
 * runs of its model, from the server's model statistics (GET benchmark/model). The same rules and test cases run on
 * iOS and Windows — keep them identical. Pure: no Android.
 */
object Verdict {

    enum class State { FIRST, FEW, FASTEST, NORMAL, BELOW, NONE }

    /** The pill's colour, always with its words: teal good, ink1 neutral, amber below typical. */
    enum class Tone { TEAL, NEUTRAL, AMBER }

    /** The model's verified runs (the server's `runs` and `total`). [p25]…[best] are null when the server sent no spread. */
    data class Stats(val runs: Int, val median: Int?, val p25: Int?, val p75: Int?, val best: Int?) {
        val hasSpread: Boolean get() = median != null && p25 != null && p75 != null && best != null && median > 0
    }

    data class Answer(
        val state: State,
        val others: Int,                // verified runs of the model besides this one
        val pill: String?,              // null: no pill (stats missing)
        val tone: Tone?,
        val headline: String,
        val better: Int?,               // BELOW only: how much better a typical unit does, 1…99 %
        val note: String?               // under the headline: offline, or nothing to compare with
    )

    /** Runs needed besides this one before the quartiles mean anything. */
    const val MIN_OTHERS = 5

    /** `stats.runs − 1` when this run is on the board already (the stats include it), never below 0. */
    fun others(runs: Int, submittedAndVerified: Boolean): Int = (runs - if (submittedAndVerified) 1 else 0).coerceAtLeast(0)

    /** BELOW: `round((median ÷ total − 1) × 100)`, clamped to 1…99. */
    fun better(total: Int, median: Int): Int {
        if (total <= 0) return 99
        return roundHalfAway((median.toDouble() / total - 1) * 100).coerceIn(1, 99)
    }

    fun state(total: Int, stats: Stats?, submittedAndVerified: Boolean): State {
        if (stats == null) return State.NONE
        val others = others(stats.runs, submittedAndVerified)
        return when {
            others == 0 -> State.FIRST
            others < MIN_OTHERS || !stats.hasSpread -> State.FEW
            total > stats.p75!! -> State.FASTEST
            total >= stats.p25!! -> State.NORMAL
            else -> State.BELOW
        }
    }

    /**
     * [model]: the name on the box when the server knows it ("Galaxy A55 5G"); [firstHighlight]: the submit's first
     * highlight text, if any. A run that is not on the board yet passes `submittedAndVerified = false`.
     */
    fun of(total: Int, model: String, stats: Stats?, submittedAndVerified: Boolean, firstHighlight: String? = null,
           locale: Locale = Locale.getDefault()): Answer {
        val state = state(total, stats, submittedAndVerified)
        val others = stats?.let { others(it.runs, submittedAndVerified) } ?: 0
        val highlight = firstHighlight?.trim()?.takeIf { it.isNotEmpty() }
        val median = stats?.median?.takeIf { it > 0 }
        fun medianLine(): String = when {
            median == null -> Fmt.points(total, locale)
            total > median -> "Faster than the median $model"
            else -> "Close to a typical $model"
        }
        return when (state) {
            State.NONE -> Answer(state, 0, null, null, highlight ?: Fmt.points(total, locale), null,
                "Compare with other ${model}s when you're online.")
            // the pill never names the model (long names wrapped it): the model is in the title, and in the headline.
            // "first on the board" only once it is on the board; before that, there's simply no other one yet
            State.FIRST -> Answer(state, 0, if (submittedAndVerified) "First of its model on the board" else "No others of this model yet",
                Tone.TEAL, highlight ?: Fmt.points(total, locale), null, null)
            // with 1–4 other runs only the median is a fair comparison
            State.FEW -> Answer(state, others, if (others == 1) "1 other run of this model" else "$others other runs of this model",
                Tone.NEUTRAL, highlight ?: medianLine(), null, null)
            State.FASTEST -> Answer(state, others, "Among the fastest of this model", Tone.TEAL, highlight ?: medianLine(), null, null)
            State.NORMAL -> Answer(state, others, "Normal for this model", Tone.TEAL, highlight ?: medianLine(), null, null)
            State.BELOW -> {
                val b = better(total, stats!!.median!!)
                Answer(state, others, "Below typical for this model", Tone.AMBER, "Your $model can do about $b% better", b, null)
            }
        }
    }

    /** The typical-range bar's scale: min(total, p25) × 0.9 … max(total, best) × 1.02. */
    fun scale(total: Int, p25: Int, best: Int): Pair<Double, Double> =
        minOf(total, p25) * 0.9 to maxOf(total, best) * 1.02

    /** Where [value] sits on [scale], 0…1. */
    fun position(value: Int, scale: Pair<Double, Double>): Float {
        val (lo, hi) = scale
        if (hi <= lo) return 0.5f
        return ((value - lo) / (hi - lo)).toFloat().coerceIn(0f, 1f)
    }

    /** A section against the model's median for it, in whole percent ("+4%", "−12%"); null without a median. */
    fun sectionDiff(mine: Int, median: Int?): Int? =
        if (median == null || median <= 0 || mine <= 0) null else roundHalfAway((mine.toDouble() / median - 1) * 100)

    /** "+4%", "−12%" (a real minus sign), "0%" — the same text on every platform. */
    fun diffText(pct: Int): String = when {
        pct > 0 -> "+$pct%"
        pct < 0 -> "−${-pct}%"
        else -> "0%"
    }

    /** Halves away from zero, as iOS's rounded() and .NET's MidpointRounding.AwayFromZero do (Kotlin's roundToInt goes up). */
    private fun roundHalfAway(v: Double): Int = (if (v < 0) -Math.round(-v) else Math.round(v)).toInt()

    /** The phone check's verdict card: the same rules, said for a buyer. */
    fun phoneCheckLine(state: State, model: String): String = when (state) {
        State.FASTEST, State.NORMAL -> "Performs like a typical $model"
        State.BELOW -> "Below a typical $model"
        State.FIRST, State.FEW -> "Not enough ${model}s tested yet to compare"
        State.NONE -> "Compare with other ${model}s when you're online."
    }
}
