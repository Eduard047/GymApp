package com.example.gymapp.ui.screens

import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.filled.Verified
import androidx.compose.material3.DatePicker
import androidx.compose.material3.DatePickerDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberDatePickerState
import androidx.compose.ui.semantics.CustomAccessibilityAction
import com.example.gymapp.data.entity.WorkoutExerciseWithDetails
import com.example.gymapp.data.repository.BestSetCandidate
import com.example.gymapp.data.repository.BestSetSelection
import com.example.gymapp.data.repository.VoiceWorkoutDraftParser
import com.example.gymapp.data.repository.WorkoutDataLimits
import com.example.gymapp.data.repository.normalizedWorkoutNote
import com.example.gymapp.ui.components.tabularDigits
import com.example.gymapp.ui.viewmodel.parseActiveWorkoutSetInput
import android.content.Context
import android.content.Intent
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.ExpandLess
import androidx.compose.material.icons.filled.ExpandMore
import com.example.gymapp.ui.components.GymIcons
import com.example.gymapp.ui.components.adaptiveScreenHorizontalPadding
import com.example.gymapp.ui.components.ShareUp
import com.example.gymapp.ui.theme.Button
import com.example.gymapp.ui.theme.accentMarkColor
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.TextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.example.gymapp.R
import com.example.gymapp.ui.components.GymToastDuration
import com.example.gymapp.ui.components.GymToastResult
import com.example.gymapp.ui.components.LocalGymToastController
import com.example.gymapp.data.entity.ExerciseEntity
import com.example.gymapp.data.entity.SetEntryEntity
import com.example.gymapp.data.repository.defaultContributionsForExercise
import com.example.gymapp.data.repository.SharedWorkoutLink
import com.example.gymapp.data.repository.SharedWorkoutPlan
import com.example.gymapp.garmin.ActivityWorkoutPresentation
import com.example.gymapp.garmin.ActivityWorkoutSource
import com.example.gymapp.garmin.GarminSetIntervalMetrics
import com.example.gymapp.garmin.parseActivityWorkoutPresentation
import com.example.gymapp.util.AppLanguage
import com.example.gymapp.garmin.GarminSetEvidenceMetrics
import com.example.gymapp.garmin.GarminSetHeartRateChartPoint
import com.example.gymapp.garmin.GarminWorkoutMetrics
import com.example.gymapp.garmin.hasSetIntervalDetails
import com.example.gymapp.garmin.parseGarminWorkoutPresentation
import com.example.gymapp.garmin.recoverySummary
import com.example.gymapp.garmin.rhythmSummary
import com.example.gymapp.garmin.setHeartRateChartPoints
import com.example.gymapp.garmin.setRecognitionSummary
import com.example.gymapp.garmin.totalHeartRateZoneSeconds
import com.example.gymapp.ui.components.AppPanel
import com.example.gymapp.ui.components.GymAlertDialog
import com.example.gymapp.ui.components.GymAlertDialogButton
import com.example.gymapp.ui.components.GymAlertDialogButtonRole
import com.example.gymapp.ui.components.ExerciseMuscleMap
import com.example.gymapp.ui.components.ExerciseMediaPreview
import com.example.gymapp.ui.components.HeroPanel
import com.example.gymapp.ui.components.HeroTone
import com.example.gymapp.ui.components.InfoPill
import com.example.gymapp.ui.components.MetricStrip
import com.example.gymapp.ui.components.MetricTile
import com.example.gymapp.ui.components.WorkoutComparisonCard
import com.example.gymapp.ui.theme.GymCompactShape
import com.example.gymapp.ui.theme.GymControlShape
import com.example.gymapp.ui.theme.GymSpacing
import com.example.gymapp.ui.util.localizedExerciseName
import com.example.gymapp.ui.viewmodel.WorkoutDetailEvent
import com.example.gymapp.ui.viewmodel.WorkoutDetailStagedRemoval
import com.example.gymapp.ui.viewmodel.WorkoutDetailUiState
import com.example.gymapp.util.DateTimeUtils
import com.example.gymapp.util.TimeOfDayFormat
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.launch
import java.text.NumberFormat
import java.util.Locale
import com.example.gymapp.util.formatVolumeTotal
import com.example.gymapp.util.keepNumberWithUnit
import com.example.gymapp.util.formattedStringResource
import com.example.gymapp.util.formattedPluralStringResource

// Apple system grey / blue / green / yellow / orange / red for non-text marks (zone bars and legend dots).
// Dark set: >= 3:1 on the dark surface.
private val GARMIN_ZONE_COLORS_DARK = listOf(
    Color(0xFF8E8E93),
    Color(0xFF0A84FF),
    Color(0xFF30D158),
    Color(0xFFFFD60A),
    Color(0xFFFF9F0A),
    Color(0xFFFF453A)
)

// Light set: the values the iPhone zone chart resolves to in light mode
// (system blue / yellow / orange, the theme's darker green and red).
private val GARMIN_ZONE_COLORS_LIGHT = listOf(
    Color(0xFF8E8E93),
    Color(0xFF007AFF),
    Color(0xFF1C7430),
    Color(0xFFFFCC00),
    Color(0xFFFF9500),
    Color(0xFFD70015)
)

@Composable
private fun garminZoneColors(): List<Color> =
    if (isSystemInDarkTheme()) GARMIN_ZONE_COLORS_DARK else GARMIN_ZONE_COLORS_LIGHT

internal data class WorkoutDetailControlVisibility(
    val showAddExercise: Boolean,
    val showEditDetails: Boolean,
    val showRemoveExercise: Boolean,
    val showAddSet: Boolean,
    val showSetActions: Boolean,
    val showDeleteWorkout: Boolean,
    val showRestTimer: Boolean,
    val showLogSetAndRest: Boolean
)

internal fun workoutDetailControlVisibility(
    isEditingWorkout: Boolean
): WorkoutDetailControlVisibility = WorkoutDetailControlVisibility(
    showAddExercise = isEditingWorkout,
    showEditDetails = isEditingWorkout,
    showRemoveExercise = isEditingWorkout,
    showAddSet = isEditingWorkout,
    showSetActions = isEditingWorkout,
    showDeleteWorkout = isEditingWorkout,
    showRestTimer = false,
    showLogSetAndRest = false
)

internal fun nextExpandedWorkoutExerciseId(
    currentExpandedExerciseId: Long?,
    selectedExerciseId: Long
): Long? = if (currentExpandedExerciseId == selectedExerciseId) {
    null
} else {
    selectedExerciseId
}

/** The last exercise of a saved workout cannot be removed; the whole workout is deleted instead. */
internal fun canRemoveWorkoutExercise(exerciseCount: Int): Boolean = exerciseCount > 1

/**
 * The picked calendar day (a UTC-midnight millis value, as Material's DatePicker reports it) at
 * the time of day of [existingMillis] in [zone]: editing the date keeps the workout's time.
 */
internal fun workoutDateWithPickedDay(
    existingMillis: Long,
    pickedUtcMillis: Long,
    zone: java.time.ZoneId = java.time.ZoneId.systemDefault()
): Long {
    val day = java.time.Instant.ofEpochMilli(pickedUtcMillis)
        .atZone(java.time.ZoneOffset.UTC)
        .toLocalDate()
    val time = java.time.Instant.ofEpochMilli(existingMillis).atZone(zone).toLocalTime()
    return java.time.LocalDateTime.of(day, time).atZone(zone).toInstant().toEpochMilli()
}

/** The UTC-midnight millis a DatePicker needs to preselect the local day of [existingMillis]. */
internal fun datePickerUtcMillisForWorkout(
    existingMillis: Long,
    zone: java.time.ZoneId = java.time.ZoneId.systemDefault()
): Long = java.time.Instant.ofEpochMilli(existingMillis)
    .atZone(zone)
    .toLocalDate()
    .atStartOfDay(java.time.ZoneOffset.UTC)
    .toInstant()
    .toEpochMilli()

/** Message line plus the link on its own line, like the iPhone share text. */
internal fun sharedWorkoutShareText(message: String, url: String): String = "$message\n$url"

internal fun shareWorkoutUrl(
    context: Context,
    url: String,
    chooserTitle: String
) {
    require(url.startsWith(SharedWorkoutLink.BASE_URL + "#workout="))
    require(url.length <= SharedWorkoutLink.BASE_URL.length + "#workout=".length +
        SharedWorkoutLink.MAX_ENCODED_LENGTH)
    val sendIntent = Intent(Intent.ACTION_SEND).apply {
        type = "text/plain"
        putExtra(Intent.EXTRA_SUBJECT, context.getString(R.string.share_workout_subject))
        putExtra(
            Intent.EXTRA_TEXT,
            sharedWorkoutShareText(context.getString(R.string.share_workout_message), url)
        )
    }
    context.startActivity(Intent.createChooser(sendIntent, chooserTitle))
}

@Composable
internal fun WorkoutDetailScreen(
    uiState: WorkoutDetailUiState,
    exerciseMediaOwnerKey: String,
    events: Flow<WorkoutDetailEvent>,
    onAddExerciseToWorkout: (Long) -> Unit,
    onCreateExercise: (suspend (String) -> Long)? = null,
    onAddSet: (Long) -> Unit,
    onDeleteSet: (SetEntryEntity) -> Unit,
    onConfirmDeleteSet: () -> Unit,
    onDismissDeleteSet: () -> Unit,
    onUndoStagedRemoval: () -> Unit = {},
    onDeleteSession: () -> Unit,
    onSessionDeleted: () -> Unit,
    onUpdateSet: (SetEntryEntity, String, String) -> Unit,
    onRemoveExercise: (Long) -> Unit = {},
    onUpdateSessionDetails: (Long, String) -> Unit = { _, _ -> },
    onShareWorkout: ((SharedWorkoutPlan) -> Unit)? = null,
    onEditModeChanged: (Boolean) -> Unit = {},
    modifier: Modifier = Modifier
) {
    val toastController = LocalGymToastController.current
    val context = LocalContext.current
    val is24Hour = remember(context) { TimeOfDayFormat.systemUses24Hour(context) }
    val coroutineScope = rememberCoroutineScope()
    var exerciseToRemoveId by remember { mutableStateOf<Long?>(null) }
    var confirmDeleteSession by remember { mutableStateOf(false) }
    var editingWorkoutSessionId by rememberSaveable { mutableStateOf<Long?>(null) }
    var expandedExerciseId by rememberSaveable { mutableStateOf<Long?>(null) }
    var expandedSetId by rememberSaveable { mutableStateOf<Long?>(null) }
    var areWatchMetricsExpanded by rememberSaveable { mutableStateOf(false) }
    val currentOnEditModeChanged by rememberUpdatedState(onEditModeChanged)
    val isAnyWorkoutEditing = editingWorkoutSessionId != null
    LaunchedEffect(isAnyWorkoutEditing) { currentOnEditModeChanged(isAnyWorkoutEditing) }
    DisposableEffect(Unit) { onDispose { currentOnEditModeChanged(false) } }

    // Undo bar for a set or exercise hidden by the view model (iOS pending deletion). It lives
    // exactly as long as the staged removal: the view model commits it on timeout / leaving, which
    // clears it and cancels this effect (dismissing the bar).
    val stagedRemoval = uiState.stagedRemoval
    val currentOnUndoStagedRemoval by rememberUpdatedState(onUndoStagedRemoval)
    LaunchedEffect(stagedRemoval) {
        val removal = stagedRemoval ?: return@LaunchedEffect
        val result = toastController.show(
            message = context.getString(
                when (removal) {
                    is WorkoutDetailStagedRemoval.Set -> R.string.message_set_deleted
                    is WorkoutDetailStagedRemoval.Exercise -> R.string.message_exercise_removed
                }
            ),
            actionLabel = context.getString(R.string.workout_detail_undo_action),
            duration = GymToastDuration.Indefinite
        )
        if (result == GymToastResult.ActionPerformed) currentOnUndoStagedRemoval()
    }

    LaunchedEffect(events, context) {
        events.collect { event ->
            when (event) {
                WorkoutDetailEvent.AddSetFailed -> {
                    toastController.show(
                        message = context.getString(R.string.message_add_set_failed)
                    )
                }

                WorkoutDetailEvent.AddExerciseFailed -> {
                    toastController.show(
                        message = context.getString(R.string.message_add_exercise_failed)
                    )
                }

                WorkoutDetailEvent.SetDeleted -> {
                    toastController.show(
                        message = context.getString(R.string.message_set_deleted)
                    )
                }

                WorkoutDetailEvent.SessionDeleted -> {
                    onSessionDeleted()
                }

                WorkoutDetailEvent.InvalidInput -> {
                    toastController.show(
                        message = context.getString(R.string.message_invalid_set_input)
                    )
                }

                WorkoutDetailEvent.DeleteTargetChanged -> {
                    toastController.show(
                        message = context.getString(R.string.message_delete_target_changed)
                    )
                }

                WorkoutDetailEvent.ExerciseRemoved -> {
                    toastController.show(
                        message = context.getString(R.string.message_exercise_removed)
                    )
                }

                WorkoutDetailEvent.RemoveExerciseFailed -> {
                    toastController.show(
                        message = context.getString(R.string.message_remove_exercise_failed)
                    )
                }

                WorkoutDetailEvent.DetailsSaved -> {
                    toastController.show(
                        message = context.getString(R.string.message_workout_details_saved)
                    )
                }

                WorkoutDetailEvent.DetailsInvalid -> {
                    toastController.show(
                        message = context.getString(R.string.message_workout_details_invalid)
                    )
                }

                WorkoutDetailEvent.DetailsSaveFailed -> {
                    toastController.show(
                        message = context.getString(R.string.message_workout_details_failed)
                    )
                }

                WorkoutDetailEvent.DeleteFailed -> {
                    toastController.show(
                        message = context.getString(R.string.message_delete_failed)
                    )
                }
            }
        }
    }

    Box(
        modifier = modifier.fillMaxSize()
    ) {
        val details = uiState.sessionDetails
        if (details == null) {
            AppPanel(
                modifier = Modifier
                    .padding(14.dp)
                    .fillMaxWidth(),
                highlighted = true
            ) {
                Text(
                    text = stringResource(R.string.empty_detail),
                    style = MaterialTheme.typography.titleMedium,
                    modifier = Modifier.padding(20.dp)
                )
            }
        } else {
            val isActivityOnly = details.workoutExercises.isEmpty() &&
                details.session.durationSeconds?.let { it > 0L } == true
            val isEditingWorkout = editingWorkoutSessionId == details.session.id
            val controls = workoutDetailControlVisibility(isEditingWorkout)
            val listState = rememberLazyListState()
            val toggleEditMode = {
                editingWorkoutSessionId = if (isEditingWorkout) {
                    expandedSetId = null
                    exerciseToRemoveId = null
                    confirmDeleteSession = false
                    onDismissDeleteSet()
                    null
                } else {
                    details.session.id
                }
            }
            val shareWorkout: () -> Unit = {
                runCatching {
                    val plan = SharedWorkoutLink.planFromSession(details)
                    if (onShareWorkout != null) {
                        onShareWorkout(plan)
                    } else {
                        shareWorkoutUrl(
                            context = context,
                            url = SharedWorkoutLink.buildUrl(plan.exercises),
                            chooserTitle = context.getString(R.string.action_share_workout)
                        )
                    }
                }.onFailure {
                    coroutineScope.launch {
                        toastController.show(
                            message = context.getString(R.string.message_share_workout_failed)
                        )
                    }
                }
            }
            val garminPresentation = remember(details.session.note, uiState.hasGarminReceipt) {
                parseGarminWorkoutPresentation(
                    note = details.session.note.orEmpty(),
                    hasGarminReceipt = uiState.hasGarminReceipt
                )
            }
            val garminMetrics = garminPresentation?.metrics
            val isGarminWorkout = garminMetrics != null
            // An activity-only workout is labelled by its real source; only a Garmin one keeps the Garmin card.
            val importedActivity = remember(
                details.session.note,
                uiState.hasGarminReceipt,
                isActivityOnly
            ) {
                if (isActivityOnly) {
                    parseActivityWorkoutPresentation(
                        note = details.session.note,
                        hasGarminReceipt = uiState.hasGarminReceipt
                    ).takeIf { it.source != ActivityWorkoutSource.Garmin }
                } else {
                    null
                }
            }
            // Cap the detail to the shared max content width and centre it in landscape / on tablets.
            val screenHorizontalPadding = adaptiveScreenHorizontalPadding()
            LazyColumn(
                state = listState,
                modifier = Modifier.fillMaxSize().imePadding(),
                contentPadding = androidx.compose.foundation.layout.PaddingValues(
                    start = screenHorizontalPadding,
                    top = GymSpacing.ScreenTop,
                    end = screenHorizontalPadding,
                    bottom = GymSpacing.ScreenBottom + WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
                ),
                verticalArrangement = Arrangement.spacedBy(GymSpacing.Large)
            ) {
                item {
                    val workoutTitle = remember(details.session.date, is24Hour) {
                        TimeOfDayFormat.formatWorkoutTitle(
                            details.session.date,
                            Locale.getDefault(),
                            is24Hour
                        )
                    }
                    if (importedActivity != null) {
                        ImportedActivityHeaderCard(
                            date = workoutTitle,
                            presentation = importedActivity,
                            durationSeconds = details.session.durationSeconds,
                            isEditing = isEditingWorkout,
                            onToggleEdit = toggleEditMode,
                            onDelete = { confirmDeleteSession = true }
                        )
                    } else if (garminMetrics != null) {
                        GarminWorkoutHeaderCard(
                            date = workoutTitle,
                            metrics = garminMetrics,
                            hasVerifiedGarminOrigin =
                                garminPresentation?.hasVerifiedGarminOrigin == true,
                            exerciseCount = details.workoutExercises.size,
                            setCount = details.workoutExercises.sumOf { it.sets.size },
                            isActivityOnly = isActivityOnly,
                            onShare = shareWorkout,
                            isEditing = isEditingWorkout,
                            showDelete = controls.showDeleteWorkout || isActivityOnly,
                            onToggleEdit = toggleEditMode,
                            onDelete = { confirmDeleteSession = true }
                        )
                    } else {
                        WorkoutHeaderCard(
                            date = workoutTitle,
                            note = details.session.note,
                            exerciseCount = details.workoutExercises.size,
                            setCount = details.workoutExercises.sumOf { it.sets.size },
                            volume = details.workoutExercises.sumOf { exercise ->
                                exercise.sets.sumOf { set -> set.weight * set.reps }
                            },
                            durationSeconds = details.session.durationSeconds,
                            isActivityOnly = isActivityOnly,
                            onShare = shareWorkout,
                            isEditing = isEditingWorkout,
                            showDelete = controls.showDeleteWorkout || isActivityOnly,
                            onToggleEdit = toggleEditMode,
                            onDelete = { confirmDeleteSession = true }
                        )
                    }
                }

                if (garminMetrics != null) {
                    item {
                        WatchMetricsDisclosureCard(
                            isActivityOnly = isActivityOnly,
                            expanded = areWatchMetricsExpanded,
                            onToggle = { areWatchMetricsExpanded = !areWatchMetricsExpanded }
                        )
                    }
                    if (areWatchMetricsExpanded) {
                        item {
                            GarminWorkoutMetricsCard(metrics = garminMetrics)
                        }
                        if (
                            garminMetrics.setIntervals.isNotEmpty() ||
                            garminMetrics.setEvidence.isNotEmpty()
                        ) {
                            item {
                                GarminWatchInsightsCard(metrics = garminMetrics)
                            }
                        }
                        if (garminMetrics.hasSetIntervalDetails()) {
                            item {
                                GarminSetIntervalsCard(metrics = garminMetrics)
                            }
                        }
                    }
                }

                uiState.workoutComparison?.let { comparison ->
                    item {
                        WorkoutComparisonCard(comparison = comparison)
                    }
                }

                if (controls.showEditDetails && !isActivityOnly) {
                    item {
                        WorkoutDetailsEditPanel(
                            sessionId = details.session.id,
                            dateMillis = details.session.date,
                            note = details.session.note,
                            noteEditable = !isGarminWorkout,
                            onSave = onUpdateSessionDetails
                        )
                    }
                }

                items(
                    items = details.workoutExercises,
                    key = { it.workoutExercise.id }
                ) { exerciseDetails ->
                    val workoutExerciseId = exerciseDetails.workoutExercise.id
                    SavedWorkoutExerciseCard(
                        exerciseDetails = exerciseDetails,
                        exerciseMediaOwnerKey = exerciseMediaOwnerKey,
                        isExpanded = expandedExerciseId == workoutExerciseId,
                        onToggleExpanded = {
                            expandedExerciseId = nextExpandedWorkoutExerciseId(
                                currentExpandedExerciseId = expandedExerciseId,
                                selectedExerciseId = workoutExerciseId
                            )
                        },
                        isGarminWorkout = isGarminWorkout,
                        controls = controls,
                        canRemoveExercise = canRemoveWorkoutExercise(details.workoutExercises.size),
                        personalRecordSetIds = uiState.personalRecordSetIds,
                        isAddingSet = workoutExerciseId in uiState.setAdditionsInFlight,
                        expandedSetId = expandedSetId,
                        onExpandedSetChange = { expandedSetId = it },
                        onUpdateSet = onUpdateSet,
                        onDeleteSet = onDeleteSet,
                        onAddSet = { onAddSet(workoutExerciseId) },
                        onRequestRemoveExercise = { exerciseToRemoveId = workoutExerciseId }
                    )
                }

                if (controls.showAddExercise) {
                    item {
                        ExerciseCatalogSelector(
                            selectedExerciseId = null,
                            exercises = uiState.availableExercisesToAdd,
                            frequentExerciseIds = uiState.frequentExerciseIds,
                            recentExerciseIds = uiState.recentExerciseIds,
                            exerciseWorkoutCounts = uiState.exerciseWorkoutCounts,
                            exerciseMuscleIds = uiState.exerciseMuscleIds,
                            exerciseMediaOwnerKey = exerciseMediaOwnerKey,
                            onExerciseSelected = onAddExerciseToWorkout,
                            onCreateExercise = onCreateExercise,
                            trigger = { openPicker ->
                                WorkoutFooterButton(
                                    label = stringResource(R.string.workout_detail_add_exercise_short),
                                    accessibilityLabel = stringResource(R.string.action_add_exercise),
                                    tinted = true,
                                    enabled = uiState.availableExercisesToAdd.isNotEmpty(),
                                    onClick = openPicker,
                                    modifier = Modifier.fillMaxWidth()
                                )
                            }
                        )
                    }
                }
            }
        }
    }

    val currentSessionId = uiState.sessionDetails?.session?.id
    val isEditingWorkout = currentSessionId != null && editingWorkoutSessionId == currentSessionId

    if (isEditingWorkout) {
        val removalTarget = exerciseToRemoveId?.let { targetId ->
            uiState.sessionDetails?.workoutExercises?.firstOrNull {
                it.workoutExercise.id == targetId
            }
        }
        if (removalTarget != null) {
            WorkoutRemoveExerciseDialog(
                exerciseName = localizedExerciseName(removalTarget.exercise.name),
                recordedCount = removalTarget.sets.size,
                onConfirm = {
                    exerciseToRemoveId = null
                    onRemoveExercise(removalTarget.workoutExercise.id)
                },
                onDismiss = { exerciseToRemoveId = null }
            )
        }
    }

    if (isEditingWorkout) {
        uiState.pendingSetDeletion?.let { snapshot ->
            SetDeleteConfirmationDialog(
                snapshot = snapshot,
                isDeleting = uiState.isSetDeletionInProgress,
                error = uiState.setDeletionError,
                onDismiss = onDismissDeleteSet,
                onConfirm = onConfirmDeleteSet
            )
        }
    }

    val isActivityOnlyWorkout = uiState.sessionDetails?.let { details ->
        details.workoutExercises.isEmpty() &&
            details.session.durationSeconds?.let { it > 0L } == true
    } == true
    if (confirmDeleteSession && (isEditingWorkout || isActivityOnlyWorkout)) {
        GymAlertDialog(
            onDismissRequest = { confirmDeleteSession = false },
            title = stringResource(R.string.dialog_delete_workout_title),
            text = { Text(text = stringResource(R.string.dialog_delete_workout_message)) },
            confirmButton = {
                GymAlertDialogButton(
                    onClick = {
                        confirmDeleteSession = false
                        onDeleteSession()
                    },
                    role = GymAlertDialogButtonRole.Destructive
                ) {
                    Text(text = stringResource(R.string.action_delete))
                }
            },
            dismissButton = {
                GymAlertDialogButton(
                    onClick = { confirmDeleteSession = false },
                    role = GymAlertDialogButtonRole.Cancel
                ) {
                    Text(text = stringResource(R.string.dialog_cancel))
                }
            }
        )
    }
}

@Composable
private fun WorkoutHeaderCard(
    date: String,
    note: String?,
    exerciseCount: Int,
    setCount: Int,
    volume: Double,
    durationSeconds: Long?,
    isActivityOnly: Boolean,
    onShare: () -> Unit,
    isEditing: Boolean,
    showDelete: Boolean,
    onToggleEdit: () -> Unit,
    onDelete: () -> Unit
) {
    val summaryLine = if (isActivityOnly) {
        stringResource(R.string.garmin_free_workout_summary)
    } else {
        workoutHeaderMetricParts(
            exerciseCountLabel = formattedPluralStringResource(
                R.plurals.saved_workout_exercise_count,
                exerciseCount,
                exerciseCount
            ),
            setCountLabel = formattedPluralStringResource(
                R.plurals.saved_workout_set_count,
                setCount,
                setCount
            ),
            volume = volume,
            volumeLabel = keepNumberWithUnit(
                formattedStringResource(
                    R.string.today_history_volume_kg,
                    formatVolumeTotal(volume, Locale.getDefault())
                )
            ),
            durationSeconds = durationSeconds,
            durationLabel = keepNumberWithUnit(formatWorkoutDuration(durationSeconds ?: 0L))
        ).joinToString("\u00A0· ")
    }
    val noteText = note?.takeIf { it.isNotBlank() && !isActivityOnly }
    HeroPanel(
        modifier = Modifier.fillMaxWidth(),
        contentPadding = 16.dp
    ) {
        Column(
            verticalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                Text(
                    text = date,
                    style = MaterialTheme.typography.titleLarge,
                    fontWeight = FontWeight.Bold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f)
                )
                if (!isActivityOnly) {
                    IconButton(onClick = onShare) {
                        Icon(
                            imageVector = GymIcons.ShareUp,
                            contentDescription = stringResource(R.string.action_share_workout)
                        )
                    }
                }
                if (showDelete) {
                    IconButton(onClick = onDelete) {
                        Icon(
                            imageVector = Icons.Default.Delete,
                            contentDescription = formattedStringResource(
                                R.string.cd_delete_workout_on,
                                date
                            )
                        )
                    }
                }
            }
            // iPhone shows the note as the subtitle (no prefix, no line cap) above the metrics line.
            noteText?.let {
                Text(
                    text = it,
                    style = MaterialTheme.typography.bodyMedium,
                    color = HeroTone.supporting
                )
            }
            Text(
                text = summaryLine,
                // Medium weight and tabular digits like the iPhone metrics line.
                style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.Medium).tabularDigits(),
                color = HeroTone.supporting
            )
            WorkoutEditModeButton(
                isEditing = isEditing,
                isActivityOnly = isActivityOnly,
                onToggleEdit = onToggleEdit
            )
        }
    }
}

/** Header summary parts in iPhone order (exercises, sets, duration, volume); duration is omitted when null or not positive and volume when not positive. */
internal fun workoutHeaderMetricParts(
    exerciseCountLabel: String,
    setCountLabel: String,
    volume: Double,
    volumeLabel: String,
    durationSeconds: Long?,
    durationLabel: String
): List<String> = buildList {
    add(exerciseCountLabel)
    add(setCountLabel)
    if (durationSeconds != null && durationSeconds > 0L) add(durationLabel)
    if (volume > 0.0) add(volumeLabel)
}

/** Per-exercise summary parts after the set count; volume is omitted when not positive. */
internal fun savedExerciseSummaryParts(
    repsLabel: String,
    volume: Double,
    volumeLabel: String
): List<String> = buildList {
    add(repsLabel)
    if (volume > 0.0) add(volumeLabel)
}

@Composable
internal fun formatWorkoutDuration(totalSeconds: Long): String {
    // One duration format app-wide ("12 min", "1 h 5 min"); never shorter than a minute.
    val locale = androidx.compose.ui.platform.LocalConfiguration.current.locales[0]
        ?: java.util.Locale.getDefault()
    return workoutDurationText(totalSeconds, locale)
}

/** Spoken form of [formatWorkoutDuration] for TalkBack: "1 hour 5 minutes" instead of "1 h 5 min". */
@Composable
internal fun workoutDurationSpoken(totalSeconds: Long): String {
    val seconds = totalSeconds.coerceAtLeast(60L)
    val hours = (seconds / 3600).toInt()
    val minutes = (seconds % 3600 / 60).toInt()
    val hoursText = formattedPluralStringResource(R.plurals.metric_duration_hours_cd, hours, hours)
    val minutesText = formattedPluralStringResource(R.plurals.metric_duration_minutes_cd, minutes, minutes)
    return when {
        hours == 0 -> minutesText
        minutes == 0 -> hoursText
        else -> formattedStringResource(R.string.metric_duration_hours_minutes_cd, hoursText, minutesText)
    }
}

/** Pure core of [formatWorkoutDuration]: compact duration, never shorter than a minute. */
internal fun workoutDurationText(totalSeconds: Long, locale: java.util.Locale): String =
    DateTimeUtils.formatCompactDuration(totalSeconds.coerceAtLeast(60L), locale)

@Composable
private fun GarminWorkoutHeaderCard(
    date: String,
    metrics: GarminWorkoutMetrics,
    hasVerifiedGarminOrigin: Boolean,
    exerciseCount: Int,
    setCount: Int,
    isActivityOnly: Boolean,
    onShare: () -> Unit,
    isEditing: Boolean,
    showDelete: Boolean,
    onToggleEdit: () -> Unit,
    onDelete: () -> Unit
) {
    HeroPanel(
        modifier = Modifier.fillMaxWidth(),
        contentPadding = 16.dp
    ) {
        Column(
            verticalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                Column(modifier = Modifier.weight(1f)) {
                    Text(
                        text = stringResource(
                            if (isActivityOnly) {
                                R.string.garmin_free_workout_title
                            } else if (hasVerifiedGarminOrigin) {
                                R.string.garmin_workout_title
                            } else {
                                R.string.garmin_workout_format_title
                            }
                        ),
                        style = MaterialTheme.typography.titleLarge,
                        fontWeight = FontWeight.Bold,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis
                    )
                    Text(
                        text = formattedStringResource(
                            if (hasVerifiedGarminOrigin) {
                                R.string.garmin_workout_synced_from
                            } else {
                                R.string.garmin_workout_note_derived_from
                            },
                            date
                        ),
                        style = MaterialTheme.typography.bodySmall,
                        color = HeroTone.supporting,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }
                if (!isActivityOnly) {
                    IconButton(onClick = onShare) {
                        Icon(
                            imageVector = GymIcons.ShareUp,
                            contentDescription = stringResource(R.string.action_share_workout)
                        )
                    }
                }
                if (showDelete) {
                    IconButton(onClick = onDelete) {
                        Icon(
                            imageVector = Icons.Default.Delete,
                            contentDescription = formattedStringResource(
                                R.string.cd_delete_workout_on,
                                date
                            )
                        )
                    }
                }
            }
            Row(
                modifier = Modifier.fillMaxWidth().height(IntrinsicSize.Min),
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                // A tile is shown only when its value exists (no placeholder tiles), like iPhone.
                metrics.durationSeconds?.let { duration ->
                    MetricTile(
                        label = stringResource(R.string.garmin_metric_duration),
                        value = formatGarminDuration(duration),
                        modifier = Modifier.weight(1f),
                        onHero = true
                    )
                }
                if (isActivityOnly) {
                    metrics.gymCalories?.let { gymCalories ->
                        MetricTile(
                            label = stringResource(R.string.garmin_metric_gym_kcal),
                            value = gymCalories.toString(),
                            modifier = Modifier.weight(1f),
                            onHero = true
                        )
                    }
                } else {
                    MetricTile(
                        label = stringResource(R.string.garmin_metric_logged),
                        value = formattedPluralStringResource(
                            R.plurals.saved_workout_set_count,
                            setCount,
                            setCount
                        ),
                        modifier = Modifier.weight(1f),
                        onHero = true
                    )
                }
            }
            Text(
                text = if (isActivityOnly) {
                    stringResource(R.string.garmin_free_workout_summary)
                } else {
                    formattedPluralStringResource(
                        R.plurals.saved_workout_exercise_count,
                        exerciseCount,
                        exerciseCount
                    ) + " · " + stringResource(
                        if (hasVerifiedGarminOrigin) {
                            R.string.garmin_synced_sets_hint
                        } else {
                            R.string.garmin_note_derived_sets_hint
                        }
                    )
                },
                style = MaterialTheme.typography.bodySmall,
                color = HeroTone.supporting
            )
            if (!isActivityOnly) {
                val completedSetCount = metrics.completedSetCount
                completedSetCount?.let { completed ->
                    metrics.plannedSetCount
                        ?.takeIf { planned -> planned > completed }
                        ?.let { plannedSetCount ->
                            Text(
                                text = formattedStringResource(
                                    R.string.garmin_partial_sets_status,
                                    completed,
                                    plannedSetCount
                                ),
                                style = MaterialTheme.typography.labelLarge,
                                color = HeroTone.title
                            )
                        }
                }
            }
            WorkoutEditModeButton(
                isEditing = isEditing,
                isActivityOnly = isActivityOnly,
                onToggleEdit = onToggleEdit
            )
        }
    }
}

/** String resource naming the real source of an activity-only workout; "Garmin" only for Garmin. */
internal fun activityWorkoutSourceTitleRes(source: ActivityWorkoutSource): Int = when (source) {
    ActivityWorkoutSource.Garmin -> R.string.garmin_free_workout_title
    ActivityWorkoutSource.HealthConnect -> R.string.activity_workout_health_connect_title
    ActivityWorkoutSource.AppleHealth -> R.string.activity_workout_apple_health_title
    ActivityWorkoutSource.WearOs -> R.string.activity_workout_wear_os_title
    ActivityWorkoutSource.AppleWatch -> R.string.activity_workout_apple_watch_title
    ActivityWorkoutSource.Unknown -> R.string.activity_workout_free_title
}

/** Row and detail subtitle of an activity-only workout: its source, then the activity type when the import knows it. */
@Composable
internal fun activityWorkoutSourceLabel(presentation: ActivityWorkoutPresentation): String {
    val source = stringResource(activityWorkoutSourceTitleRes(presentation.source))
    val locale = androidx.compose.ui.platform.LocalConfiguration.current.locales[0]
        ?: Locale.getDefault()
    val type = presentation.typeLabel(AppLanguage.fromTag(locale.language) ?: AppLanguage.EN)
    return if (type.isNullOrBlank()) source else "$source · $type"
}

/**
 * Hero of an activity-only workout that did not come from Garmin (Health Connect, Apple Health,
 * Wear OS, Apple Watch): date, source and type, then the stored metrics as tiles in iPhone order
 * (duration, kcal, average and maximum heart rate). A tile exists only when its value does.
 */
@Composable
private fun ImportedActivityHeaderCard(
    date: String,
    presentation: ActivityWorkoutPresentation,
    durationSeconds: Long?,
    isEditing: Boolean,
    onToggleEdit: () -> Unit,
    onDelete: () -> Unit
) {
    // Largest text sizes: one tile per row and a two-line date, as on iOS (a half-width tile cuts "Длительность").
    val largeText = androidx.compose.ui.platform.LocalDensity.current.fontScale >= 1.5f
    val tileColumns = if (largeText) 1 else 2
    // Label, shown value, spoken value (full words: TalkBack reads "bpm" or "1 h 5 min" letter by letter).
    val tiles = mutableListOf<Triple<String, String, String>>()
    val duration = (durationSeconds ?: presentation.durationSeconds)?.takeIf { it > 0L }
    if (duration != null) {
        tiles += Triple(
            stringResource(R.string.garmin_metric_duration),
            keepNumberWithUnit(formatWorkoutDuration(duration)),
            workoutDurationSpoken(duration)
        )
    }
    val kilocalories = presentation.kilocalories
    if (kilocalories != null) {
        tiles += Triple(
            stringResource(R.string.activity_metric_calories),
            keepNumberWithUnit(formattedStringResource(R.string.activity_metric_kcal_value, kilocalories)),
            formattedPluralStringResource(R.plurals.metric_kcal_cd, kilocalories, kilocalories)
        )
    }
    val averageHeartRate = presentation.averageHeartRate
    if (averageHeartRate != null) {
        tiles += Triple(
            stringResource(R.string.garmin_metric_avg_hr),
            keepNumberWithUnit(formattedStringResource(R.string.garmin_metric_bpm_value, averageHeartRate)),
            formattedPluralStringResource(R.plurals.metric_bpm_cd, averageHeartRate, averageHeartRate)
        )
    }
    val maximumHeartRate = presentation.maximumHeartRate
    if (maximumHeartRate != null) {
        tiles += Triple(
            stringResource(R.string.garmin_metric_max_hr),
            keepNumberWithUnit(formattedStringResource(R.string.garmin_metric_bpm_value, maximumHeartRate)),
            formattedPluralStringResource(R.plurals.metric_bpm_cd, maximumHeartRate, maximumHeartRate)
        )
    }
    HeroPanel(
        modifier = Modifier.fillMaxWidth(),
        contentPadding = 16.dp
    ) {
        Column(
            verticalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                Column(
                    modifier = Modifier.weight(1f),
                    verticalArrangement = Arrangement.spacedBy(2.dp)
                ) {
                    Text(
                        text = date,
                        style = MaterialTheme.typography.titleLarge,
                        fontWeight = FontWeight.Bold,
                        maxLines = if (largeText) 2 else 1,
                        overflow = TextOverflow.Ellipsis
                    )
                    Text(
                        text = activityWorkoutSourceLabel(presentation),
                        style = MaterialTheme.typography.bodyMedium,
                        color = HeroTone.supporting
                    )
                }
                IconButton(onClick = onDelete) {
                    Icon(
                        imageVector = Icons.Default.Delete,
                        contentDescription = formattedStringResource(
                            R.string.cd_delete_workout_on,
                            date
                        )
                    )
                }
            }
            tiles.chunked(tileColumns).forEach { rowTiles ->
                Row(
                    modifier = Modifier.fillMaxWidth().height(IntrinsicSize.Min),
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    rowTiles.forEach { (label, value, spokenValue) ->
                        MetricTile(
                            label = label,
                            value = value,
                            modifier = Modifier.weight(1f),
                            onHero = true,
                            valueDescription = spokenValue
                        )
                    }
                    if (tileColumns == 2 && rowTiles.size == 1 && tiles.size > 1) {
                        androidx.compose.foundation.layout.Spacer(modifier = Modifier.weight(1f))
                    }
                }
            }
            if (tiles.isNotEmpty()) {
                // Shown only together with the tiles, so "metrics are saved" is always true.
                Text(
                    text = stringResource(R.string.activity_workout_metrics_saved_hint),
                    style = MaterialTheme.typography.bodySmall,
                    color = HeroTone.supporting
                )
            }
            WorkoutEditModeButton(
                isEditing = isEditing,
                isActivityOnly = true,
                onToggleEdit = onToggleEdit
            )
        }
    }
}

@Composable
private fun WorkoutEditModeButton(
    isEditing: Boolean,
    isActivityOnly: Boolean,
    onToggleEdit: () -> Unit
) {
    // Plain text action like the iPhone "Edit" bar button: a filled pill under the summary outweighed the date title.
    TextButton(
        onClick = onToggleEdit,
        // Grows with the text so a long label wraps instead of being clipped at large font sizes.
        modifier = Modifier.heightIn(min = 44.dp),
        contentPadding = PaddingValues(horizontal = 0.dp, vertical = 8.dp),
        colors = ButtonDefaults.textButtonColors(contentColor = HeroTone.actionLabel)
    ) {
        Icon(
            imageVector = if (isEditing) Icons.Default.Close else Icons.Default.Edit,
            contentDescription = null
        )
        Text(
            text = stringResource(
                if (isEditing) {
                    R.string.action_finish_editing_workout
                } else if (isActivityOnly) {
                    R.string.action_complete_free_workout
                } else {
                    R.string.action_edit_workout
                }
            ),
            modifier = Modifier.padding(start = 8.dp)
        )
    }
}

@Composable
private fun WatchMetricsDisclosureCard(
    isActivityOnly: Boolean,
    expanded: Boolean,
    onToggle: () -> Unit
) {
    AppPanel(
        modifier = Modifier.fillMaxWidth(),
        highlighted = true
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(16.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Column(
                modifier = Modifier.weight(1f),
                verticalArrangement = Arrangement.spacedBy(3.dp)
            ) {
                Text(
                    text = stringResource(R.string.garmin_watch_metrics_section_title),
                    style = MaterialTheme.typography.titleMedium,
                    fontWeight = FontWeight.Bold
                )
                Text(
                    text = stringResource(
                        if (isActivityOnly) R.string.garmin_free_metrics_supporting
                        else R.string.garmin_watch_metrics_section_supporting
                    ),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
            IconButton(onClick = onToggle) {
                Icon(
                    imageVector = if (expanded) {
                        Icons.Default.ExpandLess
                    } else {
                        Icons.Default.ExpandMore
                    },
                    contentDescription = stringResource(
                        if (expanded) {
                            R.string.cd_collapse_watch_metrics
                        } else {
                            R.string.cd_expand_watch_metrics
                        }
                    )
                )
            }
        }
    }
}

@Composable
private fun GarminWorkoutMetricsCard(metrics: GarminWorkoutMetrics) {
    AppPanel(modifier = Modifier.fillMaxWidth()) {
        Column(
            modifier = Modifier.padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Text(
                text = stringResource(R.string.garmin_metrics_title),
                style = MaterialTheme.typography.titleLarge,
                fontWeight = FontWeight.Bold
            )
            if (metrics.gymCalories != null || metrics.garminCalories != null) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    metrics.gymCalories?.let { gymCalories ->
                        GarminMetricCell(
                            label = stringResource(R.string.garmin_metric_gym_kcal),
                            value = gymCalories.toString(),
                            helper = stringResource(R.string.garmin_metric_our_formula),
                            modifier = Modifier.weight(1f)
                        )
                    }
                    metrics.garminCalories?.let { garminCalories ->
                        GarminMetricCell(
                            label = stringResource(R.string.garmin_metric_garmin_kcal),
                            value = garminCalories.toString(),
                            helper = stringResource(R.string.garmin_metric_system),
                            modifier = Modifier.weight(1f)
                        )
                    }
                }
            }
            if (metrics.averageHeartRate != null || metrics.maximumHeartRate != null) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    metrics.averageHeartRate?.let { averageHeartRate ->
                        GarminMetricCell(
                            label = stringResource(R.string.garmin_metric_avg_hr),
                            value = formattedStringResource(
                                R.string.garmin_metric_bpm_value,
                                averageHeartRate
                            ),
                            helper = metrics.durationSeconds?.let(::formatGarminDuration)
                                ?.let { formattedStringResource(R.string.garmin_metric_duration_value, it) }
                                ?: stringResource(R.string.garmin_metric_heart_rate),
                            modifier = Modifier.weight(1f)
                        )
                    }
                    metrics.maximumHeartRate?.let { maximumHeartRate ->
                        GarminMetricCell(
                            label = stringResource(R.string.garmin_metric_max_hr),
                            value = formattedStringResource(
                                R.string.garmin_metric_bpm_value,
                                maximumHeartRate
                            ),
                            helper = stringResource(R.string.garmin_metric_heart_rate),
                            modifier = Modifier.weight(1f)
                        )
                    }
                }
            }
            metrics.endingHeartRateZone?.let { endingZone ->
                GarminMetricCell(
                    label = stringResource(R.string.garmin_metric_ending_zone),
                    value = "Z$endingZone",
                    helper = stringResource(R.string.garmin_metric_ending_zone_helper),
                    modifier = Modifier.fillMaxWidth()
                )
            }
            if (metrics.averageHeartRate != null || metrics.maximumHeartRate != null) {
                GarminHeartRateVisual(metrics = metrics)
            }
            if (metrics.gymCalories != null && metrics.garminCalories != null) {
                GarminMetricCell(
                    label = stringResource(R.string.garmin_metric_kcal_gap),
                    value = metrics.calorieGapLabel(),
                    helper = stringResource(R.string.garmin_metric_gym_vs_garmin),
                    modifier = Modifier.fillMaxWidth()
                )
            }
            if (metrics.gymCalories != null || metrics.garminCalories != null) {
                Text(
                    text = stringResource(R.string.garmin_kcal_explainer),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
        }
    }
}

@Composable
private fun GarminWatchInsightsCard(metrics: GarminWorkoutMetrics) {
    val rhythm = remember(metrics.setIntervals) { metrics.rhythmSummary() }
    val zoneSeconds = remember(metrics.setIntervals) { metrics.totalHeartRateZoneSeconds() }
    val recognition = remember(metrics.setEvidence, metrics.setIntervals) {
        metrics.setRecognitionSummary()
    }
    val recovery = remember(metrics.setEvidence, metrics.setIntervals) {
        metrics.recoverySummary()
    }
    val heartRatePoints = remember(metrics.setEvidence, metrics.setIntervals) {
        metrics.setHeartRateChartPoints()
    }

    AppPanel(modifier = Modifier.fillMaxWidth()) {
        Column(
            modifier = Modifier.padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            Text(
                text = stringResource(R.string.garmin_watch_insights_title),
                style = MaterialTheme.typography.titleLarge,
                fontWeight = FontWeight.Bold
            )
            Text(
                text = stringResource(R.string.garmin_watch_insights_supporting),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant
            )
            if (heartRatePoints.isNotEmpty()) {
                GarminSetHeartRateOverview(points = heartRatePoints)
            }
            rhythm?.let {
                GarminWorkoutRhythmVisual(metrics = metrics, rhythm = it)
            }
            if (zoneSeconds.isNotEmpty()) {
                GarminZoneDistribution(zoneSeconds = zoneSeconds)
            }
            if (recognition != null || recovery != null) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    recognition?.let { summary ->
                        GarminMetricCell(
                            label = stringResource(R.string.garmin_detection_confidence),
                            value = formattedStringResource(
                                R.string.garmin_detection_confidence_value,
                                summary.averageConfidence
                            ),
                            helper = formattedPluralStringResource(
                                R.plurals.garmin_sets_with_evidence,
                                summary.measuredSetCount,
                                summary.measuredSetCount
                            ),
                            modifier = Modifier.weight(1f)
                        )
                    }
                    recovery?.let { summary ->
                        GarminMetricCell(
                            label = stringResource(R.string.garmin_recovery_hr_drop),
                            value = formattedStringResource(
                                R.string.garmin_recovery_hr_drop_value,
                                summary.medianHeartRateDrop
                            ),
                            helper = formattedPluralStringResource(
                                R.plurals.garmin_recovery_median_sets,
                                summary.measuredSetCount,
                                summary.measuredSetCount
                            ),
                            modifier = Modifier.weight(1f)
                        )
                    }
                }
            }
            recognition?.lowConfidenceSetNumbers
                ?.takeIf { it.isNotEmpty() }
                ?.let { lowConfidenceSets ->
                    Text(
                        text = formattedStringResource(
                            R.string.garmin_review_low_confidence_sets,
                            lowConfidenceSets.joinToString { "S$it" }
                        ),
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.error
                    )
                }
            if (recognition != null) {
                Text(
                    text = stringResource(R.string.garmin_detection_confidence_explainer),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
        }
    }
}

@Composable
private fun GarminSetHeartRateOverview(points: List<GarminSetHeartRateChartPoint>) {
    val readings = points.flatMap(GarminSetHeartRateChartPoint::readings)
    if (readings.isEmpty()) return

    val firstSetNumber = points.minOf(GarminSetHeartRateChartPoint::setNumber)
    val lastSetNumber = points.maxOf(GarminSetHeartRateChartPoint::setNumber)
    val minimumReading = readings.minOrNull() ?: return
    val maximumReading = readings.maxOrNull() ?: return
    var chartMinimum = (minimumReading - 10).coerceAtLeast(1)
    var chartMaximum = (maximumReading + 10).coerceAtMost(240)
    if (chartMaximum - chartMinimum < 20) {
        chartMinimum = (chartMaximum - 20).coerceAtLeast(1)
        chartMaximum = (chartMinimum + 20).coerceAtMost(240)
        chartMinimum = (chartMaximum - 20).coerceAtLeast(1)
    }

    val startColor = accentMarkColor()
    val peakColor = MaterialTheme.colorScheme.tertiary
    val endColor = MaterialTheme.colorScheme.secondary
    val rangeColor = MaterialTheme.colorScheme.outline
    val gridColor = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.7f)
    val accessibilityDescription = formattedPluralStringResource(
        R.plurals.garmin_set_hr_overview_accessibility,
        points.size,
        points.size,
        minimumReading,
        maximumReading
    )

    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Text(
                text = stringResource(R.string.garmin_set_hr_overview_title),
                style = MaterialTheme.typography.labelLarge,
                modifier = Modifier.weight(1f)
            )
            Text(
                text = formattedStringResource(
                    R.string.garmin_set_hr_overview_range,
                    minimumReading,
                    maximumReading
                ),
                style = MaterialTheme.typography.labelMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant
            )
        }
        Canvas(
            modifier = Modifier
                .fillMaxWidth()
                .height(142.dp)
                .clip(GymCompactShape)
                .background(MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.42f))
                .padding(horizontal = 12.dp, vertical = 12.dp)
                .semantics { contentDescription = accessibilityDescription }
        ) {
            val left = 8f
            val right = size.width - 8f
            val top = 8f
            val bottom = size.height - 8f
            val chartHeight = (bottom - top).coerceAtLeast(1f)
            val chartWidth = (right - left).coerceAtLeast(1f)

            fun xFor(setNumber: Int): Float = if (firstSetNumber == lastSetNumber) {
                left + chartWidth / 2f
            } else {
                left + (
                    (setNumber - firstSetNumber).toFloat() /
                        (lastSetNumber - firstSetNumber).toFloat()
                ) * chartWidth
            }

            fun yFor(value: Int): Float {
                val normalized = (
                    (value - chartMinimum).toFloat() /
                        (chartMaximum - chartMinimum).toFloat()
                ).coerceIn(0f, 1f)
                return bottom - normalized * chartHeight
            }

            listOf(0f, 0.5f, 1f).forEach { fraction ->
                val y = top + chartHeight * fraction
                drawLine(
                    color = gridColor,
                    start = Offset(left, y),
                    end = Offset(right, y),
                    strokeWidth = 2f,
                    cap = StrokeCap.Round
                )
            }

            points.forEach { point ->
                val x = xFor(point.setNumber)
                val setReadings = point.readings
                val setMinimum = setReadings.minOrNull()
                val setMaximum = setReadings.maxOrNull()
                if (setReadings.size > 1 && setMinimum != null && setMaximum != null) {
                    drawLine(
                        color = rangeColor,
                        start = Offset(x, yFor(setMinimum)),
                        end = Offset(x, yFor(setMaximum)),
                        strokeWidth = 5f,
                        cap = StrokeCap.Round
                    )
                }
                point.startHeartRate?.let { value ->
                    drawCircle(
                        color = startColor,
                        radius = 6f,
                        center = Offset(x - 5f, yFor(value))
                    )
                }
                point.peakHeartRate?.let { value ->
                    drawCircle(
                        color = peakColor,
                        radius = 7f,
                        center = Offset(x, yFor(value))
                    )
                }
                point.endHeartRate?.let { value ->
                    drawCircle(
                        color = endColor,
                        radius = 6f,
                        center = Offset(x + 5f, yFor(value))
                    )
                }
            }
        }
        if (firstSetNumber == lastSetNumber) {
            Text(
                text = "S$firstSetNumber",
                modifier = Modifier.align(Alignment.CenterHorizontally),
                style = MaterialTheme.typography.labelSmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant
            )
        } else {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween
            ) {
                Text(
                    text = "S$firstSetNumber",
                    style = MaterialTheme.typography.labelSmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
                Text(
                    text = "S$lastSetNumber",
                    style = MaterialTheme.typography.labelSmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
        }
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            GarminHeartRateLegendItem(
                label = stringResource(R.string.garmin_set_hr_start),
                color = startColor,
                modifier = Modifier.weight(1f)
            )
            GarminHeartRateLegendItem(
                label = stringResource(R.string.garmin_set_hr_peak),
                color = peakColor,
                modifier = Modifier.weight(1f)
            )
            GarminHeartRateLegendItem(
                label = stringResource(R.string.garmin_set_hr_end),
                color = endColor,
                modifier = Modifier.weight(1f)
            )
        }
        Text(
            text = stringResource(R.string.garmin_set_hr_overview_supporting),
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant
        )
    }
}

@Composable
private fun GarminHeartRateLegendItem(
    label: String,
    color: Color,
    modifier: Modifier = Modifier
) {
    Row(
        modifier = modifier,
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(5.dp)
    ) {
        Box(
            modifier = Modifier
                .size(8.dp)
                .clip(CircleShape)
                .background(color)
        )
        Text(
            text = label,
            style = MaterialTheme.typography.labelSmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
    }
}

@Composable
private fun GarminWorkoutRhythmVisual(
    metrics: GarminWorkoutMetrics,
    rhythm: com.example.gymapp.garmin.GarminWorkoutRhythmSummary
) {
    val intervals = metrics.setIntervals
    val finalEnd = intervals.lastOrNull()?.endOffsetSeconds ?: return
    val scaleSeconds = maxOf(metrics.durationSeconds ?: finalEnd, finalEnd).coerceAtLeast(1L)
    val activeColor = accentMarkColor()
    val trackColor = MaterialTheme.colorScheme.surfaceVariant
    val timelineDescription = formattedStringResource(
        R.string.garmin_timeline_accessibility,
        intervals.size,
        formatGarminDuration(rhythm.activeSetSeconds),
        formatGarminDuration(rhythm.betweenSetSeconds)
    )
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(
            text = stringResource(R.string.garmin_workout_rhythm_title),
            style = MaterialTheme.typography.labelLarge
        )
        Canvas(
            modifier = Modifier
                .fillMaxWidth()
                .height(34.dp)
                .semantics { contentDescription = timelineDescription }
        ) {
            val cornerRadius = CornerRadius(size.height / 2f, size.height / 2f)
            drawRoundRect(
                color = trackColor,
                size = size,
                cornerRadius = cornerRadius
            )
            intervals.forEach { interval ->
                val left = (interval.startOffsetSeconds.toFloat() / scaleSeconds) * size.width
                val right = (interval.endOffsetSeconds.toFloat() / scaleSeconds) * size.width
                val width = (right - left).coerceAtLeast(3f)
                drawRoundRect(
                    color = activeColor,
                    topLeft = Offset(left.coerceAtMost(size.width - 1f), 0f),
                    size = Size(width.coerceAtMost(size.width - left), size.height),
                    cornerRadius = cornerRadius
                )
            }
        }
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween
        ) {
            Text(
                text = formattedStringResource(
                    R.string.garmin_active_set_time,
                    formatGarminDuration(rhythm.activeSetSeconds)
                ),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.primary
            )
            Text(
                text = formattedStringResource(
                    R.string.garmin_between_set_time,
                    formatGarminDuration(rhythm.betweenSetSeconds)
                ),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant
            )
        }
        Text(
            text = stringResource(R.string.garmin_workout_rhythm_helper),
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant
        )
    }
}

@Composable
private fun GarminZoneDistribution(zoneSeconds: List<Long>) {
    val zoneColors = garminZoneColors()
    val totalSeconds = zoneSeconds.sum().takeIf { it > 0L } ?: return
    val zoneSummary = zoneSeconds.mapIndexedNotNull { zone, seconds ->
        seconds.takeIf { it > 0L }?.let {
            val label = if (zone == 0) {
                stringResource(R.string.garmin_zone_no_reading)
            } else {
                formattedStringResource(R.string.garmin_zone_label, zone)
            }
            "$label ${formatGarminDuration(seconds)}"
        }
    }.joinToString()
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(
            text = stringResource(R.string.garmin_zone_distribution_title),
            style = MaterialTheme.typography.labelLarge
        )
        Canvas(
            modifier = Modifier
                .fillMaxWidth()
                .height(18.dp)
                .clip(GymCompactShape)
                .semantics { contentDescription = zoneSummary }
        ) {
            var x = 0f
            zoneSeconds.forEachIndexed { zone, seconds ->
                if (seconds <= 0L) return@forEachIndexed
                val width = size.width * (seconds.toFloat() / totalSeconds.toFloat())
                drawRect(
                    color = zoneColors[zone],
                    topLeft = Offset(x, 0f),
                    size = Size(width, size.height)
                )
                x += width
            }
        }
        zoneSeconds.forEachIndexed { zone, seconds ->
            if (seconds <= 0L) return@forEachIndexed
            val percent = ((seconds * 100L) / totalSeconds).toInt()
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                Box(
                    modifier = Modifier
                        .size(9.dp)
                        .clip(CircleShape)
                        .background(zoneColors[zone])
                )
                Text(
                    text = if (zone == 0) {
                        stringResource(R.string.garmin_zone_no_reading)
                    } else {
                        formattedStringResource(R.string.garmin_zone_label, zone)
                    },
                    modifier = Modifier.weight(1f),
                    style = MaterialTheme.typography.bodySmall
                )
                Text(
                    text = formattedStringResource(
                        R.string.garmin_zone_time_value,
                        formatGarminDuration(seconds),
                        percent
                    ),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
        }
    }
}

@Composable
private fun GarminSetIntervalsCard(metrics: GarminWorkoutMetrics) {
    AppPanel(modifier = Modifier.fillMaxWidth()) {
        Column(
            modifier = Modifier.padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Text(
                text = stringResource(R.string.garmin_set_intervals_title),
                style = MaterialTheme.typography.titleLarge,
                fontWeight = FontWeight.Bold
            )
            Text(
                text = stringResource(R.string.garmin_set_intervals_supporting),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant
            )
            val intervalsBySet = metrics.setIntervals.associateBy { it.setNumber }
            val evidenceBySet = metrics.setEvidence.associateBy { it.setNumber }
            (intervalsBySet.keys + evidenceBySet.keys)
                .sorted()
                .forEach { setNumber ->
                    val interval = intervalsBySet[setNumber]
                    if (interval != null) {
                        GarminSetIntervalRow(interval = interval)
                    } else {
                        evidenceBySet[setNumber]?.let { evidence ->
                            GarminSetEvidenceRow(evidence = evidence)
                        }
                    }
                }
            if (metrics.omittedSetIntervalCount > 0) {
                Text(
                    text = formattedPluralStringResource(
                        R.plurals.garmin_set_intervals_omitted,
                        metrics.omittedSetIntervalCount,
                        metrics.omittedSetIntervalCount
                    ),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
        }
    }
}

@Composable
private fun GarminSetEvidenceRow(evidence: GarminSetEvidenceMetrics) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(GymCompactShape)
            .background(MaterialTheme.colorScheme.surfaceVariant, GymCompactShape)
            .padding(12.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(
                text = formattedStringResource(R.string.garmin_watch_set_label, evidence.setNumber),
                modifier = Modifier.weight(1f),
                style = MaterialTheme.typography.titleMedium,
                fontWeight = FontWeight.Bold
            )
            evidence.activeSeconds?.let { activeSeconds ->
                Text(
                    text = formattedStringResource(
                        R.string.garmin_set_interval_active,
                        formatGarminDuration(activeSeconds)
                    ),
                    style = MaterialTheme.typography.labelLarge,
                    color = MaterialTheme.colorScheme.primary
                )
            }
        }
        GarminSetEvidenceBody(
            restBeforeSeconds = evidence.restBeforeSeconds,
            startHeartRate = evidence.startHeartRate,
            peakHeartRate = evidence.peakHeartRate,
            endHeartRate = evidence.endHeartRate,
            recoveryHeartRateDrop = evidence.recoveryHeartRateDrop,
            detectionConfidence = evidence.detectionConfidence
        )
    }
}

@Composable
private fun GarminSetIntervalRow(interval: GarminSetIntervalMetrics) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(GymCompactShape)
            .background(MaterialTheme.colorScheme.surfaceVariant, GymCompactShape)
            .padding(12.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(
                text = formattedStringResource(R.string.garmin_watch_set_label, interval.setNumber),
                modifier = Modifier.weight(1f),
                style = MaterialTheme.typography.titleMedium,
                fontWeight = FontWeight.Bold
            )
            Text(
                text = formattedStringResource(
                    R.string.garmin_set_interval_active,
                    formatGarminDuration(interval.activeSeconds)
                ),
                style = MaterialTheme.typography.labelLarge,
                color = MaterialTheme.colorScheme.primary
            )
        }
        GarminSetEvidenceBody(
            restBeforeSeconds = interval.restBeforeSeconds,
            startHeartRate = interval.startHeartRate,
            peakHeartRate = interval.peakHeartRate,
            endHeartRate = interval.endHeartRate,
            recoveryHeartRateDrop = interval.recoveryHeartRateDrop,
            detectionConfidence = interval.detectionConfidence
        )
        Text(
            text = interval.garminCalories?.let { garminCalories ->
                formattedStringResource(
                    R.string.garmin_set_interval_calories,
                    formatGarminIntervalCalories(interval.gymCalories),
                    garminCalories.toString()
                )
            } ?: formattedStringResource(
                R.string.garmin_set_interval_gym_calories,
                formatGarminIntervalCalories(interval.gymCalories)
            ),
            style = MaterialTheme.typography.bodyMedium
        )
        if (interval.heartRateZoneSeconds.any { it > 0 }) {
            GarminSetZoneBar(interval = interval)
        } else {
            Text(
                text = stringResource(R.string.garmin_set_interval_no_zones),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant
            )
        }
    }
}

@Composable
private fun GarminSetEvidenceBody(
    restBeforeSeconds: Long?,
    startHeartRate: Int?,
    peakHeartRate: Int?,
    endHeartRate: Int?,
    recoveryHeartRateDrop: Int?,
    detectionConfidence: Int?
) {
    if (detectionConfidence != null || recoveryHeartRateDrop != null) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(6.dp)
        ) {
            detectionConfidence?.let { confidence ->
                InfoPill(
                    text = formattedStringResource(R.string.garmin_set_confidence_value, confidence),
                    modifier = Modifier.weight(1f),
                    accent = when {
                        confidence >= 70 -> MaterialTheme.colorScheme.primary
                        confidence >= 40 -> MaterialTheme.colorScheme.tertiary
                        else -> MaterialTheme.colorScheme.error
                    }
                )
            }
            recoveryHeartRateDrop?.let { drop ->
                InfoPill(
                    text = formattedStringResource(R.string.garmin_set_recovery_value, drop),
                    modifier = Modifier.weight(1f),
                    accent = MaterialTheme.colorScheme.secondary
                )
            }
        }
    }
    restBeforeSeconds?.let { seconds ->
        Text(
            text = formattedStringResource(
                R.string.garmin_set_rest_before,
                formatGarminDuration(seconds)
            ),
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant
        )
    }
    if (startHeartRate != null || peakHeartRate != null || endHeartRate != null) {
        GarminSetHeartRateMarkers(
            startHeartRate = startHeartRate,
            peakHeartRate = peakHeartRate,
            endHeartRate = endHeartRate
        )
    }
}

@Composable
private fun GarminSetHeartRateMarkers(
    startHeartRate: Int?,
    peakHeartRate: Int?,
    endHeartRate: Int?
) {
    val readings = listOf(
        stringResource(R.string.garmin_set_hr_start) to startHeartRate,
        stringResource(R.string.garmin_set_hr_peak) to peakHeartRate,
        stringResource(R.string.garmin_set_hr_end) to endHeartRate
    )
    val availableReadings = readings.mapIndexedNotNull { index, (label, value) ->
        value?.let { Triple(index, label, it) }
    }
    if (availableReadings.isEmpty()) return
    val chartDescription = availableReadings.joinToString { (_, label, value) -> "$label $value" }
    val lineColor = accentMarkColor()
    val pointColor = MaterialTheme.colorScheme.tertiary
    val trackColor = MaterialTheme.colorScheme.outlineVariant
    Column(verticalArrangement = Arrangement.spacedBy(5.dp)) {
        Text(
            text = stringResource(R.string.garmin_set_hr_markers_title),
            style = MaterialTheme.typography.labelMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant
        )
        Canvas(
            modifier = Modifier
                .fillMaxWidth()
                .height(48.dp)
                .clip(GymCompactShape)
                .background(MaterialTheme.colorScheme.surface.copy(alpha = 0.45f))
                .padding(horizontal = 10.dp, vertical = 7.dp)
                .semantics { contentDescription = chartDescription }
        ) {
            fun pointFor(index: Int, value: Int): Offset {
                val x = when (index) {
                    0 -> 6f
                    1 -> size.width / 2f
                    else -> size.width - 6f
                }
                val normalized = ((value - 40f) / 200f).coerceIn(0f, 1f)
                val y = size.height - 6f - (normalized * (size.height - 12f))
                return Offset(x, y)
            }
            drawLine(
                color = trackColor,
                start = Offset(6f, size.height / 2f),
                end = Offset(size.width - 6f, size.height / 2f),
                strokeWidth = 2f,
                cap = StrokeCap.Round
            )
            val points = availableReadings.map { (index, _, value) -> pointFor(index, value) }
            points.zipWithNext().forEach { (start, end) ->
                drawLine(
                    color = lineColor,
                    start = start,
                    end = end,
                    strokeWidth = 5f,
                    cap = StrokeCap.Round
                )
            }
            points.forEach { point ->
                drawCircle(color = pointColor, radius = 6f, center = point)
            }
        }
        Text(
            text = availableReadings.joinToString(separator = " · ") { (_, label, value) ->
                "$label $value"
            },
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant
        )
    }
}

@Composable
private fun GarminSetZoneBar(interval: GarminSetIntervalMetrics) {
    val zoneColors = garminZoneColors()
    val totalSeconds = interval.heartRateZoneSeconds.sum().takeIf { it > 0 } ?: return
    val summary = interval.heartRateZoneSeconds
        .mapIndexedNotNull { zone, seconds ->
            seconds.takeIf { it > 0 }?.let {
                val label = if (zone == 0) {
                    stringResource(R.string.garmin_zone_no_reading)
                } else {
                    formattedStringResource(R.string.garmin_zone_label, zone)
                }
                "$label ${formatGarminDuration(seconds.toLong())}"
            }
        }
        .joinToString()
    Column(verticalArrangement = Arrangement.spacedBy(5.dp)) {
        Canvas(
            modifier = Modifier
                .fillMaxWidth()
                .height(11.dp)
                .clip(GymCompactShape)
                .semantics { contentDescription = summary }
        ) {
            var x = 0f
            interval.heartRateZoneSeconds.forEachIndexed { zone, seconds ->
                if (seconds <= 0) return@forEachIndexed
                val width = size.width * (seconds.toFloat() / totalSeconds.toFloat())
                drawRect(
                    color = zoneColors[zone],
                    topLeft = Offset(x, 0f),
                    size = Size(width, size.height)
                )
                x += width
            }
        }
        Text(
            text = if (summary.isBlank()) {
                stringResource(R.string.garmin_set_interval_no_zones)
            } else {
                summary
            },
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant
        )
    }
}

@Composable
private fun GarminHeartRateVisual(metrics: GarminWorkoutMetrics) {
    val average = metrics.averageHeartRate
    val maximum = metrics.maximumHeartRate
    val trackColor = MaterialTheme.colorScheme.outlineVariant
    val rangeColor = accentMarkColor()
    val averageColor = MaterialTheme.colorScheme.secondary
    val maximumColor = MaterialTheme.colorScheme.tertiary
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Text(
                text = stringResource(R.string.garmin_hr_chart_title),
                style = MaterialTheme.typography.labelLarge,
                modifier = Modifier.weight(1f)
            )
            metrics.endingHeartRateZone?.let { endingZone ->
                Text(
                    text = stringResource(R.string.garmin_metric_ending_zone) + " Z$endingZone",
                    style = MaterialTheme.typography.labelMedium,
                    color = MaterialTheme.colorScheme.primary,
                    fontWeight = FontWeight.SemiBold
                )
            }
        }
        Canvas(
            modifier = Modifier
                .fillMaxWidth()
                .height(68.dp)
                .clip(GymCompactShape)
                .background(
                    color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.42f),
                    shape = GymCompactShape
                )
                .padding(horizontal = 10.dp, vertical = 12.dp)
        ) {
            val startX = 8f
            val endX = size.width - 8f
            val centerY = size.height / 2f
            fun xFor(value: Int): Float {
                val normalized = ((value - 40f) / 200f).coerceIn(0f, 1f)
                return startX + normalized * (endX - startX)
            }
            drawLine(
                color = trackColor,
                start = Offset(startX, centerY),
                end = Offset(endX, centerY),
                strokeWidth = 6f,
                cap = StrokeCap.Round
            )
            if (average != null && maximum != null) {
                drawLine(
                    color = rangeColor,
                    start = Offset(xFor(average), centerY),
                    end = Offset(xFor(maximum), centerY),
                    strokeWidth = 8f,
                    cap = StrokeCap.Round
                )
            }
            average?.let { value ->
                drawCircle(averageColor, radius = 8f, center = Offset(xFor(value), centerY))
            }
            maximum?.let { value ->
                drawCircle(maximumColor, radius = 8f, center = Offset(xFor(value), centerY))
            }
        }
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween
        ) {
            Text(
                text = average?.let { formattedStringResource(R.string.garmin_metric_avg_short, it) } ?: "—",
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant
            )
            Text(
                text = maximum?.let { formattedStringResource(R.string.garmin_metric_max_short, it) } ?: "—",
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant
            )
        }
        Text(
            text = stringResource(R.string.garmin_hr_chart_helper),
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant
        )
    }
}

@Composable
private fun GarminMetricCell(
    label: String,
    value: String,
    helper: String,
    modifier: Modifier = Modifier
) {
    Column(
        modifier = modifier
            .clip(GymCompactShape)
            .background(MaterialTheme.colorScheme.surfaceVariant, GymCompactShape)
            .padding(12.dp),
        verticalArrangement = Arrangement.spacedBy(3.dp)
    ) {
        Text(
            text = label,
            style = MaterialTheme.typography.bodySmall,
            fontWeight = FontWeight.SemiBold,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
        Text(
            text = value,
            style = MaterialTheme.typography.titleLarge,
            fontWeight = FontWeight.Bold,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
        Text(
            text = helper,
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
    }
}

@Composable
private fun SavedWorkoutExerciseCard(
    exerciseDetails: WorkoutExerciseWithDetails,
    exerciseMediaOwnerKey: String,
    isExpanded: Boolean,
    onToggleExpanded: () -> Unit,
    isGarminWorkout: Boolean,
    controls: WorkoutDetailControlVisibility,
    canRemoveExercise: Boolean,
    personalRecordSetIds: Set<Long>,
    isAddingSet: Boolean,
    expandedSetId: Long?,
    onExpandedSetChange: (Long?) -> Unit,
    onUpdateSet: (SetEntryEntity, String, String) -> Unit,
    onDeleteSet: (SetEntryEntity) -> Unit,
    onAddSet: () -> Unit,
    onRequestRemoveExercise: () -> Unit
) {
    val displayExerciseName = localizedExerciseName(exerciseDetails.exercise.name)
    val muscleIntensities = remember(exerciseDetails.exercise.name) {
        defaultContributionsForExercise(exerciseDetails.exercise.name)
            .associate { contribution ->
                contribution.muscleId to contribution.weight.toFloat()
            }
    }
    val sets = exerciseDetails.sets.sortedBy { it.orderIndex }
    val bestSetIndex = remember(sets, personalRecordSetIds) {
        BestSetSelection.bestIndex(
            sets.map { BestSetCandidate(it.weight, it.reps, it.id in personalRecordSetIds) }
        )
    }
    val bestSetCd = stringResource(R.string.workout_detail_best_set_a11y)
    val setCount = sets.size
    val repCount = sets.sumOf { it.reps }
    val setCountLabel = formattedPluralStringResource(R.plurals.saved_workout_set_count, setCount, setCount)
    val repsLabel = formattedPluralStringResource(R.plurals.saved_workout_rep_count, repCount, repCount)
    val exerciseVolume = sets.sumOf { it.weight * it.reps }
    val volumeLabel = keepNumberWithUnit(
        formattedStringResource(
            R.string.stats_volume,
            formatVolumeTotal(exerciseVolume, Locale.getDefault())
        )
    )
    val summaryParts = savedExerciseSummaryParts(repsLabel, exerciseVolume, volumeLabel)
    val removeLabel = stringResource(R.string.active_workout_remove_exercise)
    val removeAction = canRemoveExercise && controls.showRemoveExercise
    val deleteSetLabel = stringResource(R.string.active_workout_delete_set)

    WorkoutExerciseCardShell {
        WorkoutExerciseCardHeader(
            title = displayExerciseName,
            expanded = isExpanded,
            onToggleExpanded = onToggleExpanded,
            stateText = setCountLabel,
            media = {
                WorkoutExerciseMedia(
                    exerciseId = exerciseDetails.exercise.id,
                    exerciseName = exerciseDetails.exercise.name,
                    ownerKey = exerciseMediaOwnerKey,
                    editable = true
                )
            },
            menu = if (removeAction) {
                { WorkoutExerciseMenu(enabled = true, onRemove = onRequestRemoveExercise) }
            } else {
                null
            },
            accessibilityActions = if (removeAction) {
                listOf(
                    CustomAccessibilityAction(removeLabel) {
                        onRequestRemoveExercise()
                        true
                    }
                )
            } else {
                emptyList()
            }
        ) {
            if (isExpanded) {
                Text(
                    text = (listOf(setCountLabel) + summaryParts).joinToString(" · "),
                    style = MaterialTheme.typography.bodySmall.tabularDigits(),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis
                )
            } else {
                val progressColor = MaterialTheme.colorScheme.secondary
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(4.dp)
                ) {
                    Icon(
                        imageVector = Icons.Default.Verified,
                        contentDescription = null,
                        tint = progressColor,
                        modifier = Modifier.size(16.dp)
                    )
                    Text(
                        text = setCountLabel,
                        style = MaterialTheme.typography.labelLarge.copy(
                            fontWeight = FontWeight.Bold
                        ).tabularDigits(),
                        color = progressColor
                    )
                }
                Text(
                    text = summaryParts.joinToString(" · "),
                    style = MaterialTheme.typography.labelMedium.copy(
                        fontWeight = FontWeight.SemiBold
                    ).tabularDigits(),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis
                )
            }
        }

        if (isExpanded) {
            if (!isGarminWorkout && muscleIntensities.isNotEmpty()) {
                ExerciseMuscleMap(
                    muscleIntensities = muscleIntensities,
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(120.dp)
                )
            }
            Column(modifier = Modifier.fillMaxWidth()) {
                sets.forEachIndexed { index, setEntry ->
                    if (index > 0) {
                        HorizontalDivider(
                            thickness = 1.dp,
                            color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.6f)
                        )
                    }
                    val number = index + 1
                    val weightText = VoiceWorkoutDraftParser.formatWeight(setEntry.weight)
                    val repsText = setEntry.reps.toString()
                    val summary = rememberSetSummary(weightText, repsText)
                    val isRecord = setEntry.id in personalRecordSetIds
                    val isBestSet = !isRecord && index == bestSetIndex
                    if (controls.showSetActions) {
                        EditableSetRow(
                            number = number,
                            summary = summary,
                            rowDescription = formattedStringResource(
                                R.string.active_workout_set_upcoming_cd,
                                number,
                                summary
                            ) + if (isBestSet) ", $bestSetCd" else "",
                            editHint = stringResource(R.string.active_workout_set_upcoming_hint),
                            deleteLabel = deleteSetLabel,
                            deleteActionLabel = formattedStringResource(
                                R.string.cd_delete_set_named,
                                number,
                                displayExerciseName
                            ),
                            expanded = expandedSetId == setEntry.id,
                            onExpandedChange = { open ->
                                onExpandedSetChange(if (open) setEntry.id else null)
                            },
                            canDelete = true,
                            onDelete = { onDeleteSet(setEntry) },
                            summaryBadge = if (isRecord) {
                                { PersonalRecordBadge() }
                            } else if (isBestSet) {
                                { BestSetBadge() }
                            } else {
                                null
                            }
                        ) {
                            SavedSetEditor(
                                number = number,
                                initialWeight = weightText,
                                initialReps = repsText,
                                setKey = setEntry,
                                deleteDescription = formattedStringResource(
                                    R.string.cd_delete_set_named,
                                    number,
                                    displayExerciseName
                                ),
                                onDelete = { onDeleteSet(setEntry) },
                                onSave = { weight, reps ->
                                    onUpdateSet(setEntry, weight, reps)
                                    onExpandedSetChange(null)
                                }
                            )
                        }
                    } else {
                        RecordedSetRow(
                            summary = summary,
                            description = formattedStringResource(
                                if (isRecord) {
                                    R.string.active_workout_set_recorded_record_cd
                                } else {
                                    R.string.active_workout_set_recorded_cd
                                },
                                number,
                                summary
                            ) + if (isBestSet) ", $bestSetCd" else "",
                            isPersonalRecord = isRecord,
                            isBestSet = isBestSet
                        )
                    }
                }
                if (sets.isEmpty()) {
                    Text(
                        text = stringResource(R.string.empty_progress),
                        style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                }
            }
            if (controls.showAddSet) {
                WorkoutFooterButton(
                    label = stringResource(R.string.active_workout_add_set_short),
                    accessibilityLabel = stringResource(R.string.active_workout_add_set),
                    tinted = true,
                    enabled = !isAddingSet,
                    onClick = onAddSet,
                    modifier = Modifier.fillMaxWidth()
                )
            }
        }
    }
}

/**
 * Inline editor of one saved set: the shared weight and reps capsules with a visible trash button
 * (it runs the same delete-set confirmation as the long-press menu) and a primary Save. The draft
 * restarts whenever the stored set changes.
 */
@Composable
private fun SavedSetEditor(
    number: Int,
    initialWeight: String,
    initialReps: String,
    setKey: SetEntryEntity,
    deleteDescription: String,
    onDelete: () -> Unit,
    onSave: (weight: String, reps: String) -> Unit
) {
    var weightText by rememberSaveable(setKey.id, setKey.weight, setKey.reps) {
        mutableStateOf(initialWeight)
    }
    var repsText by rememberSaveable(setKey.id, setKey.weight, setKey.reps) {
        mutableStateOf(initialReps)
    }
    Column(
        modifier = Modifier.fillMaxWidth(),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        SetEditorCapsules(
            number = number,
            weightInput = weightText,
            repsInput = repsText,
            allowedWeights = emptyList(),
            enabled = true,
            onWeightChanged = { weightText = it },
            onRepsChanged = { repsText = it },
            deleteDescription = deleteDescription,
            onDelete = onDelete
        )
        Button(
            onClick = {
                FocusedNumberField.commit()
                onSave(weightText, repsText)
            },
            enabled = parseActiveWorkoutSetInput(
                FocusedNumberField.effective(weightText),
                FocusedNumberField.effective(repsText)
            ) != null,
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = 48.dp)
        ) {
            Text(
                text = stringResource(R.string.action_save),
                style = MaterialTheme.typography.titleMedium
            )
        }
    }
}

/** Edit-mode panel under the hero: workout date (time of day kept) and note, saved together. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun WorkoutDetailsEditPanel(
    sessionId: Long,
    dateMillis: Long,
    note: String?,
    noteEditable: Boolean,
    onSave: (Long, String) -> Unit
) {
    var draftDate by rememberSaveable(sessionId, dateMillis) { mutableStateOf(dateMillis) }
    var draftNote by rememberSaveable(sessionId, note) { mutableStateOf(note.orEmpty()) }
    var showDatePicker by remember { mutableStateOf(false) }
    val changed = draftDate != dateMillis ||
        (noteEditable && normalizedWorkoutNote(draftNote) != normalizedWorkoutNote(note))

    AppPanel(modifier = Modifier.fillMaxWidth()) {
        Column(
            modifier = Modifier.padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Text(
                text = stringResource(
                    if (noteEditable) {
                        R.string.workout_detail_details_title
                    } else {
                        R.string.label_workout_date
                    }
                ),
                style = MaterialTheme.typography.titleMedium,
                fontWeight = FontWeight.Bold
            )
            // Date and note share one field grammar (filled tonal, no border), like the iPhone edit form:
            // a neutral row with the label at the start and the value at the end, not a tinted capsule.
            Surface(
                onClick = { showDatePicker = true },
                modifier = Modifier
                    .fillMaxWidth()
                    .semantics { role = Role.Button },
                shape = GymControlShape,
                color = MaterialTheme.colorScheme.surfaceVariant,
                contentColor = MaterialTheme.colorScheme.onSurface
            ) {
                Row(
                    modifier = Modifier
                        .heightIn(min = 48.dp)
                        .padding(horizontal = 16.dp, vertical = 12.dp),
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    if (noteEditable) {
                        // The panel title is already "Date" when there is no note to edit.
                        Text(
                            text = stringResource(R.string.label_workout_date),
                            style = MaterialTheme.typography.bodyLarge,
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                    }
                    Text(
                        text = DateTimeUtils.formatLongDate(draftDate),
                        style = MaterialTheme.typography.bodyLarge,
                        textAlign = if (noteEditable) {
                            androidx.compose.ui.text.style.TextAlign.End
                        } else {
                            androidx.compose.ui.text.style.TextAlign.Start
                        },
                        modifier = Modifier.weight(1f)
                    )
                }
            }
            if (noteEditable) {
                val noteLabel = stringResource(R.string.label_note)
                TextField(
                    value = draftNote,
                    onValueChange = {
                        if (it.length <= WorkoutDataLimits.MAX_NOTE_LENGTH) draftNote = it
                    },
                    placeholder = { Text(stringResource(R.string.hint_note)) },
                    minLines = 2,
                    maxLines = 5,
                    shape = GymControlShape,
                    colors = planEditorFieldColors(),
                    modifier = Modifier
                        .fillMaxWidth()
                        .semantics { contentDescription = noteLabel }
                )
            }
            Button(
                onClick = {
                    onSave(draftDate, if (noteEditable) draftNote else note.orEmpty())
                },
                enabled = changed,
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 48.dp)
            ) {
                Text(text = stringResource(R.string.action_save))
            }
        }
    }

    if (showDatePicker) {
        val pickerState = rememberDatePickerState(
            initialSelectedDateMillis = datePickerUtcMillisForWorkout(draftDate)
        )
        DatePickerDialog(
            onDismissRequest = { showDatePicker = false },
            confirmButton = {
                TextButton(
                    onClick = {
                        pickerState.selectedDateMillis?.let { picked ->
                            draftDate = workoutDateWithPickedDay(draftDate, picked)
                        }
                        showDatePicker = false
                    }
                ) {
                    Text(text = stringResource(R.string.action_ok))
                }
            },
            dismissButton = {
                TextButton(onClick = { showDatePicker = false }) {
                    Text(text = stringResource(R.string.action_cancel))
                }
            }
        ) {
            DatePicker(state = pickerState)
        }
    }
}

private fun formatGarminIntervalCalories(calories: Double): String {
    if (!calories.isFinite()) return "—"
    return NumberFormat.getNumberInstance(Locale.getDefault()).apply {
        isGroupingUsed = false
        minimumFractionDigits = 0
        maximumFractionDigits = 2
    }.format(calories)
}

private fun GarminWorkoutMetrics.calorieGapLabel(): String {
    val gym = gymCalories ?: return "—"
    val garmin = garminCalories ?: return "—"
    val gap = gym - garmin
    return when {
        gap > 0 -> "+$gap"
        else -> gap.toString()
    }
}

internal fun formatGarminDuration(totalSeconds: Long): String {
    val safeSeconds = totalSeconds.coerceAtLeast(0L)
    val hours = safeSeconds / 3_600L
    val minutes = (safeSeconds % 3_600L) / 60L
    val seconds = safeSeconds % 60L
    return if (hours > 0L) {
        String.format(Locale.ROOT, "%d:%02d:%02d", hours, minutes, seconds)
    } else {
        String.format(Locale.ROOT, "%d:%02d", minutes, seconds)
    }
}
