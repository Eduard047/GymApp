package com.example.gymapp.widget

import com.example.gymapp.data.repository.SmartWorkoutFocus
import com.example.gymapp.data.repository.WeeklyTrainingDecision
import com.example.gymapp.ui.viewmodel.TodayCardTitle
import com.example.gymapp.ui.viewmodel.todayCardTitle
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.temporal.TemporalAdjusters
import org.json.JSONArray
import org.json.JSONObject

/** Display rules shared with iPhone: `shared/home-widget-v1.json`. */
internal const val HOME_WIDGET_NEXT_TITLE_MAXIMUM_AGE_DAYS = 7L

/** What the week part of the snapshot holds. */
internal data class HomeWidgetWeek(
    val trainedEpochDays: List<Long>,
    val weeklyTarget: Int,
    val active: Boolean,
    val language: String
)

/**
 * The next workout's title as Today last showed it; [key] null means no title is known.
 * [todayOnly] marks a title that speaks about the saved day only (rest or recovery).
 */
internal data class HomeWidgetTitle(
    val key: String?,
    val savedEpochDay: Long,
    val todayOnly: Boolean = false
)

internal data class HomeWidgetSnapshot(
    val trainedEpochDays: List<Long>,
    val weeklyTarget: Int,
    val nextTitle: String?,
    val active: Boolean,
    val savedEpochDay: Long,
    val titleTodayOnly: Boolean = false
)

internal sealed interface HomeWidgetState {
    data object SignedOut : HomeWidgetState

    /**
     * [trainedWeekdays] are 1 (Monday) to 7 (Sunday), ascending. [nextTitle] is null while active
     * and once today is a training day ([doneToday]).
     */
    data class Week(
        val active: Boolean,
        val trainedWeekdays: List<Int>,
        val target: Int,
        val nextTitle: String?,
        val doneToday: Boolean = false,
        val titleTodayOnly: Boolean = false
    ) : HomeWidgetState
}

internal fun homeWidgetState(snapshot: HomeWidgetSnapshot?, todayEpochDay: Long): HomeWidgetState {
    if (snapshot == null) return HomeWidgetState.SignedOut
    val monday = LocalDate.ofEpochDay(todayEpochDay)
        .with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY))
        .toEpochDay()
    val trained = snapshot.trainedEpochDays
        .filter { it in monday..monday + 6 }
        .map { (it - monday).toInt() + 1 }
        .distinct()
        .sorted()
    val doneToday = !snapshot.active && todayEpochDay in snapshot.trainedEpochDays
    val titleIsFresh = if (snapshot.titleTodayOnly) {
        todayEpochDay == snapshot.savedEpochDay
    } else {
        todayEpochDay - snapshot.savedEpochDay <= HOME_WIDGET_NEXT_TITLE_MAXIMUM_AGE_DAYS
    }
    val nextTitle = snapshot.nextTitle?.takeIf { !snapshot.active && !doneToday && titleIsFresh }
    return HomeWidgetState.Week(
        active = snapshot.active,
        trainedWeekdays = trained,
        target = snapshot.weeklyTarget,
        nextTitle = nextTitle,
        doneToday = doneToday,
        titleTodayOnly = nextTitle != null && snapshot.titleTodayOnly
    )
}

/**
 * Titles are stored as keys so the widget follows a language change at once. A finished day names
 * no next workout; the widget says so from the trained days.
 */
internal fun homeWidgetTitleKey(
    hasCompletedToday: Boolean,
    decision: WeeklyTrainingDecision?,
    focus: SmartWorkoutFocus?,
    continuesSavedPlan: Boolean
): String? = when (
    val title = todayCardTitle(hasCompletedToday, decision, focus, continuesSavedPlan)
) {
    TodayCardTitle.Rest -> HOME_WIDGET_TITLE_REST
    TodayCardTitle.Recovery -> HOME_WIDGET_TITLE_RECOVERY
    is TodayCardTitle.Focus -> title.focus.name
    TodayCardTitle.SavedPlan -> HOME_WIDGET_TITLE_SAVED_PLAN
    TodayCardTitle.Completed, TodayCardTitle.Start -> null
}

internal fun homeWidgetTitleIsTodayOnly(key: String?): Boolean =
    key == HOME_WIDGET_TITLE_REST || key == HOME_WIDGET_TITLE_RECOVERY

internal const val HOME_WIDGET_TITLE_REST = "Rest"
internal const val HOME_WIDGET_TITLE_RECOVERY = "Recovery"
internal const val HOME_WIDGET_TITLE_SAVED_PLAN = "SavedPlan"

/** Bounded, strict encoding. Anything unexpected decodes to null. */
internal object HomeWidgetCodec {
    private const val VERSION = 1
    private const val MAXIMUM_LENGTH = 1_024
    private const val MAXIMUM_DAYS = 7
    private const val MAXIMUM_EPOCH_DAY = 200_000L
    private const val MAXIMUM_TITLE_LENGTH = 80
    private const val MAXIMUM_LANGUAGE_LENGTH = 35

    fun encode(week: HomeWidgetWeek): String = JSONObject()
        .put("v", VERSION)
        .put("days", JSONArray(week.trainedEpochDays))
        .put("target", week.weeklyTarget)
        .put("active", week.active)
        .put("language", week.language.take(MAXIMUM_LANGUAGE_LENGTH))
        .toString()

    fun decodeWeek(raw: String): HomeWidgetWeek? = decode(raw) { json ->
        val array = json.opt("days") as? JSONArray ?: return@decode null
        if (array.length() > MAXIMUM_DAYS) return@decode null
        val days = (0 until array.length()).map { epochDay(array.opt(it)) ?: return@decode null }
        val target = wholeNumber(json.opt("target"))?.takeIf { it in 1L..7L }
            ?: return@decode null
        val active = json.opt("active") as? Boolean ?: return@decode null
        val language = (json.opt("language") as? String)
            ?.takeIf { it.length <= MAXIMUM_LANGUAGE_LENGTH }
            ?: return@decode null
        HomeWidgetWeek(days, target.toInt(), active, language)
    }

    fun encode(title: HomeWidgetTitle): String = JSONObject()
        .put("v", VERSION)
        .put("key", title.key?.take(MAXIMUM_TITLE_LENGTH) ?: JSONObject.NULL)
        .put("day", title.savedEpochDay)
        .put("todayOnly", title.todayOnly)
        .toString()

    fun decodeTitle(raw: String): HomeWidgetTitle? = decode(raw) { json ->
        val day = epochDay(json.opt("day")) ?: return@decode null
        val key = if (json.isNull("key")) {
            null
        } else {
            (json.opt("key") as? String)?.takeIf { it.length <= MAXIMUM_TITLE_LENGTH }
                ?: return@decode null
        }
        val todayOnly = if (json.has("todayOnly")) {
            json.opt("todayOnly") as? Boolean ?: return@decode null
        } else {
            false
        }
        HomeWidgetTitle(key, day, todayOnly)
    }

    private fun <T> decode(raw: String, read: (JSONObject) -> T?): T? {
        if (raw.length > MAXIMUM_LENGTH) return null
        return try {
            val json = JSONObject(raw)
            if (wholeNumber(json.opt("v")) != VERSION.toLong()) null else read(json)
        } catch (_: Exception) {
            null
        }
    }

    private fun wholeNumber(value: Any?): Long? =
        if (value is Int || value is Long) (value as Number).toLong() else null

    private fun epochDay(value: Any?): Long? =
        wholeNumber(value)?.takeIf { it in 0L..MAXIMUM_EPOCH_DAY }
}

/** Which optional lines fit the widget, so large text is dropped whole instead of being cut. */
internal data class HomeWidgetLines(
    val compactPadding: Boolean,
    val showLabel: Boolean,
    val showCount: Boolean,
    val showDots: Boolean,
    /** Weekday names above the dots; medium only. */
    val showDayNames: Boolean,
    val showNextLabel: Boolean,
    val titleLines: Int,
    val showContinue: Boolean
)

internal const val HOME_WIDGET_MEDIUM_MINIMUM_WIDTH_DP = 220

/** Text sizes of `widget_home_*.xml`, and the height of a line relative to its size. */
private const val LABEL_SP = 13f
private const val COUNT_SP = 24f
private const val TITLE_SP = 15f
private const val DAY_NAME_SP = 11f
private const val LINE_HEIGHT = 1.2f
/** The dot row with its top margin, the gap above the next block, the capsule's own padding. */
private const val DOTS_DP = 22f
private const val NEXT_GAP_DP = 6f
private const val CAPSULE_PADDING_DP = 10f
private const val PADDING_DP = 28f
private const val COMPACT_PADDING_DP = 16f

private enum class HomeWidgetPart { Count, Dots, Label, DayNames, SecondTitleLine, NextLabel }

internal fun homeWidgetLines(
    medium: Boolean,
    active: Boolean,
    /** The title is a status sentence without the "Next" label: today done, rest or recovery. */
    status: Boolean = false,
    heightDp: Int,
    /** The system's text scaling, which is not linear on newer Android. */
    spToDp: (Float) -> Float
): HomeWidgetLines {
    val label = spToDp(LABEL_SP) * LINE_HEIGHT
    val count = spToDp(COUNT_SP) * LINE_HEIGHT
    val title = spToDp(TITLE_SP) * LINE_HEIGHT
    val dayName = spToDp(DAY_NAME_SP) * LINE_HEIGHT
    // "Continue" sits under the status and is always kept.
    val capsule = if (active) title + CAPSULE_PADDING_DP else 0f
    val sentence = active || status

    fun height(parts: Set<HomeWidgetPart>): Float {
        fun of(part: HomeWidgetPart, value: Float) = if (part in parts) value else 0f
        val week = of(HomeWidgetPart.Label, label) + of(HomeWidgetPart.Count, count)
        val next = of(HomeWidgetPart.NextLabel, label) + title +
            of(HomeWidgetPart.SecondTitleLine, title) + capsule
        val days = of(HomeWidgetPart.Dots, DOTS_DP) + of(HomeWidgetPart.DayNames, dayName)
        // Medium has the week and the next workout side by side, small one above the other.
        return if (medium) maxOf(week, next) + days else week + days + NEXT_GAP_DP + next
    }

    // In the order they are given up last to first.
    val wanted = buildList {
        // A status sentence is longer than a plan name, so its second line goes first.
        if (sentence && !medium) add(HomeWidgetPart.SecondTitleLine)
        if (medium) add(HomeWidgetPart.Dots)
        add(HomeWidgetPart.Count)
        if (!medium) add(HomeWidgetPart.Dots)
        add(HomeWidgetPart.Label)
        if (medium) add(HomeWidgetPart.DayNames)
        if (!sentence || medium) add(HomeWidgetPart.SecondTitleLine)
        if (!sentence) add(HomeWidgetPart.NextLabel)
    }
    val compact = PADDING_DP + height(wanted.toSet()) > heightDp
    val available = heightDp - if (compact) COMPACT_PADDING_DP else PADDING_DP
    val shown = mutableSetOf<HomeWidgetPart>()
    wanted.forEach { part ->
        // The "Next" caption is the first to go: it never stays without the second title line.
        val allowed = part != HomeWidgetPart.NextLabel || HomeWidgetPart.SecondTitleLine in shown
        if (allowed && height(shown + part) <= available) shown += part
    }
    return HomeWidgetLines(
        compactPadding = compact,
        showLabel = HomeWidgetPart.Label in shown,
        showCount = HomeWidgetPart.Count in shown,
        showDots = HomeWidgetPart.Dots in shown,
        showDayNames = HomeWidgetPart.DayNames in shown,
        showNextLabel = HomeWidgetPart.NextLabel in shown,
        titleLines = if (HomeWidgetPart.SecondTitleLine in shown) 2 else 1,
        showContinue = active
    )
}
