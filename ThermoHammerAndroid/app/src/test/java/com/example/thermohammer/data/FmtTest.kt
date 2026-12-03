package com.example.thermohammer.data

import org.junit.Assert.assertEquals
import org.junit.Test
import java.util.Locale

/** Redesign polish A3: the locale's grouping, but a space separator is always the thin gap (U+202F). */
class FmtTest {
    private val gap = Fmt.GAP

    @Test fun commaLocalesAreUnchanged() {
        assertEquals("13,800", Fmt.int(13800, Locale.US))
        assertEquals("1,234,567", Fmt.int(1234567, Locale.UK))
        assertEquals("800", Fmt.int(800, Locale.US))
    }

    @Test fun spaceLocalesGetTheThinGap() {
        assertEquals("13${gap}800", Fmt.int(13800, Locale.FRANCE))
        assertEquals("13${gap}800", Fmt.int(13800, Locale.forLanguageTag("ru")))
        assertEquals("12${gap}818", Fmt.int(12818, Locale.forLanguageTag("ka")))
        assertEquals("1${gap}234${gap}567", Fmt.int(1234567, Locale.forLanguageTag("fr")))
        assertEquals("13${gap}800 points", Fmt.points(13800, Locale.FRANCE))
    }

    @Test fun otherSeparatorsStay() {
        assertEquals("13.800", Fmt.int(13800, Locale.GERMANY))
        // de-CH groups with an apostrophe: not a space, so unchanged
        assertEquals(String.format(Locale.forLanguageTag("de-CH"), "%,d", 13800), Fmt.int(13800, Locale.forLanguageTag("de-CH")))
    }

    @Test fun onlySpacesInsideNumbersChange() {
        assertEquals("13${gap}800 points", Fmt.thin("13 800 points"))
        assertEquals("12${gap}818 · 5 min", Fmt.thin("12 818 · 5 min"))
        assertEquals("2 of 3", Fmt.thin("2 of 3"))
        assertEquals("1 2345", Fmt.thin("1 2345"))          // four digits after it: not a group
        assertEquals("typical 13${gap}900–15${gap}300", Fmt.thin("typical 13 900–15 300"))
        assertEquals("", Fmt.thin(""))
    }
}
