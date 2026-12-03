package com.example.thermohammer.data

import android.content.Context

/**
 * This phone's name for people: the name on the box the server resolved its code to ("HONOR 600 Pro" for VKP-NX9) once
 * the app has seen it (Phone Health, the leaderboard), otherwise what it reports ("HONOR VKP-NX9"). No request of its own.
 */
object MyDeviceName {
    private const val PREFS = "device_name"
    private const val KEY = "board_name"

    fun get(context: Context): String = remembered(context) ?: BenchmarkRecord.thisDeviceModel()

    /** The server's name for this phone, once the app has seen it; null before. */
    fun remembered(context: Context): String? =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY, null)?.takeIf { it.isNotBlank() }

    /** Home's title and the code for its small line (see [PhoneTitle]). */
    fun shown(context: Context): PhoneTitle.Shown =
        PhoneTitle.of(remembered(context), android.os.Build.MANUFACTURER, android.os.Build.MODEL)

    fun remember(context: Context, boardName: String?) {
        if (boardName.isNullOrBlank()) return
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(KEY, boardName).apply()
    }
}

/**
 * Home's big title (redesign polish A2). Before the server has named this phone (first launch offline, or a model it
 * can't name), a raw code is never the title: the maker is ("Xiaomi"), and the code goes first in the line under it
 * ("2107113SG · Android 14 · 8 GB"). Pure: no Android.
 */
object PhoneTitle {
    /** [title] for the H1; [code] (when not null) leads the small line. */
    data class Shown(val title: String, val code: String?)

    /**
     * A model that reads like a code: it contains "_", or it is one token of letters, digits and hyphens with 4 or more
     * digits ("2107113SG", "21HM0034US", "CPH2581"), or such a token with a hyphen and a digit ("SM-S921B", "XQ-DQ72").
     */
    fun looksLikeCode(model: String): Boolean {
        val m = model.trim()
        if (m.isEmpty()) return false
        if ('_' in m) return true
        if (m.any { it.isWhitespace() } || !m.all { it.isLetterOrDigit() || it == '-' }) return false
        val digits = m.count { it.isDigit() }
        return digits >= 4 || ('-' in m && digits >= 1 && m.any { it.isLetter() })
    }

    /** The maker in normal case: "samsung" → "Samsung", "HUAWEI" → "Huawei"; "OnePlus", "LGE" and "HMD Global" stay. */
    fun maker(manufacturer: String): String {
        val m = manufacturer.trim()
        return when {
            m.isEmpty() -> m
            m == m.lowercase() -> m.replaceFirstChar { it.uppercaseChar() }
            m == m.uppercase() && m.length > 3 && m.none { it.isWhitespace() } -> m.lowercase().replaceFirstChar { it.uppercaseChar() }
            else -> m
        }
    }

    /**
     * [remembered]: the server's name for this phone, if the app has seen it; [manufacturer] and [model]: Build's.
     * A remembered name that is still a code (the server couldn't name it) counts as none.
     */
    fun of(remembered: String?, manufacturer: String, model: String): Shown {
        val maker = maker(manufacturer)
        val m = model.trim()
        // what BenchmarkRecord.thisDeviceModel() reports: "Xiaomi 2107113SG", "Google Pixel 9 Pro", "SM-S921B" → "Samsung SM-S921B"
        val reported = if (maker.isEmpty() || m.startsWith(manufacturer.trim(), ignoreCase = true)) m else "$maker $m"
        val bare = m.removePrefix(manufacturer.trim()).trim().ifEmpty { m }
        val isCode = looksLikeCode(bare)
        val known = remembered?.trim()?.takeIf { it.isNotEmpty() }
            ?.takeUnless { looksLikeCode(it) || (isCode && (it.equals(reported, true) || it.equals(bare, true))) }
        return when {
            known != null -> Shown(known, null)
            isCode && maker.isNotEmpty() -> Shown(maker, bare)
            else -> Shown(reported, null)
        }
    }
}
