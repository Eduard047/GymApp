package com.example.gymapp.wear.health

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.os.SystemClock
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.wear.ongoing.OngoingActivity
import androidx.wear.ongoing.Status
import com.example.gymapp.wear.MainActivity
import com.example.gymapp.wear.R
import com.example.gymapp.wear.ui.WorkoutClock

/**
 * Keeps the process alive as a `health` foreground service while an exercise is being tracked,
 * so Health Services keeps delivering heart rate when the screen is off or the app is
 * backgrounded. It does no work itself; [WearExerciseTracker] owns the ExerciseClient.
 */
class WearExerciseService : Service() {
    private var inForeground = false

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val manager = getSystemService(NotificationManager::class.java)
        manager?.createNotificationChannel(
            NotificationChannel(
                CHANNEL_ID,
                getString(R.string.notification_workout_channel),
                NotificationManager.IMPORTANCE_LOW
            )
        )
        val openApp = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        val notification = workoutNotification(openApp, intent?.workoutClock())
        try {
            // ServiceCompat passes the health type only where the platform knows it (API 34+).
            ServiceCompat.startForeground(
                this,
                NOTIFICATION_ID,
                notification,
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_HEALTH
                } else {
                    0
                }
            )
            inForeground = true
        } catch (_: RuntimeException) {
            // Missing permission or a background start: tracking still works while the app is in
            // front, so give up the keep-alive instead of crashing the workout. Safe because the
            // service is started with startService(), which carries no startForeground() promise.
            // A refused refresh of the notification leaves the running keep-alive alone.
            if (!inForeground) stopSelf()
        }
        return START_NOT_STICKY
    }

    /** The notification and, on the watch face and in the launcher, the ongoing workout. */
    private fun workoutNotification(openApp: PendingIntent, clock: WorkoutClock?): Notification {
        val paused = clock?.isPaused == true
        val builder = NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_launcher_monochrome)
            .setContentTitle(getString(R.string.notification_workout_title))
            .setContentText(getString(if (paused) R.string.paused else R.string.notification_workout_text))
            .setCategory(NotificationCompat.CATEGORY_WORKOUT)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setContentIntent(openApp)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
        val ongoing = OngoingActivity.Builder(applicationContext, NOTIFICATION_ID, builder)
            .setStaticIcon(R.drawable.ic_launcher_monochrome)
            .setTouchIntent(openApp)
            .setCategory(NotificationCompat.CATEGORY_WORKOUT)
        if (clock != null) {
            val times = clock.stopwatch(System.currentTimeMillis(), SystemClock.elapsedRealtime())
            val pausedAt = times.pausedAtMs
            ongoing.setStatus(
                Status.Builder()
                    .addTemplate(if (paused) "${getString(R.string.paused)} · #time#" else "#time#")
                    .addPart(
                        "time",
                        if (pausedAt == null) {
                            Status.StopwatchPart(times.timeZeroMs)
                        } else {
                            Status.StopwatchPart(times.timeZeroMs, pausedAt)
                        }
                    )
                    .build()
            )
        }
        ongoing.build().apply(applicationContext)
        return builder.build()
    }

    companion object {
        private const val CHANNEL_ID = "workout"
        private const val NOTIFICATION_ID = 1001
        private const val EXTRA_STARTED_AT = "startedAt"
        private const val EXTRA_PAUSED_TOTAL = "pausedTotalMs"
        private const val EXTRA_PAUSED_AT = "pausedAtMs"

        fun start(context: Context, clock: WorkoutClock?) {
            // Deliberately not startForegroundService(): if startForeground() is then refused
            // (permission revoked, type not allowed) the system would crash the app for the
            // broken promise. The tracker starts while the app is visible, where a plain start
            // is allowed and may still be promoted to the foreground.
            val intent = Intent(context, WearExerciseService::class.java)
            if (clock != null) {
                intent.putExtra(EXTRA_STARTED_AT, clock.startedAt)
                    .putExtra(EXTRA_PAUSED_TOTAL, clock.pausedTotalMs)
                clock.pausedAtMs?.let { intent.putExtra(EXTRA_PAUSED_AT, it) }
            }
            runCatching { context.startService(intent) }
        }

        private fun Intent.workoutClock(): WorkoutClock? {
            if (!hasExtra(EXTRA_STARTED_AT)) return null
            return WorkoutClock(
                startedAt = getLongExtra(EXTRA_STARTED_AT, 0L),
                pausedTotalMs = getLongExtra(EXTRA_PAUSED_TOTAL, 0L),
                pausedAtMs = if (hasExtra(EXTRA_PAUSED_AT)) getLongExtra(EXTRA_PAUSED_AT, 0L) else null
            )
        }

        fun stop(context: Context) {
            runCatching { context.stopService(Intent(context, WearExerciseService::class.java)) }
        }
    }
}
