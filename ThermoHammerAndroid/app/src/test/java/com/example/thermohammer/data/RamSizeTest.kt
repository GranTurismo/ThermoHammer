package com.example.thermohammer.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class RamSizeTest {
    private fun gib(g: Double) = (g * 1073741824.0).toLong()

    @Test fun `a 12 GB phone with over 1 GB set aside still reads 12`() {
        assertEquals(12, RamSize.soldGb(gib(10.9)))   // HONOR 600 Pro showed "11 GB"
        assertEquals(12, RamSize.soldGb(gib(11.3)))
    }

    @Test fun `common phones read their sold size`() {
        assertEquals(4, RamSize.soldGb(gib(3.6)))
        assertEquals(6, RamSize.soldGb(gib(5.5)))
        assertEquals(8, RamSize.soldGb(gib(7.3)))
        assertEquals(10, RamSize.soldGb(gib(9.2)))
        assertEquals(16, RamSize.soldGb(gib(14.9)))
        assertEquals(24, RamSize.soldGb(gib(22.4)))
    }

    @Test fun `an exact size stays that size`() {
        assertEquals(8, RamSize.soldGb(gib(8.0)))
        assertEquals(16, RamSize.soldGb(gib(16.0)))
    }

    @Test fun `phones with memory added from storage still read the RAM they have`() {
        // the kernel's total is what counts: "RAM Plus", "memory extension" and "RAM Turbo" add to Android's advertised size, not to this
        assertEquals(12, RamSize.soldGb(gib(10.9)))   // HONOR 600 Pro, and a Galaxy S25: both were saved as 16
        assertEquals(12, RamSize.soldGb(gib(11.1)))   // Xiaomi 12 Pro (12 GB at most): was 16
        assertEquals(16, RamSize.soldGb(gib(14.9)))   // Xiaomi 13T Pro (16 GB at most): was 32
        assertEquals(8, RamSize.soldGb(gib(7.3)))
    }

    @Test fun `beyond the list it rounds up`() {
        assertEquals(300, RamSize.soldGb(gib(299.5)))
    }

    @Test fun `nothing known gives null`() {
        assertNull(RamSize.soldGb(0))
        assertNull(RamSize.soldGb(-5))
    }
}
