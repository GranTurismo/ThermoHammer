package com.example.thermohammer

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import com.example.thermohammer.data.BenchmarkHistoryStore
import com.example.thermohammer.data.BenchmarkRecord
import com.example.thermohammer.data.BenchmarkUpdateImpact
import com.example.thermohammer.data.UpdateNotice
import com.example.thermohammer.data.UpdateNoticeStore
import com.example.thermohammer.telemetry.AppTelemetry

/**
 * A system update always ends in a reboot: on boot, if the phone now runs an OS its benchmark runs haven't seen
 * ([UpdateNotice.decide]), one notification invites a new run. Its tap opens the app, where the UPDATE DETECTED card
 * waits. Without the notification permission (asked on the result screen) it does nothing.
 */
class UpdateNoticeReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_BOOT_COMPLETED) return
        val app = context.applicationContext
        val result = goAsync()
        // the history is a file: read it off the main thread, and let the broadcast finish only when done
        Thread {
            try {
                notifyIfUpdated(app)
            } catch (e: Exception) {
                Log.w(TAG, "update notice skipped: $e")
            } finally {
                result.finish()
            }
        }.start()
    }

    companion object {
        private const val TAG = "UpdateNotice"
        private const val NOTIFICATION_ID = 4101

        /** Posts the notice when [UpdateNotice.decide] says so and notifications are allowed; true when posted. */
        fun notifyIfUpdated(context: Context): Boolean {
            if (!canNotify(context)) return false
            val history = BenchmarkHistoryStore(context)
            val store = UpdateNoticeStore(context)
            val prompt = UpdateNotice.decide(history.current(), BenchmarkRecord.thisDeviceModel(), Build.VERSION.RELEASE,
                Build.ID.ifBlank { null }, store.lastNotifiedKey, history.dismissedKeys()) ?: return false
            post(context, prompt)
            store.lastNotifiedKey = prompt.key
            // the app's own process may have started just for this broadcast: telemetry isn't set up yet
            AppTelemetry.init(context, BenchmarkRecord.thisDeviceModel(),
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) Build.SOC_MODEL else "")
            AppTelemetry.logUpdateNotified()
            return true
        }

        /** Android 13+ needs POST_NOTIFICATIONS; any version, the user may have turned the app's notifications off. */
        fun canNotify(context: Context): Boolean =
            (Build.VERSION.SDK_INT < 33 ||
                ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED) &&
                NotificationManagerCompat.from(context).areNotificationsEnabled()

        @android.annotation.SuppressLint("MissingPermission")   // canNotify checked it
        private fun post(context: Context, prompt: BenchmarkUpdateImpact.Insight.Prompt) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.getSystemService(NotificationManager::class.java)?.createNotificationChannel(
                    NotificationChannel(UpdateNotice.CHANNEL_ID, UpdateNotice.CHANNEL_NAME, NotificationManager.IMPORTANCE_DEFAULT))
            }
            val open = PendingIntent.getActivity(context, 0,
                Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            val n = NotificationCompat.Builder(context, UpdateNotice.CHANNEL_ID)
                .setSmallIcon(R.drawable.ic_stat_thermohammer)
                .setContentTitle(UpdateNotice.TITLE)
                .setContentText(UpdateNotice.TEXT)
                .setStyle(NotificationCompat.BigTextStyle().bigText(UpdateNotice.bigText(prompt)))
                .setContentIntent(open)
                .setAutoCancel(true)
                .build()
            NotificationManagerCompat.from(context).notify(NOTIFICATION_ID, n)
        }
    }
}
