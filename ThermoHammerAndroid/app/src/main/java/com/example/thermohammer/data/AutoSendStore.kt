package com.example.thermohammer.data

import android.content.Context

/**
 * The My phone switch for sending runs by themselves, in the app's preferences. No value reads as [AutoSendState.ON]; the
 * switch always writes an explicit one. This file is part of cloud backup and device transfer, so an "off" survives a restore.
 */
class AutoSendStore(context: Context) {
    private val prefs = context.applicationContext.getSharedPreferences("rankings", Context.MODE_PRIVATE)

    var state: AutoSendState
        get() = AutoSend.decode(prefs.getString(KEY, null))
        set(value) {
            prefs.edit().putString(KEY, AutoSend.encode(value)).apply()
        }

    private companion object {
        const val KEY = "auto_send"
    }
}
