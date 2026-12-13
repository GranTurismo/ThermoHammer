package com.example.thermohammer.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ReadyLineTest {
    @Test fun coolAndOnBatteryIsReady() {
        val l = ReadyLine.of(29f, charging = false, batteryPct = 72, saverOn = false, onMobileData = false)
        assertTrue(l.ok)
        assertEquals("Ready to test: cool (29 °C) and not charging", l.text)
    }

    @Test fun unknownTemperatureStillSaysWhatItKnows() {
        assertEquals("Ready to test: not charging", ReadyLine.of(null, false, 80, false, false).text)
        assertEquals("Ready to test", ReadyLine.of(null, null, null, null, null).text)
    }

    @Test fun aChargerComesFirst() {
        val l = ReadyLine.of(45f, charging = true, batteryPct = 5, saverOn = true, onMobileData = true)
        assertFalse(l.ok)
        assertTrue(l.text.startsWith("Unplug the charger"))
    }

    @Test fun lowBatteryThenMobileDataThenSaverThenWarm() {
        assertEquals("Battery is low (12%): charge it to 15% or more first", ReadyLine.of(30f, false, 12, false, false).text)
        assertTrue(ReadyLine.of(30f, false, 60, false, true).text.startsWith("On mobile data"))
        assertTrue(ReadyLine.of(30f, false, 60, true, false).text.startsWith("Battery saver is on"))
        val warm = ReadyLine.of(43f, false, 60, false, false)
        assertFalse(warm.ok)
        assertEquals("Warm (43 °C): the test cools it down for a few minutes first", warm.text)
    }

    @Test fun theStartTemperatureIsTheChecklistsOwn() {
        assertTrue(ReadyLine.of(40f, false, 60, false, false).ok)
        assertFalse(ReadyLine.of(40.5f, false, 60, false, false).ok)
        assertEquals(15, ReadyLine.MIN_BATTERY)
    }
}
