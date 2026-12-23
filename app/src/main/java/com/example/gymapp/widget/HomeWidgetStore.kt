package com.example.gymapp.widget

import android.content.Context
import com.example.gymapp.util.trainingProfileAccountKey

internal interface HomeWidgetPersistence {
    fun read(key: String): String?
    /** Writes all [values] at once; a null value removes its key. */
    fun write(values: Map<String, String?>): Boolean
}

/**
 * The widget's snapshot of the active owner. The owner tag (the hashed training profile key, never
 * an account id) is kept beside it so that a late write for a previous owner is refused. Excluded
 * from backup.
 */
internal class HomeWidgetStore(private val persistence: HomeWidgetPersistence) {
    constructor(context: Context) : this(object : HomeWidgetPersistence {
        private val preferences = context.applicationContext
            .getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

        // The untyped snapshot: a damaged entry of another type must not throw.
        override fun read(key: String): String? = preferences.all[key] as? String

        override fun write(values: Map<String, String?>): Boolean {
            val editor = preferences.edit()
            values.forEach { (key, value) -> editor.putString(key, value) }
            return editor.commit()
        }
    })

    /** Makes [ownerTag] current, erasing anything of another owner. True if something changed. */
    @Synchronized
    fun bind(ownerTag: String?): Boolean {
        if (persistence.read(KEY_OWNER) == ownerTag &&
            (ownerTag != null || (persistence.read(KEY_WEEK) == null && persistence.read(KEY_TITLE) == null))
        ) {
            return false
        }
        persistence.write(mapOf(KEY_OWNER to ownerTag, KEY_WEEK to null, KEY_TITLE to null))
        return true
    }

    /** True if the stored content changed. */
    @Synchronized
    fun writeWeek(ownerTag: String, week: HomeWidgetWeek): Boolean =
        writeOwned(ownerTag, KEY_WEEK, HomeWidgetCodec.encode(week))

    @Synchronized
    fun writeTitle(ownerTag: String, title: HomeWidgetTitle): Boolean =
        writeOwned(ownerTag, KEY_TITLE, HomeWidgetCodec.encode(title))

    private fun writeOwned(ownerTag: String, key: String, value: String): Boolean {
        if (persistence.read(KEY_OWNER) != ownerTag || persistence.read(key) == value) return false
        return persistence.write(mapOf(key to value))
    }

    /** Null without an owner, before the first week is written, or when the data is damaged. */
    @Synchronized
    fun read(): HomeWidgetSnapshot? {
        if (persistence.read(KEY_OWNER) == null) return null
        val week = persistence.read(KEY_WEEK)?.let(HomeWidgetCodec::decodeWeek) ?: return null
        val rawTitle = persistence.read(KEY_TITLE)
        val title = rawTitle?.let { HomeWidgetCodec.decodeTitle(it) ?: return null }
        return HomeWidgetSnapshot(
            trainedEpochDays = week.trainedEpochDays,
            weeklyTarget = week.weeklyTarget,
            nextTitle = title?.key,
            active = week.active,
            savedEpochDay = title?.savedEpochDay ?: 0L,
            titleTodayOnly = title?.todayOnly == true
        )
    }

    /** Profile or account deletion: erases the snapshot if it belongs to that owner. */
    @Synchronized
    fun eraseOwner(databaseName: String): Boolean {
        if (persistence.read(KEY_OWNER) != trainingProfileAccountKey(databaseName)) return true
        return persistence.write(mapOf(KEY_OWNER to null, KEY_WEEK to null, KEY_TITLE to null))
    }

    companion object {
        const val PREFS_NAME = "gym_home_widget"
        private const val KEY_OWNER = "owner"
        private const val KEY_WEEK = "week"
        private const val KEY_TITLE = "title"
    }
}
