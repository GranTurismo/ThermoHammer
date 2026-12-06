package com.example.thermohammer.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Sending a finished run by itself once the user has agreed — the same decision table runs on iOS and Windows. */
class AutoSendTest {

    private fun decide(state: AutoSendState, eligible: Boolean = true, alreadySent: Boolean = false, release: Boolean = true) =
        AutoSend.decide(state, eligible, alreadySent, release)

    @Test fun unsetAsksOnce() = assertEquals(AutoSendAction.ASK, decide(AutoSendState.UNSET))

    @Test fun onSendsWithoutAsking() = assertEquals(AutoSendAction.SEND, decide(AutoSendState.ON))

    @Test fun offLeavesTheSendButton() = assertEquals(AutoSendAction.NONE, decide(AutoSendState.OFF))

    @Test fun aRunThatCannotBeSentIsNeverAskedAbout() {
        for (s in AutoSendState.entries) assertEquals(AutoSendAction.NONE, decide(s, eligible = false))
    }

    @Test fun aRunAlreadySentIsNeverSentTwice() {
        for (s in AutoSendState.entries) assertEquals(AutoSendAction.NONE, decide(s, alreadySent = true))
    }

    @Test fun testBuildsNeverSendByThemselves() {
        for (s in AutoSendState.entries) assertEquals(AutoSendAction.NONE, decide(s, release = false))
    }

    /** Every combination of the four inputs against the rule written out: only an eligible, unsent run of the Play build acts. */
    @Test fun theWholeTable() {
        for (state in AutoSendState.entries) for (eligible in listOf(true, false))
            for (sent in listOf(true, false)) for (release in listOf(true, false)) {
                val expected = if (!release || !eligible || sent) AutoSendAction.NONE else when (state) {
                    AutoSendState.UNSET -> AutoSendAction.ASK
                    AutoSendState.ON -> AutoSendAction.SEND
                    AutoSendState.OFF -> AutoSendAction.NONE
                }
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

    // ── the stored answer: no value is UNSET ──

    @Test fun theAnswerSurvivesStoring() {
        for (s in AutoSendState.entries) assertEquals(s, AutoSend.decode(AutoSend.encode(s)))
    }

    @Test fun noAnswerOrAnUnreadableOneIsUnset() {
        assertNull(AutoSend.encode(AutoSendState.UNSET))
        assertEquals(AutoSendState.UNSET, AutoSend.decode(null))
        assertEquals(AutoSendState.UNSET, AutoSend.decode(""))
        assertEquals(AutoSendState.UNSET, AutoSend.decode("true"))
        assertEquals(AutoSendState.UNSET, AutoSend.decode("ON"))
    }

    @Test fun onAndOffAreStoredApart() {
        assertEquals("on", AutoSend.encode(AutoSendState.ON))
        assertEquals("off", AutoSend.encode(AutoSendState.OFF))
    }

    // ── the words (the same on every platform) ──

    @Test fun theDialogWords() {
        assertEquals("Add your score to the public rankings?", AutoSend.DIALOG_TITLE)
        assertEquals("Your phone's model, its scores and the test numbers are added to the public rankings, so you can see how it " +
            "compares. No name, account or personal data is sent. Later runs are added automatically. You can change this any time " +
            "in My phone.", AutoSend.DIALOG_BODY)
        assertEquals("Add it", AutoSend.DIALOG_ADD)
        assertEquals("Not now", AutoSend.DIALOG_NOT_NOW)
    }

    @Test fun theSettingWords() {
        assertEquals("Add my results to the rankings automatically", AutoSend.SETTING_LABEL)
        assertEquals("Your phone's model and scores. No name or account.", AutoSend.SETTING_HELP)
    }
}
