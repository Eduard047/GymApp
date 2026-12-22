package com.example.gymapp.ui.screens

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.VisibilityThreshold
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.height
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.semantics.isTraversalGroup
import androidx.compose.ui.unit.Dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import android.Manifest
import android.content.pm.PackageManager
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.border
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.foundation.LocalIndication
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.material.icons.filled.ArrowUpward
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.GraphicEq
import androidx.compose.material.icons.filled.Remove
import androidx.compose.material3.HorizontalDivider
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.TextUnit
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.EmojiEvents
import androidx.compose.material.icons.filled.Group
import androidx.compose.material.icons.filled.ExpandLess
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material.icons.filled.Mic
import androidx.compose.material.icons.filled.Stop
import androidx.compose.material.icons.filled.SwapHoriz
import com.example.gymapp.ui.components.GymAlertDialog
import com.example.gymapp.ui.components.GymAlertDialogButton
import com.example.gymapp.ui.components.GymAlertDialogButtonRole
import com.example.gymapp.ui.theme.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.FilledIconButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import com.example.gymapp.ui.components.GymToastResult
import com.example.gymapp.ui.components.LocalGymToastController
import com.example.gymapp.ui.components.GymIcons
import com.example.gymapp.ui.components.Trash
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.foundation.gestures.animateScrollBy
import androidx.compose.foundation.gestures.scrollBy
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.produceState
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.Constraints
import androidx.core.content.ContextCompat
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.RadioButtonUnchecked
import androidx.compose.material.icons.filled.Tune
import androidx.compose.material.icons.filled.Verified
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.Stable
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.sp
import com.example.gymapp.ui.components.BrandHeroPanel
import com.example.gymapp.R
import com.example.gymapp.auth.FriendGhost
import com.example.gymapp.auth.FriendGhosts
import com.example.gymapp.data.repository.PlateCalculator
import com.example.gymapp.data.repository.PlateLoad
import com.example.gymapp.data.repository.VoiceWorkoutCommand
import com.example.gymapp.data.repository.VoiceWorkoutCommandParser
import com.example.gymapp.data.repository.VoiceWorkoutDraftParser
import com.example.gymapp.ui.components.AppPanel
import com.example.gymapp.ui.components.GymModalBottomSheet
import com.example.gymapp.ui.components.rememberDiscardGuardedSheetState
import com.example.gymapp.data.repository.WorkoutDataLimits
import com.example.gymapp.ui.components.EmptyStatePanel
import com.example.gymapp.ui.components.ExerciseMediaPreview
import com.example.gymapp.ui.components.ExerciseReorderSync
import com.example.gymapp.ui.components.GymHapticEvent
import com.example.gymapp.ui.components.GymMotion
import com.example.gymapp.ui.components.gymExpandHorizontally
import com.example.gymapp.ui.components.gymShrinkHorizontally
import com.example.gymapp.ui.components.rememberReduceMotion
import com.example.gymapp.ui.components.GymSegmentItem
import com.example.gymapp.ui.components.GymSegmentedControl
import com.example.gymapp.ui.components.HeroPanel
import com.example.gymapp.ui.components.HeroTone
import com.example.gymapp.ui.components.InfoPill
import com.example.gymapp.ui.components.tabularDigits
import com.example.gymapp.ui.components.LoadingStatePanel
import com.example.gymapp.ui.components.SectionTitle
import com.example.gymapp.ui.components.longPressRipple
import com.example.gymapp.ui.components.pressScale
import com.example.gymapp.util.RestAlertsHintFlag
import com.example.gymapp.ui.components.exerciseReorderItem
import com.example.gymapp.ui.components.exerciseReorderViewport
import com.example.gymapp.ui.components.rememberExerciseReorderState
import com.example.gymapp.ui.components.rememberGymHaptics
import com.example.gymapp.util.rememberKeepScreenOnPreference
import com.example.gymapp.util.rememberRestEndAlertPreference
import com.example.gymapp.ui.components.adaptiveScreenHorizontalPadding
import com.example.gymapp.ui.viewmodel.ActiveWorkoutAddExerciseCatalog
import com.example.gymapp.ui.viewmodel.activeWorkoutExerciseCanBeReplaced
import com.example.gymapp.ui.viewmodel.ActiveWorkoutExerciseUiState
import com.example.gymapp.ui.viewmodel.ActiveWorkoutSetUiState
import com.example.gymapp.ui.viewmodel.ActiveWorkoutUiState
import com.example.gymapp.ui.viewmodel.DeletedPendingSet
import com.example.gymapp.ui.viewmodel.activeWorkoutNoteEditorOpen
import com.example.gymapp.ui.viewmodel.activeWorkoutOperationInProgress
import com.example.gymapp.ui.viewmodel.parseActiveWorkoutSetInput
import com.example.gymapp.ui.viewmodel.LiveConnectionMode
import com.example.gymapp.ui.viewmodel.LivePeerExerciseSummary
import com.example.gymapp.ui.theme.GymControlShape
import com.example.gymapp.ui.theme.GymSpacing
import com.example.gymapp.ui.util.currentAppLanguageTag
import com.example.gymapp.ui.util.localizedExerciseName
import com.example.gymapp.util.TimeOfDayFormat
import com.example.gymapp.util.asString
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale
import java.text.NumberFormat
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import androidx.compose.material3.LocalContentColor
import com.example.gymapp.util.formatSessionVolume
import com.example.gymapp.util.formattedStringResource
import com.example.gymapp.util.formattedPluralStringResource
import com.example.gymapp.util.safeGetString
import com.example.gymapp.ui.theme.TintedButton

internal const val ACTIVE_WORKOUT_ELAPSED_METRIC_TAG = "active_workout_elapsed_metric"
internal const val ACTIVE_WORKOUT_VOLUME_METRIC_TAG = "active_workout_volume_metric"
internal const val ACTIVE_WORKOUT_REMAINING_ESTIMATE_TAG = "active_workout_remaining_estimate"
internal const val ACTIVE_WORKOUT_COMPLETED_METRIC_TAG = "active_workout_completed_metric"
/** How long a tapped Log waits for the workout state before its haptic is dropped. */
private const val RECORD_HAPTIC_WAIT_MS = 1500L

/** Window bounds of the set rows and of the list, read once when a recorded set moves focus to the next one. */
private class SetRowBoundsHolder {
    val rows = HashMap<String, Rect>()
    var viewport: Rect? = null
    var exerciseBaseIndex: Int? = null
}

private val LocalSetRowBounds = staticCompositionLocalOf<SetRowBoundsHolder?> { null }

@Composable
private fun Modifier.trackSetRowBounds(setId: String): Modifier {
    val holder = LocalSetRowBounds.current
    DisposableEffect(holder, setId) { onDispose { holder?.rows?.remove(setId) } }
    return onGloballyPositioned { holder?.rows?.put(setId, it.boundsInRoot()) }
}

@Composable
fun ActiveWorkoutScreen(
    uiState: ActiveWorkoutUiState,
    exerciseMediaOwnerKey: String,
    onSetWeightChanged: (String, String) -> Unit,
    onSetRepsChanged: (String, String) -> Unit,
    onSaveExercise: (String) -> Unit,
    onAddSet: (String) -> Unit,
    onSkipRemainingSets: (String) -> Unit = {},
    onDeleteSet: (String) -> Unit = {},
    /** The Undo of a pending-set delete puts that set back; [onDeletedPendingSetOffered] takes the one-time offer. */
    onRestoreDeletedSet: (DeletedPendingSet) -> Unit = {},
    onDeletedPendingSetOffered: (Long) -> Unit = {},
    onRemoveExercise: (String) -> Unit = {},
    onMoveExercise: (String, Int) -> Unit = { _, _ -> },
    onMoveExerciseTo: (String, Int) -> Unit = { _, _ -> },
    /**
     * Saves the workout note from the editor (raw text; blank clears it). The callback gets null on success
     * and otherwise the message resource the open editor shows; a refused save keeps the typed text.
     */
    onUpdateNote: (String, (Int?) -> Unit) -> Unit = { _, onResult -> onResult(null) },
    addExerciseCatalog: ActiveWorkoutAddExerciseCatalog = ActiveWorkoutAddExerciseCatalog(),
    onAddExercise: (Long) -> Unit = {},
    /** Swaps a pending exercise (block id) for the picked catalog exercise in place. */
    onReplaceExercise: (String, Long) -> Unit = { _, _ -> },
    onCreateExercise: (suspend (String) -> Long)? = null,
    onRecordSet: (String) -> Unit,
    onUndoSet: (String) -> Unit,
    onUndoRecordedBatch: () -> Unit = {},
    onAdjustRestTimer: (Int) -> Unit,
    onStopRestTimer: () -> Unit,
    onFinishWorkout: () -> Unit,
    onRecordRemainingAndFinish: () -> Unit,
    onDiscardWorkout: () -> Unit,
    onDismissMessage: () -> Unit,
    onKeepBothAfterWatchOverlap: () -> Unit = {},
    onDiscardAfterWatchOverlap: () -> Unit = {},
    onDismissWatchOverlapPrompt: () -> Unit = {},
    onPreviewAdaptation: (String, Int, Long?) -> Unit = { _, _, _ -> },
    onApplyAdaptation: () -> Unit = {},
    onDismissAdaptation: () -> Unit = {},
    friendGhosts: Map<String, FriendGhost> = emptyMap(),
    toolbarState: ActiveWorkoutToolbarState? = null,
    modifier: Modifier = Modifier
) {
    val screenHorizontalPadding = adaptiveScreenHorizontalPadding()
    val gymHaptics = rememberGymHaptics()
    // Hold the screen awake while this screen is composed and the "Keep screen on" switch is on; the
    // flag is cleared again when the screen leaves or the switch is turned off.
    val keepScreenOn by rememberKeepScreenOnPreference().enabled.collectAsState()
    val restEndAlertEnabled by rememberRestEndAlertPreference().enabled.collectAsState()
    val hostView = LocalView.current
    DisposableEffect(hostView, keepScreenOn) {
        hostView.keepScreenOn = keepScreenOn
        // Always clear on exit: restoring a saved value could leave the flag on if two instances overlap.
        onDispose { hostView.keepScreenOn = false }
    }
    // Device-local cues of this account (the owner key is its database name), loaded once off the main
    // thread; the revision re-reads them after a save. Cues of another owner are never shown.
    val cueContext = LocalContext.current
    val cueStore = remember(cueContext) { com.example.gymapp.util.ExerciseCueStore.forContext(cueContext) }
    var cueRevision by remember { mutableIntStateOf(0) }
    val loadedCues by produceState(
        initialValue = "" to emptyMap<String, String>(),
        cueStore,
        exerciseMediaOwnerKey,
        cueRevision
    ) {
        value = exerciseMediaOwnerKey to withContext(Dispatchers.IO) { cueStore.cues(exerciseMediaOwnerKey) }
    }
    val cues = if (loadedCues.first == exerciseMediaOwnerKey) loadedCues.second else emptyMap()
    // Device-local custom rest per exercise, loaded the same way (off the main thread, re-read after a save).
    val restStore = remember(cueContext) { com.example.gymapp.util.ExerciseRestTimeStore.forContext(cueContext) }
    var restRevision by remember { mutableIntStateOf(0) }
    val loadedRestTimes by produceState(
        initialValue = exerciseMediaOwnerKey to emptyMap<String, Int>(),
        exerciseMediaOwnerKey,
        restStore,
        restRevision
    ) {
        value = exerciseMediaOwnerKey to withContext(Dispatchers.IO) { restStore.restTimes(exerciseMediaOwnerKey) }
    }
    val restTimes = if (loadedRestTimes.first == exerciseMediaOwnerKey) loadedRestTimes.second else emptyMap()
    val recordSetIds = uiState.exercises.asSequence()
        .flatMap { exercise -> exercise.sets.asSequence() }
        .filter { set -> set.isPersonalRecord }
        .map { set -> set.id }
        .toSet()
    var knownRecordSetIds by remember { mutableStateOf<Set<String>?>(null) }
    // The set whose Log was just tapped, and the workout message at that moment (so an older message
    // is not read as this record's failure). The tap arms it; the haptic fires with the state that
    // shows the outcome: one haptic, "recorded", "personal record" (instead of it) or "refused".
    var pendingRecordSetId by remember { mutableStateOf<String?>(null) }
    var messageWhenRecordTapped by remember { mutableStateOf<com.example.gymapp.util.LocalizedText?>(null) }
    LaunchedEffect(
        recordSetIds,
        pendingRecordSetId,
        uiState.latestCompletedSetId,
        uiState.message,
        uiState.messageSetId
    ) {
        // A newly logged record gets a short vibration; opening a workout that already holds
        // records does not.
        val known = knownRecordSetIds
        val pending = pendingRecordSetId
        val outcome = recordHaptic(
            pendingSetId = pending,
            latestCompletedSetId = uiState.latestCompletedSetId,
            hasNewPersonalRecord = known != null && (recordSetIds - known).isNotEmpty(),
            failedForPending = pending != null && uiState.message != null &&
                uiState.messageSetId == pending && uiState.message != messageWhenRecordTapped
        )
        knownRecordSetIds = recordSetIds
        when (outcome) {
            RecordHaptic.PersonalRecord -> gymHaptics.perform(GymHapticEvent.PersonalRecord)
            RecordHaptic.Record -> gymHaptics.perform(GymHapticEvent.RecordSet)
            RecordHaptic.Rejected -> gymHaptics.perform(GymHapticEvent.Error)
            RecordHaptic.None -> Unit
        }
        if (outcome != RecordHaptic.None) pendingRecordSetId = null
    }
    LaunchedEffect(pendingRecordSetId) {
        // A tap the workout never acted on (a guard refused it) must not fire a haptic later.
        if (pendingRecordSetId != null) {
            delay(RECORD_HAPTIC_WAIT_MS)
            pendingRecordSetId = null
        }
    }
    // The rest countdown reaching zero while this screen is up: one rest-end haptic and a short tint on the
    // rest controls. A stop or a shortening by the person ends the rest too, and must stay silent.
    val appContext = LocalContext.current
    val rootView = LocalView.current
    val restOverAnnouncement = stringResource(R.string.timer_notification_finished_title)
    var restEndedByUser by remember { mutableStateOf(false) }
    var restEndHighlight by remember { mutableStateOf(false) }
    var previousRestSeconds by remember { mutableIntStateOf(uiState.restSecondsRemaining) }
    LaunchedEffect(uiState.restSecondsRemaining) {
        val current = uiState.restSecondsRemaining
        val previous = previousRestSeconds
        previousRestSeconds = current
        if (current > 0) {
            restEndedByUser = false
            restEndHighlight = false
            return@LaunchedEffect
        }
        val endedNaturally = restEndedNaturally(previous, current, restEndedByUser)
        restEndedByUser = false
        if (endedNaturally) {
            // No in-app RestEnd haptic while RestTimerService's finished notification can vibrate (also in
            // the foreground): a second buzz would stack on it. With notifications off, nothing else will.
            // With the in-app "Rest end alert" switch off there is no buzz at all.
            if (inAppRestEndHapticAllowed(restEndAlertEnabled, restAlertsCurrentlyMuted(appContext))) {
                gymHaptics.perform(GymHapticEvent.RestEnd)
            }
            // Screen readers get the same cue the sighted tint gives (a no-op when none is running).
            @Suppress("DEPRECATION")
            rootView.announceForAccessibility(restOverAnnouncement)
            restEndHighlight = true
            delay(REST_END_HIGHLIGHT_MS)
            restEndHighlight = false
        }
    }
    val adjustRestTimer: (Int) -> Unit = { delta ->
        if (delta < 0) restEndedByUser = true
        onAdjustRestTimer(delta)
    }
    val stopRestTimer: () -> Unit = {
        restEndedByUser = true
        onStopRestTimer()
    }
    val reduceMotion = rememberReduceMotion()
    val voiceCommandScope = rememberCoroutineScope()
    // Feedback channel for the in-workout voice mic (LogSet/RepeatPrevious/SkipRest/
    // Unknown): an app toast with an optional action (e.g. "Отменить" after LogSet).
    val toastController = LocalGymToastController.current
    val onVoiceCommandFeedback: (String, String?, (() -> Unit)?) -> Unit = { message, actionLabel, onAction ->
        voiceCommandScope.launch {
            val result = toastController.show(message = message, actionLabel = actionLabel)
            if (result == GymToastResult.ActionPerformed) onAction?.invoke()
        }
    }
    // Deleting a pending set is immediate; the same toast pattern as a recorded set's Undo offers it back.
    val deletedPendingSet = uiState.deletedPendingSet
    val setDeletedMessage = stringResource(R.string.message_set_deleted)
    val setDeletedUndoLabel = stringResource(R.string.voice_command_undo)
    val currentOnRestoreDeletedSet by rememberUpdatedState(onRestoreDeletedSet)
    LaunchedEffect(deletedPendingSet?.token) {
        val deleted = deletedPendingSet ?: return@LaunchedEffect
        onDeletedPendingSetOffered(deleted.token)
        // Its own scope: taking the offer clears the state this effect is keyed on.
        voiceCommandScope.launch {
            val result = toastController.show(message = setDeletedMessage, actionLabel = setDeletedUndoLabel)
            if (result == GymToastResult.ActionPerformed) {
                gymHaptics.perform(GymHapticEvent.Undo)
                currentOnRestoreDeletedSet(deleted)
            }
        }
    }
    // The one confirmation banner for a recorded set (visible Log button and the voice commands).
    val bannerContext = LocalContext.current
    val bannerLocale = LocalConfiguration.current.locales[0]
    var recordedConfirmation by remember { mutableStateOf<RecordedConfirmation?>(null) }
    var confirmationWasShowing by remember(recordedConfirmation) { mutableStateOf(false) }
    LaunchedEffect(
        recordedConfirmation,
        uiState.latestCompletedSetId,
        uiState.setRecordingsInFlight,
        uiState.message,
        uiState.messageSetId
    ) {
        val current = recordedConfirmation ?: return@LaunchedEffect
        when (
            recordedConfirmationStep(
                setId = current.setId,
                latestCompletedSetId = uiState.latestCompletedSetId,
                setRecordingsInFlight = uiState.setRecordingsInFlight,
                wasShowing = confirmationWasShowing,
                hasFailureForSet = uiState.message != null && uiState.messageSetId == current.setId
            )
        ) {
            RecordedConfirmationStep.Showing -> confirmationWasShowing = true
            RecordedConfirmationStep.Clear -> recordedConfirmation = null
            RecordedConfirmationStep.Waiting -> Unit
        }
    }
    // A finished/skipped exercise replaces the recorded-set banner with its own status.
    LaunchedEffect(uiState.message) {
        val message = uiState.message
        if (message != null && uiState.messageSetId == null && activeWorkoutMessageIsSuccess(message.resourceId)) {
            recordedConfirmation = null
        }
    }
    val onSetRecorded: (String, String, String, Int) -> Unit = { setId, weightText, repsText, restSeconds ->
        messageWhenRecordTapped = uiState.message
        pendingRecordSetId = setId
        val weightFormat = NumberFormat.getNumberInstance(bannerLocale)
            .apply { maximumFractionDigits = 3 }
        val summary = bannerContext.safeGetString(
            R.string.active_workout_set_summary,
            displayWeightInput(weightText, weightFormat),
            repsText
        )
        val message = bannerContext.safeGetString(R.string.active_workout_recorded_banner, summary)
        val announcement = recordedSetAnnouncement(message, restSeconds) { text, clock ->
            bannerContext.safeGetString(R.string.active_workout_recorded_announcement, text, clock)
        }
        recordedConfirmation = RecordedConfirmation(message, announcement, setId)
    }
    val onVoiceStarted: () -> Unit = { recordedConfirmation = null }
    var showDiscardConfirmation by rememberSaveable { mutableStateOf(false) }
    var showNoLoggedSetsDialog by rememberSaveable { mutableStateOf(false) }
    var showNoteEditor by rememberSaveable { mutableStateOf(false) }
    /** Block id whose "Replace exercise" picker is open. */
    var replacingExerciseId by rememberSaveable { mutableStateOf<String?>(null) }
    var showFinishWorkoutConfirmation by rememberSaveable { mutableStateOf(false) }
    var liveParticipantTab by rememberSaveable(uiState.livePeerName) {
        mutableStateOf(LiveParticipantTab.Self)
    }

    val operationInProgress = activeWorkoutOperationInProgress(
        setRecordingsInFlight = uiState.setRecordingsInFlight,
        isRecordingAll = uiState.isRecordingAll,
        isFinishing = uiState.isFinishing,
        isDiscarding = uiState.isDiscarding,
        undoingSetId = uiState.undoingSetId
    )
    // The toolbar overflow (Adapt workout / Discard) lives in the navigation bar, so the screen
    // publishes what it may offer and consumes the discard request the menu raises.
    val overflowAvailable = !uiState.isLoading && !uiState.isMissing && uiState.liveConnectionMode == null
    val adaptAvailable = overflowAvailable &&
        !uiState.isFinishing &&
        !uiState.isDiscarding &&
        uiState.exercises.any { exercise -> exercise.sets.any { set -> !set.isCompleted } }
    // The finish action lives in the top bar; a live room has no finish there (it ends with the room).
    val finishAvailable = !uiState.isLoading && !uiState.isMissing && uiState.liveConnectionMode == null
    SideEffect {
        toolbarState?.let { toolbar ->
            toolbar.showsOverflow = overflowAvailable
            toolbar.canAdapt = adaptAvailable
            toolbar.canDiscard = !operationInProgress
            toolbar.showsFinish = finishAvailable
            toolbar.canFinish = finishAvailable && !operationInProgress
            toolbar.hasLoggedSets = uiState.completedSetCount > 0
            toolbar.previewAdaptation = onPreviewAdaptation
        }
    }
    DisposableEffect(toolbarState) {
        onDispose { toolbarState?.reset() }
    }
    val discardRequested = toolbarState?.discardRequested == true
    LaunchedEffect(discardRequested) {
        if (discardRequested) {
            showDiscardConfirmation = true
            toolbarState?.discardRequested = false
        }
    }
    val finishRequested = toolbarState?.finishRequested == true
    LaunchedEffect(finishRequested) {
        if (finishRequested) {
            toolbarState?.finishRequested = false
            if (finishAvailable && !operationInProgress) {
                if (uiState.completedSetCount <= 0) {
                    showNoLoggedSetsDialog = true
                } else {
                    when (activeWorkoutFinishDecision(uiState.completedSetCount, uiState.totalSetCount)) {
                        ActiveWorkoutFinishDecision.FinishNow -> onFinishWorkout()
                        is ActiveWorkoutFinishDecision.ConfirmUnlogged -> showFinishWorkoutConfirmation = true
                    }
                }
            }
        }
    }

    when {
        uiState.isLoading -> {
            Box(
                modifier = modifier
                    .fillMaxSize()
                    .padding(horizontal = screenHorizontalPadding),
                contentAlignment = Alignment.Center
            ) {
                LoadingStatePanel(label = stringResource(R.string.active_workout_loading))
            }
            return
        }
        uiState.isMissing -> {
            Box(
                modifier = modifier
                    .fillMaxSize()
                    .padding(16.dp),
                contentAlignment = Alignment.Center
            ) {
                EmptyStatePanel(
                    title = stringResource(R.string.active_workout_missing_title),
                    supporting = stringResource(R.string.active_workout_missing)
                )
            }
            return
        }
    }

    // New on every entry to the screen (not saved), so each exercise card re-derives its entry expansion; it is
    // stable while the screen stays in composition, so scrolling cards in and out keeps the user's toggles.
    val screenEntryToken = remember { Any() }
    val peerName = uiState.livePeerName
    val showSelfParticipant = peerName == null || liveParticipantTab == LiveParticipantTab.Self
    val currentExerciseId = uiState.exercises.firstOrNull { exercise ->
        exercise.sets.any { set -> !set.isCompleted }
    }?.id
    val currentSetId = uiState.exercises.asSequence()
        .flatMap { exercise -> exercise.sets.asSequence() }
        .firstOrNull { set -> !set.isCompleted }
        ?.id

    val listState = rememberLazyListState()
    val setRowBounds = remember { SetRowBoundsHolder() }
    // Set by a single-set Log tap only (not "log all", edits or undo): once that set shows as recorded, the
    // next incomplete set (see NextSetFocus) is scrolled into view when it is not fully visible. The
    // current-set highlight is derived from the first incomplete set, and no text field takes keyboard focus.
    var recordedSetAwaitingFocus by remember { mutableStateOf<String?>(null) }
    val recordedSetNowDone = recordedSetAwaitingFocus?.takeIf { recordedId ->
        uiState.exercises.any { exercise -> exercise.sets.any { it.id == recordedId && it.isCompleted } }
    }
    val latestExercises by rememberUpdatedState(uiState.exercises)
    // A failed Log for the awaiting set never shows it recorded; drop the pending focus so it cannot fire
    // later for an unrelated record.
    LaunchedEffect(uiState.message, uiState.messageSetId) {
        if (NextSetFocus.recordFailureClearsAwaiting(
                awaitingSetId = recordedSetAwaitingFocus,
                messageSetId = uiState.messageSetId,
                hasNewMessage = uiState.message != null && uiState.message != messageWhenRecordTapped,
                messageIsRestTimerFailure =
                    uiState.message?.resourceId == com.example.gymapp.R.string.message_rest_timer_save_failed
            )
        ) {
            recordedSetAwaitingFocus = null
        }
    }
    LaunchedEffect(recordedSetNowDone) {
        val recordedId = recordedSetNowDone ?: return@LaunchedEffect
        val exercises = latestExercises
        val states = exercises.flatMapIndexed { exerciseIndex, exercise ->
            exercise.sets.mapIndexed { setIndex, set -> NextSetFocusSet(exerciseIndex, setIndex, set.isCompleted) }
        }
        val recordedAt = exercises.indices.firstNotNullOfOrNull { exerciseIndex ->
            exercises[exerciseIndex].sets.indexOfFirst { it.id == recordedId }
                .takeIf { it >= 0 }?.let { NextSetPosition(exerciseIndex, it) }
        }
        val target = recordedAt?.let { NextSetFocus.next(states, it) }
        if (target != null) {
            val targetExercise = exercises[target.exerciseIndex]
            val targetSetId = targetExercise.sets[target.setIndex].id
            // Let the rows finish changing height before measuring: the recorded row gains the rest timer and the
            // next set swaps to its taller editor, both with animateContentSize. Measure once the target's
            // bounds hold still (a fixed delay read mid-animation and left the Record button below the fold).
            delay(if (reduceMotion) 50L else 120L)
            var lastBounds: Rect? = null
            var stableReads = 0
            var waited = 0L
            while (waited < 1500L && stableReads < 3) {
                val current = setRowBounds.rows[targetSetId]
                if (current != null && current == lastBounds) stableReads++ else stableReads = 0
                lastBounds = current
                delay(40L)
                waited += 40L
            }
            if (setRowBounds.rows[targetSetId] == null) {
                // The target row is not composed (scrolled far away): bring its exercise card in first.
                val exerciseIds = exercises.map { it.id }
                listState.layoutInfo.visibleItemsInfo
                    .firstOrNull { it.key in exerciseIds }
                    ?.let { setRowBounds.exerciseBaseIndex = it.index - exerciseIds.indexOf(it.key) }
                setRowBounds.exerciseBaseIndex?.let { base -> listState.scrollToItem(base + target.exerciseIndex) }
                repeat(10) {
                    if (setRowBounds.rows[targetSetId] == null) delay(30L)
                }
            }
            val row = setRowBounds.rows[targetSetId]
            val viewport = setRowBounds.viewport
            if (row != null && viewport != null) {
                val delta = NextSetFocus.scrollDelta(
                    rowTop = row.top,
                    rowBottom = row.bottom,
                    viewportTop = viewport.top,
                    viewportBottom = viewport.bottom - listState.layoutInfo.afterContentPadding
                )
                if (delta != 0f) {
                    if (reduceMotion) listState.scrollBy(delta) else listState.animateScrollBy(delta)
                }
            }
        }
        recordedSetAwaitingFocus = null
    }
    val reorder = rememberExerciseReorderState(listState)
    val exerciseKeys = uiState.exercises.map { it.id }
    val canReorderExercises = uiState.liveConnectionMode == null && uiState.exercises.size >= 2
    ExerciseReorderSync(reorder, exerciseKeys, enabled = canReorderExercises)
    val displayedExercises = reorder.displayed(uiState.exercises) { it.id }
    // While the "Recorded" banner carries Undo for a set, that set's row shows none: one Undo at a time.
    CompositionLocalProvider(
        LocalRecordedBannerSetId provides recordedConfirmation?.setId,
        LocalSetRowBounds provides setRowBounds
    ) {
        LazyColumn(
            state = listState,
            modifier = modifier.fillMaxSize().imePadding()
                .onGloballyPositioned { setRowBounds.viewport = it.boundsInRoot() }
                .exerciseReorderViewport(reorder),
            contentPadding = PaddingValues(
                start = screenHorizontalPadding,
                top = GymSpacing.ScreenTop,
                end = screenHorizontalPadding,
                bottom = 112.dp
            ),
            verticalArrangement = Arrangement.spacedBy(GymSpacing.Large)
        ) {
            if (peerName != null) {
                item {
                    GymSegmentedControl(
                        items = listOf(
                            GymSegmentItem(
                                LiveParticipantTab.Self,
                                uiState.liveSelfName ?: stringResource(R.string.live_workout_lane_you)
                            ),
                            GymSegmentItem(LiveParticipantTab.Peer, peerName)
                        ),
                        selected = liveParticipantTab,
                        onSelected = { liveParticipantTab = it },
                        modifier = Modifier.fillMaxWidth()
                    )
                }
            }

            item {
                if (showSelfParticipant) {
                    ActiveWorkoutHero(uiState)
                } else {
                    LivePeerWorkoutHero(uiState = uiState, peerName = peerName.orEmpty())
                }
            }

            if (showSelfParticipant) {
            val storedNote = uiState.note?.takeIf(String::isNotBlank)
            if (uiState.canEditNote) {
                item(key = "workout-note") {
                    ActiveWorkoutNoteRow(note = storedNote, onClick = { showNoteEditor = true })
                }
            } else storedNote?.let { note ->
                item {
                    AppPanel(modifier = Modifier.fillMaxWidth()) {
                        Column(
                            modifier = Modifier.padding(16.dp),
                            verticalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            Text(
                                text = stringResource(R.string.label_note),
                                style = MaterialTheme.typography.labelLarge,
                                color = MaterialTheme.colorScheme.primary
                            )
                            Text(text = note, style = MaterialTheme.typography.bodyMedium)
                        }
                    }
                }
            }

            uiState.message?.takeIf { uiState.messageSetId == null }?.let { message ->
                item {
                    val isSuccess = activeWorkoutMessageIsSuccess(message.resourceId)
                    AppPanel(
                        modifier = Modifier.fillMaxWidth(),
                        containerColor = if (isSuccess) {
                            MaterialTheme.colorScheme.primary.copy(alpha = 0.10f)
                        } else {
                            MaterialTheme.colorScheme.error.copy(alpha = 0.16f)
                        },
                        highlighted = true
                    ) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(14.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            Text(
                                text = message.asString(),
                                modifier = Modifier.weight(1f),
                                style = MaterialTheme.typography.bodyMedium,
                                color = if (isSuccess) {
                                    MaterialTheme.colorScheme.onSurface
                                } else {
                                    MaterialTheme.colorScheme.error
                                }
                            )
                            if (uiState.batchUndoAvailable &&
                                message.resourceId == R.string.active_workout_all_sets_saved
                            ) {
                                // One undo for the whole "log all remaining" batch, for a few seconds.
                                TextButton(
                                    onClick = onUndoRecordedBatch,
                                    enabled = !operationInProgress,
                                    modifier = Modifier.heightIn(min = 48.dp)
                                ) {
                                    Text(text = stringResource(R.string.voice_command_undo))
                                }
                            }
                            TextButton(onClick = onDismissMessage) {
                                Text(text = stringResource(R.string.action_close))
                            }
                        }
                    }
                }
            }

            recordedConfirmation?.let { confirmation ->
                // animateItem: fades in (150 ms) / out (90 ms) and the cards below slide with spring-standard instead of jumping.
                item(key = "recorded-confirmation") {
                    RecordedConfirmationBanner(
                        modifier = Modifier.animateItem(
                            fadeInSpec = GymMotion.fadeInSpec(),
                            placementSpec = if (reduceMotion) null else GymMotion.standardSpring(IntOffset.VisibilityThreshold),
                            fadeOutSpec = GymMotion.fadeOutSpec()
                        ),
                        confirmation = confirmation,
                        undoEnabled = confirmation.setId == uiState.latestCompletedSetId && !operationInProgress,
                        onUndo = {
                            gymHaptics.perform(GymHapticEvent.Undo)
                            onUndoSet(confirmation.setId)
                            recordedConfirmation = null
                        },
                        onDismiss = { recordedConfirmation = null }
                    )
                }
            }

            itemsIndexed(
                items = displayedExercises,
                key = { _, exercise -> exercise.id }
            ) { exerciseIndex, exercise ->
                val isDragged = reorder.draggedKey == exercise.id
                ActiveWorkoutExerciseCard(
                    modifier = Modifier
                        .exerciseReorderItem(reorder, exercise.id)
                        .animateItem(
                            fadeInSpec = GymMotion.fadeInSpec(),
                            placementSpec = when {
                                reduceMotion || isDragged -> null
                                reorder.isActive -> GymMotion.snappySpring(IntOffset.VisibilityThreshold)
                                else -> GymMotion.standardSpring(IntOffset.VisibilityThreshold)
                            },
                            fadeOutSpec = GymMotion.fadeOutSpec()
                        ),
                    exercise = exercise,
                    initiallyExpanded = exercise.id == currentExerciseId,
                    screenEntryToken = screenEntryToken,
                    isCurrent = exercise.id == currentExerciseId,
                    exerciseMediaOwnerKey = exerciseMediaOwnerKey,
                    friendGhost = friendGhosts[exercise.friendGhostKey],
                    operationInProgress = operationInProgress,
                    allowExerciseActions = uiState.liveConnectionMode == null,
                    canSkipRemaining = exercise.canSkipRemaining,
                    currentSetId = currentSetId,
                    inFlightSetIds = uiState.setRecordingsInFlight,
                    latestCompletedSetId = uiState.latestCompletedSetId,
                    canUndoOlderSets = uiState.canUndoOlderSets,
                    restSecondsRemaining = uiState.restSecondsRemaining,
                    restEnded = restEndHighlight,
                    inlineMessage = uiState.message,
                    inlineMessageSetId = uiState.messageSetId,
                    onSetWeightChanged = onSetWeightChanged,
                    onSetRepsChanged = onSetRepsChanged,
                    onSaveExercise = { onSaveExercise(exercise.id) },
                    onAddSet = { onAddSet(exercise.id) },
                    onSkipRemainingSets = { onSkipRemainingSets(exercise.id) },
                    canRemoveExercise = uiState.liveConnectionMode == null && uiState.exercises.size > 1,
                    onRemoveExercise = { onRemoveExercise(exercise.id) },
                    canReplaceExercise = uiState.liveConnectionMode == null &&
                        activeWorkoutExerciseCanBeReplaced(exercise.sets),
                    onReplaceExercise = { replacingExerciseId = exercise.id },
                    canMoveUp = exerciseIndex > 0,
                    canMoveDown = exerciseIndex < uiState.exercises.lastIndex,
                    onMoveExercise = { offset -> onMoveExercise(exercise.id, offset) },
                    cue = cues[exercise.friendGhostKey],
                    canEditCue = com.example.gymapp.util.isUsableExerciseCueKey(exercise.friendGhostKey),
                    onSaveCue = { raw ->
                        val result = withContext(Dispatchers.IO) {
                            cueStore.setCue(exerciseMediaOwnerKey, exercise.friendGhostKey, raw)
                        }
                        cueRevision++
                        result
                    },
                    customRestSeconds = restTimes[exercise.friendGhostKey],
                    onSaveRestSeconds = { seconds ->
                        val result = withContext(Dispatchers.IO) {
                            restStore.setRestSeconds(exerciseMediaOwnerKey, exercise.friendGhostKey, seconds)
                        }
                        restRevision++
                        result
                    },
                    onDeleteSet = onDeleteSet,
                    onRecordSet = { setId ->
                        recordedSetAwaitingFocus = setId
                        onRecordSet(setId)
                    },
                    onUndoSet = { setId ->
                        recordedSetAwaitingFocus = null
                        onUndoSet(setId)
                    },
                    onAdjustRestTimer = adjustRestTimer,
                    onStopRestTimer = stopRestTimer,
                    onDismissMessage = onDismissMessage,
                    onSetRecorded = onSetRecorded,
                    onVoiceStarted = onVoiceStarted,
                    onVoiceCommandFeedback = onVoiceCommandFeedback
                )
            }

            if (uiState.liveConnectionMode == null) {
                item(key = "add-exercise") {
                    // Same picker and tinted button as the saved workout screen; hidden in live rooms.
                    ExerciseCatalogSelector(
                        selectedExerciseId = null,
                        exercises = addExerciseCatalog.exercises,
                        frequentExerciseIds = addExerciseCatalog.frequentExerciseIds,
                        recentExerciseIds = addExerciseCatalog.recentExerciseIds,
                        exerciseWorkoutCounts = addExerciseCatalog.exerciseWorkoutCounts,
                        exerciseMuscleIds = addExerciseCatalog.exerciseMuscleIds,
                        exerciseMediaOwnerKey = exerciseMediaOwnerKey,
                        onExerciseSelected = onAddExercise,
                        onCreateExercise = onCreateExercise,
                        trigger = { openPicker ->
                            WorkoutFooterButton(
                                label = stringResource(R.string.workout_detail_add_exercise_short),
                                accessibilityLabel = stringResource(R.string.action_add_exercise),
                                tinted = true,
                                enabled = !operationInProgress && addExerciseCatalog.exercises.isNotEmpty(),
                                onClick = openPicker,
                                modifier = Modifier.fillMaxWidth()
                            )
                        }
                    )
                }
            }

            } else {
                item {
                    Text(
                        text = formattedStringResource(
                            when (uiState.liveConnectionMode) {
                                LiveConnectionMode.Realtime -> R.string.live_workout_active_realtime
                                LiveConnectionMode.Polling -> R.string.live_workout_active_polling
                                LiveConnectionMode.Offline,
                                null -> R.string.live_workout_active_offline
                            },
                            uiState.livePendingOperationCount
                        ),
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                }
                items(
                    items = uiState.livePeerExercises,
                    key = LivePeerExerciseSummary::exerciseId
                ) { exercise ->
                    LivePeerExerciseCard(exercise)
                }
            }
        }
    }

    uiState.adaptation?.let { adaptation ->
        // GymAlertDialog scrolls its text itself, so the choices stay reachable however many there are.
        GymAlertDialog(onDismissRequest = onDismissAdaptation,
            title = stringResource(when (adaptation.reason) { "equipmentUnavailable" -> R.string.training_equipment_busy; "timeCut" -> R.string.training_short_time; else -> R.string.training_too_hard }),
            text = { Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                if (adaptation.reason == "timeCut" && !adaptation.hasPreview) Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) { listOf(10,20,30).forEach { minutes ->
                    GymAlertDialogButton(onClick = { onPreviewAdaptation(adaptation.reason, minutes, null) }, modifier = Modifier.weight(1f)) { Text("$minutes") }
                } }
                if (adaptation.reason == "equipmentUnavailable" && !adaptation.hasPreview) adaptation.choices.forEach { choice ->
                    GymAlertDialogButton(onClick = { onPreviewAdaptation(adaptation.reason, 20, choice.exerciseId) }, modifier = Modifier.fillMaxWidth()) { Text(localizedExerciseName(choice.name)) }
                }
                if (!adaptation.hasPreview && adaptation.choices.isEmpty() && adaptation.reason == "equipmentUnavailable") Text(stringResource(R.string.training_no_alternative))
                if (adaptation.hasPreview) {
                    if (adaptation.beforePending != adaptation.afterPending) Text(formattedStringResource(R.string.training_remaining_sets, adaptation.beforePending, adaptation.afterPending))
                    if (adaptation.reason == "timeCut") Text(stringResource(R.string.training_time_estimate))
                    adaptation.previewLines.forEach { line ->
                        val name = localizedExerciseName(line.name)
                        val before = if (line.previousName.isNotEmpty() && line.previousName != line.name) localizedExerciseName(line.previousName) + " → " else ""
                        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            Text("$before$name", style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.onSurface)
                            if (line.before != line.after) Text(formattedStringResource(R.string.training_remaining_sets, line.before, line.after))
                            val number = java.text.NumberFormat.getNumberInstance()
                            line.values.forEach { value ->
                                val old = if (value.previousWeight != null) formattedStringResource(R.string.set_weight_reps_value,
                                    number.format(value.previousWeight), value.previousReps.toString()) + " → " else ""
                                Text(old + formattedStringResource(R.string.set_weight_reps_value, number.format(value.weight), value.reps.toString()),
                                    style = MaterialTheme.typography.bodyMedium)
                            }
                        }
                    }
                }
            } },
            // Stacked: "Apply" appears only once there is a preview, and Cancel must not jump sideways then.
            stackButtons = true,
            confirmButton = { if (adaptation.hasPreview) GymAlertDialogButton(onClick = onApplyAdaptation, enabled = !adaptation.isApplying) { Text(stringResource(R.string.training_apply_changes)) } },
            dismissButton = { GymAlertDialogButton(onClick = onDismissAdaptation, enabled = !adaptation.isApplying, role = GymAlertDialogButtonRole.Cancel) { Text(stringResource(R.string.action_cancel)) } })
    }

    // Screen level, not a LazyColumn item: an off-screen item would never compose, so the sheet would
    // not open (or open later, e.g. after process death) and a stray button would show in the list.
    if (uiState.liveConnectionMode == null && replacingExerciseId != null) {
        // The same catalog picker as "+ Add exercise" (already hides exercises in the workout),
        // opened from an exercise's menu; the pick swaps that exercise in place.
        ExerciseCatalogSelector(
            selectedExerciseId = null,
            exercises = addExerciseCatalog.exercises,
            frequentExerciseIds = addExerciseCatalog.frequentExerciseIds,
            recentExerciseIds = addExerciseCatalog.recentExerciseIds,
            exerciseWorkoutCounts = addExerciseCatalog.exerciseWorkoutCounts,
            exerciseMuscleIds = addExerciseCatalog.exerciseMuscleIds,
            exerciseMediaOwnerKey = exerciseMediaOwnerKey,
            externalOpen = true,
            trigger = {},
            titleRes = R.string.replace_exercise_menu,
            onExternalDismiss = { replacingExerciseId = null },
            onExerciseSelected = { newExerciseId ->
                replacingExerciseId?.let { onReplaceExercise(it, newExerciseId) }
                replacingExerciseId = null
            },
            onCreateExercise = onCreateExercise
        )
    } else if (replacingExerciseId != null) {
        // Live room joined meanwhile: nothing may replace, drop the stale request.
        SideEffect { replacingExerciseId = null }
    }

    if (showFinishWorkoutConfirmation &&
        activeWorkoutFinishNeedsConfirmation(uiState.completedSetCount, uiState.totalSetCount)
    ) {
        val unloggedSetCount = activeWorkoutUnloggedSetCount(uiState.completedSetCount, uiState.totalSetCount)
        GymAlertDialog(
            onDismissRequest = { showFinishWorkoutConfirmation = false },
            title = stringResource(R.string.active_workout_finish_confirm_title),
            text = {
                Text(
                    text = formattedPluralStringResource(
                        R.plurals.finish_remaining_body,
                        unloggedSetCount,
                        unloggedSetCount
                    )
                )
            },
            // Finish saves only what was logged; marking the rest as done is the explicit second choice.
            confirmButton = {
                GymAlertDialogButton(
                    onClick = {
                        showFinishWorkoutConfirmation = false
                        onFinishWorkout()
                    },
                    enabled = !operationInProgress
                ) {
                    Text(text = stringResource(R.string.active_workout_toolbar_finish))
                }
            },
            extraButtons = {
                GymAlertDialogButton(
                    onClick = {
                        showFinishWorkoutConfirmation = false
                        FocusedNumberField.commit()
                        onRecordRemainingAndFinish()
                    },
                    enabled = !operationInProgress
                ) {
                    Text(text = stringResource(R.string.finish_remaining_mark_all_done))
                }
            },
            dismissButton = {
                GymAlertDialogButton(
                    onClick = { showFinishWorkoutConfirmation = false },
                    role = GymAlertDialogButtonRole.Cancel
                ) {
                    Text(text = stringResource(R.string.action_cancel))
                }
            }
        )
    }
    val finishNeedsConfirmation =
        activeWorkoutFinishNeedsConfirmation(uiState.completedSetCount, uiState.totalSetCount)
    LaunchedEffect(finishNeedsConfirmation) {
        if (!finishNeedsConfirmation) showFinishWorkoutConfirmation = false
    }

    // A live room or a finish can start while the editor is open: close it (the typed text is dropped)
    // instead of leaving a stale request that would reopen the editor later.
    LaunchedEffect(showNoteEditor, uiState.canEditNote) {
        if (showNoteEditor && !activeWorkoutNoteEditorOpen(showNoteEditor, uiState.canEditNote)) {
            showNoteEditor = false
        }
    }
    if (activeWorkoutNoteEditorOpen(showNoteEditor, uiState.canEditNote)) {
        ActiveWorkoutNoteEditor(
            storedNote = uiState.note,
            onSave = { raw, showError ->
                onUpdateNote(raw) { error ->
                    // Close only on a saved note; any refusal keeps the editor and the typed text.
                    if (error == null) showNoteEditor = false
                    showError(error)
                }
            },
            onDismiss = { showNoteEditor = false }
        )
    }
    if (uiState.watchOverlapFinish != null) {
        // A watch or Health-imported workout already covers this time (audit P2-1): keeping both is
        // the safe default and comes first; discarding the phone workout is the destructive choice.
        GymAlertDialog(
            onDismissRequest = onDismissWatchOverlapPrompt,
            title = stringResource(R.string.active_workout_watch_overlap_title),
            text = { Text(text = stringResource(R.string.active_workout_watch_overlap_message)) },
            stackButtons = true,
            confirmButton = {
                GymAlertDialogButton(
                    onClick = onKeepBothAfterWatchOverlap,
                    enabled = !operationInProgress
                ) {
                    Text(text = stringResource(R.string.active_workout_watch_overlap_keep_both))
                }
            },
            dismissButton = {
                GymAlertDialogButton(
                    onClick = {
                        gymHaptics.perform(GymHapticEvent.DestructiveConfirm)
                        onDiscardAfterWatchOverlap()
                    },
                    enabled = !operationInProgress,
                    role = GymAlertDialogButtonRole.Destructive
                ) {
                    Text(text = stringResource(R.string.active_workout_watch_overlap_discard))
                }
            }
        )
    }
    // A set logged meanwhile (for example from the watch) makes the message untrue, so it goes away
    // and does not come back by itself after an undo.
    LaunchedEffect(uiState.completedSetCount > 0) {
        if (uiState.completedSetCount > 0) showNoLoggedSetsDialog = false
    }
    if (showNoLoggedSetsDialog && uiState.completedSetCount == 0) {
        GymAlertDialog(
            onDismissRequest = { showNoLoggedSetsDialog = false },
            title = stringResource(R.string.active_workout_no_sets_title),
            text = { Text(text = stringResource(R.string.active_workout_no_sets_message)) },
            confirmButton = {
                GymAlertDialogButton(
                    onClick = {
                        showNoLoggedSetsDialog = false
                        showDiscardConfirmation = true
                    },
                    role = GymAlertDialogButtonRole.Destructive
                ) {
                    Text(text = stringResource(R.string.active_workout_discard_confirm))
                }
            },
            dismissButton = {
                GymAlertDialogButton(
                    onClick = { showNoLoggedSetsDialog = false },
                    role = GymAlertDialogButtonRole.Cancel
                ) {
                    Text(text = stringResource(R.string.active_workout_no_sets_keep_training))
                }
            }
        )
    }
    if (showDiscardConfirmation) {
        GymAlertDialog(
            onDismissRequest = { if (!uiState.isDiscarding) showDiscardConfirmation = false },
            title = stringResource(R.string.active_workout_discard_title),
            text = { Text(text = stringResource(R.string.active_workout_discard_message)) },
            confirmButton = {
                GymAlertDialogButton(
                    onClick = {
                        gymHaptics.perform(GymHapticEvent.DestructiveConfirm)
                        showDiscardConfirmation = false
                        onDiscardWorkout()
                    },
                    enabled = !uiState.isDiscarding,
                    role = GymAlertDialogButtonRole.Destructive
                ) {
                    Text(text = stringResource(R.string.active_workout_discard_confirm))
                }
            },
            dismissButton = {
                GymAlertDialogButton(
                    onClick = { showDiscardConfirmation = false },
                    enabled = !uiState.isDiscarding,
                    role = GymAlertDialogButtonRole.Cancel
                ) {
                    Text(text = stringResource(R.string.active_workout_discard_keep))
                }
            }
        )
    }
}

/** Finishing drops every planned set that was not recorded, so ask first when any remain. */
internal fun activeWorkoutFinishNeedsConfirmation(completedSetCount: Int, totalSetCount: Int): Boolean =
    totalSetCount > completedSetCount

/**
 * "Finish without it" for exactly one unlogged set, "Finish without them" otherwise. Not a plural
 * resource: Russian/Ukrainian "one" also covers 21, 31, ... and those read "without them".
 */
internal fun activeWorkoutFinishWithoutLabelRes(unloggedSetCount: Int): Int =
    if (unloggedSetCount == 1) {
        R.string.active_workout_finish_exercise_without_it
    } else {
        R.string.active_workout_finish_exercise_without_them
    }

/** Number of planned sets that are not logged yet. */
internal fun activeWorkoutUnloggedSetCount(completedSetCount: Int, totalSetCount: Int): Int =
    (totalSetCount - completedSetCount).coerceAtLeast(0)

/** What tapping the top bar's Finish does: finish straight away, or ask about the unlogged sets first. */
internal sealed interface ActiveWorkoutFinishDecision {
    data object FinishNow : ActiveWorkoutFinishDecision
    data class ConfirmUnlogged(val unloggedSetCount: Int) : ActiveWorkoutFinishDecision
}

internal fun activeWorkoutFinishDecision(
    completedSetCount: Int,
    totalSetCount: Int
): ActiveWorkoutFinishDecision =
    if (activeWorkoutFinishNeedsConfirmation(completedSetCount, totalSetCount)) {
        ActiveWorkoutFinishDecision.ConfirmUnlogged(
            activeWorkoutUnloggedSetCount(completedSetCount, totalSetCount)
        )
    } else {
        ActiveWorkoutFinishDecision.FinishNow
    }

/**
 * What the navigation bar needs from the active workout screen: whether to show the overflow menu,
 * which actions it may offer, and the callbacks it triggers. The screen publishes it, the bar reads
 * it, so the Minimize/overflow controls live in the toolbar like on iOS.
 */
@Stable
class ActiveWorkoutToolbarState {
    var showsOverflow by mutableStateOf(false)
    var canAdapt by mutableStateOf(false)
    var canDiscard by mutableStateOf(false)
    var discardRequested by mutableStateOf(false)
    var showsFinish by mutableStateOf(false)
    var canFinish by mutableStateOf(false)
    var hasLoggedSets by mutableStateOf(false)
    var finishRequested by mutableStateOf(false)
    var previewAdaptation: (String, Int, Long?) -> Unit = { _, _, _ -> }

    internal fun reset() {
        showsOverflow = false
        canAdapt = false
        canDiscard = false
        discardRequested = false
        showsFinish = false
        canFinish = false
        hasLoggedSets = false
        finishRequested = false
        previewAdaptation = { _, _, _ -> }
    }
}

/** The top bar's trailing «Finish»: accent semibold text with a 48dp hit area, no ripple. */
@Composable
fun ActiveWorkoutFinishAction(state: ActiveWorkoutToolbarState) {
    val enabled = state.canFinish
    Box(
        modifier = Modifier
            .defaultMinSize(minWidth = 48.dp, minHeight = 48.dp)
            .clickable(
                enabled = enabled,
                role = Role.Button,
                interactionSource = remember { MutableInteractionSource() },
                indication = null
            ) { state.finishRequested = true }
            .padding(horizontal = 8.dp),
        contentAlignment = Alignment.Center
    ) {
        Text(
            text = stringResource(R.string.active_workout_toolbar_finish),
            style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.SemiBold),
            // Subdued until a set is logged; it stays tappable then, to say why it cannot finish yet.
            color = MaterialTheme.colorScheme.primary.copy(
                alpha = if (enabled && state.hasLoggedSets) 1f else 0.4f
            ),
            maxLines = 1
        )
    }
}

@Composable
fun ActiveWorkoutOverflowMenu(state: ActiveWorkoutToolbarState) {
    var expanded by remember { mutableStateOf(false) }
    var adaptOpen by remember { mutableStateOf(false) }
    val close = {
        expanded = false
        adaptOpen = false
    }
    Box {
        IconButton(onClick = { expanded = true }) {
            Icon(
                imageVector = Icons.Default.MoreVert,
                contentDescription = stringResource(R.string.active_workout_more_options)
            )
        }
        DropdownMenu(expanded = expanded, onDismissRequest = close) {
            if (state.canAdapt) {
                DropdownMenuItem(
                    text = { Text(stringResource(R.string.training_adapt_workout)) },
                    leadingIcon = { Icon(Icons.Default.Tune, contentDescription = null) },
                    trailingIcon = {
                        Icon(
                            imageVector = if (adaptOpen) Icons.Default.ExpandLess else Icons.Default.ExpandMore,
                            contentDescription = null
                        )
                    },
                    onClick = { adaptOpen = !adaptOpen }
                )
                if (adaptOpen) {
                    listOf(
                        "equipmentUnavailable" to R.string.training_equipment_busy,
                        "timeCut" to R.string.training_short_time,
                        "tooHard" to R.string.training_too_hard
                    ).forEach { (reason, label) ->
                        DropdownMenuItem(
                            text = { Text(stringResource(label)) },
                            modifier = Modifier.padding(start = 24.dp),
                            onClick = {
                                close()
                                state.previewAdaptation(reason, if (reason == "timeCut") 0 else 20, null)
                            }
                        )
                    }
                }
            }
            DropdownMenuItem(
                text = {
                    Text(
                        text = stringResource(R.string.active_workout_discard_short),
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
                enabled = state.canDiscard,
                onClick = {
                    close()
                    state.discardRequested = true
                }
            )
        }
    }
}

/** Id of the set whose "Recorded" banner is showing (it carries that set's Undo), or null. */
private val LocalRecordedBannerSetId = compositionLocalOf<String?> { null }

private enum class LiveParticipantTab { Self, Peer }

@Composable
private fun ActiveWorkoutHero(uiState: ActiveWorkoutUiState) {
    val locale = LocalConfiguration.current.locales[0] ?: Locale.getDefault()
    val completed = uiState.completedSetCount.coerceAtLeast(0)
    val total = uiState.totalSetCount.coerceAtLeast(0)
    val currentExerciseName = uiState.exercises
        .firstOrNull { exercise -> exercise.sets.any { set -> !set.isCompleted } }
        ?.let { exercise -> localizedExerciseName(exercise.exerciseName) }
    val elapsed = formatActiveWorkoutTime(uiState.workoutElapsedSeconds, locale)
    val setsDone = formattedPluralStringResource(
        R.plurals.active_workout_hero_sets_done,
        total,
        completed,
        total
    )
    // Hidden until a weighted set is logged; the same whole-kg format as the post-workout summary.
    val volumeText = uiState.completedVolume
        .takeIf { it.isFinite() && it >= 1.0 }
        ?.let { formattedStringResource(R.string.stats_volume, formatSessionVolume(it, locale)) }
    val baseSummary = if (currentExerciseName != null) {
        formattedStringResource(R.string.active_workout_hero_summary_now, elapsed, setsDone, currentExerciseName)
    } else {
        formattedStringResource(R.string.active_workout_hero_summary, elapsed, setsDone)
    }
    // "N sets left · ~M min" from the unrecorded sets; hidden when none are left. A running rest timer is ignored.
    val remainingEstimate = RemainingWorkoutEstimate.estimate(
        uiState.exercises.map { exercise -> exercise.sets.count { set -> !set.isCompleted } }
    )
    val setsLeftText = remainingEstimate?.let {
        formattedPluralStringResource(R.plurals.remaining_estimate_sets_left, it.setsLeft, it.setsLeft)
    }
    val remainingEstimateText = remainingEstimate?.let {
        formattedStringResource(
            R.string.remaining_estimate_line,
            setsLeftText.orEmpty(),
            formattedStringResource(R.string.remaining_estimate_time, it.minutes)
        )
    }
    val remainingEstimateDescription = remainingEstimate?.let {
        formattedStringResource(
            R.string.remaining_estimate_cd,
            setsLeftText.orEmpty(),
            formattedPluralStringResource(R.plurals.remaining_estimate_minutes_cd, it.minutes, it.minutes)
        )
    }
    val summary = listOfNotNull(baseSummary, volumeText, remainingEstimateDescription).joinToString(", ")
    val targetFraction = (completed.toFloat() / total.coerceAtLeast(1).toFloat()).coerceIn(0f, 1f)
    val reduceMotion = rememberReduceMotion()
    // The ring sweeps to the new fraction (spring, no bounce); reduced motion snaps. The count text never animates.
    val fraction by animateFloatAsState(
        targetValue = targetFraction,
        animationSpec = if (reduceMotion) snap() else GymMotion.softSpring(),
        label = "workoutProgressRing"
    )
    val titleColor = HeroTone.title
    val softColor = HeroTone.supporting
    val ringTrack = HeroTone.track
    val ringFill = HeroTone.accent
    val statusDot = MaterialTheme.colorScheme.secondary
    BrandHeroPanel(
        modifier = Modifier
            .fillMaxWidth()
            // The whole card is one accessibility element: elapsed, sets done and current exercise.
            .clearAndSetSemantics { contentDescription = summary },
        contentPadding = 18.dp
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(16.dp)
        ) {
            Column(
                modifier = Modifier.weight(1f),
                verticalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    Box(
                        modifier = Modifier
                            .size(7.dp)
                            .background(statusDot, CircleShape)
                    )
                    Text(
                        text = stringResource(R.string.active_workout_status_in_progress),
                        style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.SemiBold),
                        color = softColor
                    )
                }
                Text(
                    text = elapsed,
                    modifier = Modifier.testTag(ACTIVE_WORKOUT_ELAPSED_METRIC_TAG),
                    style = TextStyle(
                        fontWeight = FontWeight.SemiBold,
                        fontSize = 36.sp
                    ).tabularDigits(),
                    color = titleColor,
                    maxLines = 1
                )
                if (volumeText != null) {
                    Text(
                        text = volumeText,
                        modifier = Modifier.testTag(ACTIVE_WORKOUT_VOLUME_METRIC_TAG),
                        style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.SemiBold)
                            .tabularDigits(),
                        color = softColor,
                        maxLines = 1
                    )
                }
                if (remainingEstimateText != null) {
                    // Same tier and colour as the volume line; wraps at large font sizes instead of truncating.
                    Text(
                        text = remainingEstimateText,
                        modifier = Modifier.testTag(ACTIVE_WORKOUT_REMAINING_ESTIMATE_TAG),
                        style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.SemiBold)
                            .tabularDigits(),
                        color = softColor
                    )
                }
                if (currentExerciseName != null) {
                    Text(
                        text = formattedStringResource(R.string.active_workout_now, currentExerciseName),
                        style = MaterialTheme.typography.labelMedium,
                        color = softColor,
                        // Wraps at spaces at large font sizes; the name is never cut mid-word.
                        maxLines = 4
                    )
                }
            }
            // The ring grows with the font size so the "done/total" count keeps fitting inside it.
            val ringSize = 68.dp * LocalDensity.current.fontScale.coerceIn(1f, 1.6f)
            Box(
                modifier = Modifier
                    .size(ringSize)
                    .testTag(ACTIVE_WORKOUT_COMPLETED_METRIC_TAG),
                contentAlignment = Alignment.Center
            ) {
                Canvas(modifier = Modifier.fillMaxSize()) {
                    val strokeWidth = 7.dp.toPx()
                    val arcSize = Size(size.width - strokeWidth, size.height - strokeWidth)
                    val topLeft = Offset(strokeWidth / 2f, strokeWidth / 2f)
                    drawArc(
                        color = ringTrack,
                        startAngle = 0f,
                        sweepAngle = 360f,
                        useCenter = false,
                        topLeft = topLeft,
                        size = arcSize,
                        style = Stroke(width = strokeWidth)
                    )
                    if (fraction > 0f) {
                        drawArc(
                            color = ringFill,
                            startAngle = -90f,
                            sweepAngle = 360f * fraction,
                            useCenter = false,
                            topLeft = topLeft,
                            size = arcSize,
                            style = Stroke(width = strokeWidth, cap = StrokeCap.Round)
                        )
                    }
                }
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Text(
                        text = "$completed/$total",
                        style = MaterialTheme.typography.titleMedium.copy(
                            fontWeight = FontWeight.SemiBold
                        ).tabularDigits(),
                        color = titleColor,
                        maxLines = 1
                    )
                    Text(
                        text = stringResource(R.string.active_workout_sets_caption),
                        style = TextStyle(fontSize = 11.sp),
                        color = softColor,
                        maxLines = 1
                    )
                }
            }
        }
    }
}

@Composable
private fun LivePeerWorkoutHero(
    uiState: ActiveWorkoutUiState,
    peerName: String
) {
    HeroPanel(modifier = Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(
                text = peerName,
                style = MaterialTheme.typography.headlineSmall,
                color = HeroTone.title
            )
            val progressDescription = if (uiState.livePeerFinished) {
                stringResource(R.string.live_workout_peer_finished)
            } else {
                formattedStringResource(
                    R.string.live_workout_peer_progress,
                    uiState.livePeerCompletedSetCount,
                    uiState.livePeerTotalSetCount
                )
            }
            InfoPill(text = progressDescription, onHero = true)
            Text(
                text = stringResource(R.string.live_workout_peer_read_only),
                style = MaterialTheme.typography.bodyMedium,
                color = HeroTone.supporting
            )
        }
    }
}

@Composable
private fun LivePeerExerciseCard(exercise: LivePeerExerciseSummary) {
    val numberFormat = remember {
        NumberFormat.getNumberInstance().apply { maximumFractionDigits = 2 }
    }
    AppPanel(modifier = Modifier.fillMaxWidth()) {
        Column(
            modifier = Modifier.padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Text(
                text = localizedExerciseName(exercise.exerciseName),
                style = MaterialTheme.typography.titleMedium
            )
            exercise.sets.forEach { set ->
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        text = formattedStringResource(R.string.label_set, set.orderIndex + 1),
                        modifier = Modifier.weight(1f),
                        style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                    Text(
                        text = if (set.isCompleted) {
                            formattedStringResource(
                                R.string.live_workout_peer_set_completed,
                                numberFormat.format(set.completedWeight ?: 0.0),
                                set.completedReps ?: 0
                            )
                        } else {
                            formattedStringResource(
                                R.string.live_workout_peer_set_pending,
                                numberFormat.format(set.plannedWeight),
                                set.plannedReps
                            )
                        },
                        style = MaterialTheme.typography.bodyMedium,
                        color = if (set.isCompleted) {
                            MaterialTheme.colorScheme.onSurface
                        } else {
                            MaterialTheme.colorScheme.onSurfaceVariant
                        }
                    )
                }
            }
        }
    }
}

/**
 * Expansion change for an exercise card, or null to keep what the user set. Mirrors iOS
 * `collapseCompletedExercises` on appear: on every screen entry only the current exercise and the one holding
 * the latest (undoable) recorded set start open, every other exercise starts collapsed. Afterwards recording a
 * set expands its card, and a fully recorded card collapses again once a later set becomes the latest one.
 */
internal fun exerciseCardExpansionUpdate(
    entering: Boolean,
    fullyCompleted: Boolean,
    containsLatestCompletedSet: Boolean,
    wasFullyCompleted: Boolean,
    wasContainsLatestCompletedSet: Boolean,
    initiallyExpanded: Boolean
): Boolean? = when {
    entering -> initiallyExpanded || containsLatestCompletedSet
    fullyCompleted -> {
        val changed = !wasFullyCompleted || wasContainsLatestCompletedSet != containsLatestCompletedSet
        if (changed) containsLatestCompletedSet else null
    }
    containsLatestCompletedSet -> if (!wasContainsLatestCompletedSet) true else null
    initiallyExpanded -> true
    else -> null
}

@Composable
private fun ActiveWorkoutExerciseCard(
    exercise: ActiveWorkoutExerciseUiState,
    initiallyExpanded: Boolean,
    screenEntryToken: Any,
    isCurrent: Boolean,
    exerciseMediaOwnerKey: String,
    friendGhost: FriendGhost?,
    operationInProgress: Boolean,
    allowExerciseActions: Boolean,
    canSkipRemaining: Boolean,
    currentSetId: String?,
    inFlightSetIds: Set<String>,
    latestCompletedSetId: String?,
    canUndoOlderSets: Boolean,
    restSecondsRemaining: Int,
    restEnded: Boolean,
    inlineMessage: com.example.gymapp.util.LocalizedText?,
    inlineMessageSetId: String?,
    onSetWeightChanged: (String, String) -> Unit,
    onSetRepsChanged: (String, String) -> Unit,
    onSaveExercise: () -> Unit,
    onAddSet: () -> Unit,
    onSkipRemainingSets: () -> Unit,
    canRemoveExercise: Boolean,
    onRemoveExercise: () -> Unit,
    /** "Replace exercise" menu item: only while no set of the exercise is recorded and not in a live room. */
    canReplaceExercise: Boolean = false,
    onReplaceExercise: () -> Unit = {},
    canMoveUp: Boolean,
    canMoveDown: Boolean,
    onMoveExercise: (Int) -> Unit,
    /** The exercise's pinned device-local cue, shown under the name; [onSaveCue] takes raw text (empty clears). */
    cue: String? = null,
    canEditCue: Boolean = false,
    onSaveCue: suspend (String) -> com.example.gymapp.util.ExerciseCueSaveResult =
        { com.example.gymapp.util.ExerciseCueSaveResult.FAILED },
    /** The exercise's own rest in seconds (device-local), or null to use the default. */
    customRestSeconds: Int? = null,
    onSaveRestSeconds: suspend (Int?) -> com.example.gymapp.util.ExerciseRestSaveResult =
        { com.example.gymapp.util.ExerciseRestSaveResult.FAILED },
    onDeleteSet: (String) -> Unit,
    onRecordSet: (String) -> Unit,
    onUndoSet: (String) -> Unit,
    onAdjustRestTimer: (Int) -> Unit,
    onStopRestTimer: () -> Unit,
    onDismissMessage: () -> Unit,
    onSetRecorded: (setId: String, weightText: String, repsText: String, restSeconds: Int) -> Unit = { _, _, _, _ -> },
    onVoiceStarted: () -> Unit = {},
    onVoiceCommandFeedback: (String, String?, (() -> Unit)?) -> Unit = { _, _, _ -> },
    modifier: Modifier = Modifier
) {
    val fullyCompleted = exercise.sets.isNotEmpty() &&
        exercise.sets.all(ActiveWorkoutSetUiState::isCompleted)
    val containsLatestCompletedSet = latestCompletedSetId != null &&
        exercise.sets.any { it.id == latestCompletedSetId }
    var isExpanded by rememberSaveable(exercise.id, screenEntryToken) {
        mutableStateOf(initiallyExpanded || containsLatestCompletedSet)
    }
    var showFinishDialog by remember(exercise.id) { mutableStateOf(false) }
    var showRemoveDialog by remember(exercise.id) { mutableStateOf(false) }
    var showCueDialog by remember(exercise.id) { mutableStateOf(false) }
    var cueLimitReached by remember(exercise.id) { mutableStateOf(false) }
    var showRestDialog by remember(exercise.id) { mutableStateOf(false) }
    var restLimitReached by remember(exercise.id) { mutableStateOf(false) }
    val effectiveRestSeconds = com.example.gymapp.util.effectiveExerciseRestSeconds(
        customRestSeconds,
        exercise.restDurationSeconds
    )
    val cueScope = rememberCoroutineScope()
    var recordedSetToDeleteId by remember(exercise.id) { mutableStateOf<String?>(null) }
    val gymHaptics = rememberGymHaptics()
    // Set when the finish dialog starts a save or skip; the card then collapses as soon as every
    // remaining set is done, even though the latest recorded set still belongs to it.
    var collapseAfterFinish by remember(exercise.id) { mutableStateOf(false) }
    val unrecordedCount = exercise.sets.count { !it.isCompleted }
    // Last seen (fullyCompleted, containsLatestCompletedSet) as bit flags, -1 before the first pass. Saved with
    // the card so a rotation does not replay screen entry and override the user's own expand/collapse.
    var seenFlags by rememberSaveable(exercise.id, screenEntryToken) { mutableStateOf(-1) }
    LaunchedEffect(fullyCompleted, initiallyExpanded, containsLatestCompletedSet) {
        val entering = seenFlags < 0
        exerciseCardExpansionUpdate(
            entering = entering,
            fullyCompleted = fullyCompleted,
            containsLatestCompletedSet = containsLatestCompletedSet,
            wasFullyCompleted = seenFlags >= 0 && seenFlags and 2 != 0,
            wasContainsLatestCompletedSet = seenFlags >= 0 && seenFlags and 1 != 0,
            initiallyExpanded = initiallyExpanded
        )?.let { isExpanded = it }
        seenFlags = (if (containsLatestCompletedSet) 1 else 0) or (if (fullyCompleted) 2 else 0)
    }
    // Declared after the effect above so it wins when both fire for the same change: after the
    // finish dialog's save/skip succeeds, the card collapses although it still holds the latest set.
    LaunchedEffect(collapseAfterFinish, fullyCompleted) {
        if (collapseAfterFinish && fullyCompleted) {
            isExpanded = false
            collapseAfterFinish = false
        }
    }
    val completedCount = exercise.sets.count(ActiveWorkoutSetUiState::isCompleted)
    val totalCount = exercise.sets.size
    val exerciseName = localizedExerciseName(exercise.exerciseName)
    val progressValue = "$completedCount / $totalCount"
    val moveUpLabel = stringResource(R.string.workout_exercise_move_up)
    val moveDownLabel = stringResource(R.string.workout_exercise_move_down)
    val moveExercise = { offset: Int ->
        gymHaptics.perform(GymHapticEvent.Reorder)
        onMoveExercise(offset)
    }
    WorkoutExerciseCardShell(modifier = modifier) {
        WorkoutExerciseCardHeader(
            title = exerciseName,
            expanded = isExpanded,
            onToggleExpanded = { isExpanded = !isExpanded },
            stateText = progressValue,
            compact = true,
            media = exercise.exerciseId?.let { exerciseId ->
                {
                    WorkoutExerciseMedia(
                        exerciseId = exerciseId,
                        exerciseName = exercise.exerciseName,
                        ownerKey = exerciseMediaOwnerKey,
                        compact = true
                    )
                }
            },
            descriptionExtra = cue?.let { "${stringResource(R.string.exercise_cue_label)}: $it" },
            menu = if (canRemoveExercise || canEditCue || canReplaceExercise) {
                {
                    WorkoutExerciseMenu(
                        enabled = !operationInProgress,
                        onRemove = { showRemoveDialog = true },
                        onMoveUp = if (canRemoveExercise) ({ moveExercise(-1) }) else null,
                        onMoveDown = if (canRemoveExercise) ({ moveExercise(1) }) else null,
                        canMoveUp = canMoveUp,
                        canMoveDown = canMoveDown,
                        showRemove = canRemoveExercise,
                        extraItems = { closeMenu ->
                            if (canReplaceExercise) {
                                DropdownMenuItem(
                                    text = { Text(stringResource(R.string.replace_exercise_menu)) },
                                    leadingIcon = {
                                        Icon(imageVector = Icons.Default.SwapHoriz, contentDescription = null)
                                    },
                                    onClick = {
                                        closeMenu()
                                        onReplaceExercise()
                                    }
                                )
                            }
                            if (canEditCue) {
                                ExerciseCueMenuItem(hasCue = cue != null) {
                                    closeMenu()
                                    cueLimitReached = false
                    showCueDialog = true
                                }
                                ExerciseRestTimeMenuItem {
                                    closeMenu()
                                    restLimitReached = false
                                    showRestDialog = true
                                }
                            }
                        }
                    )
                }
            } else {
                null
            },
            accessibilityActions = if (canRemoveExercise && !operationInProgress) {
                buildList {
                    if (canMoveUp) add(CustomAccessibilityAction(moveUpLabel) { moveExercise(-1); true })
                    if (canMoveDown) add(CustomAccessibilityAction(moveDownLabel) { moveExercise(1); true })
                }
            } else {
                emptyList()
            }
        ) {
            if (cue != null) {
                Text(
                    text = cue,
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
            if (isExpanded) {
                if (totalCount > 0) {
                    val index = exercise.sets
                        .indexOfFirst { set -> !set.isCompleted }
                        .takeIf { it >= 0 } ?: (totalCount - 1)
                    Text(
                        text = formattedStringResource(
                            R.string.active_workout_exercise_set_subtitle,
                            index + 1,
                            totalCount
                        ),
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = 1
                    )
                }
            } else {
                val progressColor = if (fullyCompleted) {
                    MaterialTheme.colorScheme.secondary
                } else {
                    MaterialTheme.colorScheme.onSurfaceVariant
                }
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(4.dp)
                ) {
                    Icon(
                        imageVector = if (fullyCompleted) {
                            Icons.Default.Verified
                        } else {
                            Icons.Default.RadioButtonUnchecked
                        },
                        contentDescription = null,
                        tint = progressColor,
                        modifier = Modifier.size(16.dp)
                    )
                    Text(
                        text = progressValue,
                        style = MaterialTheme.typography.labelLarge.copy(
                            fontWeight = FontWeight.Bold
                        ).tabularDigits(),
                        color = progressColor
                    )
                }
                if (!isCurrent) {
                    Text(
                        text = if (fullyCompleted) {
                            stringResource(R.string.active_workout_exercise_done)
                        } else {
                            formattedPluralStringResource(
                                R.plurals.active_workout_exercise_up_next_sets,
                                totalCount,
                                totalCount
                            )
                        },
                        style = MaterialTheme.typography.labelMedium.copy(
                            fontWeight = FontWeight.SemiBold
                        ),
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                }
            }
        }
        if (isExpanded && friendGhost != null) friendGhost.let { ghost ->
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                Icon(
                    imageVector = Icons.Default.Group,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.size(16.dp)
                )
                Text(
                    text = friendGhostLine(ghost),
                    style = MaterialTheme.typography.labelMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 2
                )
            }
        }
        if (isExpanded) Column(modifier = Modifier.fillMaxWidth()) {
            exercise.sets.forEachIndexed { index, set ->
                val isCurrentSet = set.id == currentSetId && !set.isCompleted
                val followsCurrentSet = index > 0 && exercise.sets[index - 1].let { previous ->
                    previous.id == currentSetId && !previous.isCompleted
                }
                // Thin dividers separate plain rows only, never the current set's card.
                if (index > 0 && !isCurrentSet && !followsCurrentSet) {
                    HorizontalDivider(
                        thickness = 1.dp,
                        color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.6f)
                    )
                }
                ActiveWorkoutSetRow(
                    modifier = Modifier.trackSetRowBounds(set.id),
                    set = set,
                    operationInProgress = operationInProgress,
                    editable = !set.isCompleted,
                    isCurrent = set.id == currentSetId,
                    isRecording = set.id in inFlightSetIds,
                    isLatestCompleted = set.id == latestCompletedSetId,
                    canUndoOlderSet = canUndoOlderSets,
                    showsPlateCalculator = PlateCalculator.applies(exercise.catalogKey),
                    isBodyweight = isBodyweightCatalogKey(exercise.catalogKey),
                    restDurationSeconds = effectiveRestSeconds,
                    restSecondsRemaining = if (set.id == latestCompletedSetId) {
                        restSecondsRemaining
                    } else {
                        0
                    },
                    restEnded = restEnded && set.id == latestCompletedSetId,
                    inlineMessage = inlineMessage.takeIf { inlineMessageSetId == set.id },
                    onWeightChanged = { value -> onSetWeightChanged(set.id, value) },
                    onRepsChanged = { value -> onSetRepsChanged(set.id, value) },
                    onRecord = { onRecordSet(set.id) },
                    onUndo = { onUndoSet(set.id) },
                    exerciseName = exerciseName,
                    // A pending set deletes at once; a recorded one asks first (see the dialog below).
                    canDelete = allowExerciseActions && exercise.sets.size > 1 && !operationInProgress,
                    onDelete = if (set.isCompleted) {
                        { recordedSetToDeleteId = set.id }
                    } else {
                        { onDeleteSet(set.id) }
                    },
                    onAdjustRestTimer = onAdjustRestTimer,
                    onStopRestTimer = onStopRestTimer,
                    onDismissMessage = onDismissMessage,
                    isRestActive = restSecondsRemaining > 0,
                    onRecorded = { weightText, repsText ->
                        onSetRecorded(set.id, weightText, repsText, effectiveRestSeconds)
                    },
                    onVoiceStarted = onVoiceStarted,
                    onVoiceCommandFeedback = onVoiceCommandFeedback
                )
            }
        }
        if (isExpanded && allowExerciseActions) {
            // Two equal columns, no divider: tinted "+ Set" leading, outlined "Done" trailing.
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                WorkoutFooterButton(
                    label = stringResource(R.string.active_workout_add_set_short),
                    accessibilityLabel = stringResource(R.string.active_workout_add_set),
                    tinted = true,
                    enabled = !operationInProgress,
                    onClick = onAddSet,
                    modifier = Modifier.weight(1f)
                )
                WorkoutFooterButton(
                    label = stringResource(R.string.active_workout_finish_exercise),
                    accessibilityLabel = stringResource(R.string.active_workout_save_exercise),
                    tinted = true,
                    enabled = !operationInProgress,
                    onClick = {
                        // Nothing unrecorded: finish immediately (collapse). Otherwise ask first.
                        if (unrecordedCount > 0) showFinishDialog = true else isExpanded = false
                    },
                    modifier = Modifier.weight(1f)
                )
            }
        }
    }
    if (showCueDialog) {
        ExerciseCueDialog(
            initialCue = cue,
            limitReached = cueLimitReached,
            onEdited = { cueLimitReached = false },
            onSave = { raw ->
                cueScope.launch {
                    if (onSaveCue(raw) == com.example.gymapp.util.ExerciseCueSaveResult.TOO_MANY) {
                        cueLimitReached = true
                    } else {
                        showCueDialog = false
                    }
                }
            },
            onDismiss = { showCueDialog = false }
        )
    }
    if (showRestDialog) {
        ExerciseRestTimeDialog(
            customSeconds = customRestSeconds,
            defaultSeconds = exercise.restDurationSeconds,
            limitReached = restLimitReached,
            onEdited = { restLimitReached = false },
            onSave = { seconds ->
                cueScope.launch {
                    if (onSaveRestSeconds(seconds) == com.example.gymapp.util.ExerciseRestSaveResult.TOO_MANY) {
                        restLimitReached = true
                    } else {
                        showRestDialog = false
                    }
                }
            },
            onDismiss = { showRestDialog = false }
        )
    }
    if (showRemoveDialog) {
        WorkoutRemoveExerciseDialog(
            exerciseName = exerciseName,
            recordedCount = completedCount,
            onConfirm = {
                gymHaptics.perform(GymHapticEvent.DestructiveConfirm)
                showRemoveDialog = false
                onRemoveExercise()
            },
            onDismiss = { showRemoveDialog = false }
        )
    }
    recordedSetToDeleteId?.let { targetId ->
        val target = exercise.sets.firstOrNull { it.id == targetId && it.isCompleted }
        if (target == null) {
            recordedSetToDeleteId = null
        } else {
            WorkoutDeleteRecordedSetDialog(
                exerciseName = exerciseName,
                setNumber = target.orderIndex + 1,
                summary = rememberSetSummary(target.weightInput, target.repsInput),
                onConfirm = {
                    gymHaptics.perform(GymHapticEvent.DestructiveConfirm)
                    recordedSetToDeleteId = null
                    onDeleteSet(targetId)
                },
                onDismiss = { recordedSetToDeleteId = null }
            )
        }
    }
    if (showFinishDialog && unrecordedCount > 0) {
        ActiveWorkoutFinishExerciseDialog(
            unrecordedCount = unrecordedCount,
            canSkip = canSkipRemaining && allowExerciseActions,
            onLogAsPlanned = {
                showFinishDialog = false
                collapseAfterFinish = true
                onSaveExercise()
            },
            onSkip = {
                showFinishDialog = false
                collapseAfterFinish = true
                onSkipRemainingSets()
            },
            onDismiss = { showFinishDialog = false }
        )
    }
}

/**
 * "Finish exercise?": finish without the unlogged sets (when a skip candidate exists), mark them as
 * done, or cancel. Finishing without them is the primary action.
 */
@Composable
private fun ActiveWorkoutFinishExerciseDialog(
    unrecordedCount: Int,
    canSkip: Boolean,
    onLogAsPlanned: () -> Unit,
    onSkip: () -> Unit,
    onDismiss: () -> Unit
) {
    GymAlertDialog(
        onDismissRequest = onDismiss,
        title = stringResource(R.string.active_workout_finish_exercise_title),
        text = {
            Text(
                formattedPluralStringResource(
                    R.plurals.active_workout_finish_exercise_unlogged,
                    unrecordedCount,
                    unrecordedCount
                )
            )
        },
        // Always one column, with or without the skip action, so the dialog keeps its shape.
        stackButtons = true,
        confirmButton = {
            GymAlertDialogButton(onClick = if (canSkip) onSkip else onLogAsPlanned) {
                Text(
                    stringResource(
                        if (canSkip) {
                            activeWorkoutFinishWithoutLabelRes(unrecordedCount)
                        } else {
                            R.string.active_workout_finish_exercise_mark_done
                        }
                    )
                )
            }
        },
        extraButtons = {
            if (canSkip) {
                GymAlertDialogButton(onClick = onLogAsPlanned) {
                    Text(stringResource(R.string.active_workout_finish_exercise_mark_done))
                }
            }
        },
        dismissButton = {
            GymAlertDialogButton(onClick = onDismiss, role = GymAlertDialogButtonRole.Cancel) {
                Text(stringResource(R.string.action_cancel))
            }
        }
    )
}

@Composable
private fun ActiveWorkoutSetRow(
    modifier: Modifier = Modifier,
    set: ActiveWorkoutSetUiState,
    operationInProgress: Boolean,
    editable: Boolean,
    isCurrent: Boolean,
    isRecording: Boolean,
    isLatestCompleted: Boolean,
    canUndoOlderSet: Boolean,
    showsPlateCalculator: Boolean,
    isBodyweight: Boolean,
    restDurationSeconds: Int,
    restSecondsRemaining: Int,
    restEnded: Boolean,
    inlineMessage: com.example.gymapp.util.LocalizedText?,
    onWeightChanged: (String) -> Unit,
    onRepsChanged: (String) -> Unit,
    onRecord: () -> Unit,
    onUndo: () -> Unit,
    exerciseName: String,
    canDelete: Boolean,
    onDelete: () -> Unit,
    onAdjustRestTimer: (Int) -> Unit,
    onStopRestTimer: () -> Unit,
    onDismissMessage: () -> Unit,
    isRestActive: Boolean = false,
    onRecorded: (weightText: String, repsText: String) -> Unit = { _, _ -> },
    onVoiceStarted: () -> Unit = {},
    onVoiceCommandFeedback: (String, String?, (() -> Unit)?) -> Unit = { _, _, _ -> }
) {
    val validSetInput = parseActiveWorkoutSetInput(
        FocusedNumberField.effective(set.weightInput),
        FocusedNumberField.effective(set.repsInput)
    ) != null
    // Upcoming, current and recorded rows have different heights: the rows below ease into place instead of
    // jumping when a set is logged (reduced motion: instant, the row swap itself is the state change).
    val reduceMotion = rememberReduceMotion()
    Column(
        modifier = modifier
            .fillMaxWidth()
            .then(
                if (reduceMotion) {
                    Modifier
                } else {
                    Modifier.animateContentSize(GymMotion.standardSpring(IntSize.VisibilityThreshold))
                }
            )
    ) {
        when {
            set.isCompleted -> CompletedSetRow(
                set = set,
                operationInProgress = operationInProgress,
                isLatestCompleted = isLatestCompleted,
                canUndoOlderSet = canUndoOlderSet,
                restSecondsRemaining = restSecondsRemaining,
                restEnded = restEnded,
                onUndo = onUndo,
                canDelete = canDelete,
                onDelete = onDelete,
                onAdjustRestTimer = onAdjustRestTimer,
                onStopRestTimer = onStopRestTimer
            )
            isCurrent -> CurrentSetCard(
                set = set,
                operationInProgress = operationInProgress,
                validSetInput = validSetInput,
                isRecording = isRecording,
                showsPlateCalculator = showsPlateCalculator,
                isBodyweight = isBodyweight,
                restDurationSeconds = restDurationSeconds,
                isRestActive = isRestActive,
                onWeightChanged = onWeightChanged,
                onRepsChanged = onRepsChanged,
                onRecord = onRecord,
                onRecorded = onRecorded,
                onVoiceStarted = onVoiceStarted,
                onStopRestTimer = onStopRestTimer,
                onVoiceCommandFeedback = onVoiceCommandFeedback,
                exerciseName = exerciseName,
                canDelete = canDelete,
                onDelete = onDelete
            )
            else -> UpcomingSetRow(
                set = set,
                exerciseName = exerciseName,
                editorsEnabled = editable && !operationInProgress,
                canLog = validSetInput && !operationInProgress,
                isRecording = isRecording,
                canDelete = canDelete,
                onWeightChanged = onWeightChanged,
                onRepsChanged = onRepsChanged,
                onRecord = {
                    val weight = FocusedNumberField.effective(set.weightInput)
                    val reps = FocusedNumberField.effective(set.repsInput)
                    FocusedNumberField.commit()
                    onRecord()
                    onRecorded(weight, reps)
                },
                onDelete = onDelete
            )
        }
        inlineMessage?.let { message ->
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                Text(
                    text = message.asString(),
                    modifier = Modifier.weight(1f),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.error
                )
                TextButton(
                    onClick = onDismissMessage,
                    modifier = Modifier.heightIn(min = 48.dp)
                ) {
                    Text(stringResource(R.string.action_close))
                }
            }
        }
    }
}

/** A not-yet-reached set: one plain line, tappable to expand into an inline editor. */
@Composable
private fun UpcomingSetRow(
    set: ActiveWorkoutSetUiState,
    exerciseName: String,
    editorsEnabled: Boolean,
    canLog: Boolean,
    isRecording: Boolean,
    canDelete: Boolean,
    onWeightChanged: (String) -> Unit,
    onRepsChanged: (String) -> Unit,
    onRecord: () -> Unit,
    onDelete: () -> Unit
) {
    var isExpanded by rememberSaveable(set.id) { mutableStateOf(false) }
    val number = set.orderIndex + 1
    val summary = rememberSetSummary(set.weightInput, set.repsInput)
    val deleteDescription = formattedStringResource(R.string.cd_delete_set_named, number, exerciseName)
    EditableSetRow(
        number = number,
        summary = summary,
        rowDescription = formattedStringResource(R.string.active_workout_set_upcoming_cd, number, summary),
        editHint = stringResource(R.string.active_workout_set_upcoming_hint),
        deleteLabel = stringResource(R.string.active_workout_delete_set),
        deleteActionLabel = deleteDescription,
        expanded = isExpanded,
        onExpandedChange = { isExpanded = it },
        canDelete = canDelete,
        onDelete = onDelete,
        trailing = {
            UpcomingLogButton(
                enabled = canLog,
                isRecording = isRecording,
                description = formattedStringResource(R.string.active_workout_log_set_cd, number),
                onClick = onRecord
            )
        }
    ) {
        SetEditorCapsules(
            number = number,
            weightInput = set.weightInput,
            repsInput = set.repsInput,
            allowedWeights = set.allowedWeights,
            enabled = editorsEnabled,
            onWeightChanged = onWeightChanged,
            onRepsChanged = onRepsChanged,
            deleteDescription = deleteDescription.takeIf { canDelete },
            onDelete = onDelete.takeIf { canDelete }
        )
    }
}

/** Compact "Log" pill on a pending row: logs this set now, in any order. */
@Composable
private fun UpcomingLogButton(
    enabled: Boolean,
    isRecording: Boolean,
    description: String,
    onClick: () -> Unit
) {
    val primary = MaterialTheme.colorScheme.primary
    val contentColor = if (enabled) primary else primary.copy(alpha = 0.38f)
    val interactionSource = remember { MutableInteractionSource() }
    Box(
        modifier = Modifier
            .heightIn(min = GymSpacing.MinimumTouch)
            .pressScale(interactionSource)
            .clip(CircleShape)
            .clickable(
                interactionSource = interactionSource,
                indication = LocalIndication.current,
                enabled = enabled,
                role = Role.Button,
                onClick = onClick
            )
            .semantics(mergeDescendants = true) { contentDescription = description }
            .padding(horizontal = 4.dp, vertical = 6.dp),
        contentAlignment = Alignment.Center
    ) {
        Row(
            modifier = Modifier
                .background(primary.copy(alpha = if (enabled) 0.12f else 0.06f), CircleShape)
                .padding(horizontal = 14.dp, vertical = 6.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp)
        ) {
            if (isRecording) {
                CircularProgressIndicator(modifier = Modifier.size(14.dp), strokeWidth = 2.dp)
            }
            Text(
                text = stringResource(R.string.action_log_set),
                style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold),
                color = contentColor,
                maxLines = 1,
                modifier = Modifier.clearAndSetSemantics {}
            )
        }
    }
}

internal fun activeWorkoutCompletedSetTag(setId: String): String = "active_workout_completed_set_$setId"

/**
 * A recorded set: one line — check, "60 kg × 8", optional record badge, and (latest set, only
 * while its rest timer runs) a trailing compact countdown with −15 / +15 / stop pills that wraps
 * under the summary when it does not fit. The latest set also shows a visible "Undo" text button
 * (same path as the banner and the menu); every recorded row offers "Undo set" in the long-press menu
 * and as an accessibility action (live rooms: latest row only until the server allows more); Delete set (confirmed in a dialog) stays a long-press
 * menu / accessibility action, never a standing button.
 */
@Composable
private fun CompletedSetRow(
    set: ActiveWorkoutSetUiState,
    operationInProgress: Boolean,
    isLatestCompleted: Boolean,
    canUndoOlderSet: Boolean,
    restSecondsRemaining: Int,
    restEnded: Boolean,
    onUndo: () -> Unit,
    canDelete: Boolean,
    onDelete: () -> Unit,
    onAdjustRestTimer: (Int) -> Unit,
    onStopRestTimer: () -> Unit
) {
    val number = set.orderIndex + 1
    val summary = rememberSetSummary(set.weightInput, set.repsInput)
    val undoLabel = stringResource(R.string.active_workout_undo_action)
    val deleteLabel = stringResource(R.string.active_workout_delete_set)
    val description = formattedStringResource(
        if (set.isPersonalRecord) {
            R.string.active_workout_set_recorded_record_cd
        } else {
            R.string.active_workout_set_recorded_cd
        },
        number,
        summary
    )
    // The latest set also has the visible button; an older set only has the long-press menu item
    // and the accessibility action (no standing button on every row).
    val canUndo = isLatestCompleted && !operationInProgress
    val canUndoFromMenu = (isLatestCompleted || canUndoOlderSet) && !operationInProgress
    val gymHaptics = rememberGymHaptics()
    // The inline button, the long-press menu item and the accessibility action all tick the same way.
    val undoWithHaptic = {
        gymHaptics.perform(GymHapticEvent.Undo)
        onUndo()
    }
    // The controls stay up a moment after the countdown hits zero so the rest-end tint is seen.
    val showsRest = isLatestCompleted && (restSecondsRemaining > 0 || restEnded)
    val reduceMotion = rememberReduceMotion()
    Column {
        RecordedSetRow(
            summary = summary,
            description = description,
            isPersonalRecord = set.isPersonalRecord,
            modifier = Modifier.testTag(activeWorkoutCompletedSetTag(set.id)),
            actions = listOfNotNull(
                SetRowAction(label = undoLabel, onClick = undoWithHaptic).takeIf { canUndoFromMenu },
                SetRowAction(label = deleteLabel, destructive = true, onClick = onDelete).takeIf { canDelete }
            ),
            inlineAction = if (canUndo && LocalRecordedBannerSetId.current != set.id) {
                {
                    val buttonDescription = "$undoLabel, $description"
                    TextButton(
                        onClick = undoWithHaptic,
                        modifier = Modifier
                            .heightIn(min = 48.dp)
                            .semantics { contentDescription = buttonDescription }
                    ) {
                        Text(
                            text = stringResource(R.string.voice_command_undo),
                            style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold),
                            maxLines = 1
                        )
                    }
                }
            } else {
                null
            },
            // Always present so the controls can fade/expand in and out; it emits nothing while hidden.
            trailing = {
                AnimatedVisibility(
                    visible = showsRest,
                    enter = gymExpandHorizontally(reduceMotion),
                    exit = gymShrinkHorizontally(reduceMotion)
                ) {
                    CompactRestControls(
                        remainingSeconds = restSecondsRemaining,
                        enabled = !operationInProgress && restSecondsRemaining > 0,
                        highlighted = restEnded,
                        onAdjustRestTimer = onAdjustRestTimer,
                        onStopRestTimer = onStopRestTimer
                    )
                }
            }
        )
        // With the in-app "Rest end alert" switch off the user chose a silent rest end, so the
        // system-notifications hint is neither shown nor burned.
        val restEndAlertEnabled by rememberRestEndAlertPreference().enabled.collectAsState()
        if (isLatestCompleted && restSecondsRemaining > 0 && restEndAlertEnabled) RestAlertsOffHint()
    }
}

/**
 * A one-time note under the running rest when system notifications (or the rest-timer channel) are
 * off: the lock-screen alert will not come. Shown at most once per install ([RestAlertsHintFlag]):
 * it is burned when it first appears, so dismissing it, opening the settings from it or enabling the
 * notifications all keep it away for good. Re-checked on every resume.
 */
@Composable
private fun RestAlertsOffHint() {
    val context = LocalContext.current
    val flag = remember(context) { RestAlertsHintFlag.forContext(context) }
    var muted by remember { mutableStateOf(restAlertsCurrentlyMuted(context)) }
    var visible by remember { mutableStateOf(muted && flag.mayShow(alertsMuted = true)) }
    val lifecycleOwner = LocalLifecycleOwner.current
    DisposableEffect(lifecycleOwner, context) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_RESUME) muted = restAlertsCurrentlyMuted(context)
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose { lifecycleOwner.lifecycle.removeObserver(observer) }
    }
    LaunchedEffect(muted) {
        if (!muted) {
            flag.mayShow(alertsMuted = false)
            visible = false
        }
    }
    LaunchedEffect(visible) { if (visible) flag.burn() }
    if (visible && muted) {
        val dismissDescription = stringResource(R.string.action_dismiss)
        Row(
            modifier = Modifier.fillMaxWidth().padding(bottom = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp)
        ) {
            Text(
                text = stringResource(R.string.active_workout_rest_alerts_off_hint),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.weight(1f)
            )
            TextButton(
                onClick = {
                    flag.burn()
                    visible = false
                    openAppNotificationSettings(context)
                },
                modifier = Modifier.heightIn(min = 48.dp)
            ) {
                Text(
                    text = stringResource(R.string.active_workout_rest_alerts_open_settings),
                    style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold),
                    maxLines = 1
                )
            }
            IconButton(
                onClick = {
                    flag.burn()
                    visible = false
                }
            ) {
                Icon(
                    imageVector = Icons.Default.Close,
                    contentDescription = dismissDescription,
                    tint = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
        }
    }
}

/** Monospaced countdown + "−15" / "+15" / "Skip" pills (~32dp visual, 48dp targets). */
@Composable
private fun CompactRestControls(
    remainingSeconds: Int,
    enabled: Boolean,
    highlighted: Boolean,
    onAdjustRestTimer: (Int) -> Unit,
    onStopRestTimer: () -> Unit
) {
    val clock = formatRestTime(remainingSeconds)
    val timerDescription = stringResource(R.string.active_workout_rest_timer_cd)
    val decreaseDescription = stringResource(R.string.active_workout_rest_subtract)
    val increaseDescription = stringResource(R.string.active_workout_rest_add)
    val skipLabel = stringResource(R.string.active_workout_rest_skip)
    val pillTextStyle = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold)
    val primary = MaterialTheme.colorScheme.primary
    // Rest-end tint behind the readout (REST_END_HIGHLIGHT_MS); instant with reduced motion.
    val highlightColor by animateColorAsState(
        targetValue = primary.copy(alpha = if (highlighted) 0.18f else 0f),
        animationSpec = if (rememberReduceMotion()) snap() else tween(GymMotion.FadeInMillis),
        label = "restEndHighlight"
    )
    Row(
        modifier = Modifier.semantics {
            isTraversalGroup = true
            contentDescription = timerDescription
            stateDescription = clock
        },
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        Text(
            text = clock,
            style = MaterialTheme.typography.labelLarge.copy(
                fontWeight = FontWeight.SemiBold
            ).tabularDigits(),
            color = primary,
            maxLines = 1,
            softWrap = false,
            modifier = Modifier
                .drawBehind {
                    if (highlightColor.alpha > 0f) {
                        val padX = 6.dp.toPx()
                        val padY = 3.dp.toPx()
                        drawRoundRect(
                            color = highlightColor,
                            topLeft = Offset(-padX, -padY),
                            size = Size(size.width + 2 * padX, size.height + 2 * padY),
                            cornerRadius = CornerRadius(size.height)
                        )
                    }
                }
                .clearAndSetSemantics {}
        )
        RestPillButton(enabled, decreaseDescription, { onAdjustRestTimer(-15) }) { tint ->
            Text("−15", style = pillTextStyle, color = tint, maxLines = 1, softWrap = false)
        }
        RestPillButton(enabled, increaseDescription, { onAdjustRestTimer(15) }) { tint ->
            Text("+15", style = pillTextStyle, color = tint, maxLines = 1, softWrap = false)
        }
        RestPillButton(enabled, skipLabel, onStopRestTimer) { tint ->
            Text(skipLabel, style = pillTextStyle, color = tint, maxLines = 1, softWrap = false)
        }
    }
}

/** A ~32dp hairline-outlined capsule inside a full 48dp tap target. */
@Composable
private fun RestPillButton(
    enabled: Boolean,
    description: String,
    onClick: () -> Unit,
    content: @Composable (tint: Color) -> Unit
) {
    val tint = MaterialTheme.colorScheme.primary.copy(alpha = if (enabled) 1f else 0.38f)
    val interactionSource = remember { MutableInteractionSource() }
    Box(
        modifier = Modifier
            .defaultMinSize(minWidth = GymSpacing.MinimumTouch, minHeight = GymSpacing.MinimumTouch)
            .pressScale(interactionSource)
            .clip(RoundedCornerShape(24.dp))
            .clickable(
                interactionSource = interactionSource,
                indication = LocalIndication.current,
                enabled = enabled,
                role = Role.Button,
                onClick = onClick
            )
            .semantics { contentDescription = description },
        contentAlignment = Alignment.Center
    ) {
        Box(
            modifier = Modifier
                .height(32.dp)
                .background(MaterialTheme.colorScheme.surface, CircleShape)
                .border(Dp.Hairline, MaterialTheme.colorScheme.outlineVariant, CircleShape)
                .padding(horizontal = 10.dp),
            contentAlignment = Alignment.Center
        ) {
            content(tint)
        }
    }
}

internal const val ACTIVE_WORKOUT_RECORDED_BANNER_TAG = "active_workout_recorded_banner"

/**
 * "Recorded: 40 kg × 10" with a trailing "Undo" (that exact set) and a dismiss button. The message
 * is a polite live region whose spoken text carries the fuller announcement (rest duration).
 */
@Composable
private fun RecordedConfirmationBanner(
    confirmation: RecordedConfirmation,
    undoEnabled: Boolean,
    onUndo: () -> Unit,
    onDismiss: () -> Unit,
    modifier: Modifier = Modifier
) {
    val dismissDescription = stringResource(R.string.action_dismiss)
    val primary = MaterialTheme.colorScheme.primary
    Surface(
        shape = GymControlShape,
        color = MaterialTheme.colorScheme.surface,
        modifier = modifier
            .fillMaxWidth()
            .testTag(ACTIVE_WORKOUT_RECORDED_BANNER_TAG)
    ) {
        Row(
            modifier = Modifier.padding(start = 12.dp, top = 2.dp, bottom = 2.dp, end = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Icon(
                imageVector = Icons.Default.CheckCircle,
                contentDescription = null,
                tint = primary
            )
            Text(
                text = confirmation.message,
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurface,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier
                    .weight(1f)
                    .semantics {
                        contentDescription = confirmation.announcement
                        liveRegion = LiveRegionMode.Polite
                    }
            )
            TextButton(onClick = onUndo, enabled = undoEnabled) {
                Text(
                    text = stringResource(R.string.voice_command_undo),
                    style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold)
                )
            }
            IconButton(onClick = onDismiss) {
                Icon(
                    imageVector = Icons.Default.Close,
                    contentDescription = dismissDescription,
                    tint = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
        }
    }
}

/**
 * Set header: label and plates, the "previous" value, then the trash. The value stays in the row only
 * when it fits there on one line; otherwise it takes a full-width line of its own, so it is never cut.
 */
@Composable
private fun SetHeaderLayout(
    leading: @Composable () -> Unit,
    previous: @Composable () -> Unit,
    trailing: @Composable () -> Unit
) {
    Layout(
        contents = listOf(leading, previous, trailing),
        modifier = Modifier.fillMaxWidth()
    ) { (leadingMeasurables, previousMeasurables, trailingMeasurables), constraints ->
        val width = constraints.maxWidth
        val loose = constraints.copy(minWidth = 0, minHeight = 0)
        val gap = 8.dp.roundToPx()
        val trash = trailingMeasurables.firstOrNull()?.measure(loose)
        val trashWidth = trash?.width ?: 0
        val label = leadingMeasurables.first().measure(
            loose.copy(maxWidth = (width - trashWidth - gap).coerceAtLeast(0))
        )
        // Extra gap so a mistap on the "previous" value cannot hit the destructive trash.
        val trashReserve = if (trash == null) 0 else trashWidth + gap * 2
        val inlineSpace = (width - label.width - gap - trashReserve).coerceAtLeast(0)
        val value = previousMeasurables.firstOrNull()
        val inline = value != null &&
            value.maxIntrinsicWidth(Constraints.Infinity) <= inlineSpace
        val placedValue = value?.measure(
            if (inline) loose.copy(maxWidth = inlineSpace) else loose.copy(minWidth = width)
        )
        val rowHeight = maxOf(
            label.height,
            trash?.height ?: 0,
            if (inline) placedValue?.height ?: 0 else 0
        )
        val height = rowHeight + if (inline) 0 else placedValue?.height ?: 0
        layout(width, height) {
            label.placeRelative(0, (rowHeight - label.height) / 2)
            trash?.placeRelative(width - trash.width, (rowHeight - trash.height) / 2)
            placedValue?.let { placeable ->
                if (inline) {
                    placeable.placeRelative(
                        width - trashReserve - placeable.width,
                        (rowHeight - placeable.height) / 2
                    )
                } else {
                    placeable.placeRelative(0, rowHeight)
                }
            }
        }
    }
}

/**
 * The current set: brand-tinted card with "Set N" + plate calculator + tappable "previous"
 * caption, one centered value line, two step capsules, then the mic + Log action row (or the
 * listening/typed voice states, see [rememberSetVoiceCommand]).
 */
@Composable
private fun CurrentSetCard(
    set: ActiveWorkoutSetUiState,
    operationInProgress: Boolean,
    validSetInput: Boolean,
    isRecording: Boolean,
    showsPlateCalculator: Boolean,
    isBodyweight: Boolean,
    restDurationSeconds: Int,
    isRestActive: Boolean,
    onWeightChanged: (String) -> Unit,
    onRepsChanged: (String) -> Unit,
    onRecord: () -> Unit,
    onRecorded: (weightText: String, repsText: String) -> Unit,
    onVoiceStarted: () -> Unit,
    onStopRestTimer: () -> Unit,
    onVoiceCommandFeedback: (String, String?, (() -> Unit)?) -> Unit,
    exerciseName: String = "",
    canDelete: Boolean = false,
    onDelete: () -> Unit = {}
) {
    var deleteMenuOpen by remember { mutableStateOf(false) }
    val deleteHaptics = rememberGymHaptics()
    val deleteLabel = stringResource(R.string.active_workout_delete_set)
    val deleteDescription = formattedStringResource(
        R.string.cd_delete_set_named,
        set.orderIndex + 1,
        exerciseName
    )
    val voice = rememberSetVoiceCommand(
        set = set,
        enabled = !operationInProgress,
        isRestActive = isRestActive,
        onWeightChanged = onWeightChanged,
        onRepsChanged = onRepsChanged,
        onRecord = onRecord,
        onRecorded = onRecorded,
        onVoiceStarted = onVoiceStarted,
        onStopRestTimer = onStopRestTimer,
        onFeedback = onVoiceCommandFeedback
    )
    val format = rememberDecimalFormat()
    val caption = previousCaption(set.previousWeight, set.previousReps, isBodyweight)
    val repeatWeight = set.repeatWeight
    val repeatReps = set.repeatReps
    val currentSetState = stringResource(R.string.active_workout_current_set_state)
    val editorsEnabled = !operationInProgress
    Box {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 4.dp)
            .background(
                MaterialTheme.colorScheme.primary.copy(alpha = 0.10f),
                RoundedCornerShape(16.dp)
            )
            // Long-press on an empty part of the card; its buttons and fields consume their own presses.
            .longPressRipple(enabled = canDelete) {
                deleteHaptics.perform(GymHapticEvent.LongPress)
                deleteMenuOpen = true
            }
            .padding(10.dp)
            .semantics {
                selected = true
                stateDescription = currentSetState
                if (canDelete) {
                    customActions = listOf(
                        CustomAccessibilityAction(deleteLabel) {
                            deleteMenuOpen = false
                            onDelete()
                            true
                        }
                    )
                }
            },
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        val hasPrevious = caption != null && repeatWeight != null && repeatReps != null
        val previousChip: @Composable () -> Unit = {
            if (caption != null && repeatWeight != null && repeatReps != null) {

                val captionText = if (caption.showsWeight) {
                    formattedStringResource(
                        R.string.active_workout_previous_caption,
                        format.format(caption.weight),
                        caption.reps
                    )
                } else {
                    formattedStringResource(R.string.active_workout_previous_caption_bodyweight, caption.reps)
                }
                val captionDescription = if (caption.showsWeight) {
                    formattedStringResource(
                        R.string.active_workout_previous_cd,
                        format.format(caption.weight),
                        caption.reps
                    )
                } else {
                    formattedPluralStringResource(
                        R.plurals.active_workout_previous_bodyweight_cd,
                        caption.reps,
                        caption.reps
                    )
                }
                val captionHint = stringResource(R.string.active_workout_previous_hint)
                Text(
                    text = captionText,
                    // One step below the "Set N" label, as on iPhone, so it fits beside the trash.
                    style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.SemiBold),
                    color = MaterialTheme.colorScheme.primary,
                    modifier = Modifier
                        .heightIn(min = GymSpacing.MinimumTouch)
                        .clickable(
                            enabled = editorsEnabled,
                            onClickLabel = captionHint,
                            role = Role.Button,
                            onClick = {
                                onWeightChanged(VoiceWorkoutDraftParser.formatWeight(repeatWeight))
                                onRepsChanged(repeatReps.toString())
                            }
                        )
                        .wrapContentHeight(Alignment.CenterVertically)
                        .clearAndSetSemantics { contentDescription = captionDescription }
                )
            }
        }
        SetHeaderLayout(
            leading = {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    Text(
                        text = formattedStringResource(R.string.label_set, set.orderIndex + 1),
                        style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold),
                        color = MaterialTheme.colorScheme.primary
                    )
                    if (showsPlateCalculator) {
                        PlateCalculatorButton(
                            weight = com.example.gymapp.util.parseWeightInputOrNull(set.weightInput)
                        )
                    }
                }
            },
            previous = { if (hasPrevious) previousChip() },
            trailing = {
                if (canDelete) {
                    // Visible delete; the long-press menu on the card stays as the secondary path.
                    IconButton(
                        onClick = onDelete,
                        enabled = editorsEnabled,
                        modifier = Modifier.size(48.dp)
                    ) {
                        Icon(
                            imageVector = GymIcons.Trash,
                            contentDescription = deleteDescription,
                            tint = MaterialTheme.colorScheme.error.copy(
                                alpha = if (editorsEnabled) 1f else 0.38f
                            )
                        )
                    }
                }
            }
        )
        if (voice.phase == VoicePhase.Listening) {
            VoiceListeningValueLine(transcript = voice.partial)
        } else {
            SetValueLine(
                number = set.orderIndex + 1,
                weightInput = set.weightInput,
                repsInput = set.repsInput,
                enabled = editorsEnabled,
                onWeightChanged = onWeightChanged,
                onRepsChanged = onRepsChanged
            )
            SetStepCapsules(
                weightInput = set.weightInput,
                repsInput = set.repsInput,
                allowedWeights = set.allowedWeights,
                enabled = editorsEnabled,
                format = format,
                onWeightChanged = onWeightChanged,
                onRepsChanged = onRepsChanged
            )
        }
        when (voice.phase) {
            VoicePhase.Typed -> VoiceTypedActionRow(voice)
            VoicePhase.Listening -> VoiceListeningActionRow(voice)
            else -> Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                VoiceMicButton(
                    enabled = editorsEnabled,
                    onClick = {
                        FocusedNumberField.commit()
                        voice.onMic()
                    }
                )
                SetLogButton(
                    enabled = validSetInput && !operationInProgress,
                    isRecording = isRecording,
                    restDurationSeconds = restDurationSeconds,
                    onClick = {
                        val weight = FocusedNumberField.effective(set.weightInput)
                        val reps = FocusedNumberField.effective(set.repsInput)
                        FocusedNumberField.commit()
                        onRecord()
                        onRecorded(weight, reps)
                    },
                    modifier = Modifier.weight(1f)
                )
            }
        }
    }
    DropdownMenu(expanded = deleteMenuOpen && canDelete, onDismissRequest = { deleteMenuOpen = false }) {
        DropdownMenuItem(
            text = { Text(deleteLabel, color = MaterialTheme.colorScheme.error) },
            onClick = {
                deleteMenuOpen = false
                onDelete()
            }
        )
    }
    }
}

/** "Log" plus, when a rest applies, a lighter " · 3:00"; always one line. */
@Composable
private fun SetLogButton(
    enabled: Boolean,
    isRecording: Boolean,
    restDurationSeconds: Int,
    onClick: () -> Unit,
    modifier: Modifier
) {
    val label = stringResource(R.string.action_log_set)
    val rest = restClockLabel(restDurationSeconds)
    val description = if (rest != null) {
        formattedStringResource(R.string.action_log_set_and_rest, rest)
    } else {
        label
    }
    // The suffix keeps the button's own content color (white on the solid primary fill, >= 4.5:1 in
    // both appearances) and is set apart by its lighter weight and size, not by transparency.
    val suffixStyle = SpanStyle(
        fontSize = MaterialTheme.typography.bodyMedium.fontSize,
        fontWeight = FontWeight.Normal
    )
    val interactionSource = remember { MutableInteractionSource() }
    Button(
        onClick = onClick,
        enabled = enabled,
        modifier = modifier.heightIn(min = GymSpacing.MinimumTouch).pressScale(interactionSource),
        interactionSource = interactionSource
    ) {
        if (isRecording) {
            CircularProgressIndicator(
                modifier = Modifier.padding(end = 8.dp).size(18.dp),
                strokeWidth = 2.dp,
                color = LocalContentColor.current
            )
        }
        Text(
            text = buildAnnotatedString {
                append(label)
                if (rest != null) withStyle(suffixStyle) { append(" · $rest") }
            },
            style = MaterialTheme.typography.titleMedium,
            maxLines = 1,
            overflow = TextOverflow.Clip,
            modifier = Modifier.clearAndSetSemantics { contentDescription = description }
        )
    }
}

/** Compact "Блины" capsule in the current set's header, like iOS; opens the per-side plates. */
@Composable
private fun PlateCalculatorButton(weight: Double?) {
    var showsPlates by remember { mutableStateOf(false) }
    val locale = LocalConfiguration.current.locales[0]
    val numberFormat = remember(locale) {
        NumberFormat.getNumberInstance(locale).apply { maximumFractionDigits = 2 }
    }
    val description = stringResource(R.string.plate_calculator_content_description)
    Box {
        Surface(
            onClick = { showsPlates = true },
            enabled = weight != null,
            shape = RoundedCornerShape(percent = 50),
            color = MaterialTheme.colorScheme.primary.copy(alpha = 0.12f),
            contentColor = MaterialTheme.colorScheme.primary,
            modifier = Modifier.semantics { contentDescription = description }
        ) {
            Text(
                text = stringResource(R.string.plate_calculator_button),
                style = MaterialTheme.typography.labelMedium,
                maxLines = 1,
                modifier = Modifier.padding(horizontal = 10.dp, vertical = 4.dp)
            )
        }
        DropdownMenu(expanded = showsPlates && weight != null, onDismissRequest = { showsPlates = false }) {
            if (weight != null) {
                Column(
                    modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    Text(
                        text = formattedStringResource(R.string.plate_calculator_total, numberFormat.format(weight)),
                        style = MaterialTheme.typography.titleSmall
                    )
                    plateSummaryLines(PlateCalculator.load(weight)) { value -> numberFormat.format(value) }
                        .forEach { line -> Text(text = line, style = MaterialTheme.typography.bodyMedium) }
                    WarmupRampSection(weight = weight, format = { value -> numberFormat.format(value) })
                }
            }
        }
    }
}

/** Read-only "Warm-up" list under the plates: weight × reps and the plates per side for each step. */
@Composable
private fun WarmupRampSection(weight: Double, format: (Double) -> String) {
    val steps = remember(weight) { PlateCalculator.warmup(weight) }
    if (steps.isEmpty()) return
    Column(
        modifier = Modifier.padding(top = 8.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        Text(
            text = stringResource(R.string.plate_calculator_warmup),
            style = MaterialTheme.typography.titleSmall
        )
        steps.forEach { step ->
            Column {
                Text(
                    text = formattedStringResource(
                        R.string.active_workout_set_summary,
                        format(step.weight),
                        step.reps.toString()
                    ),
                    style = MaterialTheme.typography.bodyMedium
                )
                // The bar step reads "Bar only (20 kg)"; loaded steps read "Per side: 25 + 5".
                plateSummaryLines(step.load.takeIf { it.platesPerSide.isNotEmpty() } ?: PlateCalculator.load(step.weight), format)
                    .forEach { line ->
                        Text(
                            text = line,
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                    }
            }
        }
    }
}

@Composable
private fun plateSummaryLines(load: PlateLoad, format: (Double) -> String): List<String> {
    val bar = format(PlateCalculator.BAR_WEIGHT)
    return when (load.status) {
        PlateLoad.Status.BelowBar -> listOf(formattedStringResource(R.string.plate_calculator_below_bar, bar))
        PlateLoad.Status.BarOnly -> listOf(formattedStringResource(R.string.plate_calculator_bar_only, bar))
        PlateLoad.Status.Loaded -> buildList {
            if (load.platesPerSide.isNotEmpty()) {
                add(
                    formattedStringResource(
                        R.string.plate_calculator_per_side,
                        load.platesPerSide.joinToString(separator = " + ", transform = format)
                    )
                )
            }
            if (load.remainderPerSide > 0.0) {
                add(formattedStringResource(R.string.plate_calculator_remainder, format(load.remainderPerSide)))
            }
        }
    }
}

/** "Саша: 85 × 8 · 3 дня назад"; a bodyweight result reads "Саша: 12 повторений · вчера". */
@Composable
private fun friendGhostLine(ghost: FriendGhost): String {
    val locale = LocalConfiguration.current.locales[0]
    val numberFormat = remember(locale) {
        NumberFormat.getNumberInstance(locale).apply { maximumFractionDigits = 2 }
    }
    val result = if (ghost.weightKg > 0.0) {
        formattedStringResource(R.string.friend_ghost_weight_reps, numberFormat.format(ghost.weightKg), ghost.reps)
    } else {
        formattedPluralStringResource(R.plurals.friend_ghost_reps, ghost.reps, ghost.reps)
    }
    val days = FriendGhosts.daysAgo(ghost.workoutDay, java.time.LocalDate.now())
    val day = when (days) {
        0 -> stringResource(R.string.friend_ghost_today)
        1 -> stringResource(R.string.friend_ghost_yesterday)
        else -> formattedPluralStringResource(R.plurals.friend_ghost_days_ago, days, days)
    }
    return formattedStringResource(R.string.friend_ghost_line, ghost.friendName, result, day)
}

internal fun formatRestTime(totalSeconds: Int): String = String.format(
    Locale.getDefault(),
    "%d:%02d",
    totalSeconds.coerceAtLeast(0) / 60,
    totalSeconds.coerceAtLeast(0) % 60
)

private enum class VoicePhase { Idle, Requesting, Listening, Typed }

/** Phase + text for one current set's voice row; the lambdas are refreshed on every recomposition. */
@Stable
private class SetVoiceCommand {
    var phase by mutableStateOf(VoicePhase.Idle)
    var partial by mutableStateOf("")
    var typed by mutableStateOf("")
    var onMic: () -> Unit = {}
    var onStop: () -> Unit = {}
    var onTypeInstead: () -> Unit = {}
    var onCancel: () -> Unit = {}
    var onSubmit: () -> Unit = {}
}

/**
 * In-workout voice command state machine for the current set (shared/voice-workout-command-v1.json):
 * Idle -> (Requesting) -> Listening, or Idle/Listening -> Typed. On-device recognition only
 * (reuses [OnDeviceVoiceTranscriber], the wrapper [VoiceWorkoutDraftSheet] uses); when it is
 * unavailable or the microphone permission is denied the row goes straight to typed entry, never
 * to a cloud recognizer. Recognized commands are routed through exactly the same
 * [onRecord]/[onUndo]/[onStopRestTimer] actions the visible buttons use, so live-room freeze and
 * commit locks apply identically. No audio or transcript is persisted or logged. State is keyed
 * to the set id, so it resets (and recognition stops) when another set becomes current.
 */
@Composable
private fun rememberSetVoiceCommand(
    set: ActiveWorkoutSetUiState,
    enabled: Boolean,
    isRestActive: Boolean,
    onWeightChanged: (String) -> Unit,
    onRepsChanged: (String) -> Unit,
    onRecord: () -> Unit,
    onRecorded: (weightText: String, repsText: String) -> Unit,
    onVoiceStarted: () -> Unit,
    onStopRestTimer: () -> Unit,
    onFeedback: (message: String, actionLabel: String?, onAction: (() -> Unit)?) -> Unit
): SetVoiceCommand {
    val context = LocalContext.current
    val languageTag = currentAppLanguageTag()
    val ui = remember(set.id) { SetVoiceCommand() }
    val unavailable = remember { voiceTranscriptionAvailability(context) }

    fun handleHeard(heard: String) {
        if (heard.isBlank()) {
            onFeedback(context.getString(R.string.voice_command_no_speech), null, null)
            return
        }
        when (val command = VoiceWorkoutCommandParser.parse(heard, languageTag)) {
            is VoiceWorkoutCommand.LogSet -> {
                if (!enabled) {
                    onFeedback(context.getString(R.string.voice_command_busy), null, null)
                    return
                }
                val weightText = command.weightKg?.let(VoiceWorkoutDraftParser::formatWeight) ?: set.weightInput
                val repsText = command.reps?.toString() ?: set.repsInput
                val parsed = parseActiveWorkoutSetInput(weightText, repsText)
                if (parsed == null) {
                    onFeedback(context.getString(R.string.voice_command_missing_values), null, null)
                    return
                }
                onWeightChanged(weightText)
                onRepsChanged(repsText)
                onRecord()
                onRecorded(weightText.ifBlank { "0" }, repsText.ifBlank { "0" })
            }
            VoiceWorkoutCommand.RepeatPrevious -> {
                val weight = set.repeatWeight
                val reps = set.repeatReps
                if (weight == null || reps == null) {
                    onFeedback(context.getString(R.string.voice_command_no_previous_set), null, null)
                    return
                }
                if (!enabled) {
                    onFeedback(context.getString(R.string.voice_command_busy), null, null)
                    return
                }
                // Same text the "previous" caption fills in, so no "60.0".
                val weightText = VoiceWorkoutDraftParser.formatWeight(weight)
                val repsText = reps.toString()
                onWeightChanged(weightText)
                onRepsChanged(repsText)
                onRecord()
                onRecorded(weightText.ifBlank { "0" }, repsText)
            }
            VoiceWorkoutCommand.SkipRest -> {
                if (!isRestActive) {
                    onFeedback(context.getString(R.string.voice_command_not_resting), null, null)
                    return
                }
                onStopRestTimer()
            }
            is VoiceWorkoutCommand.Unknown -> {
                // Shows what was heard and records nothing.
                onFeedback(context.safeGetString(R.string.voice_command_unknown, command.transcript), null, null)
            }
        }
    }

    val handler by rememberUpdatedState<(String) -> Unit>({ heard -> handleHeard(heard) })
    val feedback by rememberUpdatedState(onFeedback)

    val transcriber = remember(set.id) {
        OnDeviceVoiceTranscriber(
            context = context.applicationContext,
            onPartial = { ui.partial = it },
            onFinished = { error ->
                if (ui.phase == VoicePhase.Listening) {
                    val heard = ui.partial
                    ui.partial = ""
                    when (error) {
                        VoiceTranscriptionError.LanguageDownloading -> {
                            // Stay on the mic so another tap listens once the pack is installed.
                            ui.phase = VoicePhase.Idle
                            feedback(voiceErrorMessage(context, error, languageTag), null, null)
                        }
                        VoiceTranscriptionError.Unavailable,
                        VoiceTranscriptionError.UnsupportedLanguage,
                        VoiceTranscriptionError.PermissionDenied,
                        VoiceTranscriptionError.AudioFailure -> {
                            ui.typed = ""
                            ui.phase = VoicePhase.Typed
                            val settingsAction: (() -> Unit)? =
                                if (error == VoiceTranscriptionError.UnsupportedLanguage) {
                                    { openVoiceInputSettings(context) }
                                } else {
                                    null
                                }
                            feedback(
                                voiceErrorMessage(context, error, languageTag),
                                if (settingsAction != null) context.getString(R.string.voice_workout_open_settings) else null,
                                settingsAction
                            )
                        }
                        else -> {
                            ui.phase = VoicePhase.Idle
                            handler(if (error == null) heard else "")
                        }
                    }
                }
            }
        )
    }
    DisposableEffect(transcriber) { onDispose { transcriber.stop() } }

    // Leaving the foreground cancels an in-progress recognition without acting on it, like the
    // iPhone client cancelling when the scene goes inactive.
    val lifecycleOwner = LocalLifecycleOwner.current
    DisposableEffect(lifecycleOwner, transcriber, ui) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_STOP && ui.phase == VoicePhase.Listening) {
                transcriber.stop()
                ui.partial = ""
                ui.phase = VoicePhase.Idle
            }
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose { lifecycleOwner.lifecycle.removeObserver(observer) }
    }

    // Tapping stop (or hitting the auto-stop cap) processes whatever partial transcript was heard
    // so far: SpeechRecognizer.cancel() (used by transcriber.stop()) never delivers onResults, so
    // this is the only path that acts on it in those cases.
    fun stopAndProcess() {
        val heard = ui.partial
        transcriber.stop()
        ui.partial = ""
        ui.phase = VoicePhase.Idle
        handler(heard)
    }
    LaunchedEffect(ui, ui.phase) {
        if (ui.phase == VoicePhase.Listening) {
            delay(VoiceWorkoutDraftParser.AUTO_STOP_SECONDS * 1_000L)
            if (ui.phase == VoicePhase.Listening) stopAndProcess()
        }
    }

    fun beginListening() {
        ui.partial = ""
        ui.phase = VoicePhase.Listening
        transcriber.start(languageTag)
    }
    val permissionLauncher = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        if (ui.phase == VoicePhase.Requesting) {
            if (granted) {
                beginListening()
            } else {
                ui.typed = ""
                ui.phase = VoicePhase.Typed
            }
        }
    }

    ui.onMic = {
        when {
            // Tapping again while the permission prompt is pending cancels the attempt.
            ui.phase == VoicePhase.Requesting -> ui.phase = VoicePhase.Idle
            !enabled -> Unit
            unavailable != null -> {
                onVoiceStarted()
                ui.typed = ""
                ui.phase = VoicePhase.Typed
            }
            ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO) ==
                PackageManager.PERMISSION_GRANTED -> {
                onVoiceStarted()
                beginListening()
            }
            else -> {
                onVoiceStarted()
                ui.phase = VoicePhase.Requesting
                permissionLauncher.launch(Manifest.permission.RECORD_AUDIO)
            }
        }
    }
    ui.onStop = { stopAndProcess() }
    ui.onTypeInstead = {
        transcriber.stop()
        ui.partial = ""
        ui.typed = ""
        ui.phase = VoicePhase.Typed
    }
    ui.onCancel = {
        transcriber.stop()
        ui.partial = ""
        ui.typed = ""
        ui.phase = VoicePhase.Idle
    }
    ui.onSubmit = {
        val text = ui.typed.trim()
        ui.typed = ""
        ui.phase = VoicePhase.Idle
        if (text.isNotEmpty()) handler(text)
    }
    return ui
}

private val VoiceButtonShape = RoundedCornerShape(12.dp)

@Composable
private fun VoiceMicButton(enabled: Boolean, onClick: () -> Unit) {
    val description = stringResource(R.string.voice_command_mic_description)
    val hint = stringResource(R.string.voice_command_mic_hint)
    Box(
        modifier = Modifier
            .size(48.dp)
            .background(MaterialTheme.colorScheme.surface, VoiceButtonShape)
            .clip(VoiceButtonShape)
            .clickable(enabled = enabled, onClickLabel = hint, role = Role.Button, onClick = onClick)
            .semantics { contentDescription = description },
        contentAlignment = Alignment.Center
    ) {
        Icon(
            imageVector = Icons.Default.Mic,
            contentDescription = null,
            tint = MaterialTheme.colorScheme.primary.copy(alpha = if (enabled) 1f else 0.38f)
        )
    }
}

/** Listening value line: live partial transcript (large, quoted) plus the phrase hint. */
@Composable
private fun VoiceListeningValueLine(transcript: String) {
    Column(
        modifier = Modifier.fillMaxWidth(),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        Text(
            text = if (transcript.isBlank()) {
                stringResource(R.string.voice_command_listening)
            } else {
                "«$transcript»"
            },
            style = MaterialTheme.typography.titleLarge.copy(fontWeight = FontWeight.SemiBold),
            color = MaterialTheme.colorScheme.onSurface,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
            textAlign = TextAlign.Center,
            modifier = Modifier
                .fillMaxWidth()
                .semantics { liveRegion = LiveRegionMode.Polite }
        )
        Text(
            text = stringResource(R.string.voice_command_hint),
            style = MaterialTheme.typography.labelMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            textAlign = TextAlign.Center,
            modifier = Modifier.fillMaxWidth()
        )
    }
}

/** Filled stop button + capsule ("Listening…" with a trailing "Type instead" escape hatch). */
@Composable
private fun VoiceListeningActionRow(voice: SetVoiceCommand) {
    val stopDescription = stringResource(R.string.voice_command_stop_description)
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Box(
            modifier = Modifier
                .size(48.dp)
                .background(MaterialTheme.colorScheme.primary, VoiceButtonShape)
                .clip(VoiceButtonShape)
                .clickable(role = Role.Button, onClick = voice.onStop)
                .semantics { contentDescription = stopDescription },
            contentAlignment = Alignment.Center
        ) {
            Icon(
                imageVector = Icons.Default.Stop,
                contentDescription = null,
                tint = Color.White
            )
        }
        Row(
            modifier = Modifier
                .weight(1f)
                .heightIn(min = 48.dp)
                .background(MaterialTheme.colorScheme.surface, CircleShape)
                .padding(horizontal = 14.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Icon(
                imageVector = Icons.Default.GraphicEq,
                contentDescription = null,
                tint = MaterialTheme.colorScheme.primary
            )
            Text(
                text = stringResource(R.string.voice_command_listening),
                style = MaterialTheme.typography.titleSmall,
                color = MaterialTheme.colorScheme.onSurface,
                maxLines = 1
            )
            Spacer(modifier = Modifier.weight(1f))
            Text(
                text = stringResource(R.string.voice_command_type_instead),
                style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.SemiBold),
                color = MaterialTheme.colorScheme.primary,
                maxLines = 1,
                modifier = Modifier
                    .heightIn(min = GymSpacing.MinimumTouch)
                    .clickable(role = Role.Button, onClick = voice.onTypeInstead)
                    .wrapContentHeight(Alignment.CenterVertically)
            )
        }
    }
}

/** Cancel button + text field with a 36dp send control inside its trailing edge. */
@Composable
private fun VoiceTypedActionRow(voice: SetVoiceCommand) {
    val cancelDescription = stringResource(R.string.action_cancel)
    val fieldLabel = stringResource(R.string.voice_command_typed_label)
    val sendDescription = stringResource(R.string.voice_command_send_description)
    val isEmpty = voice.typed.isBlank()
    val focusRequester = remember { FocusRequester() }
    LaunchedEffect(Unit) { runCatching { focusRequester.requestFocus() } }
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Box(
            modifier = Modifier
                .size(48.dp)
                .background(MaterialTheme.colorScheme.surface, VoiceButtonShape)
                .clip(VoiceButtonShape)
                .clickable(role = Role.Button, onClick = voice.onCancel)
                .semantics { contentDescription = cancelDescription },
            contentAlignment = Alignment.Center
        ) {
            Icon(
                imageVector = Icons.Default.Close,
                contentDescription = null,
                tint = MaterialTheme.colorScheme.onSurfaceVariant
            )
        }
        Box(
            modifier = Modifier
                .weight(1f)
                .heightIn(min = 48.dp)
                .background(MaterialTheme.colorScheme.surface, VoiceButtonShape),
            contentAlignment = Alignment.CenterStart
        ) {
            BasicTextField(
                value = voice.typed,
                onValueChange = { voice.typed = it },
                singleLine = true,
                textStyle = MaterialTheme.typography.bodyLarge.copy(color = MaterialTheme.colorScheme.onSurface),
                cursorBrush = SolidColor(MaterialTheme.colorScheme.primary),
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Send),
                keyboardActions = KeyboardActions(onSend = { voice.onSubmit() }),
                modifier = Modifier
                    .fillMaxWidth()
                    .focusRequester(focusRequester)
                    .padding(start = 14.dp, end = 48.dp)
                    .semantics { contentDescription = fieldLabel },
                decorationBox = { innerTextField ->
                    Box(contentAlignment = Alignment.CenterStart) {
                        if (voice.typed.isEmpty()) {
                            Text(
                                text = stringResource(R.string.voice_command_typed_placeholder),
                                style = MaterialTheme.typography.bodyLarge,
                                color = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.6f)
                            )
                        }
                        innerTextField()
                    }
                }
            )
            // A 36dp key inside a full 48dp touch target.
            Box(
                modifier = Modifier
                    .align(Alignment.CenterEnd)
                    .size(GymSpacing.MinimumTouch)
                    .clip(RoundedCornerShape(12.dp))
                    .clickable(enabled = !isEmpty, role = Role.Button, onClick = voice.onSubmit)
                    .semantics { contentDescription = sendDescription },
                contentAlignment = Alignment.Center
            ) {
                Box(
                    modifier = Modifier
                        .size(36.dp)
                        .background(
                            MaterialTheme.colorScheme.primary.copy(alpha = if (isEmpty) 0.4f else 1f),
                            RoundedCornerShape(10.dp)
                        ),
                    contentAlignment = Alignment.Center
                ) {
                    Icon(
                        imageVector = Icons.Default.ArrowUpward,
                        contentDescription = null,
                        tint = Color.White,
                        modifier = Modifier.size(18.dp)
                    )
                }
            }
        }
    }
}

internal fun formatActiveWorkoutTime(
    totalSeconds: Long,
    locale: Locale = Locale.getDefault()
): String {
    val bounded = totalSeconds.coerceAtLeast(0L)
    val hours = bounded / 3_600L
    val minutes = (bounded % 3_600L) / 60L
    val seconds = bounded % 60L
    return if (hours > 0L) {
        String.format(locale, "%d:%02d:%02d", hours, minutes, seconds)
    } else {
        String.format(locale, "%02d:%02d", minutes, seconds)
    }
}

internal fun formatActiveWorkoutStartedAt(
    timestamp: Long,
    locale: Locale = Locale.getDefault(),
    zoneId: ZoneId = ZoneId.systemDefault(),
    is24Hour: Boolean = true
): String = TimeOfDayFormat.formatTime(timestamp, locale, is24Hour, zoneId)

/** The tappable note row under the hero: "Add note" without a note, label + 2-line preview + chevron with one. */
@Composable
private fun ActiveWorkoutNoteRow(note: String?, onClick: () -> Unit) {
    val colors = MaterialTheme.colorScheme
    val addLabel = stringResource(R.string.active_workout_note_add)
    val noteLabel = stringResource(R.string.label_note)
    val spoken = if (note == null) addLabel else "$noteLabel: $note"
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(colors.surfaceVariant.copy(alpha = if (note == null) 0.5f else 0.8f))
            .clickable(role = Role.Button, onClick = onClick)
            .semantics { contentDescription = spoken }
            .heightIn(min = 48.dp)
            .padding(horizontal = 16.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        if (note == null) {
            Icon(
                imageVector = Icons.Default.Edit,
                contentDescription = null,
                tint = colors.onSurfaceVariant,
                modifier = Modifier.size(20.dp)
            )
            Text(
                text = addLabel,
                style = MaterialTheme.typography.bodyLarge,
                color = colors.onSurfaceVariant,
                modifier = Modifier.weight(1f)
            )
        } else {
            Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(
                    text = noteLabel,
                    style = MaterialTheme.typography.labelLarge,
                    color = colors.primary
                )
                Text(
                    text = note,
                    style = MaterialTheme.typography.bodyMedium,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis
                )
            }
            Icon(
                imageVector = Icons.Default.ChevronRight,
                contentDescription = null,
                tint = colors.onSurfaceVariant,
                modifier = Modifier.size(20.dp)
            )
        }
    }
}

/**
 * Bottom-sheet editor for the running workout's note. Explicit Save only; Cancel discards silently,
 * and while the text differs from the stored note swiping down or tapping outside does not dismiss.
 * The field cuts input beyond [WorkoutDataLimits.MAX_NOTE_LENGTH] code points.
 */
@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
private fun ActiveWorkoutNoteEditor(
    storedNote: String?,
    /** Saves the text; the callback gets null when it was saved, otherwise the error message resource. */
    onSave: (String, (Int?) -> Unit) -> Unit,
    onDismiss: () -> Unit
) {
    var draft by rememberSaveable { mutableStateOf(storedNote.orEmpty()) }
    /** The refusal from the last Save (stale, shared workout, storage); cleared when the text changes. */
    var saveError by rememberSaveable { mutableStateOf<Int?>(null) }
    var saving by remember { mutableStateOf(false) }
    val dirty = draft != storedNote.orEmpty()
    val failure = WorkoutDataLimits.noteFailure(draft)
    val valid = failure == null
    val errorText = when {
        failure == WorkoutDataLimits.NoteFailure.TOO_LONG -> R.string.active_workout_note_too_long
        failure == WorkoutDataLimits.NoteFailure.CONTROL_CHARACTER -> R.string.active_workout_note_unsupported_character
        else -> saveError
    }
    val sheetState = rememberDiscardGuardedSheetState(hasUnsavedChanges = dirty, onHideBlocked = {})
    GymModalBottomSheet(onDismissRequest = onDismiss, sheetState = sheetState) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(start = 16.dp, top = 4.dp, end = 16.dp, bottom = 28.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            OutlinedTextField(
                value = draft,
                onValueChange = { next ->
                    saveError = null
                    draft = if (next.codePointCount(0, next.length) > WorkoutDataLimits.MAX_NOTE_LENGTH) {
                        next.substring(0, next.offsetByCodePoints(0, WorkoutDataLimits.MAX_NOTE_LENGTH))
                    } else {
                        next
                    }
                },
                modifier = Modifier.fillMaxWidth(),
                label = { Text(stringResource(R.string.label_note)) },
                placeholder = { Text(stringResource(R.string.hint_note)) },
                minLines = 3,
                maxLines = 8,
                isError = errorText != null,
                supportingText = {
                    if (errorText != null) {
                        Text(stringResource(errorText))
                    } else {
                        Text("${draft.codePointCount(0, draft.length)} / ${WorkoutDataLimits.MAX_NOTE_LENGTH}")
                    }
                }
            )
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                TintedButton(onClick = onDismiss, modifier = Modifier.weight(1f)) {
                    Text(stringResource(R.string.action_cancel))
                }
                Button(
                    onClick = {
                        saving = true
                        saveError = null
                        onSave(draft) { error ->
                            saving = false
                            saveError = error
                        }
                    },
                    enabled = valid && !saving,
                    modifier = Modifier.weight(1f)
                ) {
                    Text(stringResource(R.string.action_save))
                }
            }
        }
    }
}
