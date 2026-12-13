package com.example.thermohammer.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Sending a finished run by itself: ON unless the user turned the switch off, with no question — the same decision table
 * runs on iOS and Windows.
 */
class AutoSendTest {

    private fun decide(state: AutoSendState, eligible: Boolean = true, alreadySent: Boolean = false, release: Boolean = true) =
        AutoSend.decide(state, eligible, alreadySent, release)

    @Test fun onSends() = assertEquals(AutoSendAction.SEND, decide(AutoSendState.ON))

    @Test fun offLeavesTheSendButton() = assertEquals(AutoSendAction.NONE, decide(AutoSendState.OFF))

    /** A phone that never touched the switch has nothing stored — and sends. */
    @Test fun aPhoneThatNeverAnsweredSends() {
        assertEquals(AutoSendAction.SEND, decide(AutoSend.decode(null)))
    }

    @Test fun aRunThatCannotBeSentIsNeverSent() {
        for (s in AutoSendState.entries) assertEquals(AutoSendAction.NONE, decide(s, eligible = false))
    }

    @Test fun aRunAlreadySentIsNeverSentTwice() {
        for (s in AutoSendState.entries) assertEquals(AutoSendAction.NONE, decide(s, alreadySent = true))
    }

    @Test fun testBuildsNeverSendByThemselves() {
        for (s in AutoSendState.entries) assertEquals(AutoSendAction.NONE, decide(s, release = false))
        // …not even a phone that never answered (default ON)
        assertEquals(AutoSendAction.NONE, decide(AutoSend.decode(null), release = false))
    }

    /** Every combination of the four inputs against the rule written out: only an eligible, unsent run of the Play build with the switch on acts. */
    @Test fun theWholeTable() {
        for (state in AutoSendState.entries) for (eligible in listOf(true, false))
            for (sent in listOf(true, false)) for (release in listOf(true, false)) {
                val expected = if (!release || !eligible || sent || state == AutoSendState.OFF) AutoSendAction.NONE else AutoSendAction.SEND
                assertEquals("$state eligible=$eligible sent=$sent release=$release", expected,
                    AutoSend.decide(state, eligible, sent, release))
            }
    }

    // ── what "eligible" is: the Send button's conditions, with every section scored ──

    @Test fun eligibleNeedsAVerifiedCompleteCurrentRunOnline() {
        assertTrue(AutoSend.eligible(verified = true, complete = true, currentVersion = true, online = true))
        assertFalse(AutoSend.eligible(verified = false, complete = true, currentVersion = true, online = true))
        assertFalse(AutoSend.eligible(verified = true, complete = false, currentVersion = true, online = true))
        assertFalse(AutoSend.eligible(verified = true, complete = true, currentVersion = false, online = true))
        assertFalse(AutoSend.eligible(verified = true, complete = true, currentVersion = true, online = false))
    }

    // ── the stress verdict's run: verified, online, and its result already saved ──

    @Test fun aStressRunNeedsToBeVerifiedOnlineAndSaved() {
        assertTrue(AutoSend.eligibleStress(verified = true, saved = true, online = true))
        assertFalse(AutoSend.eligibleStress(verified = false, saved = true, online = true))
        assertFalse(AutoSend.eligibleStress(verified = true, saved = true, online = false))
    }

    /** The race the stress send must never lose: the pending save is written on another thread while the verdict slides in. */
    @Test fun aStressRunIsNeverSentBeforeItsSaveIsDone() {
        assertFalse(AutoSend.eligibleStress(verified = true, saved = false, online = true))
        for (s in AutoSendState.entries)
            assertEquals(AutoSendAction.NONE, decide(s, eligible = AutoSend.eligibleStress(verified = true, saved = false, online = true)))
    }

    @Test fun aSavedVerifiedStressRunGoesThroughTheSameGate() {
        val ok = AutoSend.eligibleStress(verified = true, saved = true, online = true)
        assertEquals(AutoSendAction.SEND, decide(AutoSendState.ON, eligible = ok))
        assertEquals(AutoSendAction.SEND, decide(AutoSend.decode(null), eligible = ok))      // never answered: on
        assertEquals(AutoSendAction.NONE, decide(AutoSendState.OFF, eligible = ok))
        assertEquals(AutoSendAction.NONE, decide(AutoSendState.ON, eligible = ok, alreadySent = true))
        assertEquals(AutoSendAction.NONE, decide(AutoSendState.ON, eligible = ok, release = false))
    }

    // ── the stored switch: only an explicit "off" is off ──

    @Test fun theSwitchSurvivesStoring() {
        for (s in AutoSendState.entries) assertEquals(s, AutoSend.decode(AutoSend.encode(s)))
    }

    @Test fun noValueIsOn() {
        assertEquals(AutoSendState.ON, AutoSend.decode(null))
    }

    @Test fun garbageIsOn() {
        assertEquals(AutoSendState.ON, AutoSend.decode(""))
        assertEquals(AutoSendState.ON, AutoSend.decode("true"))
        assertEquals(AutoSendState.ON, AutoSend.decode("ON"))
        assertEquals(AutoSendState.ON, AutoSend.decode("OFF"))
        assertEquals(AutoSendState.ON, AutoSend.decode("no"))
    }

    @Test fun anOldInstallsAnswerStillReadsRight() {
        assertEquals(AutoSendState.ON, AutoSend.decode("on"))
        assertEquals(AutoSendState.OFF, AutoSend.decode("off"))
    }

    @Test fun onAndOffAreStoredApartAndAlwaysExplicit() {
        assertEquals("on", AutoSend.encode(AutoSendState.ON))
        assertEquals("off", AutoSend.encode(AutoSendState.OFF))
    }

    // ── the words (the same on every platform) ──

    @Test fun theSettingWords() {
        assertEquals("Share results with the rankings", AutoSend.SETTING_LABEL)
        assertEquals("Your phone's model, specs and scores. No name or account.", AutoSend.SETTING_HELP)
        assertEquals("Results stay on this phone.", AutoSend.SETTING_HELP_OFF)
    }
}
