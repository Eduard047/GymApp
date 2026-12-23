package com.example.gymapp.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.util.SizeF
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import com.example.gymapp.MainActivity
import com.example.gymapp.R
import com.example.gymapp.data.repository.SmartWorkoutFocus
import com.example.gymapp.service.ACTION_OPEN_ACTIVE_WORKOUT
import com.example.gymapp.service.ACTION_OPEN_WORKOUT_REMINDER
import com.example.gymapp.ui.screens.labelResource
import com.example.gymapp.util.safeGetString
import com.example.gymapp.util.withAppLanguage
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.format.TextStyle
import kotlin.math.roundToInt

private const val REQUEST_OPEN_TODAY = 4041
private const val REQUEST_OPEN_ACTIVE = 4042
private const val DEFAULT_SIZE_DP = 110
private const val MAXIMUM_SIZES = 8

private val DAY_NAME_IDS = intArrayOf(
    R.id.widget_day_1, R.id.widget_day_2, R.id.widget_day_3, R.id.widget_day_4,
    R.id.widget_day_5, R.id.widget_day_6, R.id.widget_day_7
)

/** The same names in the accent colour; one of the two is shown per column. */
private val TODAY_NAME_IDS = intArrayOf(
    R.id.widget_today_1, R.id.widget_today_2, R.id.widget_today_3, R.id.widget_today_4,
    R.id.widget_today_5, R.id.widget_today_6, R.id.widget_today_7
)

private val DOT_IDS = intArrayOf(
    R.id.widget_dot_1, R.id.widget_dot_2, R.id.widget_dot_3, R.id.widget_dot_4,
    R.id.widget_dot_5, R.id.widget_dot_6, R.id.widget_dot_7
)

internal fun drawHomeWidget(
    context: Context,
    manager: AppWidgetManager,
    widgetId: Int,
    snapshot: HomeWidgetSnapshot?
) {
    val localized = context.withAppLanguage()
    val today = LocalDate.now()
    val state = homeWidgetState(snapshot, today.toEpochDay())
    val options = manager.getAppWidgetOptions(widgetId) ?: Bundle.EMPTY
    fun views(width: Int, height: Int): RemoteViews =
        homeWidgetViews(context, localized, state, today.dayOfWeek.value, width, height)

    val views = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
        @Suppress("DEPRECATION")
        val sizes = options.getParcelableArrayList<SizeF>(AppWidgetManager.OPTION_APPWIDGET_SIZES)
            .orEmpty()
            .take(MAXIMUM_SIZES)
        if (sizes.isEmpty()) {
            val wide = HOME_WIDGET_MEDIUM_MINIMUM_WIDTH_DP
            RemoteViews(
                mapOf(
                    SizeF(DEFAULT_SIZE_DP.toFloat(), DEFAULT_SIZE_DP.toFloat()) to
                        views(DEFAULT_SIZE_DP, DEFAULT_SIZE_DP),
                    SizeF(wide.toFloat(), DEFAULT_SIZE_DP.toFloat()) to views(wide, DEFAULT_SIZE_DP)
                )
            )
        } else {
            RemoteViews(sizes.associateWith { views(it.width.roundToInt(), it.height.roundToInt()) })
        }
    } else {
        fun option(key: String) = options.getInt(key, 0).takeIf { it > 0 } ?: DEFAULT_SIZE_DP
        // Portrait is the narrow, tall size; landscape the wide, short one.
        RemoteViews(
            views(
                option(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH),
                option(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT)
            ),
            views(
                option(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH),
                option(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT)
            )
        )
    }
    manager.updateAppWidget(widgetId, views)
}

private fun homeWidgetViews(
    context: Context,
    localized: Context,
    state: HomeWidgetState,
    todayWeekday: Int,
    widthDp: Int,
    heightDp: Int
): RemoteViews {
    val medium = widthDp >= HOME_WIDGET_MEDIUM_MINIMUM_WIDTH_DP
    val views = RemoteViews(
        context.packageName,
        if (medium) R.layout.widget_home_medium else R.layout.widget_home_small
    )
    val metrics = context.resources.displayMetrics
    val spToDp = { sp: Float ->
        TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, sp, metrics) / metrics.density
    }
    val active = (state as? HomeWidgetState.Week)?.active == true
    views.setOnClickPendingIntent(android.R.id.background, openIntent(context, active))

    if (state !is HomeWidgetState.Week) {
        val lines = ((heightDp - 28) / (spToDp(14f) * 1.3f)).toInt().coerceIn(1, 5)
        views.setViewVisibility(R.id.widget_content, View.GONE)
        views.setViewVisibility(R.id.widget_message, View.VISIBLE)
        views.setTextViewText(R.id.widget_message, localized.getString(R.string.widget_home_signed_out))
        views.setInt(R.id.widget_message, "setMaxLines", lines)
        return views
    }

    val status = state.doneToday || state.titleTodayOnly
    val lines = homeWidgetLines(medium, active, status, heightDp, spToDp)
    val padding = ((if (lines.compactPadding) 8 else 14) * metrics.density).roundToInt()
    views.setViewPadding(android.R.id.background, padding, padding, padding, padding)
    views.setViewVisibility(R.id.widget_content, View.VISIBLE)
    views.setViewVisibility(R.id.widget_message, View.GONE)

    val label = localized.getString(R.string.widget_home_this_week)
    val count = localized.safeGetString(
        R.string.widget_home_count,
        state.trainedWeekdays.size,
        state.target
    )
    views.setTextViewText(R.id.widget_label, label)
    views.setTextViewText(R.id.widget_count, count)
    views.setViewVisibility(R.id.widget_label, visible(lines.showLabel))
    views.setViewVisibility(R.id.widget_count, visible(lines.showCount))
    views.setViewVisibility(R.id.widget_dots, visible(lines.showDots))
    DOT_IDS.forEachIndexed { index, id ->
        val weekday = index + 1
        val trained = weekday in state.trainedWeekdays
        views.setImageViewResource(
            id,
            when {
                weekday == todayWeekday && trained -> R.drawable.widget_dot_today_done
                weekday == todayWeekday -> R.drawable.widget_dot_today
                trained -> R.drawable.widget_dot_done
                else -> R.drawable.widget_dot_empty
            }
        )
    }
    views.setContentDescription(R.id.widget_week, "$label, $count")
    if (medium) {
        val locale = localized.resources.configuration.locales[0]
        DayOfWeek.entries.forEachIndexed { index, day ->
            val name = day.getDisplayName(TextStyle.SHORT, locale)
                .replaceFirstChar { it.titlecase(locale) }
            val isToday = day.value == todayWeekday
            views.setTextViewText(DAY_NAME_IDS[index], name)
            views.setTextViewText(TODAY_NAME_IDS[index], name)
            views.setViewVisibility(DAY_NAME_IDS[index], visible(lines.showDayNames && !isToday))
            views.setViewVisibility(TODAY_NAME_IDS[index], visible(lines.showDayNames && isToday))
        }
    }

    val nextLabel = localized.getString(R.string.widget_home_next)
    val title = when {
        state.active -> localized.getString(R.string.widget_home_active)
        state.doneToday -> localized.getString(R.string.today_workout_completed)
        else -> state.nextTitle?.let(::titleResource)?.let(localized::getString)
            ?: localized.getString(R.string.widget_home_start)
    }
    val continueText = localized.getString(R.string.widget_home_continue)
    views.setTextViewText(R.id.widget_next_label, nextLabel)
    views.setViewVisibility(R.id.widget_next_label, visible(lines.showNextLabel))
    views.setTextViewText(R.id.widget_title, title)
    views.setInt(R.id.widget_title, "setMaxLines", lines.titleLines)
    views.setTextViewText(R.id.widget_action, continueText)
    views.setViewVisibility(R.id.widget_action, visible(lines.showContinue))
    views.setContentDescription(
        R.id.widget_next,
        when {
            state.active -> "$title. $continueText"
            status -> title
            else -> "$nextLabel: $title"
        }
    )
    return views
}

private fun visible(show: Boolean): Int = if (show) View.VISIBLE else View.GONE

/** Null for a key this version does not know. */
private fun titleResource(key: String): Int? = when (key) {
    HOME_WIDGET_TITLE_REST -> R.string.today_rest
    HOME_WIDGET_TITLE_RECOVERY -> R.string.widget_home_recovery
    HOME_WIDGET_TITLE_SAVED_PLAN -> R.string.title_workout_plan
    else -> SmartWorkoutFocus.entries.firstOrNull { it.name == key }?.labelResource()
}

/** The same routes as the workout reminder (Today) and the ongoing-workout notification. */
private fun openIntent(context: Context, active: Boolean): PendingIntent = PendingIntent.getActivity(
    context,
    if (active) REQUEST_OPEN_ACTIVE else REQUEST_OPEN_TODAY,
    Intent(context, MainActivity::class.java).apply {
        action = if (active) ACTION_OPEN_ACTIVE_WORKOUT else ACTION_OPEN_WORKOUT_REMINDER
        flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or
            Intent.FLAG_ACTIVITY_CLEAR_TOP
    },
    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
)
