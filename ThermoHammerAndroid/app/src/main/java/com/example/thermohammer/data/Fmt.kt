package com.example.thermohammer.data

import java.util.Locale

/**
 * Numbers on screen (redesign polish A3): the locale's own grouping, but a space-like group separator (fr U+202F,
 * ru/ka U+00A0 …) is always a narrow no-break space. JetBrains Mono draws U+00A0 a full digit wide ("13  800") and has
 * no U+202F, so U+202F comes from the system font: a thin gap, about a third of a mono digit, that never breaks a line.
 * Comma, dot and apostrophe locales are unchanged. Pure: no Android.
 */
object Fmt {
    const val GAP = ' '
    private val SPACES = charArrayOf(' ', ' ', ' ', ' ', ' ')

    /** 13,800 · 13 800 (thin) · 13.800 · 13’800 — as the locale groups, with the thin gap. */
    fun int(n: Long, locale: Locale = Locale.getDefault()): String = thin(String.format(locale, "%,d", n))
    fun int(n: Int, locale: Locale = Locale.getDefault()): String = int(n.toLong(), locale)

    /** "13 800 points" with the thin gap. */
    fun points(n: Int, locale: Locale = Locale.getDefault()): String = "${int(n, locale)} points"

    /**
     * [s] with every space-like group separator inside a number made the thin gap: a space between a digit and exactly
     * three digits that end the group ("13 800", "1 234 567"). Other spaces ("5 min", "2 of 3") stay as they are.
     */
    fun thin(s: String): String {
        if (s.none { it in SPACES }) return s
        val b = StringBuilder(s)
        for (i in 1 until b.length - 3) {
            if (b[i] !in SPACES || !b[i - 1].isDigit()) continue
            if (b[i + 1].isDigit() && b[i + 2].isDigit() && b[i + 3].isDigit() && (i + 4 >= b.length || !b[i + 4].isDigit()))
                b[i] = GAP
        }
        return b.toString()
    }
}

/** `"%,d points".fmt(n)`: String.format in the user's locale, with [Fmt.thin] group gaps. */
fun String.fmt(vararg args: Any?): String = Fmt.thin(String.format(Locale.getDefault(), this, *args))
