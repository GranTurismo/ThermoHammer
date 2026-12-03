package com.example.thermohammer.data

/**
 * The pre-flight checks (StressEngine.runPreflight) in plain words for the "Before we start" checklist. The engine's gates
 * stay as they are — same ids, same blocking rules; this only says them for people. Numbers come from the gate's own
 * detail text. Pure: no Android.
 */
object PreflightCopy {

    /** What the row can offer to fix it. */
    enum class Fix { NONE, BATTERY_SAVER, NETWORK }

    enum class Status { PASSED, WARNING, BLOCKING }

    data class Row(val id: String, val title: String, val reason: String, val status: Status, val fix: Fix = Fix.NONE)

    private fun percent(detail: String): Int? = Regex("""(\d+)\s*%""").find(detail)?.groupValues?.get(1)?.toIntOrNull()
    private fun celsius(detail: String): String? = Regex("""(\d+(?:\.\d+)?)\s*°C""").find(detail)?.groupValues?.get(1)
        ?.toDoubleOrNull()?.let { "%.0f °C".format(java.util.Locale.US, it) }

    /** [warmLimitC]: the start temperature the cooldown waits for (StressEngine.GATE_TEMP_C). */
    fun row(id: String, passed: Boolean, blocking: Boolean, detail: String, warmLimitC: Int = 40): Row {
        val status = when { passed -> Status.PASSED; blocking -> Status.BLOCKING; else -> Status.WARNING }
        return when (id) {
            "level" -> {
                val p = percent(detail)
                if (passed) Row(id, p?.let { "Battery $it%" } ?: "Battery", "Enough for the full run", status)
                else Row(id, p?.let { "Battery $it%" } ?: "Battery low", "Charge it to 15% or more, then unplug", status)
            }
            "charging" -> if (passed) Row(id, "Not charging", "A charger warms the phone and changes the score", status)
                else Row(id, "Charger connected", "Unplug it to start: a charger warms the phone and changes the score", status)
            "starttemp" -> {
                val t = celsius(detail)
                when {
                    t == null -> Row(id, "Temperature", "This phone doesn't report it. The run starts after a short wait.", status)
                    detail.contains("cooldown", ignoreCase = true) ->
                        Row(id, "Warm · $t", "We let it cool down first. That can add a few minutes.", Status.WARNING)
                    else -> Row(id, "Cool enough · $t", "Every run starts below $warmLimitC °C", status)
                }
            }
            "headroom" -> when {
                detail.contains("unavailable", ignoreCase = true) -> Row(id, "Heat reserve", "Not reported on this phone", status)
                passed -> Row(id, "Not close to slowing down", "Android reports room before it throttles", status)
                else -> Row(id, "Close to slowing down", "We let it cool down first", status)
            }
            "bgload" -> {
                val p = percent(detail)
                when {
                    passed && p == null -> Row(id, "Background work", "This phone doesn't report it", status)
                    passed -> Row(id, "Phone is idle", "Other apps use $p% of the processor", status)
                    else -> Row(id, "Phone is busy" + (p?.let { " · $it%" } ?: ""),
                        "Something else is using the processor. This re-checks by itself.", status)
                }
            }
            "freq" -> if (passed) Row(id, "Clock speeds readable", "We can see when the chip slows down", status)
                else Row(id, "Clock speeds hidden", "This phone hides them. The run still counts.", status)
            "saver" -> if (passed) Row(id, "Battery saver is off", "Full speed", status)
                else Row(id, "Battery saver is on", "It slows the processor, so this run won't be ranked", status, Fix.BATTERY_SAVER)
            "cellular" -> if (passed) Row(id, if (detail.contains("Airplane", ignoreCase = true)) "Airplane mode" else "Not on mobile data",
                    "The modem stays quiet and cool", status)
                else Row(id, "On mobile data", "Switch to Wi-Fi or airplane mode: the modem heats the chip", status, Fix.NETWORK)
            "gpu" -> if (passed) Row(id, "3D graphics ready", detail.substringBefore(" —").trim(), status)
                else Row(id, "No OpenGL ES 3", "The 3D tests can't run on this phone", status)
            else -> Row(id, id, detail, status)
        }
    }

    /** Blocking rows first, then warnings, then what passed — the order a person fixes things in. */
    fun order(rows: List<Row>): List<Row> = rows.sortedBy { when (it.status) { Status.BLOCKING -> 0; Status.WARNING -> 1; Status.PASSED -> 2 } }
}
