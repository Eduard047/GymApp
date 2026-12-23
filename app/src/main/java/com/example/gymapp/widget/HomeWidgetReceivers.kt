package com.example.gymapp.widget

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.util.Log
import com.example.gymapp.gymApplication
import java.time.LocalDate
import java.time.ZoneId
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeout

internal const val ACTION_REDRAW_HOME_WIDGET = "com.setforge.gymapp.action.REDRAW_HOME_WIDGET"
private const val REQUEST_MIDNIGHT = 4040
private const val MIDNIGHT_WINDOW_MILLIS = 10 * 60 * 1000L
private const val RECEIVER_TIMEOUT_MILLIS = 8_000L

/** One inexact, non-waking alarm just after the next local midnight. */
internal fun scheduleMidnightRedraw(context: Context) {
    val zone = ZoneId.systemDefault()
    val midnight = LocalDate.now(zone).plusDays(1).atStartOfDay(zone).toInstant().toEpochMilli()
    val alarm = midnightIntent(context, PendingIntent.FLAG_UPDATE_CURRENT) ?: return
    context.getSystemService(AlarmManager::class.java)
        ?.setWindow(AlarmManager.RTC, midnight + 1_000L, MIDNIGHT_WINDOW_MILLIS, alarm)
}

internal fun cancelMidnightRedraw(context: Context) {
    val alarm = midnightIntent(context, PendingIntent.FLAG_NO_CREATE) ?: return
    context.getSystemService(AlarmManager::class.java)?.cancel(alarm)
    alarm.cancel()
}

private fun midnightIntent(context: Context, flags: Int): PendingIntent? =
    PendingIntent.getBroadcast(
        context,
        REQUEST_MIDNIGHT,
        Intent(context, HomeWidgetRedrawReceiver::class.java).setAction(ACTION_REDRAW_HOME_WIDGET),
        flags or PendingIntent.FLAG_IMMUTABLE
    )

private fun BroadcastReceiver.runBounded(block: suspend () -> Unit) {
    val pending = goAsync()
    CoroutineScope(SupervisorJob() + Dispatchers.IO).launch {
        try {
            withTimeout(RECEIVER_TIMEOUT_MILLIS) { block() }
        } catch (error: Exception) {
            // The next app launch writes and draws again.
            Log.w("HomeWidget", "Home widget broadcast failed", error)
        } finally {
            pending.finish()
        }
    }
}

/** The system also sends an update after a reboot and an app update, which re-arms the alarm. */
class HomeWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        val controller = context.gymApplication.homeWidget
        controller.invalidate()
        runBounded {
            controller.redraw()
            controller.refresh()
        }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle
    ) {
        val controller = context.gymApplication.homeWidget
        runBounded { controller.redraw() }
    }

    /** The last widget was removed: the alarm and the time receiver go with it. */
    override fun onDisabled(context: Context) {
        val controller = context.gymApplication.homeWidget
        controller.invalidate()
        runBounded { controller.redraw() }
    }
}

/** Midnight, a clock or time zone change, or a system language change: draw from the snapshot. */
class HomeWidgetRedrawReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            ACTION_REDRAW_HOME_WIDGET,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            Intent.ACTION_LOCALE_CHANGED -> Unit
            else -> return
        }
        val controller = context.gymApplication.homeWidget
        runBounded { controller.redraw() }
    }
}
