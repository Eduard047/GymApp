package com.example.gymapp.util

import android.content.Context

internal interface WorkoutReminderPersistence {
    fun read(key: String): String?
    fun write(key: String, value: String?): Boolean
}

/** The one alarm that is currently set: whose it is and when it was planned for. */
internal data class ArmedWorkoutReminder(val ownerKey: String, val plannedMillis: Long)

/**
 * Device-local reminder settings, one bounded record per account or local profile under the same
 * hashed owner key as the training profile. Not part of sync, backup or export. Anything that does
 * not decode exactly is treated as "off".
 */
internal class WorkoutReminderStore(private val persistence: WorkoutReminderPersistence) {
    constructor(context: Context) : this(object : WorkoutReminderPersistence {
        private val preferences = context.applicationContext
            .getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

        // The untyped snapshot: a damaged entry of another type must not throw.
        override fun read(key: String): String? = preferences.all[key] as? String

        override fun write(key: String, value: String?): Boolean =
            preferences.edit().putString(key, value).commit()
    })

    @Synchronized
    fun read(ownerKey: String): WorkoutReminderSettings? =
        if (ownerKey.matches(OWNER_KEY)) persistence.read(ownerKey)?.let(::decode) else null

    @Synchronized
    fun write(ownerKey: String, settings: WorkoutReminderSettings): Boolean {
        if (!ownerKey.matches(OWNER_KEY)) return false
        val encoded = encode(settings)
        if (decode(encoded) != settings) return false
        return persistence.write(ownerKey, encoded)
    }

    /** Moves the horizon start without recreating settings that were erased in the meantime. */
    @Synchronized
    fun markRefreshed(ownerKey: String, nowMillis: Long): WorkoutReminderSettings? {
        val updated = read(ownerKey)?.copy(refreshedAtMillis = nowMillis) ?: return null
        write(ownerKey, updated)
        return updated
    }

    @Synchronized
    fun armed(): ArmedWorkoutReminder? {
        val parts = persistence.read(KEY_ARMED)?.takeIf { it.length <= MAX_LENGTH }?.split(';')
            ?: return null
        if (parts.size != 2 || !parts[0].matches(OWNER_KEY)) return null
        return parts[1].toLongOrNull()?.takeIf { it > 0L }?.let { ArmedWorkoutReminder(parts[0], it) }
    }

    @Synchronized
    fun setArmed(armed: ArmedWorkoutReminder?) {
        persistence.write(KEY_ARMED, armed?.let { "${it.ownerKey};${it.plannedMillis}" })
    }

    /** Profile or account deletion: erases that owner's settings. */
    @Synchronized
    fun clear(databaseName: String): Boolean {
        val ownerKey = trainingProfileAccountKey(databaseName)
        if (armed()?.ownerKey == ownerKey) setArmed(null)
        return persistence.write(ownerKey, null) && persistence.read(ownerKey) == null
    }

    companion object {
        const val PREFS_NAME = "gym_workout_reminders"
        private const val KEY_ARMED = "armed"
        private const val MAX_LENGTH = 128
        private val OWNER_KEY = Regex("[0-9a-f]{64}")
        private val RECORD = Regex("v1;([01]);([1-7]{1,7});(\\d{1,2});(\\d{1,2});(\\d{1,18})")

        fun encode(settings: WorkoutReminderSettings): String = listOf(
            "v1",
            if (settings.enabled) "1" else "0",
            settings.weekdays.sorted().joinToString(""),
            settings.hour.toString(),
            settings.minute.toString(),
            settings.refreshedAtMillis.toString()
        ).joinToString(";")

        fun decode(raw: String): WorkoutReminderSettings? {
            if (raw.length > MAX_LENGTH) return null
            val values = RECORD.matchEntire(raw)?.groupValues ?: return null
            val days = values[2].map { it - '0' }
            // Strictly increasing: no repeated or reordered days.
            if (days.zipWithNext().any { (first, second) -> first >= second }) return null
            val hour = values[3].toInt()
            val minute = values[4].toInt()
            if (hour !in 0..23 || minute !in 0..59) return null
            return WorkoutReminderSettings(
                enabled = values[1] == "1",
                weekdays = days.toSet(),
                hour = hour,
                minute = minute,
                refreshedAtMillis = values[5].toLong()
            )
        }
    }
}
