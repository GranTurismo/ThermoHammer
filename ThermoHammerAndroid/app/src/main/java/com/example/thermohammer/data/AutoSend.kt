package com.example.thermohammer.data

/**
 * Whether a finished run goes to the public rankings without a tap. ON unless the user turned it off on My phone: a phone
 * that never touched the switch is ON, with no question and no warning (the more runs on the board, the better the
 * comparison for everyone). The stored form stays "on" / "off" / no value, so an older install's answer still reads right.
 */
enum class AutoSendState { ON, OFF }

/** What the result screen does with a finished run: send it, or leave the Send button as it is. */
enum class AutoSendAction { SEND, NONE }

/**
 * Sending a finished run to the rankings by itself. Only 1 run in 4 was ever sent by hand, so most runs never got a rank,
 * a highlight or a page of their own. The rules every app follows — pure logic, no Android; [AutoSendStore] keeps the
 * switch. Nothing about WHAT is sent changes: the same submit as the Send button.
 */
object AutoSend {

    /**
     * What to do with the run on screen. [eligible] is what the Send button needs ([eligible], [eligibleStress]);
     * [alreadySent] a run is never sent twice; [releaseBuild] only the Play build sends on its own, so a test copy can't
     * put a run on the board. The switch ([state]) is the only thing the user can say no with.
     */
    fun decide(state: AutoSendState, eligible: Boolean, alreadySent: Boolean, releaseBuild: Boolean): AutoSendAction = when {
        !releaseBuild || !eligible || alreadySent -> AutoSendAction.NONE
        state == AutoSendState.OFF -> AutoSendAction.NONE
        else -> AutoSendAction.SEND
    }

    /**
     * The Send button's own conditions on the result screen — a verified run of the current benchmark version, with a
     * connection — plus every section scored: a run with a part missing stays a manual send.
     */
    fun eligible(verified: Boolean, complete: Boolean, currentVersion: Boolean, online: Boolean): Boolean =
        verified && complete && currentVersion && online

    /**
     * The stress test's: a verified run with a connection, and its result [saved] (the pending result and the history
     * entry written) — the send deletes the pending copy and files the server's id on the history entry, which a send that
     * got ahead of the save would miss, leaving a run that is already on the board in the unsent list.
     */
    fun eligibleStress(verified: Boolean, saved: Boolean, online: Boolean): Boolean = verified && saved && online

    /** The stored form: only an explicit "off" turns it off. No value, or one that can't be read, is ON (the default). */
    fun decode(raw: String?): AutoSendState = if (raw == "off") AutoSendState.OFF else AutoSendState.ON

    /** What to store for [state]: always explicit, so a later default change can't flip a choice the user made. */
    fun encode(state: AutoSendState): String = when (state) {
        AutoSendState.ON -> "on"
        AutoSendState.OFF -> "off"
    }

    // ── The words, the same on every platform ──
    const val SETTING_LABEL = "Share results with the rankings"
    const val SETTING_HELP = "Your phone's model, specs and scores. No name or account."
    const val SETTING_HELP_OFF = "Results stay on this phone."
}
