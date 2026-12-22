package com.example.gymapp.ui.screens

import com.example.gymapp.ui.components.GymProgressBar
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ShowChart
import androidx.compose.material.icons.filled.FitnessCenter
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.Icon
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.filled.EmojiEvents
import androidx.compose.material3.TextButton
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import com.example.gymapp.data.repository.PersonalRecordEvent
import com.example.gymapp.data.repository.PersonalRecordKind
import java.time.ZoneId
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.draw.clip
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.example.gymapp.R
import com.example.gymapp.data.entity.ExerciseHistoryEntry
import com.example.gymapp.ui.components.AppPanel
import com.example.gymapp.ui.components.EmptyStatePanel
import com.example.gymapp.ui.components.ExerciseMediaPreview
import com.example.gymapp.ui.components.ExerciseSpotlightCard
import com.example.gymapp.ui.components.ExerciseTrendChartsCard
import com.example.gymapp.ui.components.GymMonthNavigator
import com.example.gymapp.ui.components.InfoPill
import com.example.gymapp.ui.components.LoadingStatePanel
import com.example.gymapp.ui.components.MetricTile
import com.example.gymapp.ui.components.SectionTitle
import com.example.gymapp.ui.components.rememberGymTrackedSwipe
import com.example.gymapp.ui.components.adaptiveScreenHorizontalPadding
import com.example.gymapp.ui.theme.GymSpacing
import com.example.gymapp.ui.util.currentAppLanguageTag
import com.example.gymapp.ui.util.localizedExerciseName
import com.example.gymapp.ui.util.localizedMuscleName
import com.example.gymapp.ui.viewmodel.ExerciseProgressUiState
import com.example.gymapp.util.DateTimeUtils
import java.text.NumberFormat
import java.util.Locale
import com.example.gymapp.util.formatVolumeTotal
import com.example.gymapp.util.formattedStringResource
import com.example.gymapp.util.formattedPluralStringResource

private data class ProgressSessionHistoryGroup(
    val sessionId: Long,
    val sessionDate: Long,
    val sets: List<ExerciseHistoryEntry>
)

private data class ProgressMetricUi(
    val label: String,
    val value: String,
    val emphasized: Boolean = false
)

@Composable
fun ExerciseProgressScreen(
    uiState: ExerciseProgressUiState,
    exerciseMediaOwnerKey: String,
    onSelectExercise: (Long) -> Unit,
    onPreviousMonth: () -> Unit,
    onCurrentMonth: () -> Unit,
    onNextMonth: () -> Unit,
    modifier: Modifier = Modifier,
    onStartWorkout: () -> Unit = {},
    onShowLatestDataMonth: () -> Unit = {}
) {
    val screenHorizontalPadding = adaptiveScreenHorizontalPadding()
    val selectedRawExerciseName = uiState.selectedExerciseName
    val selectedDisplayExerciseName = if (selectedRawExerciseName != null) {
        localizedExerciseName(selectedRawExerciseName)
    } else {
        null
    }
    val spotlightSubtitle = formattedStringResource(
        R.string.progress_spotlight_subtitle,
        formattedPluralStringResource(
            R.plurals.progress_sessions_count,
            uiState.progressPoints.size,
            uiState.progressPoints.size
        )
    )
    val localizedSpotlight = uiState.spotlight.copy(
        title = selectedDisplayExerciseName ?: uiState.spotlight.title,
        subtitle = spotlightSubtitle
    )
    val selectedMuscleIntensities = uiState.selectedMuscleIntensities

    val sessionGroups = remember(uiState.history) {
        uiState.history
            .groupBy { it.sessionId }
            .values
            .map { entries ->
                ProgressSessionHistoryGroup(
                    sessionId = entries.first().sessionId,
                    sessionDate = entries.first().sessionDate,
                    sets = entries.sortedBy { it.setOrderIndex }
                )
            }
            .sortedByDescending { it.sessionDate }
    }

    // The month page follows the finger (rubber-banded at the current month); the chevrons stay.
    val swipe = rememberGymTrackedSwipe(
        canPrevious = true,
        canNext = uiState.monthOffset < 0,
        onPrevious = onPreviousMonth,
        onNext = onNextMonth
    )
    LazyColumn(
        modifier = modifier
            .fillMaxSize()
            .then(swipe.gesture)
            .graphicsLayer { translationX = swipe.offset },
        contentPadding = PaddingValues(
            start = screenHorizontalPadding,
            top = GymSpacing.ScreenTop,
            end = screenHorizontalPadding,
            bottom = GymSpacing.ScreenBottom
        ),
        verticalArrangement = Arrangement.spacedBy(GymSpacing.Medium)
    ) {
            item {
                GymMonthNavigator(
                    monthLabel = uiState.monthLabel,
                    isCurrentMonth = uiState.monthOffset == 0,
                    onPrevious = onPreviousMonth,
                    onCurrent = onCurrentMonth,
                    onNext = onNextMonth,
                    modifier = Modifier.fillMaxWidth()
                )
            }

            // Without a selection yet the selector would show a photo placeholder, so it waits too.
            if (!uiState.isLoading || selectedDisplayExerciseName != null) {
                item {
                    ExerciseSelectorCard(
                        uiState = uiState,
                        exerciseMediaOwnerKey = exerciseMediaOwnerKey,
                        onSelectExercise = onSelectExercise
                    )
                }
            }

            if (uiState.isLoading) {
                item {
                    LoadingStatePanel(modifier = Modifier.fillMaxWidth())
                }
            } else if (selectedDisplayExerciseName == null) {
                item {
                    EmptyStatePanel(
                        title = stringResource(R.string.empty_exercises),
                        supporting = stringResource(R.string.chart_no_data),
                        actionLabel = stringResource(R.string.action_start_workout),
                        onAction = onStartWorkout,
                        modifier = Modifier.fillMaxWidth()
                    )
                }
            } else {
                if (selectedMuscleIntensities.isNotEmpty()) {
                    item {
                        ProgressMuscleBreakdownCard(
                            muscleIntensities = selectedMuscleIntensities
                        )
                    }
                }

                if (sessionGroups.isNotEmpty()) {
                    item {
                        ProgressSummaryCard(
                            uiState = uiState,
                            sessionCount = sessionGroups.size,
                            setCount = uiState.history.size,
                            totalVolume = uiState.history.sumOf { it.weight * it.reps }
                        )
                    }
                }

                if (uiState.personalRecords.isNotEmpty()) {
                    item(key = "personal-records") {
                        PersonalRecordsHistoryCard(records = uiState.personalRecords)
                    }
                }

                if (sessionGroups.isEmpty()) {
                    item {
                        val latestOffset = uiState.latestDataMonthOffset
                        val hasOtherMonth = latestOffset != null && latestOffset != uiState.monthOffset
                        EmptyStatePanel(
                            title = stringResource(
                                if (hasOtherMonth) {
                                    R.string.progress_empty_other_month_title
                                } else {
                                    R.string.progress_empty_month_title
                                }
                            ),
                            supporting = if (hasOtherMonth) {
                                null
                            } else {
                                stringResource(R.string.progress_empty_month_text)
                            },
                            actionLabel = if (hasOtherMonth) {
                                stringResource(R.string.progress_show_latest_data_month)
                            } else {
                                null
                            },
                            onAction = onShowLatestDataMonth,
                            icon = Icons.AutoMirrored.Filled.ShowChart,
                            modifier = Modifier.fillMaxWidth()
                        )
                    }
                } else {
                    item {
                        ExerciseSpotlightCard(spotlight = localizedSpotlight)
                    }

                    item {
                        ExerciseTrendChartsCard(chart = uiState.trendChart)
                    }

                    item {
                        SectionTitle(
                            eyebrow = stringResource(R.string.progress_recent_sessions_title),
                            title = stringResource(R.string.progress_history_title),
                            modifier = Modifier.padding(horizontal = 4.dp, vertical = 2.dp)
                        )
                    }

                    items(
                        items = sessionGroups,
                        key = { it.sessionId }
                    ) { sessionGroup ->
                        ProgressSessionHistoryCard(
                            sessionGroup = sessionGroup
                        )
                    }
                }
            }
    }
}

private const val PERSONAL_RECORDS_COLLAPSED_COUNT = 5

/** Flat tonal list of the sets that broke this exercise's record, newest first. */
@Composable
private fun PersonalRecordsHistoryCard(records: List<PersonalRecordEvent>) {
    var expanded by rememberSaveable { mutableStateOf(false) }
    val languageTag = currentAppLanguageTag()
    val locale = remember(languageTag) { Locale.forLanguageTag(languageTag) }
    val visible = if (expanded) records else records.take(PERSONAL_RECORDS_COLLAPSED_COUNT)

    AppPanel(modifier = Modifier.fillMaxWidth()) {
        Column(
            modifier = Modifier.padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Text(
                text = stringResource(R.string.progress_pr_history_title),
                modifier = Modifier.semantics { heading() },
                style = MaterialTheme.typography.titleMedium
            )
            visible.forEachIndexed { index, record ->
                if (index > 0) HorizontalDivider()
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(vertical = 4.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(12.dp)
                ) {
                    Icon(
                        imageVector = Icons.Default.EmojiEvents,
                        contentDescription = null,
                        modifier = Modifier.size(20.dp),
                        tint = MaterialTheme.colorScheme.primary
                    )
                    Column(modifier = Modifier.weight(1f)) {
                        Text(
                            text = DateTimeUtils.formatShortDate(record.sessionDate, locale, ZoneId.systemDefault()),
                            style = MaterialTheme.typography.bodyMedium
                        )
                        Text(
                            text = stringResource(
                                if (record.kind == PersonalRecordKind.WEIGHT) {
                                    R.string.progress_pr_history_kind_weight
                                } else {
                                    R.string.progress_pr_history_kind_e1rm
                                }
                            ),
                            style = MaterialTheme.typography.labelMedium,
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                    }
                    Text(
                        text = formattedStringResource(
                            R.string.progress_pr_history_set_value,
                            formattedStringResource(R.string.progress_weight_value, formatProgressWeight(record.weight)),
                            record.reps
                        ),
                        style = MaterialTheme.typography.titleSmall
                    )
                }
            }
            if (records.size > PERSONAL_RECORDS_COLLAPSED_COUNT) {
                TextButton(onClick = { expanded = !expanded }) {
                    Text(
                        text = stringResource(
                            if (expanded) R.string.progress_pr_history_show_less else R.string.progress_pr_history_show_all
                        )
                    )
                }
            }
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun ProgressMuscleBreakdownCard(
    muscleIntensities: Map<String, Float>,
    modifier: Modifier = Modifier
) {
    val languageTag = currentAppLanguageTag()
    val sortedMuscles = remember(muscleIntensities, languageTag) {
        muscleIntensities
            .filterValues { it > 0f }
            .toList()
            .sortedByDescending { it.second }
    }
    val title: @Composable (Modifier) -> Unit = { titleModifier ->
        Text(
            text = stringResource(R.string.progress_muscle_breakdown_title),
            modifier = titleModifier.semantics { heading() },
            style = MaterialTheme.typography.titleMedium,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis
        )
    }
    val groupsPill: @Composable () -> Unit = {
        InfoPill(
            text = formattedPluralStringResource(
                R.plurals.progress_muscle_groups_count,
                sortedMuscles.size,
                sortedMuscles.size
            ),
            leadingIcon = Icons.Default.FitnessCenter
        )
    }

    AppPanel(
        modifier = modifier.fillMaxWidth(),
        highlighted = true
    ) {
        Column(
            modifier = Modifier.padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            // The group count sits under the title at every font size (iOS layout); beside the title
            // it only fitted on wide phones and wrapped on narrow ones.
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                title(Modifier)
                groupsPill()
            }

            sortedMuscles.forEach { (muscleId, intensity) ->
                val normalizedIntensity = intensity.coerceIn(0f, 1f)
                Column(verticalArrangement = Arrangement.spacedBy(5.dp)) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Text(
                            text = localizedMuscleName(muscleId, languageTag),
                            style = MaterialTheme.typography.bodyMedium,
                            modifier = Modifier.weight(1f),
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                        Text(
                            text = "${(normalizedIntensity * 100f).toInt()}%",
                            style = MaterialTheme.typography.labelMedium,
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                    }
                    GymProgressBar(
                        progress = { normalizedIntensity },
                        modifier = Modifier.fillMaxWidth(),
                        // Every bar uses the accent mark; the leader reads by length, not by hue.
                        color = MaterialTheme.colorScheme.primary
                    )
                }
            }
        }
    }
}

@Composable
private fun ExerciseSelectorCard(
    uiState: ExerciseProgressUiState,
    exerciseMediaOwnerKey: String,
    onSelectExercise: (Long) -> Unit
) {
    val selectedExercise = uiState.exercises.firstOrNull { it.id == uiState.selectedExerciseId }
    AppPanel(modifier = Modifier.fillMaxWidth()) {
        Column(
            modifier = Modifier.padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Text(
                text = stringResource(R.string.progress_choose_exercise),
                modifier = Modifier.semantics { heading() },
                style = MaterialTheme.typography.titleMedium
            )
            ExerciseCatalogSelector(
                selectedExerciseId = uiState.selectedExerciseId,
                exercises = uiState.exercises,
                frequentExerciseIds = uiState.frequentExerciseIds,
                exerciseWorkoutCounts = uiState.exerciseWorkoutCounts,
                exerciseMuscleIds = uiState.exerciseMuscleIds,
                exerciseMediaOwnerKey = exerciseMediaOwnerKey,
                onExerciseSelected = onSelectExercise,
                mode = ExerciseSelectorMode.Choose,
                trigger = selectedExercise?.let { exercise ->
                    { openPicker ->
                        val sessionCount = uiState.exerciseWorkoutCounts[exercise.id] ?: 0
                        val exerciseName = localizedExerciseName(exercise.name)
                        val changeLabel = stringResource(R.string.cd_change_exercise)
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(12.dp)
                        ) {
                            ExerciseMediaPreview(
                                exerciseId = exercise.id,
                                exerciseName = exercise.name,
                                ownerKey = exerciseMediaOwnerKey,
                                width = 84.dp,
                                height = 68.dp
                            )
                            Row(
                                modifier = Modifier
                                    .weight(1f)
                                    .heightIn(min = 48.dp)
                                    .clickable(role = Role.Button, onClick = openPicker)
                                    .semantics(mergeDescendants = true) {
                                        contentDescription = changeLabel
                                        stateDescription = exerciseName
                                    },
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(10.dp)
                            ) {
                                Column(
                                    modifier = Modifier.weight(1f),
                                    verticalArrangement = Arrangement.spacedBy(4.dp)
                                ) {
                                    Text(
                                        text = exerciseName,
                                        style = MaterialTheme.typography.titleMedium,
                                        maxLines = 3,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                    Text(
                                        text = formattedPluralStringResource(
                                            R.plurals.progress_logged_sessions_count,
                                            sessionCount,
                                            sessionCount
                                        ),
                                        style = MaterialTheme.typography.bodySmall,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant
                                    )
                                }
                                Box(
                                    modifier = Modifier
                                        .size(38.dp)
                                        .clip(CircleShape)
                                        .background(
                                            MaterialTheme.colorScheme.primary.copy(alpha = 0.1f)
                                        ),
                                    contentAlignment = Alignment.Center
                                ) {
                                    Icon(
                                        imageVector = Icons.Default.Search,
                                        contentDescription = null,
                                        modifier = Modifier.size(20.dp),
                                        tint = MaterialTheme.colorScheme.primary
                                    )
                                }
                            }
                        }
                    }
                }
            )
        }
    }
}

@Composable
private fun ProgressSummaryCard(
    uiState: ExerciseProgressUiState,
    sessionCount: Int,
    setCount: Int,
    totalVolume: Double
) {
    val totalReps = uiState.progressPoints.sumOf { it.totalReps }
    val metrics = listOf(
        ProgressMetricUi(
            label = stringResource(R.string.progress_stat_sessions),
            value = sessionCount.toString()
        ),
        ProgressMetricUi(
            label = stringResource(R.string.progress_stat_total_sets),
            value = setCount.toString()
        ),
        ProgressMetricUi(
            label = stringResource(R.string.progress_stat_total_reps),
            value = totalReps.toString()
        ),
        ProgressMetricUi(
            label = stringResource(R.string.progress_stat_best_weight),
            value = uiState.bestWeight?.let {
                formattedStringResource(R.string.progress_weight_value, formatProgressWeight(it))
            } ?: "—",
            emphasized = true
        ),
        ProgressMetricUi(
            label = stringResource(R.string.progress_stat_avg_weight),
            value = uiState.averageWeight?.let {
                formattedStringResource(R.string.progress_weight_value, formatProgressWeight(it))
            } ?: "—"
        ),
        ProgressMetricUi(
            label = stringResource(R.string.progress_stat_total_volume),
            value = formattedStringResource(
                R.string.today_history_volume_kg,
                formatVolumeTotal(totalVolume, Locale.getDefault())
            )
        )
    )

    AppPanel(modifier = Modifier.fillMaxWidth()) {
        Column(
            modifier = Modifier.padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Text(
                text = stringResource(R.string.progress_summary_title),
                style = MaterialTheme.typography.titleMedium
            )
            Text(
                text = stringResource(R.string.progress_summary_subtitle),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant
            )

            metrics.chunked(2).forEach { rowMetrics ->
                Row(
                    modifier = Modifier.fillMaxWidth().height(IntrinsicSize.Min),
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    rowMetrics.forEach { metric ->
                        MetricTile(
                            label = metric.label,
                            value = metric.value,
                            modifier = Modifier.weight(1f),
                            emphasized = metric.emphasized
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun ProgressSessionHistoryCard(
    sessionGroup: ProgressSessionHistoryGroup
) {
    val totalVolume = sessionGroup.sets.sumOf { it.weight * it.reps }
    val totalReps = sessionGroup.sets.sumOf { it.reps }

    AppPanel(modifier = Modifier.fillMaxWidth()) {
        Column(
            modifier = Modifier.padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    text = DateTimeUtils.formatDate(sessionGroup.sessionDate),
                    style = MaterialTheme.typography.titleMedium,
                    modifier = Modifier.weight(1f),
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis
                )
                InfoPill(text = formattedStringResource(R.string.stats_sets, sessionGroup.sets.size))
            }

            Text(
                text = "${formattedPluralStringResource(R.plurals.progress_reps_value, totalReps, totalReps)} • " +
                    formattedStringResource(
                        R.string.stats_volume,
                        formatVolumeTotal(totalVolume, Locale.getDefault())
                    ),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant
            )

            HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.55f))

            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                Text(
                    text = stringResource(R.string.label_set_short),
                    modifier = Modifier.weight(1f),
                    style = MaterialTheme.typography.labelLarge
                )
                Text(
                    text = stringResource(R.string.label_weight_kg),
                    modifier = Modifier.weight(1f),
                    style = MaterialTheme.typography.labelLarge
                )
                Text(
                    text = stringResource(R.string.label_reps),
                    modifier = Modifier.weight(1f),
                    style = MaterialTheme.typography.labelLarge
                )
            }

            sessionGroup.sets.forEachIndexed { setIndex, set ->
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    Text(
                        text = formattedStringResource(R.string.label_set, setIndex + 1),
                        modifier = Modifier.weight(1f),
                        style = MaterialTheme.typography.bodyMedium
                    )
                    Text(
                        text = formatProgressWeight(set.weight),
                        modifier = Modifier.weight(1f),
                        style = MaterialTheme.typography.bodyMedium
                    )
                    Text(
                        text = set.reps.toString(),
                        modifier = Modifier.weight(1f),
                        style = MaterialTheme.typography.bodyMedium
                    )
                }
                if (setIndex < sessionGroup.sets.lastIndex) {
                    HorizontalDivider(
                        color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.45f)
                    )
                }
            }
        }
    }
}

/** A weight without a trailing ".0", with the app language's decimal separator ("92,5", "160"). */
internal fun formatProgressWeight(weight: Double, locale: Locale = Locale.getDefault()): String =
    NumberFormat.getNumberInstance(locale).apply {
        minimumFractionDigits = 0
        maximumFractionDigits = 2
    }.format(weight)
