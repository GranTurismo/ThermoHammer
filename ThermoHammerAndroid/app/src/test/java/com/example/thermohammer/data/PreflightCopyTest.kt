package com.example.thermohammer.data

import com.example.thermohammer.data.PreflightCopy.Fix
import com.example.thermohammer.data.PreflightCopy.Status
import org.junit.Assert.assertEquals
import org.junit.Test

/** The checklist's words for the engine's gate texts (StressEngine.runPreflight). */
class PreflightCopyTest {

    @Test fun batteryAndCharger() {
        PreflightCopy.row("level", true, true, "Battery 78% (min 15%)").let {
            assertEquals("Battery 78%", it.title); assertEquals(Status.PASSED, it.status)
        }
        PreflightCopy.row("level", false, true, "Battery 9% (min 15%)").let {
            assertEquals("Battery 9%", it.title); assertEquals(Status.BLOCKING, it.status)
        }
        assertEquals("Charger connected", PreflightCopy.row("charging", false, true, "Charger connected — unplug to run").title)
        assertEquals("Not charging", PreflightCopy.row("charging", true, true, "On battery").title)
    }

    @Test fun temperatureIsAWarningOnlyWhenWarm() {
        PreflightCopy.row("starttemp", true, false, "Warmest CPU zone 31.4°C").let {
            assertEquals("Cool enough · 31 °C", it.title); assertEquals(Status.PASSED, it.status)
        }
        PreflightCopy.row("starttemp", true, false, "Warmest CPU zone 44.6°C — cooldown will run first").let {
            assertEquals("Warm · 45 °C", it.title); assertEquals(Status.WARNING, it.status)
        }
    }

    @Test fun saverAndMobileDataOfferAFix() {
        PreflightCopy.row("saver", false, false, "Saver ON — clocks capped, run flagged").let {
            assertEquals(Status.WARNING, it.status); assertEquals(Fix.BATTERY_SAVER, it.fix)
        }
        PreflightCopy.row("cellular", false, true, "On mobile data — switch to Wi-Fi or airplane mode").let {
            assertEquals(Status.BLOCKING, it.status); assertEquals(Fix.NETWORK, it.fix)
        }
        assertEquals("Airplane mode", PreflightCopy.row("cellular", true, true, "Airplane mode").title)
    }

    @Test fun busyPhone() {
        assertEquals("Phone is busy · 42%", PreflightCopy.row("bgload", false, true, "System busy 42% (limit 15%)").title)
        assertEquals("Other apps use 3% of the processor", PreflightCopy.row("bgload", true, true, "System busy 3% (limit 15%)").reason)
    }

    @Test fun blockingFirst() {
        val rows = listOf(PreflightCopy.row("freq", true, false, ""), PreflightCopy.row("saver", false, false, "Saver ON"),
            PreflightCopy.row("charging", false, true, "Charger connected"))
        assertEquals(listOf("charging", "saver", "freq"), PreflightCopy.order(rows).map { it.id })
    }
}
