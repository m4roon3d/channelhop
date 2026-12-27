package io.github.m4roon3d.channelhop

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import org.json.JSONObject

/**
 * Show reminders from the guide: an alarm a few minutes before a show starts posts a notification,
 * and tapping it opens the show's channel. The reminders are kept here too, so a restart of the phone
 * sets their alarms again.
 */
object Reminders {
    private const val CHANNEL = "io.github.m4roon3d.channelhop.reminders"
    private const val STORE = "channelhop_reminders"
    private const val AHEAD = 3 * 60 * 1000L

    fun set(c: Context, key: Int, id: String, title: String, text: String, at: Long) {
        c.getSharedPreferences(STORE, Context.MODE_PRIVATE).edit()
            .putString(key.toString(), JSONObject().put("id", id).put("title", title).put("text", text).put("at", at).toString())
            .apply()
        arm(c, key, at)
    }

    fun clear(c: Context, key: Int) {
        c.getSharedPreferences(STORE, Context.MODE_PRIVATE).edit().remove(key.toString()).apply()
        c.getSystemService(AlarmManager::class.java)?.cancel(fire(c, key))
    }

    /** After a restart: every reminder still to come gets its alarm back. */
    fun rearm(c: Context) {
        val store = c.getSharedPreferences(STORE, Context.MODE_PRIVATE)
        val now = System.currentTimeMillis()
        for ((k, v) in store.all) {
            val j = try { JSONObject(v as String) } catch (e: Exception) { null }
            val at = j?.optLong("at") ?: 0L
            if (j == null || at < now - 10 * 60 * 1000L) store.edit().remove(k).apply() else arm(c, k.toInt(), at)
        }
    }

    private fun fire(c: Context, key: Int): PendingIntent = PendingIntent.getBroadcast(
        c, key, Intent(c, ReminderReceiver::class.java).setAction(ReminderReceiver.FIRE).putExtra("key", key),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    private fun arm(c: Context, key: Int, at: Long) {
        val am = c.getSystemService(AlarmManager::class.java) ?: return
        val due = maxOf(System.currentTimeMillis() + 1000, at - AHEAD)
        // Exact when the phone allows it, otherwise as close as Android lets an alarm come
        if (Build.VERSION.SDK_INT < 31 || am.canScheduleExactAlarms()) {
            am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, due, fire(c, key))
        } else {
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, due, fire(c, key))
        }
    }

    fun show(c: Context, key: Int) {
        val store = c.getSharedPreferences(STORE, Context.MODE_PRIVATE)
        val j = try { JSONObject(store.getString(key.toString(), null) ?: return) } catch (e: Exception) { return }
        store.edit().remove(key.toString()).apply()
        val nm = c.getSystemService(NotificationManager::class.java) ?: return
        if (Build.VERSION.SDK_INT >= 26 && nm.getNotificationChannel(CHANNEL) == null) {
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL, "Show reminders", NotificationManager.IMPORTANCE_HIGH).apply {
                    description = "Shows you asked to be reminded of, a few minutes before they start"
                }
            )
        }
        val open = PendingIntent.getActivity(
            c, key,
            Intent(Intent.ACTION_VIEW, Uri.parse("channelhop://watch/" + Uri.encode(j.getString("id"))), c, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        @Suppress("DEPRECATION")
        val b = if (Build.VERSION.SDK_INT >= 26) android.app.Notification.Builder(c, CHANNEL) else android.app.Notification.Builder(c)
        val n = b.setSmallIcon(R.drawable.ic_stat_channelhop)
            .setContentTitle(j.getString("title"))
            .setContentText(j.getString("text"))
            .setContentIntent(open)
            .setAutoCancel(true)
            .setCategory(android.app.Notification.CATEGORY_REMINDER)
            .build()
        try { nm.notify(key, n) } catch (e: SecurityException) {}
    }
}

class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent) {
        when (i.action) {
            FIRE -> Reminders.show(c, i.getIntExtra("key", 0))
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED -> Reminders.rearm(c)
        }
    }

    companion object {
        const val FIRE = "io.github.m4roon3d.channelhop.REMIND"
    }
}
