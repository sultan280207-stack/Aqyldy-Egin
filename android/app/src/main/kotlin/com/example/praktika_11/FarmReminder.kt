package com.example.praktika_11

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class FarmReminder : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val date = intent.getStringExtra("date")
        if (date == null) {
            schedule(context)
            return
        }
        val titles = tasks(context)[date].orEmpty()
        val kazakh = FarmDatabase(context).use { db ->
            runCatching { JSONObject(db.read("settings") ?: "{}").optBoolean("kk") }.getOrDefault(false)
        }
        val label = if (kazakh) "Жоспарланған жұмыстар" else "Запланированные работы"
        if (titles.isNotEmpty() && post(context, "$label: ${titles.joinToString(", ")}")) {
            context.getSharedPreferences("aqyldy", Context.MODE_PRIVATE)
                .edit().putString("reminder_date", date).apply()
        }
        schedule(context, after = date)
    }

    companion object {
        private const val CHANNEL = "farm_alerts"

        private fun tasks(context: Context): Map<String, List<String>> {
            val raw = FarmDatabase(context).use { it.read("farm") }
                ?: context.getSharedPreferences("aqyldy", Context.MODE_PRIVATE).getString("farm", null)
                ?: return emptyMap()
            val rows = runCatching { JSONObject(raw).optJSONArray("jobs") }.getOrNull() ?: return emptyMap()
            return (0 until rows.length()).mapNotNull { rows.optJSONObject(it) }
                .filter { it.optString("done") != "1" }
                .groupBy({ it.optString("date") }, { it.optString("Название") })
        }

        fun schedule(context: Context, after: String? = null) {
            val formatter = SimpleDateFormat("yyyy-MM-dd HH:mm", Locale.US).apply { isLenient = false }
            val today = formatter.format(Date()).substringBefore(' ')
            val lastDelivered = context.getSharedPreferences("aqyldy", Context.MODE_PRIVATE)
                .getString("reminder_date", null)
            val next = tasks(context).keys
                .filter { it >= today && it != lastDelivered && (after == null || it > after) }
                .sorted()
                .firstNotNullOfOrNull { date ->
                    runCatching { formatter.parse("$date 08:00")?.let { date to it.time } }.getOrNull()
                }
            val alarm = context.getSystemService(AlarmManager::class.java)
            val intent = Intent(context, FarmReminder::class.java).apply {
                if (next != null) putExtra("date", next.first)
            }
            val pending = PendingIntent.getBroadcast(
                context, 703, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            alarm.cancel(pending)
            if (next != null) {
                val time = maxOf(next.second, System.currentTimeMillis() + 1000)
                alarm.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, time, pending)
            }
        }

        fun enabled(context: Context): Boolean {
            val manager = context.getSystemService(NotificationManager::class.java)
            if (!manager.areNotificationsEnabled()) return false
            if (Build.VERSION.SDK_INT < 26) return true
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL, "Срочные сообщения хозяйства", NotificationManager.IMPORTANCE_HIGH)
            )
            return manager.getNotificationChannel(CHANNEL).importance != NotificationManager.IMPORTANCE_NONE
        }

        @Suppress("DEPRECATION")
        fun post(context: Context, message: String): Boolean {
            if (!enabled(context)) return false
            val builder = if (Build.VERSION.SDK_INT >= 26) {
                Notification.Builder(context, CHANNEL)
            } else {
                Notification.Builder(context).setPriority(Notification.PRIORITY_HIGH)
            }
            val open = PendingIntent.getActivity(
                context, 704, Intent(context, MainActivity::class.java),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            context.getSystemService(NotificationManager::class.java).notify(
                System.currentTimeMillis().toInt(),
                builder.setSmallIcon(android.R.drawable.ic_dialog_alert)
                    .setContentTitle("Ақылды Егін")
                    .setContentText(message)
                    .setStyle(Notification.BigTextStyle().bigText(message))
                    .setContentIntent(open)
                    .setAutoCancel(true)
                    .build()
            )
            return true
        }
    }
}
