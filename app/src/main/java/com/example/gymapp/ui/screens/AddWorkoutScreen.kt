package com.example.gymapp.ui.screens

import com.example.gymapp.ui.components.TrainingSettingsSummaryRow
import com.example.gymapp.ui.components.trainingSettingsSummary
import com.example.gymapp.ui.components.TrainingSettingsSheet
import android.app.DatePickerDialog
import android.content.Context
import androidx.activity.compose.BackHandler
import java.text.NumberFormat
import com.example.gymapp.ui.viewmodel.SetInputState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.ui.draw.clip
import androidx.compose.foundation.background
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.DirectionsWalk
import androidx.compose.material.icons.filled.Accessibility
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material.icons.filled.CalendarMonth
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.ExpandLess
import androidx.compose.material.icons.filled.FitnessCenter
import androidx.compose.material.icons.filled.NorthEast
import androidx.compose.material.icons.filled.SouthEast
import androidx.compose.material.icons.filled.SouthWest
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.Mic
import androidx.compose.material.icons.filled.MoreHoriz
import androidx.compose.material.icons.filled.Search
import com.example.gymapp.ui.components.GymIcons
import com.example.gymapp.ui.components.ShareUp
import androidx.compose.material.icons.filled.Star
import androidx.compose.material.icons.filled.Replay
import androidx.compose.material.icons.filled.TrackChanges
import androidx.compose.material.icons.filled.Tune
import com.example.gymapp.ui.theme.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilledIconButton
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Surface
import androidx.compose.material3.IconButton
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.material3.OutlinedIconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.minimumInteractiveComponentSize
import com.example.gymapp.ui.components.GymModalBottomSheet
import com.example.gymapp.ui.components.GymSheetTitleRow
import com.example.gymapp.ui.components.sheetListScrollGuard
import com.example.gymapp.ui.components.GymAlertDialogButtonRole
import com.example.gymapp.ui.components.GymAlertDialogButton
import com.example.gymapp.ui.components.GymAlertDialog
import androidx.compose.material3.TextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.disabled
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.animation.core.VisibilityThreshold
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import com.example.gymapp.R
import com.example.gymapp.data.catalog.BuiltInExerciseCatalog
import com.example.gymapp.data.entity.ExerciseEntity
import com.example.gymapp.data.repository.SmartWorkoutAlternative
import com.example.gymapp.data.repository.SmartWorkoutAlternativeReason
import com.example.gymapp.data.repository.SmartWorkoutEffort
import com.example.gymapp.data.repository.SmartWorkoutEffortAdjustment
import com.example.gymapp.data.repository.SmartWorkoutFocus
import com.example.gymapp.data.repository.WorkoutRecommendation
import com.example.gymapp.data.repository.WorkoutRecommendationKind
import com.example.gymapp.data.repository.defaultContributionsForExercise
import com.example.gymapp.ui.components.AppPanel
import com.example.gymapp.ui.components.ExerciseDragHandle
import com.example.gymapp.ui.components.ExerciseReorderSync
import com.example.gymapp.ui.components.GymHapticEvent
import com.example.gymapp.ui.components.GymMotion
import com.example.gymapp.ui.components.GymToastResult
import com.example.gymapp.ui.components.LocalGymToastController
import com.example.gymapp.ui.components.exerciseReorderItem
import com.example.gymapp.ui.components.exerciseReorderViewport
import com.example.gymapp.ui.components.rememberExerciseReorderState
import com.example.gymapp.ui.components.rememberGymHaptics
import com.example.gymapp.ui.components.rememberReduceMotion
import com.example.gymapp.ui.components.ExerciseMuscleBreakdownCard
import com.example.gymapp.ui.components.ExerciseMuscleMap
import com.example.gymapp.ui.components.ExerciseMediaPreview
import com.example.gymapp.ui.components.SectionTitle
import com.example.gymapp.ui.components.adaptiveScreenHorizontalPadding
import com.example.gymapp.ui.util.currentAppLanguageTag
import com.example.gymapp.ui.theme.GymPanelShape
import com.example.gymapp.ui.theme.GymControlShape
import com.example.gymapp.ui.util.localizedExerciseName
import com.example.gymapp.ui.viewmodel.AddWorkoutUiState
import com.example.gymapp.ui.viewmodel.WorkoutTemplatePreset
import com.example.gymapp.ui.viewmodel.titleResId
import com.example.gymapp.ui.viewmodel.ExerciseInputState
import com.example.gymapp.ui.viewmodel.SetFieldKey
import com.example.gymapp.ui.viewmodel.SetInputField
import com.example.gymapp.ui.viewmodel.isValidRepsInput
import com.example.gymapp.ui.viewmodel.isValidWeightInput
import com.example.gymapp.ui.viewmodel.SmartWorkoutPlanSummaryUiModel
import com.example.gymapp.ui.viewmodel.WorkoutTemplatePreviewUiModel
import com.example.gymapp.ui.theme.GymSpacing
import com.example.gymapp.util.CalorieMode
import com.example.gymapp.util.DateTimeUtils
import com.example.gymapp.util.TrainingGoal
import com.example.gymapp.util.TrainingProfile
import com.example.gymapp.util.TrainingSplit
import com.example.gymapp.util.asString
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.Locale
import androidx.compose.material3.LocalContentColor
import com.example.gymapp.util.formattedStringResource
import com.example.gymapp.util.formattedPluralStringResource
import com.example.gymapp.ui.theme.TintedButton

/** Lazy items (coach panel, exercises header) that precede the exercise cards in the plan editor. */
private const val PLAN_EDITOR_LEADING_ITEM_COUNT = 2

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
fun AddWorkoutScreen(
    uiState: AddWorkoutUiState,
    exerciseMediaOwnerKey: String,
    onWorkoutDateSelected: (Long) -> Unit,
    onNoteChange: (String) -> Unit,
    onTrainingSplitSelected: (TrainingSplit) -> Unit,
    onWorkoutsPerWeekSelected: (Int) -> Unit,
    onTrainingGoalSelected: (TrainingGoal) -> Unit,
    onCalorieModeSelected: (CalorieMode) -> Unit,
    onSmartWorkoutEffortSelected: (SmartWorkoutEffort) -> Unit,
    onGenerateSmartWorkout: () -> Unit,
    onOpenSmartAlternatives: (Long) -> Unit,
    onCloseSmartAlternatives: () -> Unit,
    onApplySmartAlternative: (Long, Long, Long) -> Unit,
    onAddExerciseWithSelection: (Long) -> Unit,
    onCreateExercise: (suspend (String) -> Long)? = null,
    onClearPlan: () -> Unit,
    onRemoveExerciseDraft: (Long) -> Unit,
    onMoveExerciseDraft: (Long, Int) -> Boolean = { _, _ -> false },
    onMoveExerciseDraftTo: (Long, Int) -> Boolean = { _, _ -> false },
    onExerciseSelected: (Long, Long) -> Unit,
    onAddSet: (Long) -> Unit,
    onRemoveSet: (Long, Int) -> Unit,
    onSetWeightChanged: (Long, Int, String) -> Unit,
    onSetRepsChanged: (Long, Int, String) -> Unit,
    onApplyLastWeightToSet: (Long, Int) -> Unit,
    onCopyPreviousSet: (Long, Int) -> Unit,
    onDuplicateSet: (Long, Int) -> Unit,
    onApplySetToAllSets: (Long, Int) -> Unit = { _, _ -> },
    removedExerciseUndoToken: Long? = null,
    onUndoRemoveExercise: (Long) -> Unit = {},
    onDiscardRemovedExerciseUndo: () -> Unit = {},
    onApplyWorkoutRecommendation: (Long) -> Unit,
    onRepeatLastWorkout: () -> Unit,
    onApplyWorkoutPreset: (WorkoutTemplatePreset, String) -> Unit = { _, _ -> },
    onOpenTemplatePicker: () -> Unit,
    onCloseTemplatePicker: () -> Unit,
    onCopyWorkoutTemplate: (Long) -> Unit,
    onSyncPlanToWatch: () -> Unit,
    onShareWorkout: () -> Unit,
    garminWatchIsLite: Boolean = false,
    liveInviteTargetName: String? = null,
    hasLiveInviteTarget: Boolean = !liveInviteTargetName.isNullOrBlank(),
    isLiveInviteAvailable: Boolean = true,
    isLiveInviteSending: Boolean = false,
    onSendLiveInvite: () -> Unit = {},
    onStartWorkout: () -> Unit,
    onNavigateToHistory: () -> Unit,
    onDiscardPlan: () -> Unit,
    externalCloseRequestVersion: Long,
    onExternalCloseRequestHandled: () -> Unit,
    onDirtyStateChanged: (Boolean) -> Unit,
    onInteractionLockChanged: (Boolean) -> Unit = {},
    onApplyVoiceWorkout: (List<com.example.gymapp.data.repository.WorkoutExerciseDraft>, Boolean) -> Unit = { _, _ -> },
    modifier: Modifier = Modifier
) {
    val context = LocalContext.current
    val screenHorizontalPadding = adaptiveScreenHorizontalPadding()
    val selectedExerciseCount = uiState.exerciseDrafts.count { it.exerciseId != null }
    val primaryAction = workoutPlanPrimaryAction(hasLiveInviteTarget)
    val primaryActionInProgress = uiState.isSaving ||
        (primaryAction == WorkoutPlanPrimaryAction.SendLiveInvite && isLiveInviteSending)
    val editorInteractionsLocked = workoutPlanEditorInteractionsLocked(isLiveInviteSending)
    var secondaryOptionsExpanded by rememberSaveable { mutableStateOf(false) }
    var showTrainingSettings by rememberSaveable { mutableStateOf(false) }
    if (showTrainingSettings) {
        val profile = uiState.trainingProfile
        TrainingSettingsSheet(
            profile = profile,
            onProfileChange = { updated ->
                when {
                    updated.goal != profile.goal -> onTrainingGoalSelected(updated.goal)
                    updated.calorieMode != profile.calorieMode -> onCalorieModeSelected(updated.calorieMode)
                    updated.split != profile.split -> onTrainingSplitSelected(updated.split)
                    updated.workoutsPerWeek != profile.workoutsPerWeek ->
                        onWorkoutsPerWeekSelected(updated.workoutsPerWeek)
                }
            },
            onDismiss = { showTrainingSettings = false }
        )
    }
    val listState = rememberLazyListState()
    // New exercises are appended at the end, so bring the freshly added card into view.
    var revealAppendedDraft by remember { mutableStateOf(false) }
    var lastDraftCount by remember { mutableIntStateOf(uiState.exerciseDrafts.size) }
    val draftCount = uiState.exerciseDrafts.size
    LaunchedEffect(draftCount) {
        val shouldReveal = revealAppendedDraft && draftCount > lastDraftCount
        revealAppendedDraft = false
        lastDraftCount = draftCount
        if (shouldReveal) {
            listState.animateScrollToItem(PLAN_EDITOR_LEADING_ITEM_COUNT + draftCount - 1)
        }
    }
    // "Add exercise" opens the picker first; a card is only created once an exercise is chosen.
    var showAddExercisePicker by rememberSaveable { mutableStateOf(false) }
    val openAddExercisePicker: () -> Unit = { showAddExercisePicker = true }
    // A failed Start brings the first invalid card into view (its bad fields are marked in red).
    val startFeedback = uiState.startValidation
    var handledValidationVersion by remember { mutableIntStateOf(startFeedback.version) }
    LaunchedEffect(startFeedback.version) {
        if (startFeedback.version != handledValidationVersion) {
            handledValidationVersion = startFeedback.version
            val index = uiState.exerciseDrafts.indexOfFirst { it.draftId == startFeedback.firstInvalidDraftId }
            if (index >= 0) {
                listState.animateScrollToItem(PLAN_EDITOR_LEADING_ITEM_COUNT + index)
            }
        }
    }
    // "Exercise removed - Undo": a new removal replaces the pending toast; leaving the screen drops the undo.
    val toastController = LocalGymToastController.current
    val currentOnUndoRemoveExercise by rememberUpdatedState(onUndoRemoveExercise)
    val currentOnDiscardRemovedExerciseUndo by rememberUpdatedState(onDiscardRemovedExerciseUndo)
    LaunchedEffect(removedExerciseUndoToken) {
        val token = removedExerciseUndoToken ?: return@LaunchedEffect
        val result = toastController.show(
            message = context.getString(R.string.message_exercise_removed),
            actionLabel = context.getString(R.string.workout_detail_undo_action)
        )
        if (result == GymToastResult.ActionPerformed) currentOnUndoRemoveExercise(token)
    }
    DisposableEffect(Unit) { onDispose { currentOnDiscardRemovedExerciseUndo() } }
    var showDiscardConfirmation by rememberSaveable { mutableStateOf(false) }
    var showClearConfirmation by rememberSaveable { mutableStateOf(false) }
    var showVoiceWorkoutSheet by rememberSaveable { mutableStateOf(false) }
    val requestClose = onNavigateToHistory
    Box(modifier = modifier.fillMaxSize()) {
    ExerciseCatalogSelector(
        selectedExerciseId = null,
        addedExerciseIds = uiState.exerciseDrafts.mapNotNull { it.exerciseId }.toSet(),
        exercises = uiState.exercises,
        frequentExerciseIds = uiState.frequentExerciseIds,
        recentExerciseIds = uiState.recentExerciseIds,
        exerciseWorkoutCounts = uiState.exerciseWorkoutCounts,
        exerciseMuscleIds = uiState.exerciseMuscleIds,
        exerciseMediaOwnerKey = exerciseMediaOwnerKey,
        onExerciseSelected = { exerciseId ->
            revealAppendedDraft = true
            onAddExerciseWithSelection(exerciseId)
        },
        trigger = {},
        externalOpen = showAddExercisePicker && !editorInteractionsLocked,
        onExternalDismiss = { showAddExercisePicker = false },
        onCreateExercise = onCreateExercise
    )
    val gymHaptics = rememberGymHaptics()
    val reduceMotion = rememberReduceMotion()
    val reorder = rememberExerciseReorderState(listState)
    val draftKeys = uiState.exerciseDrafts.map { it.draftId }
    val canReorderDrafts = uiState.exerciseDrafts.size >= 2 && !editorInteractionsLocked
    ExerciseReorderSync(reorder, draftKeys, enabled = canReorderDrafts)
    val displayedDrafts = reorder.displayed(uiState.exerciseDrafts) { it.draftId }
    LazyColumn(
        state = listState,
        modifier = Modifier
            .fillMaxSize()
            .imePadding()
            .exerciseReorderViewport(reorder)
            .testTag("workout_plan_editor_list")
            .then(
                if (editorInteractionsLocked) {
                    Modifier.clearAndSetSemantics { disabled() }
                } else {
                    Modifier
                }
            ),
        contentPadding = PaddingValues(
            start = screenHorizontalPadding,
            top = GymSpacing.ScreenTop,
            end = screenHorizontalPadding,
            bottom = GymSpacing.ScreenBottom
        ),
        verticalArrangement = Arrangement.spacedBy(GymSpacing.Large)
    ) {
        item {
            SmartCoachPanel(
                trainingProfile = uiState.trainingProfile,
                onEditTrainingSettings = { showTrainingSettings = true },
                selectedEffort = uiState.smartWorkoutEffort,
                generatedPlan = uiState.generatedSmartPlan,
                generatedPlanNeedsRefresh = uiState.generatedSmartPlanNeedsRefresh,
                onEffortSelected = onSmartWorkoutEffortSelected,
                onGenerateSmartWorkout = onGenerateSmartWorkout
            )
        }

        item {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                SectionTitle(
                    eyebrow = "",
                    title = stringResource(R.string.title_exercises),
                    modifier = Modifier.weight(1f)
                )
                val voiceLabel = stringResource(R.string.voice_workout_open)
                FilledIconButton(
                    onClick = { showVoiceWorkoutSheet = true },
                    colors = IconButtonDefaults.filledIconButtonColors(
                        containerColor = MaterialTheme.colorScheme.surfaceVariant,
                        contentColor = MaterialTheme.colorScheme.primary
                    ),
                    modifier = Modifier
                        .minimumInteractiveComponentSize()
                        .size(44.dp)
                        .testTag("voice_workout_open")
                        .semantics { contentDescription = voiceLabel }
                ) {
                    Icon(imageVector = Icons.Default.Mic, contentDescription = null)
                }
                if (uiState.exerciseDrafts.isNotEmpty()) {
                    // Outlined, so the bottom "Start workout" stays the only filled primary on this screen.
                    OutlinedIconButton(
                        onClick = openAddExercisePicker,
                        colors = IconButtonDefaults.outlinedIconButtonColors(
                            contentColor = MaterialTheme.colorScheme.primary
                        ),
                        modifier = Modifier.minimumInteractiveComponentSize().size(44.dp)
                    ) {
                        Icon(
                            imageVector = Icons.Default.Add,
                            contentDescription = stringResource(R.string.action_add_exercise)
                        )
                    }
                    var planMenuExpanded by remember { mutableStateOf(false) }
                    Box {
                        FilledIconButton(
                            onClick = { planMenuExpanded = true },
                            colors = IconButtonDefaults.filledIconButtonColors(
                                containerColor = MaterialTheme.colorScheme.surfaceVariant,
                                contentColor = MaterialTheme.colorScheme.primary
                            ),
                            modifier = Modifier
                                .minimumInteractiveComponentSize()
                                .size(44.dp)
                                .testTag("workout_plan_exercises_menu")
                        ) {
                            Icon(
                                imageVector = Icons.Default.MoreHoriz,
                                contentDescription = stringResource(
                                    R.string.workout_plan_exercises_more_options
                                )
                            )
                        }
                        DropdownMenu(
                            expanded = planMenuExpanded,
                            onDismissRequest = { planMenuExpanded = false }
                        ) {
                            DropdownMenuItem(
                                text = {
                                    Text(
                                        text = stringResource(R.string.workout_plan_clear_action),
                                        color = MaterialTheme.colorScheme.error
                                    )
                                },
                                leadingIcon = {
                                    Icon(
                                        imageVector = Icons.Default.Delete,
                                        contentDescription = null,
                                        tint = MaterialTheme.colorScheme.error
                                    )
                                },
                                onClick = {
                                    planMenuExpanded = false
                                    showClearConfirmation = true
                                },
                                modifier = Modifier.testTag("workout_plan_clear_action")
                            )
                        }
                    }
                }
            }
        }

        if (uiState.exerciseDrafts.isEmpty()) {
            item {
                Column(
                    modifier = Modifier.fillMaxWidth(),
                    verticalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    TintedButton(
                        onClick = openAddExercisePicker,
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Icon(imageVector = Icons.Default.Add, contentDescription = null)
                        Spacer(modifier = Modifier.size(8.dp))
                        Text(stringResource(R.string.action_add_exercise))
                    }
                }
            }
        }

        itemsIndexed(
            items = displayedDrafts,
            key = { _, draft -> draft.draftId }
        ) { index, draft ->
            val isDragged = reorder.draggedKey == draft.draftId
            ExerciseDraftCard(
                index = index,
                draft = draft,
                exercises = uiState.exercises,
                frequentExerciseIds = uiState.frequentExerciseIds,
                recentExerciseIds = uiState.recentExerciseIds,
                exerciseWorkoutCounts = uiState.exerciseWorkoutCounts,
                exerciseMuscleIds = uiState.exerciseMuscleIds,
                addedExerciseIds = uiState.exerciseDrafts.mapNotNull { it.exerciseId }.toSet(),
                lastWeight = draft.exerciseId?.let { uiState.lastWeights[it] },
                invalidFields = startFeedback.invalidFields,
                allowedWeights = draft.exerciseId
                    ?.let { uiState.exerciseLoadProfiles[it]?.allowedWeightsKg }
                    .orEmpty(),
                recommendation = draft.exerciseId?.let { uiState.workoutRecommendations[it] },
                exerciseMediaOwnerKey = exerciseMediaOwnerKey,
                onExerciseSelected = { selectedExerciseId ->
                    onExerciseSelected(draft.draftId, selectedExerciseId)
                },
                onAddSet = { onAddSet(draft.draftId) },
                onRemoveSet = { setIndex -> onRemoveSet(draft.draftId, setIndex) },
                onWeightChanged = { setIndex, value ->
                    onSetWeightChanged(draft.draftId, setIndex, value)
                },
                onRepsChanged = { setIndex, value ->
                    onSetRepsChanged(draft.draftId, setIndex, value)
                },
                onApplyLastWeightToSet = { setIndex -> onApplyLastWeightToSet(draft.draftId, setIndex) },
                onCopyPreviousSet = { setIndex -> onCopyPreviousSet(draft.draftId, setIndex) },
                onDuplicateSet = { setIndex -> onDuplicateSet(draft.draftId, setIndex) },
                onApplySetToAllSets = { setIndex -> onApplySetToAllSets(draft.draftId, setIndex) },
                onApplyWorkoutRecommendation = { onApplyWorkoutRecommendation(draft.draftId) },
                onOpenSmartAlternatives = { onOpenSmartAlternatives(draft.draftId) },
                onRemoveExerciseDraft = { onRemoveExerciseDraft(draft.draftId) },
                canMoveUp = index > 0,
                canMoveDown = index < uiState.exerciseDrafts.lastIndex,
                onMoveExerciseDraft = { offset ->
                    if (onMoveExerciseDraft(draft.draftId, offset)) gymHaptics.perform(GymHapticEvent.Reorder)
                },
                reorderHandle = if (canReorderDrafts) {
                    {
                        ExerciseDragHandle(
                            state = reorder,
                            itemKey = draft.draftId,
                            sourceKeys = draftKeys,
                            enabled = true,
                            onCommit = { _, toIndex -> onMoveExerciseDraftTo(draft.draftId, toIndex) }
                        )
                    }
                } else {
                    null
                },
                modifier = Modifier
                    .exerciseReorderItem(reorder, draft.draftId)
                    .animateItem(
                        fadeInSpec = GymMotion.fadeInSpec(),
                        placementSpec = when {
                            reduceMotion || isDragged -> null
                            reorder.isActive -> GymMotion.snappySpring(IntOffset.VisibilityThreshold)
                            else -> GymMotion.standardSpring(IntOffset.VisibilityThreshold)
                        },
                        fadeOutSpec = GymMotion.fadeOutSpec()
                    )
            )
        }

        if (uiState.exerciseDrafts.isNotEmpty()) {
            item(key = "workout_plan_add_exercise_footer") {
                val addExerciseDescription = stringResource(R.string.action_add_exercise)
                WorkoutFooterButton(
                    label = stringResource(R.string.workout_detail_add_exercise_short),
                    accessibilityLabel = addExerciseDescription,
                    tinted = true,
                    enabled = true,
                    onClick = openAddExercisePicker,
                    modifier = Modifier
                        .fillMaxWidth()
                        .testTag("workout_plan_add_exercise_footer")
                )
            }
        }

        if (uiState.hasValidationError) {
            item {
                AppPanel(
                    modifier = Modifier.fillMaxWidth(),
                    containerColor = MaterialTheme.colorScheme.error.copy(alpha = 0.20f),
                    highlighted = true
                ) {
                    Text(
                        text = stringResource(R.string.message_validation_error),
                        modifier = Modifier.padding(14.dp),
                        style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.colorScheme.error
                    )
                }
            }
        }

        item {
            Column(
                verticalArrangement = Arrangement.spacedBy(8.dp),
                modifier = Modifier.fillMaxWidth()
            ) {
                Button(
                    onClick = when (primaryAction) {
                        WorkoutPlanPrimaryAction.StartSolo -> onStartWorkout
                        WorkoutPlanPrimaryAction.SendLiveInvite -> onSendLiveInvite
                    }.let { action ->
                        {
                            // A field still being edited hands over its value before the plan is read.
                            FocusedNumberField.commit()
                            action()
                        }
                    },
                    modifier = Modifier
                        .fillMaxWidth()
                        .testTag("workout_plan_primary_action"),
                    enabled = !primaryActionInProgress &&
                        !uiState.isTemplateLoading &&
                        !uiState.isSyncingPlanToWatch &&
                        uiState.exerciseDrafts.isNotEmpty() &&
                        (primaryAction != WorkoutPlanPrimaryAction.SendLiveInvite ||
                            isLiveInviteAvailable)
                ) {
                    if (primaryActionInProgress) {
                        CircularProgressIndicator(
                            modifier = Modifier.padding(end = 8.dp).size(18.dp),
                            strokeWidth = 2.dp,
                            color = LocalContentColor.current
                        )
                    }
                    Text(
                        text = when (primaryAction) {
                            WorkoutPlanPrimaryAction.StartSolo ->
                                stringResource(R.string.action_start_workout)
                            WorkoutPlanPrimaryAction.SendLiveInvite ->
                                if (liveInviteTargetName.isNullOrBlank()) {
                                    stringResource(R.string.workout_share_live_friend_title)
                                } else {
                                    formattedStringResource(
                                        R.string.workout_share_live_friend_action,
                                        liveInviteTargetName
                                    )
                                }
                        }
                    )
                }
                // Says why the button above is disabled.
                if (uiState.exerciseDrafts.isEmpty() && !uiState.isTemplateLoading) {
                    Text(
                        text = stringResource(R.string.workout_plan_start_needs_exercise),
                        modifier = Modifier.fillMaxWidth(),
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        textAlign = TextAlign.Center
                    )
                }
            }
        }

        item {
            AppPanel(modifier = Modifier.fillMaxWidth()) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .semantics {
                            stateDescription = if (secondaryOptionsExpanded) {
                                context.getString(R.string.state_expanded)
                            } else {
                                context.getString(R.string.state_collapsed)
                            }
                        }
                        .clickable(role = Role.Button) {
                            secondaryOptionsExpanded = !secondaryOptionsExpanded
                        }
                        .padding(16.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Icon(
                        imageVector = Icons.Default.Tune,
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.primary,
                        modifier = Modifier.padding(end = 12.dp)
                    )
                    Column(modifier = Modifier.weight(1f)) {
                        Text(
                            text = stringResource(R.string.workout_plan_more_options),
                            style = MaterialTheme.typography.titleMedium
                        )
                    }
                    Icon(
                        imageVector = if (secondaryOptionsExpanded) {
                            Icons.Default.ExpandLess
                        } else {
                            Icons.Default.ExpandMore
                        },
                        contentDescription = null
                    )
                }
            }
        }

        if (secondaryOptionsExpanded) {
        item {
            AppPanel(modifier = Modifier.fillMaxWidth()) {
                Column(
                    modifier = Modifier.padding(16.dp),
                    verticalArrangement = Arrangement.spacedBy(14.dp)
                ) {
                    SectionTitle(
                        eyebrow = stringResource(R.string.label_workout_date),
                        title = stringResource(R.string.label_note)
                    )
                    TintedButton(
                        onClick = {
                            showWorkoutDatePicker(
                                context = context,
                                currentTimestamp = uiState.workoutDate,
                                onSelectedEpochDay = onWorkoutDateSelected
                            )
                        },
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Icon(
                            imageVector = Icons.Default.CalendarMonth,
                            contentDescription = null
                        )
                        Spacer(modifier = Modifier.size(8.dp))
                        Text(DateTimeUtils.formatDate(uiState.workoutDate))
                    }
                    // The section title above already names the field, so it carries a placeholder only.
                    val noteLabel = stringResource(R.string.label_note)
                    TextField(
                        value = uiState.note,
                        onValueChange = onNoteChange,
                        modifier = Modifier
                            .fillMaxWidth()
                            .semantics { contentDescription = noteLabel },
                        placeholder = { Text(stringResource(R.string.hint_note)) },
                        minLines = 2,
                        maxLines = 4,
                        shape = GymControlShape,
                        colors = planEditorFieldColors()
                    )
                }
            }
        }

        item {
            AppPanel(modifier = Modifier.fillMaxWidth(), highlighted = true) {
                Column(
                    modifier = Modifier.padding(16.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp)
                ) {
                    SectionTitle(
                        eyebrow = "",
                        title = stringResource(R.string.add_workout_choose_training_day)
                    )
                    val deloadLabel = stringResource(R.string.add_workout_preset_deload)
                    FlowRow(
                        modifier = Modifier
                            .fillMaxWidth()
                            .testTag("workout_plan_presets"),
                        horizontalArrangement = Arrangement.spacedBy(9.dp),
                        verticalArrangement = Arrangement.spacedBy(9.dp)
                    ) {
                        WorkoutTemplatePreset.entries.forEach { preset ->
                            WorkoutPresetPill(
                                preset = preset,
                                enabled = !uiState.isTemplateLoading && !uiState.isSaving,
                                onClick = { onApplyWorkoutPreset(preset, deloadLabel) }
                            )
                        }
                    }
                    uiState.presetMessage?.let { message ->
                        val title = message.preset?.let { stringResource(it.titleResId()) }
                        Text(
                            text = if (title != null) {
                                formattedStringResource(message.textResId, title)
                            } else {
                                stringResource(message.textResId)
                            },
                            style = MaterialTheme.typography.bodyMedium,
                            color = if (message.isError) {
                                MaterialTheme.colorScheme.error
                            } else {
                                MaterialTheme.colorScheme.onSurfaceVariant
                            },
                            modifier = Modifier
                                .fillMaxWidth()
                                .semantics { liveRegion = LiveRegionMode.Polite }
                                .testTag("workout_plan_preset_message")
                        )
                    }
                    TintedButton(
                        onClick = onRepeatLastWorkout,
                        enabled = uiState.canRepeatFromLast && !uiState.isTemplateLoading,
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Icon(imageVector = Icons.Default.Replay, contentDescription = null)
                        Text(
                            text = stringResource(R.string.action_repeat_last_workout),
                            modifier = Modifier.padding(start = 8.dp),
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis
                        )
                    }
                    TintedButton(
                        onClick = onOpenTemplatePicker,
                        enabled = uiState.workoutTemplates.isNotEmpty() && !uiState.isTemplateLoading,
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Icon(imageVector = Icons.Default.Replay, contentDescription = null)
                        Text(
                            text = stringResource(R.string.action_copy_workout_day),
                            modifier = Modifier.padding(start = 8.dp),
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis
                        )
                    }
                }
            }
        }

        item {
            AppPanel(modifier = Modifier.fillMaxWidth()) {
                Column(
                    modifier = Modifier.padding(16.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp)
                ) {
                    SectionTitle(
                        eyebrow = stringResource(R.string.title_add_workout),
                        title = stringResource(R.string.action_sync_plan_to_garmin),
                        supporting = stringResource(R.string.add_workout_plan_mode_hint)
                    )
                    if (garminWatchIsLite) {
                        Text(
                            text = stringResource(R.string.garmin_lite_free_only_notice),
                            style = MaterialTheme.typography.bodyMedium,
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                    }
                    TintedButton(
                        onClick = onSyncPlanToWatch,
                        modifier = Modifier.fillMaxWidth(),
                        enabled = selectedExerciseCount > 0 &&
                            !uiState.isSyncingPlanToWatch &&
                            !garminWatchIsLite
                    ) {
                        if (uiState.isSyncingPlanToWatch) {
                            CircularProgressIndicator(
                                modifier = Modifier
                                    .padding(end = 8.dp)
                                    .size(18.dp),
                                strokeWidth = 2.dp
                            )
                        }
                        Text(
                            text = if (uiState.isSyncingPlanToWatch) {
                                stringResource(R.string.action_sync_plan_to_watch_in_progress)
                            } else {
                                stringResource(R.string.action_sync_plan_to_garmin)
                            }
                        )
                    }
                    when (uiState.didSyncPlanToWatch) {
                        true -> Text(
                            text = uiState.watchPlanSyncNotice?.asString()
                                ?: stringResource(R.string.message_plan_sync_success),
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.primary
                        )
                        false -> Text(
                            text = uiState.watchPlanSyncError?.asString()
                                ?: stringResource(R.string.message_plan_sync_failed),
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.error
                        )
                        null -> Unit
                    }
                }
            }
        }

        item {
            Column(
                verticalArrangement = Arrangement.spacedBy(8.dp),
                modifier = Modifier.fillMaxWidth()
            ) {
                Text(
                    text = stringResource(R.string.add_workout_active_mode_hint),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
                if (workoutPlanAllowsGenericShare(hasLiveInviteTarget)) {
                    TintedButton(
                        onClick = onShareWorkout,
                        modifier = Modifier.fillMaxWidth(),
                        enabled = selectedExerciseCount > 0 && !uiState.isSaving
                    ) {
                        Icon(
                            imageVector = GymIcons.ShareUp,
                            contentDescription = null
                        )
                        Spacer(modifier = Modifier.size(8.dp))
                        Text(text = stringResource(R.string.action_share_workout))
                    }
                }
                if (uiState.isDirty ||
                    uiState.exerciseDrafts.isNotEmpty() ||
                    uiState.note.isNotBlank()
                ) {
                    TextButton(
                        onClick = { showDiscardConfirmation = true },
                        enabled = !uiState.isSaving && !uiState.isTemplateLoading,
                        modifier = Modifier
                            .fillMaxWidth()
                            .testTag("workout_plan_discard_draft")
                    ) {
                        Icon(
                            imageVector = Icons.Default.Delete,
                            contentDescription = null,
                            tint = MaterialTheme.colorScheme.error
                        )
                        Spacer(modifier = Modifier.size(8.dp))
                        Text(
                            text = stringResource(R.string.workout_plan_discard_draft),
                            color = MaterialTheme.colorScheme.error
                        )
                    }
                }
            }
        }
        }
    }
        if (editorInteractionsLocked) {
            val lockInteractionSource = remember { MutableInteractionSource() }
            Box(
                modifier = Modifier
                    .matchParentSize()
                    .testTag("workout_plan_editor_locked")
                    .clickable(
                        interactionSource = lockInteractionSource,
                        indication = null,
                        onClick = {}
                    )
                    .semantics { disabled() }
            )
        }
    }

    BackHandler(enabled = editorInteractionsLocked) {}
    BackHandler(enabled = !editorInteractionsLocked, onBack = requestClose)
    LaunchedEffect(externalCloseRequestVersion, editorInteractionsLocked) {
        if (externalCloseRequestVersion > 0L && !editorInteractionsLocked) {
            requestClose()
            onExternalCloseRequestHandled()
        }
    }
    LaunchedEffect(uiState.isDirty) {
        onDirtyStateChanged(uiState.isDirty)
    }
    LaunchedEffect(editorInteractionsLocked) {
        onInteractionLockChanged(editorInteractionsLocked)
    }
    DisposableEffect(Unit) {
        onDispose {
            onDirtyStateChanged(false)
            onInteractionLockChanged(false)
        }
    }
    if (showDiscardConfirmation && !editorInteractionsLocked) {
        GymAlertDialog(
            onDismissRequest = { showDiscardConfirmation = false },
            title = stringResource(R.string.workout_plan_discard_title),
            text = { Text(stringResource(R.string.workout_plan_discard_message)) },
            confirmButton = {
                GymAlertDialogButton(
                    onClick = onDiscardPlan,
                    role = GymAlertDialogButtonRole.Destructive
                ) {
                    Text(stringResource(R.string.workout_plan_discard_changes))
                }
            },
            dismissButton = {
                GymAlertDialogButton(
                    onClick = { showDiscardConfirmation = false },
                    role = GymAlertDialogButtonRole.Cancel
                ) {
                    Text(stringResource(R.string.workout_plan_keep_editing))
                }
            }
        )
    }
    if (showVoiceWorkoutSheet && !editorInteractionsLocked) {
        VoiceWorkoutDraftSheet(
            exercises = uiState.exercises,
            existingExerciseCount = uiState.exerciseDrafts.size,
            onApply = { drafts, replace ->
                onApplyVoiceWorkout(drafts, replace)
                showVoiceWorkoutSheet = false
            },
            onDismiss = { showVoiceWorkoutSheet = false }
        )
    }
    if (showClearConfirmation && !editorInteractionsLocked) {
        GymAlertDialog(
            onDismissRequest = { showClearConfirmation = false },
            title = stringResource(R.string.workout_plan_clear_title),
            text = { Text(stringResource(R.string.workout_plan_clear_message)) },
            confirmButton = {
                GymAlertDialogButton(
                    onClick = {
                        showClearConfirmation = false
                        onClearPlan()
                    },
                    role = GymAlertDialogButtonRole.Destructive
                ) {
                    Text(stringResource(R.string.workout_plan_clear_action))
                }
            },
            dismissButton = {
                GymAlertDialogButton(
                    onClick = { showClearConfirmation = false },
                    role = GymAlertDialogButtonRole.Cancel
                ) {
                    Text(stringResource(R.string.workout_plan_clear_keep))
                }
            }
        )
    }

    if (uiState.isTemplatePickerOpen && !editorInteractionsLocked) {
        GymModalBottomSheet(
            onDismissRequest = onCloseTemplatePicker,
        ) {
            WorkoutTemplatePickerContent(
                templates = uiState.workoutTemplates,
                onCopyWorkoutTemplate = onCopyWorkoutTemplate,
                onDismiss = onCloseTemplatePicker
            )
        }
    }

    uiState.smartAlternativePicker?.takeUnless { editorInteractionsLocked }?.let { picker ->
        GymModalBottomSheet(
            onDismissRequest = onCloseSmartAlternatives,
        ) {
            SmartWorkoutAlternativePickerContent(
                currentExerciseName = uiState.exercises
                    .firstOrNull { it.id == picker.expectedExerciseId }
                    ?.name,
                alternatives = picker.alternatives,
                exerciseMediaOwnerKey = exerciseMediaOwnerKey,
                onSelect = { replacementExerciseId ->
                    onApplySmartAlternative(
                        picker.draftId,
                        picker.expectedExerciseId,
                        replacementExerciseId
                    )
                },
                onDismiss = onCloseSmartAlternatives
            )
        }
    }
}

internal enum class WorkoutPlanPrimaryAction {
    StartSolo,
    SendLiveInvite
}

internal fun workoutPlanAllowsGenericShare(hasLiveInviteTarget: Boolean): Boolean =
    !hasLiveInviteTarget

internal fun workoutPlanEditorInteractionsLocked(isLiveInviteSending: Boolean): Boolean =
    isLiveInviteSending

internal fun workoutPlanPrimaryAction(hasLiveInviteTarget: Boolean): WorkoutPlanPrimaryAction =
    if (hasLiveInviteTarget) {
        WorkoutPlanPrimaryAction.SendLiveInvite
    } else {
        WorkoutPlanPrimaryAction.StartSolo
    }

private fun showWorkoutDatePicker(
    context: Context,
    currentTimestamp: Long,
    onSelectedEpochDay: (Long) -> Unit
) {
    val zoneId = ZoneId.systemDefault()
    val currentDate = Instant.ofEpochMilli(currentTimestamp).atZone(zoneId).toLocalDate()
    DatePickerDialog(
        context,
        { _, year, zeroBasedMonth, dayOfMonth ->
            runCatching { LocalDate.of(year, zeroBasedMonth + 1, dayOfMonth) }
                .getOrNull()
                ?.let { selectedDate -> onSelectedEpochDay(selectedDate.toEpochDay()) }
        },
        currentDate.year,
        currentDate.monthValue - 1,
        currentDate.dayOfMonth
    ).apply {
        datePicker.maxDate = System.currentTimeMillis()
    }.show()
}

@Composable
private fun SmartCoachPanel(
    trainingProfile: TrainingProfile,
    onEditTrainingSettings: () -> Unit,
    selectedEffort: SmartWorkoutEffort,
    generatedPlan: SmartWorkoutPlanSummaryUiModel?,
    generatedPlanNeedsRefresh: Boolean,
    onEffortSelected: (SmartWorkoutEffort) -> Unit,
    onGenerateSmartWorkout: () -> Unit
) {
    // Collapsed by default: title, settings summary, edit link and chevron. Expanding reveals the
    // settings row, effort chips, plan info and Build.
    var expanded by rememberSaveable { mutableStateOf(false) }
    val context = LocalContext.current
    AppPanel(modifier = Modifier.fillMaxWidth(), highlighted = true) {
        Column(
            modifier = Modifier.padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Column(
                    modifier = Modifier
                        .weight(1f)
                        .heightIn(min = 48.dp)
                        .semantics {
                            stateDescription = if (expanded) {
                                context.getString(R.string.state_expanded)
                            } else {
                                context.getString(R.string.state_collapsed)
                            }
                        }
                        .clickable(role = Role.Button) { expanded = !expanded },
                    verticalArrangement = Arrangement.Center
                ) {
                    Text(
                        text = stringResource(R.string.smart_coach_title),
                        modifier = Modifier.semantics { heading() },
                        style = MaterialTheme.typography.titleLarge,
                        color = MaterialTheme.colorScheme.onSurface
                    )
                    if (!expanded) {
                        Text(
                            text = trainingProfile.trainingSettingsSummary(),
                            style = MaterialTheme.typography.bodyMedium,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis
                        )
                    }
                }
                if (!expanded) {
                    Spacer(modifier = Modifier.width(8.dp))
                    Box(
                        modifier = Modifier
                            .heightIn(min = 48.dp)
                            .clickable(
                                onClickLabel = stringResource(R.string.training_settings_edit_description),
                                role = Role.Button,
                                onClick = onEditTrainingSettings
                            )
                            .padding(horizontal = 8.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = stringResource(R.string.training_settings_edit),
                            style = MaterialTheme.typography.bodyMedium,
                            fontWeight = FontWeight.SemiBold,
                            color = MaterialTheme.colorScheme.primary
                        )
                    }
                }
                Box(
                    modifier = Modifier
                        .size(48.dp)
                        .clickable { expanded = !expanded }
                        .clearAndSetSemantics { },
                    contentAlignment = Alignment.Center
                ) {
                    Icon(
                        imageVector = if (expanded) Icons.Default.ExpandLess else Icons.Default.ExpandMore,
                        contentDescription = null
                    )
                }
            }
            if (expanded) {
                // The coach settings summary sits at the top of the expanded card; the full editor is shared.
                TrainingSettingsSummaryRow(profile = trainingProfile, onEdit = onEditTrainingSettings)
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    SmartWorkoutEffort.entries.chunked(2).forEach { rowEfforts ->
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            rowEfforts.forEach { effort ->
                                FilterChip(
                                    selected = selectedEffort == effort,
                                    onClick = { onEffortSelected(effort) },
                                    label = { Text(effort.smartCoachLabel()) },
                                    modifier = Modifier.weight(1f),
                                    colors = planEditorChipColors(),
                                    border = null
                                )
                            }
                        }
                    }
                }
                generatedPlan?.let { plan ->
                    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        if (generatedPlanNeedsRefresh) {
                            Text(
                                text = stringResource(R.string.smart_coach_plan_needs_refresh),
                                style = MaterialTheme.typography.labelMedium,
                                color = MaterialTheme.colorScheme.error
                            )
                        }
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            Icon(
                                imageVector = Icons.Default.TrackChanges,
                                contentDescription = null,
                                modifier = Modifier.size(18.dp),
                                tint = MaterialTheme.colorScheme.onSurfaceVariant
                            )
                            Text(
                                text = formattedStringResource(
                                    R.string.smart_coach_focus_rir,
                                    plan.focus.smartCoachLabel(),
                                    plan.rirSummary
                                ),
                                style = MaterialTheme.typography.titleSmall
                            )
                        }
                        if (plan.requestedEffort != plan.appliedEffort) {
                            Text(
                                text = formattedStringResource(
                                    R.string.smart_coach_effort_override,
                                    plan.requestedEffort.smartCoachLabel(),
                                    plan.appliedEffort.smartCoachLabel()
                                ),
                                style = MaterialTheme.typography.bodySmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant
                            )
                        }
                        plan.effortAdjustment?.let { adjustment ->
                            Text(
                                text = adjustment.smartCoachLabel(),
                                style = MaterialTheme.typography.bodySmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant
                            )
                        }
                    }
                }
                Button(
                    onClick = onGenerateSmartWorkout,
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Icon(imageVector = Icons.Default.AutoAwesome, contentDescription = null)
                    Text(
                        text = stringResource(R.string.action_generate_smart_workout),
                        modifier = Modifier.padding(start = 8.dp),
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }
            }
        }
    }
}

@Composable
private fun SmartWorkoutEffort.smartCoachLabel(): String = when (this) {
    SmartWorkoutEffort.Auto -> stringResource(R.string.smart_effort_auto)
    SmartWorkoutEffort.Recovery -> stringResource(R.string.smart_effort_recovery)
    SmartWorkoutEffort.Standard -> stringResource(R.string.smart_effort_standard)
    SmartWorkoutEffort.Hard -> stringResource(R.string.smart_effort_hard)
}

@Composable
private fun SmartWorkoutEffortAdjustment.smartCoachLabel(): String = when (this) {
    SmartWorkoutEffortAdjustment.AutoRecovery ->
        stringResource(R.string.smart_effort_adjustment_auto_recovery)
    SmartWorkoutEffortAdjustment.FeedbackHardRecovery ->
        stringResource(R.string.smart_effort_adjustment_feedback_hard)
    SmartWorkoutEffortAdjustment.FeedbackEasyExtraSet ->
        stringResource(R.string.smart_effort_adjustment_feedback_easy)
    SmartWorkoutEffortAdjustment.ReadinessLowRecovery ->
        stringResource(R.string.smart_effort_adjustment_readiness_low)
    SmartWorkoutEffortAdjustment.HardInsufficientHistory ->
        stringResource(R.string.smart_effort_adjustment_history)
    SmartWorkoutEffortAdjustment.HardRecentBreak ->
        stringResource(R.string.smart_effort_adjustment_break)
    SmartWorkoutEffortAdjustment.HardMusclesRecovering ->
        stringResource(R.string.smart_effort_adjustment_recovery)
}

@Composable
private fun SmartWorkoutFocus.smartCoachLabel(): String = when (this) {
    SmartWorkoutFocus.Upper -> stringResource(R.string.smart_focus_upper)
    SmartWorkoutFocus.Lower -> stringResource(R.string.smart_focus_lower)
    SmartWorkoutFocus.Push -> stringResource(R.string.smart_focus_push)
    SmartWorkoutFocus.Pull -> stringResource(R.string.smart_focus_pull)
    SmartWorkoutFocus.Legs -> stringResource(R.string.smart_focus_legs)
    SmartWorkoutFocus.FullBody -> stringResource(R.string.smart_focus_full_body)
}

@Composable
private fun WorkoutTemplatePickerContent(
    templates: List<WorkoutTemplatePreviewUiModel>,
    onCopyWorkoutTemplate: (Long) -> Unit,
    onDismiss: () -> Unit
) {
    LazyColumn(
        modifier = Modifier.fillMaxWidth().sheetListScrollGuard(),
        contentPadding = PaddingValues(start = 16.dp, top = 4.dp, end = 16.dp, bottom = 28.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        item {
            Text(
                text = stringResource(R.string.template_picker_title),
                style = MaterialTheme.typography.headlineSmall
            )
        }

        if (templates.isEmpty()) {
            item {
                Text(
                    text = stringResource(R.string.template_picker_empty),
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
        } else {
            items(
                items = templates,
                key = { it.sessionId }
            ) { template ->
                val copyLabel = stringResource(R.string.action_copy_workout_day)
                val exerciseNames = template.exerciseNames
                    .map { localizedExerciseName(it) }
                    .joinToString(" \u00B7 ")
                AppPanel(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(GymPanelShape)
                        .clickable(
                            role = Role.Button,
                            onClickLabel = copyLabel
                        ) { onCopyWorkoutTemplate(template.sessionId) },
                    highlighted = true
                ) {
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .heightIn(min = 48.dp)
                            .padding(horizontal = 12.dp, vertical = 12.dp),
                        verticalArrangement = Arrangement.spacedBy(4.dp)
                    ) {
                        Text(
                            text = DateTimeUtils.formatDate(template.date),
                            style = MaterialTheme.typography.titleSmall
                        )
                        if (exerciseNames.isNotEmpty()) {
                            Text(
                                text = exerciseNames,
                                style = MaterialTheme.typography.bodySmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                        Text(
                            text = formattedStringResource(
                                R.string.template_picker_summary,
                                formattedPluralStringResource(
                                    R.plurals.saved_workout_exercise_count,
                                    template.exerciseCount,
                                    template.exerciseCount
                                ),
                                formattedPluralStringResource(
                                    R.plurals.saved_workout_set_count,
                                    template.setCount,
                                    template.setCount
                                )
                            ),
                            style = MaterialTheme.typography.labelMedium,
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                    }
                }
            }
        }

        item {
            HorizontalDivider()
            TintedButton(
                onClick = onDismiss,
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(top = 10.dp)
            ) {
                Text(stringResource(R.string.action_cancel))
            }
        }
    }
}

/**
 * One exercise of the plan, built from the same card pieces as the active and saved workout screens
 * ([WorkoutExerciseCardShell], header, [SetEditorCapsules], tinted [WorkoutFooterButton]) so all
 * three read alike. The plan's cards are highlighted and never collapse; the header menu holds
 * "Replace with similar" and the immediate (draft-only) "Delete".
 */
@Composable
private fun ExerciseDraftCard(
    index: Int,
    draft: ExerciseInputState,
    exercises: List<ExerciseEntity>,
    frequentExerciseIds: List<Long>,
    recentExerciseIds: List<Long>,
    exerciseWorkoutCounts: Map<Long, Int>,
    exerciseMuscleIds: Map<String, Set<String>>,
    addedExerciseIds: Set<Long>,
    lastWeight: Double?,
    invalidFields: Set<SetFieldKey>,
    allowedWeights: List<Double>,
    recommendation: WorkoutRecommendation?,
    exerciseMediaOwnerKey: String,
    onExerciseSelected: (Long) -> Unit,
    onAddSet: () -> Unit,
    onRemoveSet: (Int) -> Unit,
    onWeightChanged: (Int, String) -> Unit,
    onRepsChanged: (Int, String) -> Unit,
    onApplyLastWeightToSet: (Int) -> Unit,
    onCopyPreviousSet: (Int) -> Unit,
    onDuplicateSet: (Int) -> Unit,
    onApplySetToAllSets: (Int) -> Unit,
    onApplyWorkoutRecommendation: () -> Unit,
    onOpenSmartAlternatives: () -> Unit,
    onRemoveExerciseDraft: () -> Unit,
    canMoveUp: Boolean,
    canMoveDown: Boolean,
    onMoveExerciseDraft: (Int) -> Unit,
    reorderHandle: (@Composable () -> Unit)? = null,
    modifier: Modifier = Modifier
) {
    val selectedExercise = exercises.firstOrNull { it.id == draft.exerciseId }
    val exerciseName = selectedExercise?.let { localizedExerciseName(it.name) }
        ?: formattedStringResource(R.string.exercise_block_title, index + 1)
    val locale = Locale.forLanguageTag(currentAppLanguageTag())
    val addSetDescription = stringResource(R.string.action_add_planned_set)

    val moveUpLabel = stringResource(R.string.workout_exercise_move_up)
    val moveDownLabel = stringResource(R.string.workout_exercise_move_down)

    WorkoutExerciseCardShell(modifier = modifier, highlighted = true) {
        WorkoutExerciseCardHeader(
            title = exerciseName,
            onToggleExpanded = null,
            leading = reorderHandle,
            accessibilityActions = buildList {
                if (canMoveUp) add(CustomAccessibilityAction(moveUpLabel) { onMoveExerciseDraft(-1); true })
                if (canMoveDown) add(CustomAccessibilityAction(moveDownLabel) { onMoveExerciseDraft(1); true })
            },
            media = selectedExercise?.let { exercise ->
                {
                    WorkoutExerciseMedia(
                        exerciseId = exercise.id,
                        exerciseName = exercise.name,
                        ownerKey = exerciseMediaOwnerKey
                    )
                }
            },
            menu = {
                WorkoutExerciseMenu(
                    enabled = true,
                    onRemove = onRemoveExerciseDraft,
                    modifier = Modifier.testTag("workout_plan_exercise_menu"),
                    removeLabel = stringResource(R.string.action_delete),
                    buttonDescription = formattedStringResource(R.string.cd_exercise_actions, exerciseName),
                    onMoveUp = { onMoveExerciseDraft(-1) },
                    onMoveDown = { onMoveExerciseDraft(1) },
                    canMoveUp = canMoveUp,
                    canMoveDown = canMoveDown,
                    extraItems = { closeMenu ->
                        if (selectedExercise != null) {
                            DropdownMenuItem(
                                text = { Text(stringResource(R.string.editor_replace_with_similar)) },
                                leadingIcon = {
                                    Icon(imageVector = Icons.Default.Replay, contentDescription = null)
                                },
                                onClick = {
                                    closeMenu()
                                    onOpenSmartAlternatives()
                                }
                            )
                        }
                    }
                )
            }
        ) {
            if (lastWeight != null) {
                val formattedLastWeight = remember(lastWeight, locale) {
                    NumberFormat.getNumberInstance(locale).apply {
                        minimumFractionDigits = 0
                        maximumFractionDigits = 2
                    }.format(lastWeight)
                }
                Text(
                    text = formattedStringResource(R.string.editor_last_logged, formattedLastWeight),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
        }

        if (draft.exerciseId == null) {
            val selectExerciseLabel = stringResource(R.string.label_select_exercise)
            ExerciseCatalogSelector(
                selectedExerciseId = draft.exerciseId,
                addedExerciseIds = addedExerciseIds,
                exercises = exercises,
                frequentExerciseIds = frequentExerciseIds,
                recentExerciseIds = recentExerciseIds,
                exerciseWorkoutCounts = exerciseWorkoutCounts,
                exerciseMuscleIds = exerciseMuscleIds,
                exerciseMediaOwnerKey = exerciseMediaOwnerKey,
                onExerciseSelected = onExerciseSelected,
                modifier = Modifier.fillMaxWidth(),
                trigger = { openPicker ->
                    WorkoutFooterButton(
                        label = selectExerciseLabel,
                        accessibilityLabel = selectExerciseLabel,
                        tinted = true,
                        enabled = true,
                        onClick = openPicker,
                        modifier = Modifier.fillMaxWidth()
                    )
                }
            )
        }

        if (recommendation != null) {
            SmartRecommendationPanel(
                recommendation = recommendation,
                onApplyWorkoutRecommendation = onApplyWorkoutRecommendation
            )
        }

        // Set rows are addressed by index: a field being edited is committed before rows move or copy.
        val focusManager = LocalFocusManager.current
        val afterCommit: (() -> Unit) -> Unit = { action ->
            FocusedNumberField.commit()
            focusManager.clearFocus()
            action()
        }

        if (draft.sets.isNotEmpty()) {
            Column(modifier = Modifier.fillMaxWidth()) {
                draft.sets.forEachIndexed { setIndex, set ->
                    if (setIndex > 0) {
                        HorizontalDivider(
                            thickness = 1.dp,
                            color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.6f)
                        )
                    }
                    WorkoutSetDraftRow(
                        position = setIndex,
                        isFirst = setIndex == 0,
                        isLast = setIndex == draft.sets.lastIndex,
                        set = set,
                        exerciseName = exerciseName,
                        lastWeight = lastWeight,
                        weightError = SetFieldKey(draft.draftId, setIndex, SetInputField.Weight) in invalidFields &&
                            !isValidWeightInput(set.weight),
                        repsError = SetFieldKey(draft.draftId, setIndex, SetInputField.Reps) in invalidFields &&
                            !isValidRepsInput(set.reps),
                        allowedWeights = allowedWeights,
                        onWeightChanged = { onWeightChanged(setIndex, it) },
                        onRepsChanged = { onRepsChanged(setIndex, it) },
                        onApplyLastWeight = { afterCommit { onApplyLastWeightToSet(setIndex) } },
                        onCopyPrevious = { afterCommit { onCopyPreviousSet(setIndex) } },
                        onDuplicate = { afterCommit { onDuplicateSet(setIndex) } },
                        canApplyToAll = draft.sets.size > 1 &&
                            isValidWeightInput(set.weight) && isValidRepsInput(set.reps),
                        onApplyToAll = { afterCommit { onApplySetToAllSets(setIndex) } },
                        onDelete = { afterCommit { onRemoveSet(setIndex) } }
                    )
                }
            }
        }

        WorkoutFooterButton(
            label = stringResource(R.string.editor_add_set_short),
            accessibilityLabel = addSetDescription,
            tinted = true,
            enabled = true,
            onClick = onAddSet,
            modifier = Modifier.fillMaxWidth()
        )
    }
}

/**
 * One planned set: the number badge, the shared `− 12 kg +` / `− 4 +` capsules with the trash
 * button (the editor is always open; the weight value is tappable for keyboard entry), and a row of
 * compact tonal quick-fill pills (Last, Prev., Copy) aligned under the capsules.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun WorkoutSetDraftRow(
    position: Int,
    isFirst: Boolean,
    isLast: Boolean,
    set: SetInputState,
    exerciseName: String,
    lastWeight: Double?,
    weightError: Boolean,
    repsError: Boolean,
    allowedWeights: List<Double>,
    onWeightChanged: (String) -> Unit,
    onRepsChanged: (String) -> Unit,
    onApplyLastWeight: () -> Unit,
    onCopyPrevious: () -> Unit,
    onDuplicate: () -> Unit,
    canApplyToAll: Boolean,
    onApplyToAll: () -> Unit,
    onDelete: () -> Unit
) {
    val number = position + 1
    Column(
        modifier = Modifier
            .fillMaxWidth()
            // The card's 12dp rhythm already separates the first and last set from their neighbours.
            .padding(
                top = if (isFirst) 0.dp else PlainSetRowPadding,
                bottom = if (isLast) 0.dp else PlainSetRowPadding
            ),
        verticalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            SetNumberBadge(number)
            SetEditorCapsules(
                modifier = Modifier.weight(1f),
                number = number,
                weightInput = set.weight,
                repsInput = set.reps,
                allowedWeights = allowedWeights,
                enabled = true,
                onWeightChanged = onWeightChanged,
                onRepsChanged = onRepsChanged,
                deleteDescription = formattedStringResource(R.string.cd_delete_set_named, number, exerciseName),
                onDelete = onDelete,
                weightError = weightError,
                repsError = repsError
            )
        }
        // The quick chips wrap onto a second line at large fonts; none is clipped at the edge.
        FlowRow(
            modifier = Modifier
                .fillMaxWidth()
                .padding(start = SetNumberBadgeSize + 8.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            val lastWeightLabel = stringResource(R.string.cd_chip_last_weight)
            val previousLabel = stringResource(R.string.cd_chip_previous)
            val copyLabel = stringResource(R.string.cd_chip_copy_set)
            SetQuickChip(
                text = stringResource(R.string.editor_chip_last_weight),
                description = lastWeightLabel,
                enabled = lastWeight != null,
                onClick = onApplyLastWeight
            )
            SetQuickChip(
                text = stringResource(R.string.editor_chip_previous),
                description = previousLabel,
                enabled = position > 0,
                onClick = onCopyPrevious
            )
            SetQuickChip(
                text = stringResource(R.string.editor_chip_copy),
                description = copyLabel,
                enabled = true,
                onClick = onDuplicate
            )
            if (canApplyToAll) {
                SetQuickChip(
                    text = stringResource(R.string.plan_editor_apply_to_all_sets),
                    description = null,
                    enabled = true,
                    onClick = onApplyToAll
                )
            }
        }
    }
}

/** Compact tonal pill (36dp, fully rounded like the capsules, primary text on primary 12%) inside a 44dp tap target. */
@Composable
private fun SetQuickChip(
    text: String,
    description: String?,
    enabled: Boolean,
    onClick: () -> Unit
) {
    val primary = MaterialTheme.colorScheme.primary
    Box(
        modifier = Modifier
            .heightIn(min = 44.dp)
            .clip(CircleShape)
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick)
            .semantics(mergeDescendants = true) {
                if (description != null) contentDescription = description
            },
        contentAlignment = Alignment.Center
    ) {
        Box(
            modifier = Modifier
                .height(36.dp)
                .background(primary.copy(alpha = if (enabled) 0.12f else 0.06f), CircleShape)
                .padding(horizontal = 14.dp),
            contentAlignment = Alignment.Center
        ) {
            Text(
                text = text,
                style = MaterialTheme.typography.labelLarge,
                color = if (enabled) primary else primary.copy(alpha = 0.38f),
                maxLines = 1,
                modifier = Modifier.clearAndSetSemantics {}
            )
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun SmartRecommendationPanel(
    recommendation: WorkoutRecommendation,
    onApplyWorkoutRecommendation: () -> Unit
) {
    // At large fonts the action drops under the status instead of cutting the status to "Удер…".
    FlowRow(
        modifier = Modifier.fillMaxWidth().heightIn(min = 40.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalArrangement = Arrangement.spacedBy(2.dp)
    ) {
        Text(
            text = formattedStringResource(
                R.string.smart_coach_status_compact,
                recommendation.kind.smartCoachLabel(),
                recommendation.targetRir.first,
                recommendation.targetRir.last
            ),
            modifier = Modifier.align(Alignment.CenterVertically).padding(end = 8.dp),
            style = MaterialTheme.typography.labelLarge,
            // Informational for every kind (Deload and Comeback are advice, not errors).
            color = MaterialTheme.colorScheme.primary
        )
        TextButton(
            onClick = onApplyWorkoutRecommendation,
            modifier = Modifier.height(40.dp).align(Alignment.CenterVertically),
            contentPadding = PaddingValues(horizontal = 8.dp)
        ) {
            Text(stringResource(R.string.action_apply_smart_plan))
        }
    }
}

@Composable
private fun WorkoutRecommendationKind.smartCoachLabel(): String {
    return when (this) {
        WorkoutRecommendationKind.NewExercise -> stringResource(R.string.smart_kind_new_exercise)
        WorkoutRecommendationKind.ProgressiveOverload -> stringResource(R.string.smart_kind_progressive_overload)
        WorkoutRecommendationKind.HoldAndBuild -> stringResource(R.string.smart_kind_hold_and_build)
        WorkoutRecommendationKind.Deload -> stringResource(R.string.smart_kind_deload)
        WorkoutRecommendationKind.Comeback -> stringResource(R.string.smart_kind_comeback)
        WorkoutRecommendationKind.PlateauBreak -> stringResource(R.string.smart_kind_plateau_break)
    }
}

@Composable
private fun SmartWorkoutAlternativePickerContent(
    currentExerciseName: String?,
    alternatives: List<SmartWorkoutAlternative>,
    exerciseMediaOwnerKey: String,
    onSelect: (Long) -> Unit,
    onDismiss: () -> Unit
) {
    LazyColumn(
        modifier = Modifier.fillMaxWidth().sheetListScrollGuard(),
        contentPadding = PaddingValues(start = 16.dp, top = 4.dp, end = 16.dp, bottom = 28.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        item {
            Text(
                text = stringResource(R.string.smart_alternatives_title),
                style = MaterialTheme.typography.headlineSmall
            )
            currentExerciseName?.let { name ->
                Text(
                    text = formattedStringResource(
                        R.string.smart_alternatives_for,
                        localizedExerciseName(name)
                    ),
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
        }

        items(
            items = alternatives,
            key = { it.exercise.id }
        ) { alternative ->
            SmartWorkoutAlternativeCard(
                alternative = alternative,
                exerciseMediaOwnerKey = exerciseMediaOwnerKey,
                onSelect = { onSelect(alternative.exercise.id) }
            )
        }

        if (alternatives.isEmpty()) {
            item {
                Text(
                    text = stringResource(R.string.smart_alternatives_empty),
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
        }

        item {
            TintedButton(
                onClick = onDismiss,
                modifier = Modifier.fillMaxWidth()
            ) {
                Text(stringResource(R.string.action_close))
            }
        }
    }
}

@Composable
private fun SmartWorkoutAlternativeCard(
    alternative: SmartWorkoutAlternative,
    exerciseMediaOwnerKey: String,
    onSelect: () -> Unit
) {
    AppPanel(modifier = Modifier.fillMaxWidth(), highlighted = true) {
        Column(
            modifier = Modifier.padding(12.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(10.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                ExerciseMediaPreview(
                    exerciseId = alternative.exercise.id,
                    exerciseName = alternative.exercise.name,
                    ownerKey = exerciseMediaOwnerKey,
                    width = 76.dp,
                    height = 64.dp,
                    editable = false
                )
                Column(modifier = Modifier.weight(1f)) {
                    Text(
                        text = localizedExerciseName(alternative.exercise.name),
                        style = MaterialTheme.typography.titleMedium,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis
                    )
                    Text(
                        text = formattedStringResource(
                            R.string.smart_alternative_prescription,
                            formattedPluralStringResource(
                                R.plurals.saved_workout_set_count,
                                alternative.recommendation.sets.size,
                                alternative.recommendation.sets.size
                            ),
                            (alternative.recommendation.sets.firstOrNull()?.reps ?: 0).let { reps ->
                                formattedPluralStringResource(R.plurals.saved_workout_rep_count, reps, reps)
                            },
                            alternative.recommendation.targetRir.first,
                            alternative.recommendation.targetRir.last
                        ),
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                }
            }
            val reasonLabels = mutableListOf<String>()
            alternative.reasons.take(3).forEach { reason ->
                reasonLabels += reason.smartCoachLabel()
            }
            Text(
                text = reasonLabels.joinToString(separator = " · "),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant
            )
            Button(onClick = onSelect, modifier = Modifier.fillMaxWidth()) {
                Text(stringResource(R.string.smart_alternative_select))
            }
        }
    }
}

@Composable
private fun SmartWorkoutAlternativeReason.smartCoachLabel(): String = when (this) {
    SmartWorkoutAlternativeReason.SameMovement -> stringResource(R.string.smart_alternative_same_movement)
    SmartWorkoutAlternativeReason.SameMuscles -> stringResource(R.string.smart_alternative_same_muscles)
    SmartWorkoutAlternativeReason.SimilarRole -> stringResource(R.string.smart_alternative_similar_role)
    SmartWorkoutAlternativeReason.SameEquipment -> stringResource(R.string.smart_alternative_same_equipment)
    SmartWorkoutAlternativeReason.Familiar -> stringResource(R.string.smart_alternative_familiar)
    SmartWorkoutAlternativeReason.Favorite -> stringResource(R.string.smart_alternative_favorite)
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun ExerciseSelector(
    selectedExerciseId: Long?,
    exercises: List<ExerciseEntity>,
    frequentExerciseIds: List<Long>,
    exerciseWorkoutCounts: Map<Long, Int>,
    exerciseMuscleIds: Map<String, Set<String>>,
    onExerciseSelected: (Long) -> Unit,
    modifier: Modifier = Modifier
) {
    var expanded by rememberSaveable { mutableStateOf(false) }
    var query by rememberSaveable { mutableStateOf("") }
    var frequentOnly by rememberSaveable { mutableStateOf(false) }
    var bodyFilter by rememberSaveable { mutableStateOf(ExerciseBodyFilter.All) }
    var muscleFilter by rememberSaveable { mutableStateOf<String?>(null) }
    var sortMode by rememberSaveable { mutableStateOf(ExerciseSortMode.Name) }
    var favoritesOnly by rememberSaveable { mutableStateOf(false) }
    val languageTag = currentAppLanguageTag()
    val selectedLabel = exercises
        .firstOrNull { it.id == selectedExerciseId }
        ?.let { BuiltInExerciseCatalog.displayName(it.name, languageTag) }
        ?: stringResource(R.string.label_select_exercise)
    val visibleExercises = remember(
        exercises,
        frequentExerciseIds,
        exerciseWorkoutCounts,
        exerciseMuscleIds,
        query,
        frequentOnly,
        bodyFilter,
        muscleFilter,
        sortMode,
        favoritesOnly,
        languageTag
    ) {
        filterAndSortExercises(
            exercises = exercises,
            exerciseWorkoutCounts = exerciseWorkoutCounts,
            muscleIdsByExerciseName = exerciseMuscleIds,
            query = query,
            bodyFilter = bodyFilter,
            muscleFilter = muscleFilter,
            sortMode = sortMode,
            favoritesOnly = favoritesOnly,
            languageTag = languageTag
        ).filter { exercise -> !frequentOnly || exercise.id in frequentExerciseIds }
    }

    TintedButton(
        onClick = { expanded = true },
        modifier = modifier.fillMaxWidth()
    ) {
        Icon(imageVector = Icons.Default.Search, contentDescription = null)
        Text(
            text = selectedLabel,
            modifier = Modifier.padding(start = 8.dp),
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
    }

    if (expanded) {
        GymModalBottomSheet(
            // Fixed-height picker: one resting position, so the list never fights the sheet.
            skipPartiallyExpanded = true,
            onDismissRequest = { expanded = false },
        ) {
            Column(
                // Fixed height: the sheet never resizes while the list is filtered or flung.
                modifier = Modifier
                    .fillMaxWidth()
                    .fillMaxHeight(0.9f)
                    .imePadding()
                    .padding(start = 16.dp, end = 16.dp, bottom = 28.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                GymSheetTitleRow(
                    title = stringResource(R.string.action_add_exercise),
                    onClose = { expanded = false }
                )
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    FilterChip(
                        selected = !frequentOnly,
                        onClick = { frequentOnly = false },
                        label = { Text(stringResource(R.string.exercise_picker_all)) },
                        colors = planEditorChipColors(),
                        border = null
                    )
                    FilterChip(
                        selected = frequentOnly,
                        onClick = {
                            frequentOnly = true
                            sortMode = ExerciseSortMode.MostFrequent
                        },
                        label = { Text(stringResource(R.string.exercise_picker_frequent)) },
                        colors = planEditorChipColors(),
                        border = null,
                        leadingIcon = {
                            Icon(
                                imageVector = Icons.Default.Star,
                                contentDescription = null,
                                modifier = Modifier.size(18.dp)
                            )
                        }
                    )
                }
                ExerciseSearchAndFilters(
                    query = query,
                    onQueryChange = { query = it },
                    bodyFilter = bodyFilter,
                    onBodyFilterChange = { bodyFilter = it },
                    muscleFilter = muscleFilter,
                    onMuscleFilterChange = { muscleFilter = it },
                    sortMode = sortMode,
                    onSortModeChange = { sortMode = it },
                    favoritesOnly = favoritesOnly,
                    onFavoritesOnlyChange = { favoritesOnly = it },
                    resultCount = visibleExercises.size
                )
                LazyColumn(
                    modifier = Modifier
                        .fillMaxWidth()
                        .weight(1f)
                        .sheetListScrollGuard(),
                    verticalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    if (visibleExercises.isEmpty()) {
                        item {
                            Text(
                                text = if (frequentOnly && frequentExerciseIds.isEmpty()) {
                                    stringResource(R.string.exercise_picker_frequent_empty)
                                } else {
                                    stringResource(R.string.exercise_search_no_results)
                                },
                                modifier = Modifier.padding(vertical = 20.dp),
                                style = MaterialTheme.typography.bodyMedium,
                                color = MaterialTheme.colorScheme.onSurfaceVariant
                            )
                        }
                    } else {
                        items(visibleExercises, key = { it.id }) { exercise ->
                            TintedButton(
                                onClick = {
                                    onExerciseSelected(exercise.id)
                                    expanded = false
                                },
                                modifier = Modifier.fillMaxWidth()
                            ) {
                                Text(
                                    text = BuiltInExerciseCatalog.displayName(
                                        exercise.name,
                                        languageTag
                                    ),
                                    modifier = Modifier.weight(1f),
                                    maxLines = 2,
                                    overflow = TextOverflow.Ellipsis
                                )
                                if (exercise.id == selectedExerciseId) {
                                    Spacer(modifier = Modifier.size(8.dp))
                                    Icon(
                                        imageVector = Icons.Default.CheckCircle,
                                        contentDescription = null,
                                        tint = MaterialTheme.colorScheme.primary
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

/** Tonal capsule for one training-day preset: icon and title on a faint primary wash, 48dp tall. */
@Composable
private fun WorkoutPresetPill(
    preset: WorkoutTemplatePreset,
    enabled: Boolean,
    onClick: () -> Unit
) {
    val title = stringResource(preset.titleResId())
    val hint = formattedStringResource(R.string.add_workout_preset_hint, title)
    val tint = MaterialTheme.colorScheme.primary
    Surface(
        shape = CircleShape,
        color = tint.copy(alpha = if (enabled) 0.10f else 0.05f),
        modifier = Modifier
            .heightIn(min = 48.dp)
            .clip(CircleShape)
            .clickable(
                enabled = enabled,
                onClickLabel = hint,
                role = Role.Button,
                onClick = onClick
            )
            .testTag("workout_plan_preset_${preset.name.lowercase()}")
    ) {
        Row(
            modifier = Modifier
                .heightIn(min = 48.dp)
                .padding(horizontal = 14.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Icon(
                imageVector = preset.icon(),
                contentDescription = null,
                modifier = Modifier.size(18.dp),
                tint = tint
            )
            Spacer(modifier = Modifier.size(8.dp))
            Text(
                text = title,
                style = MaterialTheme.typography.labelLarge,
                color = tint,
                maxLines = 1
            )
        }
    }
}

private fun WorkoutTemplatePreset.icon() = when (this) {
    WorkoutTemplatePreset.Push -> Icons.Default.NorthEast
    WorkoutTemplatePreset.Pull -> Icons.Default.SouthWest
    WorkoutTemplatePreset.Legs -> Icons.Default.FitnessCenter
    WorkoutTemplatePreset.Upper -> Icons.Default.Accessibility
    WorkoutTemplatePreset.Lower -> Icons.AutoMirrored.Filled.DirectionsWalk
    WorkoutTemplatePreset.Deload -> Icons.Default.SouthEast
}

/**
 * Choice chips in the plan editor, matching the iOS tinted capsules: the neutral inner-tile fill while
 * idle, a subtle accent tint with an accent label when selected. Never a solid accent fill.
 */
@Composable
private fun planEditorChipColors() = FilterChipDefaults.filterChipColors(
    containerColor = MaterialTheme.colorScheme.surfaceVariant,
    labelColor = MaterialTheme.colorScheme.onSurface,
    iconColor = MaterialTheme.colorScheme.onSurfaceVariant,
    selectedContainerColor = MaterialTheme.colorScheme.primary.copy(alpha = 0.16f),
    selectedLabelColor = MaterialTheme.colorScheme.primary,
    selectedLeadingIconColor = MaterialTheme.colorScheme.primary
)
