package com.example.thermohammer.data

import java.util.Locale

/**
 * The one sentence under the phone's name on the Test screen: "Ready to test: cool (29 °C) and not charging", or the first
 * thing worth fixing before a run. Advice only, it never blocks Start (the checklist before a run is what blocks). The
 * limits are the checklist's own: a charger or mobile data are blocking there, 15 % battery, 40 °C the start temperature.
 * Pure: no Android.
 */
object ReadyLine {
    /** [ok]: nothing to fix (a mint dot); otherwise an amber one. */
    data class Line(val text: String, val ok: Boolean)

    const val WARM_C = 40
    const val MIN_BATTERY = 15

    /** Each input is null when the phone doesn't say; the sentence only mentions what it knows. */
    fun of(tempC: Float?, charging: Boolean?, batteryPct: Int?, saverOn: Boolean?, onMobileData: Boolean?,
           locale: Locale = Locale.US): Line {
        fun deg(v: Float) = String.format(locale, "%.0f °C", v)
        return when {
            charging == true -> Line("Unplug the charger first: it warms the phone and changes the score", false)
            batteryPct != null && batteryPct < MIN_BATTERY ->
                Line("Battery is low ($batteryPct%): charge it to $MIN_BATTERY% or more first", false)
            onMobileData == true -> Line("On mobile data: switch to Wi-Fi or airplane mode first", false)
            saverOn == true -> Line("Battery saver is on: this result wouldn't be ranked", false)
            tempC != null && tempC > WARM_C -> Line("Warm (${deg(tempC)}): the test cools it down for a few minutes first", false)
            else -> {
                val parts = listOfNotNull(tempC?.let { "cool (${deg(it)})" }, if (charging == false) "not charging" else null)
                Line("Ready to test" + if (parts.isEmpty()) "" else ": " + parts.joinToString(" and "), true)
            }
        }
    }
}
