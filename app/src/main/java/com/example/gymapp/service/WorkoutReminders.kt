package com.example.gymapp.service

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import com.example.gymapp.GymApplication
import com.example.gymapp.MainActivity
import com.example.gymapp.R
import com.example.gymapp.auth.AccountSession
import com.example.gymapp.gymApplication
import com.example.gymapp.util.ArmedWorkoutReminder
import com.example.gymapp.util.WorkoutReminderSettings
import com.example.gymapp.util.WorkoutReminderStore
import com.example.gymapp.util.trainingProfileAccountKey
import com.example.gymapp.util.withAppLanguage
import com.example.gymapp.util.workoutReminderAlarmIsArmed
import com.example.gymapp.util.workoutReminderReceiverStateChange
import com.example.gymapp.util.workoutReminderSkip
import com.example.gymapp.util.workoutReminderTimes
import java.time.Instant
import java.time.ZoneId
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.collect
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeout

/** Content-intent action of the workout reminder: open the app on Today. */
internal const val ACTION_OPEN_WORKOUT_REMINDER = "com.setforge.gymapp.action.OPEN_WORKOUT_REMINDER"
private const val ACTION_FIRE_WORKOUT_REMINDER = "com.setforge.gymapp.action.FIRE_WORKOUT_REMINDER"
private const val EXTRA_OWNER = "extra_reminder_owner"
private const val EXTRA_PLANNED_AT = "extra_reminder_planned_at"
private const val CHANNEL_ID = "workout_reminders"
private const val NOTIFICATION_ID = 4030
private const val REQUEST_ALARM = 4031
private const val REQUEST_OPEN = 4032
private const val REQUEST_ALARM_DOZE = 4033
/** The shortest window Android honours for an inexact alarm. */
private const val ALARM_WINDOW_MILLIS = 10 * 60 * 1000L
private const val RECEIVER_TIMEOUT_MILLIS = 8_000L
private const val TAG = "WorkoutReminders"

/**
 * Local workout reminders for the active owner: keeps the next occurrence armed with two inexact
 * alarms (a short window, and an allow-while-idle fallback for Doze) and rechecks everything when
 * the first one fires. Nothing leaves the device.
 */
internal class WorkoutReminderController(
    private val app: GymApplication,
    private val scope: CoroutineScope
) {
    val store = WorkoutReminderStore(app)
    private val mutex = Mutex()
    private val revision = MutableStateFlow(0L)

    @Volatile
    private var startedActivities = 0

    fun start() {
        scope.launch(Dispatchers.IO) {
            var previousOwner: String? = null
            app.cloudAuthManager.authState
                .map { it.session }
                .distinctUntilChanged()
                .collectLatest { session ->
                    val owner = trainingProfileAccountKey(session)
                    if (previousOwner != null && previousOwner != owner) cancelNotification(app)
                    previousOwner = owner
                    revision.collectLatest { follow(session, owner) }
                }
        }
    }

    /** The app came to the front: this is what extends the 28-day horizon. */
    fun onActivityStarted() {
        startedActivities += 1
        revision.update { it + 1 }
    }

    fun onActivityStopped() {
        startedActivities -= 1
    }

    fun settings(ownerKey: String): WorkoutReminderSettings? = store.read(ownerKey)

    /** A settings change made by the user. */
    fun save(ownerKey: String, settings: WorkoutReminderSettings): Boolean {
        val saved = store.write(
            ownerKey,
            settings.copy(refreshedAtMillis = System.currentTimeMillis())
        )
        if (saved) {
            // The pending alarm belongs to the previous choice.
            store.setArmed(null)
            revision.update { it + 1 }
        }
        return saved
    }

    private suspend fun follow(session: AccountSession?, ownerKey: String?) {
        try {
            refresh()
            // Workout data is only watched for owners who use reminders.
            if (session == null || ownerKey == null || store.read(ownerKey)?.enabled != true) return
            val repository = app.repositoryFor(session)
            combine(
                repository.observeActiveWorkout().map { it != null },
                repository.observeSessions().map { sessions -> sessions.map { it.session.date } }
            ) { active, dates -> active to dates }
                .distinctUntilChanged()
                .collect { (active, _) ->
                    if (active) cancelNotification(app)
                    refresh()
                }
        } catch (cancellation: CancellationException) {
            throw cancellation
        } catch (error: Exception) {
            Log.e(TAG, "Workout reminder refresh failed", error)
        }
    }

    /** [alarmsWereCleared] is true after a reboot or app update, which drop pending alarms. */
    suspend fun refresh(alarmsWereCleared: Boolean = false) = withContext(Dispatchers.IO) {
        mutex.withLock { refreshLocked(alarmsWereCleared) }
    }

    /** The alarm fired for [alarmOwner]'s reminder planned at [plannedMillis]. */
    suspend fun deliver(alarmOwner: String?, plannedMillis: Long) = withContext(Dispatchers.IO) {
        mutex.withLock {
            // The other alarm of this occurrence, or one that was replaced meanwhile.
            if (!workoutReminderAlarmIsArmed(store.armed(), alarmOwner, plannedMillis)) {
                return@withLock
            }
            // Disarmed before posting, so nothing can post this occurrence a second time.
            cancelAlarm()
            try {
                postIfStillDue(alarmOwner, plannedMillis)
            } finally {
                refreshLocked(alarmsWereCleared = false)
            }
        }
    }

    private suspend fun postIfStillDue(alarmOwner: String?, plannedMillis: Long) {
        val session = app.cloudAuthManager.authState.value.session
        val owner = trainingProfileAccountKey(session)
        val settings = owner?.let(store::read)
        val now = Instant.now()
        val zone = ZoneId.systemDefault()
        var trained = false
        var inProgress = false
        if (session != null && owner == alarmOwner && settings?.enabled == true) {
            inProgress = app.repositoryFor(session).getActiveWorkoutSnapshot() != null
            trained = trainedToday(session, now, zone)
        }
        val skip = workoutReminderSkip(
            now = now,
            zone = zone,
            planned = Instant.ofEpochMilli(plannedMillis),
            alarmOwner = alarmOwner,
            activeOwner = owner,
            settings = settings,
            trainedToday = trained,
            workoutInProgress = inProgress,
            canPost = workoutRemindersCanPost(app)
        )
        if (skip == null) post(app)
    }

    private suspend fun refreshLocked(alarmsWereCleared: Boolean) {
        val session = app.cloudAuthManager.authState.value.session
        val owner = trainingProfileAccountKey(session)
        var settings = owner?.let(store::read)
        if (session == null || owner == null || settings == null || !settings.enabled) {
            setRescheduleReceiverEnabled(false)
            cancelAlarm()
            cancelNotification(app)
            return
        }
        setRescheduleReceiverEnabled(true)
        val now = Instant.now()
        val zone = ZoneId.systemDefault()
        if (startedActivities > 0) {
            settings = store.markRefreshed(owner, now.toEpochMilli()) ?: return
        }
        ensureChannel(app.withAppLanguage())
        val trained = try {
            trainedToday(session, now, zone)
        } catch (cancellation: CancellationException) {
            throw cancellation
        } catch (_: Exception) {
            false // Checked again when the alarm fires.
        }
        // In the background a due alarm the system has not delivered yet must not be replaced by
        // the next one. With the app open the user needs no reminder, so the next one is set.
        val due = store.armed()?.takeIf {
            startedActivities == 0 && it.ownerKey == owner && workoutReminderSkip(
                now, zone, Instant.ofEpochMilli(it.plannedMillis), owner, owner, settings,
                trained, workoutInProgress = false, canPost = true
            ) == null
        }
        if (due != null) {
            if (alarmsWereCleared) setAlarm(owner, due.plannedMillis)
            return
        }
        val next = workoutReminderTimes(
            now = now,
            zone = zone,
            weekdays = settings.weekdays,
            hour = settings.hour,
            minute = settings.minute,
            trainedToday = trained,
            refreshedAt = Instant.ofEpochMilli(settings.refreshedAtMillis)
        ).firstOrNull()
        if (next == null) cancelAlarm() else setAlarm(owner, next.toInstant().toEpochMilli())
    }

    private suspend fun trainedToday(session: AccountSession, now: Instant, zone: ZoneId): Boolean {
        val today = now.atZone(zone).toLocalDate()
        val start = today.atStartOfDay(zone).toInstant().toEpochMilli()
        val end = today.plusDays(1).atStartOfDay(zone).toInstant().toEpochMilli() - 1
        return app.repositoryFor(session).observeSessions(start, end).first().isNotEmpty()
    }

    /** Only an owner with reminders on has the app started by a reboot or clock change. */
    private fun setRescheduleReceiverEnabled(remindersOn: Boolean) {
        try {
            val receiver = ComponentName(app, WorkoutReminderRescheduleReceiver::class.java)
            val manager = app.packageManager
            val state = workoutReminderReceiverStateChange(
                remindersOn,
                manager.getComponentEnabledSetting(receiver)
            ) ?: return
            manager.setComponentEnabledSetting(receiver, state, PackageManager.DONT_KILL_APP)
        } catch (error: Exception) {
            Log.w(TAG, "Workout reminder receiver state not changed", error)
        }
    }

    private fun setAlarm(ownerKey: String, plannedMillis: Long) {
        val alarmManager = app.getSystemService(AlarmManager::class.java) ?: return
        val intent = alarmBroadcast()
            .putExtra(EXTRA_OWNER, ownerKey)
            .putExtra(EXTRA_PLANNED_AT, plannedMillis)
        val windowed = alarmIntent(REQUEST_ALARM, intent, PendingIntent.FLAG_UPDATE_CURRENT)
            ?: return
        val idle = alarmIntent(REQUEST_ALARM_DOZE, intent, PendingIntent.FLAG_UPDATE_CURRENT)
            ?: return
        store.setArmed(ArmedWorkoutReminder(ownerKey, plannedMillis))
        // Normally on time; in Doze the window is deferred and the fallback gets through.
        alarmManager.setWindow(
            AlarmManager.RTC_WAKEUP,
            plannedMillis,
            ALARM_WINDOW_MILLIS,
            windowed
        )
        alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, plannedMillis, idle)
    }

    private fun cancelAlarm() {
        store.setArmed(null)
        listOf(REQUEST_ALARM, REQUEST_ALARM_DOZE).forEach { requestCode ->
            val pendingIntent =
                alarmIntent(requestCode, alarmBroadcast(), PendingIntent.FLAG_NO_CREATE)
                    ?: return@forEach
            app.getSystemService(AlarmManager::class.java)?.cancel(pendingIntent)
            pendingIntent.cancel()
        }
    }

    private fun alarmBroadcast(): Intent =
        Intent(app, WorkoutReminderAlarmReceiver::class.java).setAction(ACTION_FIRE_WORKOUT_REMINDER)

    private fun alarmIntent(requestCode: Int, intent: Intent, flags: Int): PendingIntent? =
        PendingIntent.getBroadcast(app, requestCode, intent, flags or PendingIntent.FLAG_IMMUTABLE)
}

/** Permission, app-wide notification switch and the reminder channel all allow posting. */
internal fun workoutRemindersCanPost(context: Context): Boolean {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
        ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) !=
        PackageManager.PERMISSION_GRANTED
    ) return false
    if (!NotificationManagerCompat.from(context).areNotificationsEnabled()) return false
    return Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
        context.getSystemService(NotificationManager::class.java)
            ?.getNotificationChannel(CHANNEL_ID)
            ?.importance != NotificationManager.IMPORTANCE_NONE
}

private fun ensureChannel(localized: Context) {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
    // Re-creating an existing channel only updates its name, so it follows the app language.
    localized.getSystemService(NotificationManager::class.java)?.createNotificationChannel(
        NotificationChannel(
            CHANNEL_ID,
            localized.getString(R.string.workout_reminders_title),
            NotificationManager.IMPORTANCE_DEFAULT
        )
    )
}

private fun post(context: Context) {
    val localized = context.withAppLanguage()
    ensureChannel(localized)
    val openApp = PendingIntent.getActivity(
        context,
        REQUEST_OPEN,
        Intent(context, MainActivity::class.java).apply {
            action = ACTION_OPEN_WORKOUT_REMINDER
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        },
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    )
    val notification = NotificationCompat.Builder(localized, CHANNEL_ID)
        .setSmallIcon(R.drawable.ic_stat_gymapp)
        .setContentTitle(localized.getString(R.string.workout_reminder_notification_title))
        .setContentText(localized.getString(R.string.workout_reminder_notification_body))
        .setStyle(
            NotificationCompat.BigTextStyle()
                .bigText(localized.getString(R.string.workout_reminder_notification_body))
        )
        .setCategory(NotificationCompat.CATEGORY_REMINDER)
        .setContentIntent(openApp)
        .setAutoCancel(true)
        .build()
    try {
        NotificationManagerCompat.from(context).notify(NOTIFICATION_ID, notification)
    } catch (_: SecurityException) {
        // Notifications were turned off between the check and the post.
    }
}

private fun cancelNotification(context: Context) {
    NotificationManagerCompat.from(context).cancel(NOTIFICATION_ID)
}

private fun BroadcastReceiver.runBounded(block: suspend () -> Unit) {
    val pending = goAsync()
    CoroutineScope(SupervisorJob() + Dispatchers.Default).launch {
        try {
            withTimeout(RECEIVER_TIMEOUT_MILLIS) { block() }
        } catch (error: Exception) {
            // The next app launch schedules again.
            Log.w(TAG, "Workout reminder broadcast failed", error)
        } finally {
            pending.finish()
        }
    }
}

class WorkoutReminderAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != ACTION_FIRE_WORKOUT_REMINDER) return
        val controller = context.gymApplication.workoutReminders
        val owner = intent.getStringExtra(EXTRA_OWNER)
        val plannedAt = intent.getLongExtra(EXTRA_PLANNED_AT, -1L)
        runBounded { controller.deliver(owner, plannedAt) }
    }
}

/** Reboot and app update drop alarms; a time or zone change moves them. */
class WorkoutReminderRescheduleReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val alarmsWereCleared = when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED -> true
            Intent.ACTION_TIMEZONE_CHANGED, Intent.ACTION_TIME_CHANGED -> false
            else -> return
        }
        val controller = context.gymApplication.workoutReminders
        runBounded { controller.refresh(alarmsWereCleared) }
    }
}
