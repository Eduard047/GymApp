package com.example.gymapp.ui.viewmodel

import com.example.gymapp.data.repository.SmartWorkoutFocus
import com.example.gymapp.data.repository.WeeklyTrainingDecision

/** The headline of Today's main card while no workout is running; also names the widget's next workout. */
sealed interface TodayCardTitle {
    data object Completed : TodayCardTitle
    data object Rest : TodayCardTitle
    data object Recovery : TodayCardTitle
    data class Focus(val focus: SmartWorkoutFocus) : TodayCardTitle
    data object SavedPlan : TodayCardTitle
    data object Start : TodayCardTitle
}

/** [decision] and [focus] come from the recommended plan; both are null when there is none. */
internal fun todayCardTitle(
    hasCompletedToday: Boolean,
    decision: WeeklyTrainingDecision?,
    focus: SmartWorkoutFocus?,
    continuesSavedPlan: Boolean
): TodayCardTitle = when {
    hasCompletedToday -> TodayCardTitle.Completed
    decision == WeeklyTrainingDecision.Rest -> TodayCardTitle.Rest
    decision == WeeklyTrainingDecision.Recovery -> TodayCardTitle.Recovery
    focus != null -> TodayCardTitle.Focus(focus)
    continuesSavedPlan -> TodayCardTitle.SavedPlan
    else -> TodayCardTitle.Start
}
