package com.example.thermohammer.data

/**
 * Whether a finished benchmark goes to the public rankings without a tap. UNSET until the user has answered the
 * one-time question; ON and OFF are their answer (My phone's switch changes it later).
 */
enum class AutoSendState { UNSET, ON, OFF }

/** What the result screen does with a finished run: ask the one-time question, send it, or leave the Send button as it is. */
enum class AutoSendAction { ASK, SEND, NONE }

/**
 * Sending a run to the rankings by itself, once the user has agreed. Only 1 run in 4 was ever sent by hand, so most runs
 * never got a rank, a highlight or a page of their own. The rules every app follows — pure logic, no Android;
 * [AutoSendStore] keeps the answer. Nothing about WHAT is sent changes: the same submit as the Send button.
 */
object AutoSend {

    /**
     * What to do with the run on screen. [eligible] is what the Send button needs ([eligible]); [alreadySent] a run is
     * never sent twice; [releaseBuild] only the Play build sends on its own, so a test copy can't put a run on the board.
     */
    fun decide(state: AutoSendState, eligible: Boolean, alreadySent: Boolean, releaseBuild: Boolean): AutoSendAction = when {
        !releaseBuild || !eligible || alreadySent -> AutoSendAction.NONE
        else -> when (state) {
            AutoSendState.UNSET -> AutoSendAction.ASK
            AutoSendState.ON -> AutoSendAction.SEND
            AutoSendState.OFF -> AutoSendAction.NONE
        }
    }

    /**
     * The Send button's own conditions on the result screen — a verified run of the current benchmark version, with a
     * connection — plus every section scored: a run with a part missing stays a manual send.
     */
    fun eligible(verified: Boolean, complete: Boolean, currentVersion: Boolean, online: Boolean): Boolean =
        verified && complete && currentVersion && online

    /** The stored form: no value is UNSET. Anything unreadable also reads as UNSET, so the user is asked again. */
    fun decode(raw: String?): AutoSendState = when (raw) {
        "on" -> AutoSendState.ON
        "off" -> AutoSendState.OFF
        else -> AutoSendState.UNSET
    }

    /** What to store for [state]; null (UNSET) removes the value. */
    fun encode(state: AutoSendState): String? = when (state) {
        AutoSendState.ON -> "on"
        AutoSendState.OFF -> "off"
        AutoSendState.UNSET -> null
    }

    // ── The words, the same on every platform ──
    const val DIALOG_TITLE = "Add your score to the public rankings?"
    const val DIALOG_BODY = "Your phone's model, its scores and the test numbers are added to the public rankings, " +
        "so you can see how it compares. No name, account or personal data is sent. " +
        "Later runs are added automatically. You can change this any time in My phone."
    const val DIALOG_ADD = "Add it"
    const val DIALOG_NOT_NOW = "Not now"
    const val SETTING_LABEL = "Add my results to the rankings automatically"
    const val SETTING_HELP = "Your phone's model and scores. No name or account."
}
