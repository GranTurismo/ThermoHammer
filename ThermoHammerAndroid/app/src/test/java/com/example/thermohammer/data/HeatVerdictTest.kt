package com.example.thermohammer.data

import org.junit.Assert.assertEquals
import org.junit.Test

class HeatVerdictTest {
    @Test fun thresholds() {
        assertEquals(HeatVerdict.Level.WELL, HeatVerdict.of(100.0))
        assertEquals(HeatVerdict.Level.WELL, HeatVerdict.of(90.0))
        assertEquals(HeatVerdict.Level.LITTLE, HeatVerdict.of(89.9))
        assertEquals(HeatVerdict.Level.LITTLE, HeatVerdict.of(75.0))
        assertEquals(HeatVerdict.Level.LOT, HeatVerdict.of(74.9))
        assertEquals(HeatVerdict.Level.LOT, HeatVerdict.of(0.0))
    }

    @Test fun words() {
        assertEquals("Holds up well", HeatVerdict.pill(HeatVerdict.Level.WELL))
        assertEquals("Slows a little", HeatVerdict.pill(HeatVerdict.Level.LITTLE))
        assertEquals("Slows a lot", HeatVerdict.pill(HeatVerdict.Level.LOT))
    }

    @Test fun startTimeIsShort() {
        assertEquals("45 s", HeatVerdict.startsAt(45))
        assertEquals("119 s", HeatVerdict.startsAt(119))
        assertEquals("2 min", HeatVerdict.startsAt(120))
        assertEquals("8 min", HeatVerdict.startsAt(500))
        assertEquals("9 min", HeatVerdict.startsAt(520))
    }
}
