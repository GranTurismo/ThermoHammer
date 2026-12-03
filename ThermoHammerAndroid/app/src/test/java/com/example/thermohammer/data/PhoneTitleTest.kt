package com.example.thermohammer.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Redesign polish A2: a raw code is never Home's big title. */
class PhoneTitleTest {
    @Test fun codes() {
        for (c in listOf("2107113SG", "SM-S921B", "sdk_gphone64_arm64", "21HM0034US", "CPH2581", "XQ-DQ72", "VKP-NX9"))
            assertTrue(c, PhoneTitle.looksLikeCode(c))
        for (n in listOf("Pixel 9 Pro", "Galaxy A55 5G", "moto g54 5G", "Pixel", "A063", "iPhone", ""))
            assertFalse(n, PhoneTitle.looksLikeCode(n))
    }

    @Test fun makerInNormalCase() {
        assertEquals("Samsung", PhoneTitle.maker("samsung"))
        assertEquals("Huawei", PhoneTitle.maker("HUAWEI"))
        assertEquals("Xiaomi", PhoneTitle.maker("Xiaomi"))
        assertEquals("OnePlus", PhoneTitle.maker("OnePlus"))
        assertEquals("LGE", PhoneTitle.maker("LGE"))
    }

    @Test fun beforeTheServerNamesItTheMakerIsTheTitle() {
        assertEquals(PhoneTitle.Shown("Xiaomi", "2107113SG"), PhoneTitle.of(null, "Xiaomi", "2107113SG"))
        assertEquals(PhoneTitle.Shown("Samsung", "SM-S921B"), PhoneTitle.of(null, "samsung", "SM-S921B"))
        assertEquals(PhoneTitle.Shown("Google", "sdk_gphone64_arm64"), PhoneTitle.of(null, "Google", "sdk_gphone64_arm64"))
        // the server answered with the code itself: still not a name
        assertEquals(PhoneTitle.Shown("Google", "sdk_gphone64_arm64"), PhoneTitle.of("Google sdk_gphone64_arm64", "Google", "sdk_gphone64_arm64"))
        assertEquals(PhoneTitle.Shown("Xiaomi", "2107113SG"), PhoneTitle.of("2107113SG", "Xiaomi", "2107113SG"))
        assertEquals(PhoneTitle.Shown("Xiaomi", "2107113SG"), PhoneTitle.of("Xiaomi 2107113SG", "Xiaomi", "2107113SG"))
    }

    @Test fun aKnownOrReadableNameIsTheTitle() {
        assertEquals(PhoneTitle.Shown("Xiaomi 11T", null), PhoneTitle.of("Xiaomi 11T", "Xiaomi", "2107113SG"))
        assertEquals(PhoneTitle.Shown("Galaxy S24", null), PhoneTitle.of("Galaxy S24", "samsung", "SM-S921B"))
        assertEquals(PhoneTitle.Shown("Google Pixel 9 Pro", null), PhoneTitle.of(null, "Google", "Pixel 9 Pro"))
        assertEquals(PhoneTitle.Shown("Motorola moto g54 5G", null), PhoneTitle.of(null, "motorola", "moto g54 5G"))
    }
}
