package com.example.gymapp.util

import android.content.pm.PackageManager
import java.io.File
import java.time.DayOfWeek
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.OffsetDateTime
import java.time.ZoneId
import java.util.Locale
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class WorkoutReminderTest {
    private val zone = ZoneId.of("Europe/Kyiv")
    private val vectors = JSONObject(sharedFile("workout-reminders-v1.json").readText())

    @Test
    fun `shared schedule vectors`() {
        assertEquals(WORKOUT_REMINDER_HORIZON_DAYS, vectors.getLong("horizonDays"))
        assertEquals(WORKOUT_REMINDER_DEFAULT_HOUR, vectors.getInt("defaultHour"))
        assertEquals(WORKOUT_REMINDER_DEFAULT_MINUTE, vectors.getInt("defaultMinute"))
        val cases = vectors.getJSONArray("cases")
        assertTrue(cases.length() > 0)
        for (index in 0 until cases.length()) {
            val case = cases.getJSONObject(index)
            val name = case.getString("name")
            val times = workoutReminderTimes(
                now = instant(case.getString("now")),
                zone = ZoneId.of(case.getString("zone")),
                weekdays = ints(case.getJSONArray("weekdays")).toSet(),
                hour = case.getInt("hour"),
                minute = case.getInt("minute"),
                trainedToday = case.getBoolean("trainedToday")
            ).map { it.toOffsetDateTime() }
            assertEquals(name, case.getInt("count"), times.size)
            val first = case.getJSONArray("first")
            assertEquals(
                name,
                (0 until first.length()).map { OffsetDateTime.parse(first.getString(it)) },
                times.take(first.length())
            )
            val last = if (case.isNull("last")) null else OffsetDateTime.parse(case.getString("last"))
            assertEquals(name, last, times.lastOrNull())
        }
    }

    @Test
    fun `default weekdays match the shared table`() {
        val table = vectors.getJSONObject("defaultWeekdaysByWorkoutsPerWeek")
        for (count in 1..7) {
            assertEquals(
                ints(table.getJSONArray(count.toString())).toSet(),
                defaultWorkoutReminderWeekdays(count)
            )
        }
    }

    @Test
    fun `an active program supplies the first weekdays and anything else falls back`() {
        val now = instant("2026-12-23T10:00:00+02:00")
        fun millis(date: String) = LocalDate.parse(date).atStartOfDay(zone).toInstant().toEpochMilli()
        val program = TrainingProgram(
            id = 1, createdAt = 1, days = 3, goal = "g", status = "active",
            slots = listOf(
                TrainingProgramSlot(1, millis("2026-12-21")),
                TrainingProgramSlot(2, millis("2026-12-24"), sessionId = 5),
                TrainingProgramSlot(3, millis("2026-12-26")),
                TrainingProgramSlot(4, millis("2026-12-29"))
            )
        )
        val initial = initialWorkoutReminderSettings(program, 3, now, zone)
        assertEquals(setOf(2, 6), initial.weekdays)
        assertTrue(initial.enabled)
        assertEquals(18, initial.hour)
        assertEquals(0, initial.minute)
        assertEquals(
            setOf(1, 3, 5),
            initialWorkoutReminderSettings(program.copy(status = "paused"), 3, now, zone).weekdays
        )
        assertEquals(setOf(1, 4), initialWorkoutReminderSettings(null, 2, now, zone).weekdays)
    }

    @Test
    fun `the last selected day cannot be cleared`() {
        assertEquals(setOf(1, 3), toggledWorkoutReminderWeekdays(setOf(3), 1))
        assertEquals(setOf(1), toggledWorkoutReminderWeekdays(setOf(1, 3), 3))
        assertEquals(setOf(3), toggledWorkoutReminderWeekdays(setOf(3), 3))
        assertEquals(setOf(3), toggledWorkoutReminderWeekdays(setOf(3), 8))
    }

    @Test
    fun `weekdays start at the given first day`() {
        assertEquals(DayOfWeek.SUNDAY, orderedWeekdays(DayOfWeek.SUNDAY).first())
        assertEquals(DayOfWeek.SATURDAY, orderedWeekdays(DayOfWeek.SUNDAY).last())
        assertEquals(DayOfWeek.entries.toSet(), orderedWeekdays(DayOfWeek.SATURDAY).toSet())
    }

    @Test
    fun `the horizon counts from the last refresh and cannot be stretched`() {
        val refreshed = instant("2026-12-23T10:00:00+02:00")
        fun times(now: String) = workoutReminderTimes(
            now = instant(now), zone = zone, weekdays = setOf(1, 2, 3, 4, 5, 6, 7),
            hour = 18, minute = 0, trainedToday = false, refreshedAt = refreshed
        )
        // Rescheduled ten days later (a reboot): the end does not move.
        val later = times("2027-01-02T10:00:00+02:00")
        assertEquals(LocalDate.parse("2027-01-19"), later.last().toLocalDate())
        assertEquals(18, later.size)
        assertTrue(times("2027-01-20T10:00:00+02:00").isEmpty())
        // A clock set back before the refresh keeps at most 28 days ahead.
        assertEquals(28, times("2026-12-01T10:00:00+02:00").size)
    }

    @Test
    fun `fire time posts only when every condition still holds`() {
        val planned = instant("2026-12-23T18:00:00+02:00")
        val owner = "a".repeat(64)
        val settings = WorkoutReminderSettings(
            enabled = true, weekdays = setOf(3), hour = 18, minute = 0,
            refreshedAtMillis = instant("2026-12-22T09:00:00+02:00").toEpochMilli()
        )
        fun skip(
            now: Instant = planned.plusSeconds(60),
            alarmOwner: String? = owner,
            activeOwner: String? = owner,
            current: WorkoutReminderSettings? = settings,
            trained: Boolean = false,
            inProgress: Boolean = false,
            canPost: Boolean = true,
            at: Instant = planned
        ) = workoutReminderSkip(
            now, zone, at, alarmOwner, activeOwner, current, trained, inProgress, canPost
        )

        assertNull(skip())
        assertNull(skip(now = planned))
        assertNull(skip(now = planned.plus(Duration.ofHours(3))))
        assertEquals(WorkoutReminderSkip.OwnerNotActive, skip(activeOwner = null))
        assertEquals(WorkoutReminderSkip.OwnerNotActive, skip(activeOwner = "b".repeat(64)))
        assertEquals(WorkoutReminderSkip.OwnerNotActive, skip(alarmOwner = null, activeOwner = null))
        assertEquals(WorkoutReminderSkip.Disabled, skip(current = null))
        assertEquals(WorkoutReminderSkip.Disabled, skip(current = settings.copy(enabled = false)))
        assertEquals(WorkoutReminderSkip.TooEarly, skip(now = planned.minusSeconds(120)))
        assertEquals(
            WorkoutReminderSkip.TooLate,
            skip(now = planned.plus(Duration.ofHours(3)).plusSeconds(1))
        )
        val lateEvening = instant("2026-12-23T23:00:00+02:00")
        assertEquals(
            WorkoutReminderSkip.TooLate,
            skip(
                now = lateEvening.plus(Duration.ofHours(2)),
                current = settings.copy(hour = 23),
                at = lateEvening
            )
        )
        assertEquals(WorkoutReminderSkip.NotScheduled, skip(current = settings.copy(weekdays = setOf(4))))
        assertEquals(WorkoutReminderSkip.NotScheduled, skip(current = settings.copy(minute = 30)))
        assertEquals(
            WorkoutReminderSkip.BeyondHorizon,
            skip(current = settings.copy(refreshedAtMillis = instant("2026-11-25T09:00:00+02:00").toEpochMilli()))
        )
        assertEquals(WorkoutReminderSkip.TrainedToday, skip(trained = true))
        assertEquals(WorkoutReminderSkip.WorkoutInProgress, skip(inProgress = true))
        assertEquals(WorkoutReminderSkip.NoPermission, skip(canPost = false))
    }

    @Test
    fun `only the armed alarm delivers, and only once`() {
        val owner = "a".repeat(64)
        val armed = ArmedWorkoutReminder(owner, 5_000L)
        assertTrue(workoutReminderAlarmIsArmed(armed, owner, 5_000L))
        // The first delivery disarms (or arms the next one) before the second one is handled.
        assertFalse(workoutReminderAlarmIsArmed(null, owner, 5_000L))
        assertFalse(workoutReminderAlarmIsArmed(armed.copy(plannedMillis = 9_000L), owner, 5_000L))
        assertFalse(workoutReminderAlarmIsArmed(armed, "b".repeat(64), 5_000L))
        assertFalse(workoutReminderAlarmIsArmed(armed, null, 5_000L))
    }

    @Test
    fun `weekday buttons start with a capital`() {
        assertEquals("Пн", workoutReminderDayLabel(DayOfWeek.MONDAY, Locale("ru")))
        assertEquals("Пн", workoutReminderDayLabel(DayOfWeek.MONDAY, Locale("uk")))
        assertEquals("Mon", workoutReminderDayLabel(DayOfWeek.MONDAY, Locale.ENGLISH))
    }

    @Test
    fun `the reschedule receiver is written only when its state differs`() {
        val default = PackageManager.COMPONENT_ENABLED_STATE_DEFAULT
        val enabled = PackageManager.COMPONENT_ENABLED_STATE_ENABLED
        val disabled = PackageManager.COMPONENT_ENABLED_STATE_DISABLED
        assertEquals(enabled, workoutReminderReceiverStateChange(true, default))
        assertEquals(enabled, workoutReminderReceiverStateChange(true, disabled))
        assertNull(workoutReminderReceiverStateChange(true, enabled))
        assertEquals(default, workoutReminderReceiverStateChange(false, enabled))
        assertNull(workoutReminderReceiverStateChange(false, default))
        assertNull(workoutReminderReceiverStateChange(false, disabled))
    }

    @Test
    fun `the reschedule receiver is disabled in the manifest`() {
        val receiver = appFile("src/main/AndroidManifest.xml").readText()
            .substringAfter("android:name=\".service.WorkoutReminderRescheduleReceiver\"")
            .substringBefore(">")
        assertTrue(receiver.contains("android:enabled=\"false\""))
        assertTrue(receiver.contains("android:exported=\"false\""))
    }

    @Test
    fun `settings are stored per owner and erased with that owner`() {
        val values = mutableMapOf<String, String>()
        val store = WorkoutReminderStore(memory(values))
        val first = trainingProfileAccountKey("gym_user_first")
        val second = trainingProfileAccountKey("gym_user_second")
        val settings = WorkoutReminderSettings(true, setOf(1, 5), 7, 30, 1_000L)

        assertNull(store.read(first))
        assertTrue(store.write(first, settings))
        assertNull(store.read(second))
        assertTrue(store.write(second, settings.copy(enabled = false)))
        assertEquals(settings, store.read(first))
        assertEquals(2_000L, store.markRefreshed(first, 2_000L)?.refreshedAtMillis)
        store.setArmed(ArmedWorkoutReminder(first, 3_000L))
        assertEquals(ArmedWorkoutReminder(first, 3_000L), store.armed())

        assertTrue(store.clear("gym_user_first"))
        assertNull(store.read(first))
        assertNull(store.armed())
        assertNull(store.markRefreshed(first, 4_000L))
        assertNull(store.read(first))
        assertFalse(store.read(second)!!.enabled)
        assertFalse(store.write("not-an-owner", settings))
    }

    @Test
    fun `invalid settings are never written and corrupt data reads as off`() {
        val values = mutableMapOf<String, String>()
        val store = WorkoutReminderStore(memory(values))
        val owner = trainingProfileAccountKey("gym_user")
        val settings = WorkoutReminderSettings(true, setOf(1), 18, 0, 1_000L)
        assertFalse(store.write(owner, settings.copy(weekdays = emptySet())))
        assertFalse(store.write(owner, settings.copy(weekdays = setOf(8))))
        assertFalse(store.write(owner, settings.copy(hour = 24)))
        assertFalse(store.write(owner, settings.copy(minute = 60)))
        assertFalse(store.write(owner, settings.copy(refreshedAtMillis = -1)))
        assertTrue(values.isEmpty())

        listOf(
            "", "v1", "v2;1;135;18;0;1", "v1;2;135;18;0;1", "v1;1;;18;0;1", "v1;1;8;18;0;1",
            "v1;1;11;18;0;1", "v1;1;31;18;0;1", "v1;1;135;24;0;1", "v1;1;135;18;60;1",
            "v1;1;135;18;0;x", "v1;1;135;18;0;1;extra", "v1;1;135;18;0;" + "9".repeat(200)
        ).forEach { raw ->
            values[owner] = raw
            assertNull(raw, store.read(owner))
        }
        values["armed"] = "garbage"
        assertNull(store.armed())
    }

    @Test
    fun `reminder settings stay out of every Android backup mode`() {
        val legacy = appFile("src/main/res/xml/backup_rules.xml").readText()
        val extraction = appFile("src/main/res/xml/data_extraction_rules.xml").readText()
        listOf("gym_workout_reminders.xml", "gym_workout_reminders.xml.bak").forEach { path ->
            val exclude = "path=\"$path\""
            assertEquals(1, legacy.split(exclude).size - 1)
            assertEquals(2, extraction.split(exclude).size - 1)
        }
    }

    private fun memory(values: MutableMap<String, String>) = object : WorkoutReminderPersistence {
        override fun read(key: String): String? = values[key]

        override fun write(key: String, value: String?): Boolean {
            if (value == null) values.remove(key) else values[key] = value
            return true
        }
    }

    private fun instant(value: String): Instant = OffsetDateTime.parse(value).toInstant()

    private fun ints(array: JSONArray): List<Int> = (0 until array.length()).map(array::getInt)

    private fun sharedFile(name: String): File {
        val direct = File("shared/$name")
        return if (direct.isFile) direct else File("../shared/$name")
    }

    private fun appFile(path: String): File {
        val direct = File(path)
        return if (direct.isFile) direct else File("app/$path")
    }
}
