package com.example.thermohammer.data

import java.net.URLDecoder

/**
 * How a challenge reaches the app: a `thermohammer://challenge/{runId}` link (the run page's button, or the site's
 * intent:// link, which arrives as the same link), or — for a fresh install from the run page's Play link — Google Play's
 * install referrer carrying `utm_content=challenge_{runId}`. Pure logic, no Android; iOS and Windows parse the same forms.
 */
object ChallengeLink {
    const val SCHEME = "thermohammer"
    const val HOST = "challenge"

    /** A run id: 1–10 digits that fit an Int and are above 0 — anything longer is not an id. */
    private val ID = Regex("""^\d{1,10}$""")
    private val REFERRER_ID = Regex("""^challenge_(\d{1,10})$""")

    /**
     * The run id of `thermohammer://challenge/123`, `thermohammer://challenge/123/` or `thermohammer:challenge/123` (the
     * form Windows hands over); null for another host, a missing, non-numeric, zero, negative or absurdly long id.
     * A query or fragment after the id is ignored.
     */
    fun parse(uri: String?): Int? {
        val s = uri?.trim() ?: return null
        val colon = s.indexOf(':')
        if (colon <= 0 || !s.substring(0, colon).equals(SCHEME, ignoreCase = true)) return null
        val rest = s.substring(colon + 1).removePrefix("//").substringBefore('?').substringBefore('#')
        val parts = rest.trimEnd('/').split('/')
        if (parts.size != 2 || !parts[0].equals(HOST, ignoreCase = true)) return null
        return id(parts[1])
    }

    /**
     * The run id in a Play install referrer: `utm_source=thermohammer.gtgroup.dev&utm_medium=challenge&utm_content=challenge_2028`
     * → 2028, also when the whole string arrives URL-encoded. Null for anything else (no utm_content, another campaign).
     */
    fun fromReferrer(referrer: String?): Int? {
        var s = referrer?.trim() ?: return null
        // encoded as one value ("utm_source%3D…%26utm_content%3Dchallenge_2028"): decode it once to get the pairs back
        if (!s.contains('=') && s.contains("%3D", ignoreCase = true)) s = decode(s) ?: return null
        for (pair in s.split('&')) {
            val key = decode(pair.substringBefore('=', ""))?.trim() ?: continue
            if (key != "utm_content") continue
            val value = decode(pair.substringAfter('='))?.trim() ?: continue
            return REFERRER_ID.matchEntire(value)?.groupValues?.get(1)?.let { id(it) }
        }
        return null
    }

    private fun id(s: String): Int? = if (ID.matches(s)) s.toIntOrNull()?.takeIf { it > 0 } else null

    private fun decode(s: String): String? = try { URLDecoder.decode(s, "UTF-8") } catch (_: Exception) { null }
}
