package com.example.thermohammer.data

import android.content.Context

/** The user's answer about sending runs by themselves, in the app's preferences. No answer yet reads as [AutoSendState.UNSET]. */
class AutoSendStore(context: Context) {
    private val prefs = context.applicationContext.getSharedPreferences("rankings", Context.MODE_PRIVATE)

    var state: AutoSendState
        get() = AutoSend.decode(prefs.getString(KEY, null))
        set(value) {
            val raw = AutoSend.encode(value)
            prefs.edit().apply { if (raw == null) remove(KEY) else putString(KEY, raw) }.apply()
        }

    private companion object {
        const val KEY = "auto_send"
    }
}
