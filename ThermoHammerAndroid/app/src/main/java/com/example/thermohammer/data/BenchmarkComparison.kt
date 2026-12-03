package com.example.thermohammer.data

import com.example.thermohammer.network.BenchmarkDetailDto
import java.util.Locale

/** Which of the two compared runs leads on one number. */
enum class Lead { A, B, EVEN, NONE }

/**
 * Who is ahead on one number of two runs, and by how much: [advantage] is how many percent the better result beats the
 * other (null when only one run has a result, or the other one is zero). Results closer than [EVEN_WITHIN] are even.
 */
data class Duel(val winner: Lead, val advantage: Double? = null) {
    companion object {
        const val EVEN_WITHIN = 0.01
        val NONE = Duel(Lead.NONE)

        /**
         * [better] is the server's "higher" or "lower"; anything else is text or context, not a contest. A missing number
         * means the test didn't run on that device: the other one is ahead, but not by "100 %".
         */
        fun of(a: Double?, b: Double?, better: String?): Duel {
            if (better != "higher" && better != "lower") return NONE
            val lower = better == "lower"
            fun has(v: Double?) = v != null && !v.isNaN() && (if (lower) v >= 0 else v > 0)
            val hasA = has(a)
            val hasB = has(b)
            if (!hasA && !hasB) return NONE
            if (!hasB) return Duel(Lead.A)
            if (!hasA) return Duel(Lead.B)
            val x = a!!
            val y = b!!
            if (x == y) return Duel(Lead.EVEN, 0.0)
            val aAhead = if (lower) x < y else x > y
            val hi = maxOf(x, y)
            val lo = minOf(x, y)
            if (lo <= 0.0) return Duel(if (aAhead) Lead.A else Lead.B)   // 0 % dropped against 2 %: ahead, no ratio
            val pct = (hi / lo - 1) * 100
            return if (hi / lo - 1 < EVEN_WITHIN) Duel(Lead.EVEN, pct) else Duel(if (aAhead) Lead.A else Lead.B, pct)
        }

        /** Points and scores: more is better, 0 means nothing was scored. */
        fun scores(a: Int?, b: Int?): Duel = of(a?.toDouble(), b?.toDouble(), "higher")
    }
}

data class ComparedRow(val label: String, val a: String?, val b: String?, val duel: Duel)

data class ComparedGroup(val title: String, val pointsA: Int?, val pointsB: Int?, val duel: Duel, val rows: List<ComparedRow>)

data class ComparedSection(
    val key: String, val title: String, val scoreA: Int?, val scoreB: Int?, val duel: Duel, val groups: List<ComparedGroup>
) {
    /** The section's code for names and colours: CPU, MEM, GPU, UX, AI (others as the server's key, upper case). */
    val code: String get() = key.uppercase(Locale.ROOT)

    /** Who leads this section and by how many whole percent: the bar on the compare screen. */
    val lead: CompareWords.SectionLead get() = CompareWords.sectionLead(scoreA, scoreB)
}

/**
 * Two leaderboard runs side by side: every section, group and row of both, matched by the server's keys, titles and
 * labels (so a measurement the server adds later is compared too), each with who is ahead and by how much.
 */
class BenchmarkComparison private constructor(
    val a: BenchmarkDetailDto,
    val b: BenchmarkDetailDto,
    val total: Duel,
    val sections: List<ComparedSection>
) {
    /** The same two runs the other way round. */
    fun swapped(): BenchmarkComparison = of(b, a)

    /** The verdict line (polish B1): "{A} is 12% faster overall", or "About the same overall" within 3 %. */
    fun overall(nameA: String, nameB: String): String = CompareWords.overall(a.totalScore, b.totalScore, nameA, nameB)

    companion object {
        fun of(a: BenchmarkDetailDto, b: BenchmarkDetailDto): BenchmarkComparison {
            val sections = union(a.shownSections, b.shownSections) { it.key }.map { (sa, sb) ->
                val groups = union(sa?.groups.orEmpty(), sb?.groups.orEmpty()) { it.title }.map { (ga, gb) ->
                    val rows = union(ga?.rows.orEmpty(), gb?.rows.orEmpty()) { it.label }.map { (ra, rb) ->
                        ComparedRow((ra ?: rb)!!.label, ra?.value, rb?.value, Duel.of(ra?.number, rb?.number, ra?.better ?: rb?.better))
                    }
                    ComparedGroup((ga ?: gb)!!.title, ga?.points, gb?.points, Duel.scores(ga?.points, gb?.points), rows)
                }
                val s = (sa ?: sb)!!
                ComparedSection(s.key, s.title, sa?.score, sb?.score, Duel.scores(sa?.score, sb?.score), groups)
            }
            val ordered = sections.sortedBy { s -> ORDER.indexOf(s.key.lowercase(Locale.ROOT)).let { if (it < 0) ORDER.size else it } }
            return BenchmarkComparison(a, b, Duel.scores(a.totalScore, b.totalScore), ordered)
        }

        /** Processor, Memory, Graphics, Everyday, AI: the order every screen lists the sections in. */
        private val ORDER = listOf("cpu", "mem", "gpu", "ux", "ai")

        /** Both lists matched by [key]: A's order first, then whatever only B has. */
        private fun <T, K> union(a: List<T>, b: List<T>, key: (T) -> K): List<Pair<T?, T?>> {
            val byB = b.associateBy(key)
            val seen = HashSet<K>()
            val out = ArrayList<Pair<T?, T?>>()
            for (x in a) { val k = key(x); if (seen.add(k)) out += x to byB[k] }
            for (y in b) { val k = key(y); if (seen.add(k)) out += null to y }
            return out
        }
    }
}

/**
 * The words of both compare screens (polish B1 and B2), the same on iOS and Windows. Pure: no Android.
 */
object CompareWords {
    /** Totals closer than this many whole percent read "About the same overall". */
    const val SAME_WITHIN = 3

    /** How many whole percent the higher of two positive numbers beats the lower: round((hi ÷ lo − 1) × 100). */
    fun leadPct(a: Double, b: Double): Int? {
        if (a.isNaN() || b.isNaN() || a <= 0 || b <= 0) return null
        return Math.round((maxOf(a, b) / minOf(a, b) - 1) * 100).toInt()
    }

    /** The two runs' names: "This run" and "That run" when both are the same model, else the model names. */
    fun sides(nameA: String, nameB: String): Pair<String, String> =
        if (sameModel(nameA, nameB)) "This run" to "That run" else nameA.trim() to nameB.trim()

    fun sameModel(nameA: String, nameB: String): Boolean = nameA.trim().equals(nameB.trim(), ignoreCase = true)

    /** "{A model} is 12% faster overall" from the faster side; within [SAME_WITHIN] % "About the same overall". */
    fun overall(totalA: Int, totalB: Int, nameA: String, nameB: String): String {
        val (sa, sb) = sides(nameA, nameB)
        if (totalA <= 0 && totalB <= 0) return "Neither run has a total score"
        if (totalB <= 0) return "Only $sa has a total score"
        if (totalA <= 0) return "Only $sb has a total score"
        val n = leadPct(totalA.toDouble(), totalB.toDouble()) ?: 0
        if (n <= SAME_WITHIN) return "About the same overall"
        return "${if (totalA > totalB) sa else sb} is $n% faster overall"
    }

    /**
     * One section's bar: [side] A or B leads by [pct] whole percent; EVEN when it rounds to 0; NONE when a side has no
     * score (shown "—", no bar) or nothing to divide by.
     */
    data class SectionLead(val side: Lead, val pct: Int? = null) {
        /** "+12%" next to the leader's bar; null without one. */
        val text: String? get() = if ((side == Lead.A || side == Lead.B) && pct != null) "+$pct%" else null
    }

    fun sectionLead(a: Int?, b: Int?): SectionLead {
        if (a == null || b == null || a <= 0 || b <= 0) return SectionLead(Lead.NONE)
        val n = leadPct(a.toDouble(), b.toDouble()) ?: return SectionLead(Lead.NONE)
        if (n == 0) return SectionLead(Lead.EVEN, 0)
        return SectionLead(if (a > b) Lead.A else Lead.B, n)
    }

    /** A row's lead ([Duel.advantage], %) as "+12%"; "+<1%" never shows: below 1 % a duel is even. */
    fun advantage(pct: Double?): String? = pct?.let { "+${Math.round(it).coerceAtLeast(1)}%" }

    /** The stress compare's headline (polish B2): "{A} keeps 91% of its speed, {B} keeps 78%". */
    fun keeps(nameA: String, stabilityA: Float, nameB: String, stabilityB: Float): String {
        val same = sameModel(nameA, nameB)
        val (sa, sb) = sides(nameA, nameB)
        return "$sa keeps ${Math.round(stabilityA)}% of its speed, ${if (same) "that run" else sb} keeps ${Math.round(stabilityB)}%"
    }
}
