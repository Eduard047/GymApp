package com.example.gymapp.util

import android.content.pm.PackageManager
import java.time.DayOfWeek
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZonedDateTime
import java.time.format.TextStyle
import java.util.Locale

/*
 * Pure workout reminder rules, pinned by shared/workout-reminders-v1.json. Weekdays are ISO 8601
 * numbers (1 = Monday, 7 = Sunday).
 */

internal const val WORKOUT_REMINDER_HORIZON_DAYS = 28L
internal const val WORKOUT_REMINDER_DEFAULT_HOUR = 18
internal const val WORKOUT_REMINDER_DEFAULT_MINUTE = 0

/** An alarm arriving later than this (for example after the phone was off) is skipped. */
internal val WORKOUT_REMINDER_LATE_LIMIT: Duration = Duration.ofHours(3)

data class WorkoutReminderSettings(
    val enabled: Boolean,
    val weekdays: Set<Int>,
    val hour: Int,
    val minute: Int,
    /** When the user last had the app open; the 28-day horizon counts from here. */
    val refreshedAtMillis: Long
)

internal fun defaultWorkoutReminderWeekdays(workoutsPerWeek: Int): Set<Int> =
    when (workoutsPerWeek.coerceIn(1, 7)) {
        1 -> setOf(1)
        2 -> setOf(1, 4)
        3 -> setOf(1, 3, 5)
        4 -> setOf(1, 2, 4, 5)
        5 -> setOf(1, 2, 3, 4, 5)
        6 -> setOf(1, 2, 3, 4, 5, 6)
        else -> setOf(1, 2, 3, 4, 5, 6, 7)
    }

/** Weekdays of the upcoming, not yet trained slots of an active program; empty when there is none. */
internal fun programWorkoutReminderWeekdays(
    program: TrainingProgram?,
    now: Instant,
    zone: ZoneId
): Set<Int> {
    if (program == null || program.status != "active") return emptySet()
    val today = now.atZone(zone).toLocalDate()
    return program.slots.asSequence()
        .filter { it.sessionId == null }
        .map { Instant.ofEpochMilli(it.date).atZone(zone).toLocalDate() }
        .filter { !it.isBefore(today) }
        .map { it.dayOfWeek.value }
        .toSortedSet()
}

/** Settings for the first time the reminder is switched on. */
internal fun initialWorkoutReminderSettings(
    program: TrainingProgram?,
    workoutsPerWeek: Int,
    now: Instant,
    zone: ZoneId
): WorkoutReminderSettings = WorkoutReminderSettings(
    enabled = true,
    weekdays = programWorkoutReminderWeekdays(program, now, zone)
        .ifEmpty { defaultWorkoutReminderWeekdays(workoutsPerWeek) },
    hour = WORKOUT_REMINDER_DEFAULT_HOUR,
    minute = WORKOUT_REMINDER_DEFAULT_MINUTE,
    refreshedAtMillis = now.toEpochMilli()
)

/** Toggles [day]; the last selected day cannot be cleared. */
internal fun toggledWorkoutReminderWeekdays(weekdays: Set<Int>, day: Int): Set<Int> = when {
    day !in 1..7 -> weekdays
    day !in weekdays -> (weekdays + day).toSortedSet()
    weekdays.size > 1 -> weekdays - day
    else -> weekdays
}

/** The seven weekdays starting with [first], the locale's first day of the week. */
internal fun orderedWeekdays(first: DayOfWeek): List<DayOfWeek> = (0L..6L).map(first::plus)

/** The wall-clock reminder time on [date]; a time skipped by a clock change moves forward. */
internal fun workoutReminderInstant(date: LocalDate, hour: Int, minute: Int, zone: ZoneId): Instant =
    date.atTime(hour, minute).atZone(zone).toInstant()

/** First date without reminders. A clock set back never stretches the horizon. */
internal fun workoutReminderHorizonEnd(refreshedAt: Instant, now: Instant, zone: ZoneId): LocalDate =
    minOf(refreshedAt.atZone(zone).toLocalDate(), now.atZone(zone).toLocalDate())
        .plusDays(WORKOUT_REMINDER_HORIZON_DAYS)

internal fun workoutReminderTimes(
    now: Instant,
    zone: ZoneId,
    weekdays: Set<Int>,
    hour: Int,
    minute: Int,
    trainedToday: Boolean,
    refreshedAt: Instant = now
): List<ZonedDateTime> {
    if (weekdays.isEmpty()) return emptyList()
    val today = now.atZone(zone).toLocalDate()
    val end = workoutReminderHorizonEnd(refreshedAt, now, zone)
    return generateSequence(today) { it.plusDays(1) }
        .takeWhile { it.isBefore(end) }
        .filter { it.dayOfWeek.value in weekdays && !(trainedToday && it == today) }
        .map { workoutReminderInstant(it, hour, minute, zone) }
        .filter { it.isAfter(now) }
        .map { it.atZone(zone) }
        .toList()
}

/**
 * The component state to write for the boot and clock-change receiver, or null when it already
 * matches. The manifest default is disabled.
 */
internal fun workoutReminderReceiverStateChange(remindersOn: Boolean, current: Int): Int? = when {
    remindersOn -> PackageManager.COMPONENT_ENABLED_STATE_ENABLED
        .takeIf { current != PackageManager.COMPONENT_ENABLED_STATE_ENABLED }
    current == PackageManager.COMPONENT_ENABLED_STATE_ENABLED ->
        PackageManager.COMPONENT_ENABLED_STATE_DEFAULT
    else -> null
}

/** True only for the alarm that is currently set; a second or outdated broadcast does nothing. */
internal fun workoutReminderAlarmIsArmed(
    armed: ArmedWorkoutReminder?,
    alarmOwner: String?,
    plannedMillis: Long
): Boolean = armed != null && armed.ownerKey == alarmOwner && armed.plannedMillis == plannedMillis

/** Short weekday name for a button, starting with a capital as on iPhone ("Пн", not "пн"). */
internal fun workoutReminderDayLabel(day: DayOfWeek, locale: Locale): String =
    day.getDisplayName(TextStyle.SHORT_STANDALONE, locale)
        .replaceFirstChar { it.titlecase(locale) }

internal enum class WorkoutReminderSkip {
    OwnerNotActive,
    Disabled,
    TooEarly,
    TooLate,
    NotScheduled,
    BeyondHorizon,
    TrainedToday,
    WorkoutInProgress,
    NoPermission
}

/** Fire-time recheck of an alarm planned for [planned]; null means the notification is posted. */
internal fun workoutReminderSkip(
    now: Instant,
    zone: ZoneId,
    planned: Instant,
    alarmOwner: String?,
    activeOwner: String?,
    settings: WorkoutReminderSettings?,
    trainedToday: Boolean,
    workoutInProgress: Boolean,
    canPost: Boolean
): WorkoutReminderSkip? {
    if (alarmOwner == null || alarmOwner != activeOwner) return WorkoutReminderSkip.OwnerNotActive
    if (settings == null || !settings.enabled) return WorkoutReminderSkip.Disabled
    if (now.isBefore(planned)) return WorkoutReminderSkip.TooEarly
    val plannedDate = planned.atZone(zone).toLocalDate()
    // "Workout day" shown on the following day would be wrong, however small the delay.
    if (Duration.between(planned, now) > WORKOUT_REMINDER_LATE_LIMIT ||
        now.atZone(zone).toLocalDate() != plannedDate
    ) return WorkoutReminderSkip.TooLate
    if (plannedDate.dayOfWeek.value !in settings.weekdays ||
        workoutReminderInstant(plannedDate, settings.hour, settings.minute, zone) != planned
    ) return WorkoutReminderSkip.NotScheduled
    val refreshedAt = Instant.ofEpochMilli(settings.refreshedAtMillis)
    if (!plannedDate.isBefore(workoutReminderHorizonEnd(refreshedAt, now, zone))) {
        return WorkoutReminderSkip.BeyondHorizon
    }
    if (trainedToday) return WorkoutReminderSkip.TrainedToday
    if (workoutInProgress) return WorkoutReminderSkip.WorkoutInProgress
    if (!canPost) return WorkoutReminderSkip.NoPermission
    return null
}
