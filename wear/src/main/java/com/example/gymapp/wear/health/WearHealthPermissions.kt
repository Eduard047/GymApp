package com.example.gymapp.wear.health

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.content.ContextCompat

/** Runtime permissions for heart rate (and calories) during a workout. */
object WearHealthPermissions {
    const val READ_HEART_RATE = "android.permission.health.READ_HEART_RATE"

    /** API 33+; spelled out because minSdk is older. */
    const val POST_NOTIFICATIONS = "android.permission.POST_NOTIFICATIONS"

    /** Wear OS 6 (API 36) replaced BODY_SENSORS with the granular health permission. */
    fun heartRatePermission(sdk: Int = Build.VERSION.SDK_INT): String =
        if (sdk >= 36) READ_HEART_RATE else Manifest.permission.BODY_SENSORS

    fun hasHeartRate(context: Context): Boolean =
        isGranted(context, heartRatePermission()) ||
            // A device that still honours the legacy permission is fine as well.
            isGranted(context, Manifest.permission.BODY_SENSORS)

    fun hasActivityRecognition(context: Context): Boolean =
        isGranted(context, Manifest.permission.ACTIVITY_RECOGNITION)

    /** Heart rate and calorie permissions not granted yet; says nothing about notifications. */
    fun missing(context: Context): List<String> = buildList {
        if (!hasHeartRate(context)) add(heartRatePermission())
        if (!hasActivityRecognition(context)) add(Manifest.permission.ACTIVITY_RECOGNITION)
    }

    fun hasNotifications(context: Context, sdk: Int = Build.VERSION.SDK_INT): Boolean =
        sdk < Build.VERSION_CODES.TIRAMISU || isGranted(context, POST_NOTIFICATIONS)

    /**
     * The single request made at workout start: what tracking is missing, plus the notification
     * permission that makes the ongoing workout visible. The latter is asked for only once, so
     * a refusal is not repeated at every workout.
     */
    fun startRequest(
        healthMissing: List<String>,
        notificationsGranted: Boolean,
        notificationsAsked: Boolean,
        sdk: Int = Build.VERSION.SDK_INT
    ): List<String> =
        if (sdk >= Build.VERSION_CODES.TIRAMISU && !notificationsGranted && !notificationsAsked) {
            healthMissing + POST_NOTIFICATIONS
        } else {
            healthMissing
        }

    private fun isGranted(context: Context, permission: String): Boolean =
        ContextCompat.checkSelfPermission(context, permission) == PackageManager.PERMISSION_GRANTED
}
