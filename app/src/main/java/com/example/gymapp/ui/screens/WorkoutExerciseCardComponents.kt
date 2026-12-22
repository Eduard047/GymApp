package com.example.gymapp.ui.screens

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.snap
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.LocalIndication
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.waitForUpOrCancellation
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.ArrowDownward
import androidx.compose.material.icons.filled.ArrowUpward
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.EmojiEvents
import androidx.compose.material.icons.filled.ExpandLess
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.Remove
import androidx.compose.material.icons.filled.Star
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.unit.IntSize
import com.example.gymapp.ui.components.GymAlertDialog
import com.example.gymapp.ui.components.GymAlertDialogButton
import com.example.gymapp.ui.components.GymAlertDialogButtonRole
import kotlinx.coroutines.FlowPreview
import kotlinx.coroutines.flow.debounce
import kotlinx.coroutines.flow.distinctUntilChanged
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.input.TextFieldValue
import android.os.SystemClock
import com.example.gymapp.util.NormalizedWeightEdit
import com.example.gymapp.util.NumberFieldFocus
import com.example.gymapp.util.normalizeRepsEdit
import com.example.gymapp.util.normalizeWeightEdit
import com.example.gymapp.util.resolveRepsFieldCommit
import com.example.gymapp.util.resolveWeightFieldCommit
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.OffsetMapping
import androidx.compose.ui.text.input.TransformedText
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.example.gymapp.R
import com.example.gymapp.data.repository.WorkoutDataLimits
import com.example.gymapp.data.repository.VoiceWorkoutDraftParser
import androidx.compose.ui.graphics.Color
import com.example.gymapp.ui.components.brandFillColor
import com.example.gymapp.ui.components.AppPanel
import com.example.gymapp.ui.components.ExerciseMediaPreview
import com.example.gymapp.ui.components.GymMotion
import com.example.gymapp.ui.components.StepperHoldRepeat
import com.example.gymapp.ui.components.gymExpandVertically
import com.example.gymapp.ui.components.gymShrinkVertically
import com.example.gymapp.ui.components.rememberReduceMotion
import com.example.gymapp.ui.components.longPressRipple
import com.example.gymapp.ui.components.pressScale
import com.example.gymapp.ui.components.GymHapticEvent
import com.example.gymapp.ui.components.rememberGymHaptics
import com.example.gymapp.ui.components.tabularDigits
import com.example.gymapp.ui.components.GymIcons
import com.example.gymapp.ui.components.Trash
import com.example.gymapp.ui.theme.GymSpacing
import com.example.gymapp.ui.theme.GymCapsuleShape
import com.example.gymapp.util.keepShortWordsWithNext
import java.text.DecimalFormatSymbols
import java.text.NumberFormat
import kotlin.math.roundToLong
import com.example.gymapp.util.formattedStringResource
import com.example.gymapp.util.formattedPluralStringResource

/*
 * Stateless building blocks of an exercise card, shared by the active-workout screen and the saved
 * workout screen so both read and edit with the same look: card shell and header, set rows (editable
 * and recorded), the inline set editor pieces, the tinted footer button and the remove-exercise menu
 * and dialog. They hold no screen state of their own beyond transient menu visibility.
 */

internal val PlainSetRowPadding = 10.dp

/**
 * The panel every exercise card sits in: 16dp padding, 12dp between header, body and footer.
 * [highlighted] uses the primary-tinted panel (the plan editor's cards).
 */
@Composable
internal fun WorkoutExerciseCardShell(
    modifier: Modifier = Modifier,
    highlighted: Boolean = false,
    content: @Composable ColumnScope.() -> Unit
) {
    AppPanel(modifier = modifier.fillMaxWidth(), highlighted = highlighted) {
        Column(
            modifier = Modifier.padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
            content = content
        )
    }
}

/**
 * Exercise thumbnail at the size the card header uses: 76x64dp, or with [compact] a 48dp square
 * (10dp corners, small play badge) so the title keeps the width.
 */
@Composable
internal fun WorkoutExerciseMedia(
    exerciseId: Long,
    exerciseName: String,
    ownerKey: String,
    editable: Boolean = false,
    compact: Boolean = false
) {
    ExerciseMediaPreview(
        exerciseId = exerciseId,
        exerciseName = exerciseName,
        ownerKey = ownerKey,
        width = if (compact) 48.dp else 76.dp,
        height = if (compact) 48.dp else 64.dp,
        editable = editable,
        playBadgeSize = if (compact) 18.dp else 28.dp,
        cornerRadius = if (compact) 10.dp else 13.dp
    )
}

/**
 * Card header: optional [leading] slot (the drag handle) and [media], a title block (title plus the [subtitle] lines) and an optional
 * [menu] slot (the overflow button) at the end. With an [onToggleExpanded] the title block is
 * tappable and shows an expand/collapse chevron; with null (the plan editor's cards) it is a plain,
 * non-collapsible title block without a chevron.
 */
@Composable
internal fun WorkoutExerciseCardHeader(
    title: String,
    onToggleExpanded: (() -> Unit)?,
    modifier: Modifier = Modifier,
    expanded: Boolean = true,
    stateText: String? = null,
    leading: (@Composable () -> Unit)? = null,
    media: (@Composable () -> Unit)? = null,
    menu: (@Composable () -> Unit)? = null,
    accessibilityActions: List<CustomAccessibilityAction> = emptyList(),
    /** Read together with [title] by a screen reader (the exercise's cue line). */
    descriptionExtra: String? = null,
    /**
     * Compact layout (active workout): title is 17sp semibold, up to two lines with an ellipsis, with
     * Russian short words bound to the next word; no collapse chevron (the title block still toggles).
     */
    compact: Boolean = false,
    subtitle: @Composable ColumnScope.() -> Unit
) {
    val toggleLabel = stringResource(
        if (expanded) R.string.cd_collapse_exercise else R.string.cd_expand_exercise
    )
    // At large font scales the drag handle, thumbnail and overflow menu leave the title a sliver
    // (it broke mid-word), so the title block moves to its own full-width line under them.
    val stackTitle = !compact && LocalDensity.current.fontScale >= 1.3f &&
        (leading != null || media != null || menu != null)
    val displayTitle = if (compact) keepShortWordsWithNext(title) else title
    val titleBlock: @Composable (Modifier) -> Unit = { titleModifier ->
        Row(
            modifier = titleModifier
                .heightIn(min = 48.dp)
                .then(
                    if (onToggleExpanded != null) {
                        Modifier
                            .clickable(
                                onClickLabel = toggleLabel,
                                role = Role.Button,
                                onClick = onToggleExpanded
                            )
                            .semantics {
                                contentDescription = if (descriptionExtra == null) title else "$title. $descriptionExtra"
                                if (stateText != null) stateDescription = stateText
                                if (accessibilityActions.isNotEmpty()) {
                                    this.customActions = accessibilityActions
                                }
                            }
                    } else {
                        Modifier.semantics(mergeDescendants = true) {
                            if (accessibilityActions.isNotEmpty()) {
                                this.customActions = accessibilityActions
                            }
                        }
                    }
                ),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Column(
                modifier = Modifier.weight(1f),
                verticalArrangement = Arrangement.spacedBy(3.dp)
            ) {
                Text(
                    text = displayTitle,
                    style = if (compact) {
                        MaterialTheme.typography.titleMedium.copy(fontSize = 17.sp, fontWeight = FontWeight.SemiBold)
                    } else {
                        MaterialTheme.typography.titleMedium
                    },
                    color = MaterialTheme.colorScheme.onSurface,
                    maxLines = if (onToggleExpanded == null || compact) 2 else Int.MAX_VALUE,
                    overflow = TextOverflow.Ellipsis
                )
                subtitle()
            }
            if (onToggleExpanded != null && !compact) {
                Icon(
                    imageVector = if (expanded) Icons.Default.ExpandLess else Icons.Default.ExpandMore,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
        }
    }
    if (stackTitle) {
        Column(
            modifier = modifier.fillMaxWidth(),
            verticalArrangement = Arrangement.spacedBy(4.dp)
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                leading?.invoke()
                media?.invoke()
                androidx.compose.foundation.layout.Spacer(Modifier.weight(1f))
                menu?.invoke()
            }
            titleBlock(Modifier.fillMaxWidth())
        }
    } else {
        Row(
            modifier = modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            leading?.invoke()
            media?.invoke()
            titleBlock(Modifier.weight(1f))
            menu?.invoke()
        }
    }
}

/**
 * Card header overflow: optional "Move up" / "Move down" items first (composed when the matching
 * callback is set, disabled at the list edge via [canMoveUp] / [canMoveDown]), then any [extraItems]
 * (e.g. the plan editor's "Replace with similar"), then a destructive remove item (only composed when
 * the exercise may be removed). The defaults read
 * "Remove exercise"; the plan editor passes its own [removeLabel], [buttonDescription] and
 * [modifier] (test tag for the overflow button).
 */
@Composable
internal fun WorkoutExerciseMenu(
    enabled: Boolean,
    onRemove: () -> Unit,
    modifier: Modifier = Modifier,
    removeLabel: String = stringResource(R.string.active_workout_remove_exercise),
    buttonDescription: String = stringResource(R.string.active_workout_more_options),
    onMoveUp: (() -> Unit)? = null,
    onMoveDown: (() -> Unit)? = null,
    canMoveUp: Boolean = true,
    canMoveDown: Boolean = true,
    /** False hides the remove item (a menu that only carries [extraItems], such as the cue editor). */
    showRemove: Boolean = true,
    extraItems: @Composable ColumnScope.(closeMenu: () -> Unit) -> Unit = {}
) {
    var expanded by remember { mutableStateOf(false) }
    Box {
        IconButton(onClick = { expanded = true }, enabled = enabled, modifier = modifier) {
            Icon(
                imageVector = Icons.Default.MoreVert,
                contentDescription = buttonDescription,
                tint = MaterialTheme.colorScheme.onSurfaceVariant
            )
        }
        DropdownMenu(expanded = expanded && enabled, onDismissRequest = { expanded = false }) {
            if (onMoveUp != null) {
                DropdownMenuItem(
                    text = { Text(stringResource(R.string.workout_exercise_move_up)) },
                    leadingIcon = { Icon(imageVector = Icons.Default.ArrowUpward, contentDescription = null) },
                    enabled = canMoveUp,
                    onClick = {
                        expanded = false
                        onMoveUp()
                    }
                )
            }
            if (onMoveDown != null) {
                DropdownMenuItem(
                    text = { Text(stringResource(R.string.workout_exercise_move_down)) },
                    leadingIcon = { Icon(imageVector = Icons.Default.ArrowDownward, contentDescription = null) },
                    enabled = canMoveDown,
                    onClick = {
                        expanded = false
                        onMoveDown()
                    }
                )
            }
            extraItems { expanded = false }
            if (showRemove) DropdownMenuItem(
                text = {
                    Text(
                        text = removeLabel,
                        color = MaterialTheme.colorScheme.error
                    )
                },
                leadingIcon = {
                    Icon(
                        imageVector = GymIcons.Trash,
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.error
                    )
                },
                onClick = {
                    expanded = false
                    onRemove()
                }
            )
        }
    }
}

/**
 * Confirms removing an exercise; states how many recorded sets go with it. Same destructive dialog
 * pattern as the persisted-delete dialogs: impact line in the error colour, plain Cancel and an
 * error-coloured text confirm button.
 */
@Composable
internal fun WorkoutRemoveExerciseDialog(
    exerciseName: String,
    recordedCount: Int,
    onConfirm: () -> Unit,
    onDismiss: () -> Unit
) {
    GymAlertDialog(
        onDismissRequest = onDismiss,
        title = stringResource(R.string.active_workout_remove_exercise_title),
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text(text = exerciseName, style = MaterialTheme.typography.titleSmall)
                Text(
                    text = if (recordedCount > 0) {
                        formattedPluralStringResource(
                            R.plurals.active_workout_remove_exercise_recorded_sets,
                            recordedCount,
                            recordedCount
                        )
                    } else {
                        stringResource(R.string.active_workout_remove_exercise_message)
                    },
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.error
                )
            }
        },
        confirmButton = {
            GymAlertDialogButton(onClick = onConfirm, role = GymAlertDialogButtonRole.Destructive) {
                Text(text = stringResource(R.string.active_workout_remove_exercise_confirm))
            }
        },
        dismissButton = {
            GymAlertDialogButton(onClick = onDismiss, role = GymAlertDialogButtonRole.Cancel) {
                Text(text = stringResource(R.string.dialog_cancel))
            }
        }
    )
}

/**
 * Confirms deleting a recorded set of the running workout. Same destructive pattern as
 * [WorkoutRemoveExerciseDialog]: target lines, impact line in the error colour, plain Cancel and an
 * error-coloured text confirm button.
 */
@Composable
internal fun WorkoutDeleteRecordedSetDialog(
    exerciseName: String,
    setNumber: Int,
    summary: String,
    onConfirm: () -> Unit,
    onDismiss: () -> Unit
) {
    GymAlertDialog(
        onDismissRequest = onDismiss,
        title = stringResource(R.string.dialog_delete_set_title),
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text(text = exerciseName, style = MaterialTheme.typography.titleSmall)
                Text(
                    text = formattedStringResource(
                        R.string.active_workout_delete_recorded_set_target,
                        setNumber,
                        summary
                    ),
                    style = MaterialTheme.typography.bodyMedium
                )
                Text(
                    text = stringResource(R.string.active_workout_delete_recorded_set_message),
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.error
                )
            }
        },
        confirmButton = {
            GymAlertDialogButton(onClick = onConfirm, role = GymAlertDialogButtonRole.Destructive) {
                Text(text = stringResource(R.string.action_delete))
            }
        },
        dismissButton = {
            GymAlertDialogButton(onClick = onDismiss, role = GymAlertDialogButtonRole.Cancel) {
                Text(text = stringResource(R.string.dialog_cancel))
            }
        }
    )
}

/**
 * Footer action, 48dp min, capsule: [tinted] (accent 15% fill, no border, accent label) for "+ Set" and
 * "+ Add exercise"; otherwise an outlined capsule (primary 70% hairline) for "Done". Both press-scale.
 */
@Composable
internal fun WorkoutFooterButton(
    label: String,
    accessibilityLabel: String,
    tinted: Boolean,
    enabled: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier
) {
    val primary = MaterialTheme.colorScheme.primary
    val contentColor = if (enabled) primary else primary.copy(alpha = 0.38f)
    val shape = GymCapsuleShape
    val interactionSource = remember { MutableInteractionSource() }
    val density = LocalDensity.current
    val borderColor = primary.copy(alpha = if (enabled) 0.7f else 0.35f)
    Box(
        modifier = modifier
            .heightIn(min = 48.dp)
            .pressScale(interactionSource)
            .clip(shape)
            .then(
                if (tinted) {
                    Modifier.background(primary.copy(alpha = if (enabled) 0.15f else 0.07f))
                } else {
                    Modifier.drawBehind {
                        val strokeWidth = with(density) { 1.dp.toPx() }
                        val inset = strokeWidth / 2f
                        drawRoundRect(
                            color = borderColor,
                            topLeft = Offset(inset, inset),
                            size = Size(size.width - strokeWidth, size.height - strokeWidth),
                            cornerRadius = CornerRadius(size.height / 2f - inset),
                            style = Stroke(width = strokeWidth)
                        )
                    }
                }
            )
            .clickable(
                interactionSource = interactionSource,
                indication = LocalIndication.current,
                enabled = enabled,
                role = Role.Button,
                onClick = onClick
            )
            .semantics(mergeDescendants = true) { contentDescription = accessibilityLabel }
            .padding(horizontal = 12.dp, vertical = 10.dp),
        contentAlignment = Alignment.Center
    ) {
        Text(
            text = label,
            style = MaterialTheme.typography.titleSmall,
            color = contentColor,
            maxLines = 1,
            textAlign = TextAlign.Center,
            modifier = Modifier.clearAndSetSemantics {}
        )
    }
}

/** "60 kg × 8" for a set's weight and reps inputs (blank counts as 0). */
@Composable
internal fun rememberSetSummary(weightInput: String, repsInput: String): String {
    val format = rememberDecimalFormat()
    return formattedStringResource(
        R.string.active_workout_set_summary,
        displayWeightInput(weightInput.ifBlank { "0" }, format),
        repsInput.ifBlank { "0" }
    )
}

/** The 22dp outlined circle with the set number that leads every set row (plain and editable). */
@Composable
internal fun SetNumberBadge(number: Int, modifier: Modifier = Modifier) {
    Box(
        modifier = modifier
            .size(SetNumberBadgeSize)
            .border(1.5.dp, MaterialTheme.colorScheme.outlineVariant, CircleShape)
            .clearAndSetSemantics {},
        contentAlignment = Alignment.Center
    ) {
        Text(
            text = number.toString(),
            style = MaterialTheme.typography.labelSmall.copy(
                fontWeight = FontWeight.Bold
            ).tabularDigits(),
            color = MaterialTheme.colorScheme.onSurfaceVariant
        )
    }
}

internal val SetNumberBadgeSize = 22.dp

/**
 * A set that can be edited in place: one plain line (number badge, "60 kg × 8", optional
 * [summaryBadge], chevron) that expands into [editor]. Tap toggles the editor; long-press opens
 * "Delete set" ([deleteLabel] in the menu, [deleteActionLabel] for TalkBack) when [canDelete]. [trailing] sits at the end of the line, outside the tap target.
 * Expansion is owned by the caller.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
internal fun EditableSetRow(
    number: Int,
    summary: String,
    rowDescription: String,
    editHint: String,
    deleteLabel: String,
    expanded: Boolean,
    onExpandedChange: (Boolean) -> Unit,
    canDelete: Boolean,
    onDelete: () -> Unit,
    modifier: Modifier = Modifier,
    deleteActionLabel: String = deleteLabel,
    summaryBadge: (@Composable () -> Unit)? = null,
    trailing: (@Composable () -> Unit)? = null,
    editor: @Composable ColumnScope.() -> Unit
) {
    var menuOpen by remember { mutableStateOf(false) }
    val haptics = rememberGymHaptics()
    val currentExpanded by rememberUpdatedState(expanded)
    val currentOnExpandedChange by rememberUpdatedState(onExpandedChange)
    val secondary = MaterialTheme.colorScheme.onSurfaceVariant
    val reduceMotion = rememberReduceMotion()
    val expandedState = stringResource(R.string.state_expanded)
    val collapsedState = stringResource(R.string.state_collapsed)
    // One chevron turned half a way round (spring-snappy); reduced motion turns it at once.
    val chevronRotation by animateFloatAsState(
        targetValue = if (expanded) 180f else 0f,
        animationSpec = if (reduceMotion) snap() else GymMotion.snappySpring(),
        label = "setEditorChevron"
    )
    Column(
        modifier = modifier
            .fillMaxWidth()
            .padding(vertical = PlainSetRowPadding),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = GymSpacing.MinimumTouch),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Box(modifier = Modifier.weight(1f)) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = GymSpacing.MinimumTouch)
                        .clip(RoundedCornerShape(12.dp))
                        // Tap expands the editor; long-press opens "Delete set" (mirrors Undo on a recorded set).
                        // A real clickable, so the ripple shows from touch-down.
                        .combinedClickable(
                            onClickLabel = editHint,
                            role = Role.Button,
                            onLongClickLabel = deleteLabel.takeIf { canDelete },
                            onLongClick = if (canDelete) {
                                {
                                    haptics.perform(GymHapticEvent.LongPress)
                                    menuOpen = true
                                }
                            } else {
                                null
                            },
                            onClick = { currentOnExpandedChange(!currentExpanded) }
                        )
                        .semantics {
                            contentDescription = rowDescription
                            stateDescription = if (expanded) expandedState else collapsedState
                            if (canDelete) {
                                customActions = listOf(
                                    CustomAccessibilityAction(deleteActionLabel) {
                                        menuOpen = false
                                        onDelete()
                                        true
                                    }
                                )
                            }
                        },
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    SetNumberBadge(number)
                    Text(
                        text = summary,
                        style = MaterialTheme.typography.titleSmall,
                        color = secondary,
                        modifier = Modifier
                            .weight(1f)
                            .clearAndSetSemantics {}
                    )
                    summaryBadge?.invoke()
                    Icon(
                        imageVector = Icons.Default.ExpandMore,
                        contentDescription = null,
                        tint = secondary,
                        modifier = Modifier
                            .size(20.dp)
                            .rotate(chevronRotation)
                    )
                }
                DropdownMenu(expanded = menuOpen && canDelete, onDismissRequest = { menuOpen = false }) {
                    DropdownMenuItem(
                        text = { Text(deleteLabel, color = MaterialTheme.colorScheme.error) },
                        onClick = {
                            menuOpen = false
                            onDelete()
                        }
                    )
                }
            }
            trailing?.invoke()
        }
        AnimatedVisibility(
            visible = expanded,
            enter = gymExpandVertically(reduceMotion),
            exit = gymShrinkVertically(reduceMotion)
        ) {
            Column(
                modifier = Modifier.fillMaxWidth(),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                editor()
            }
        }
    }
}

/** Height of every capsule in the set editor (the trash beside them is a full 48dp target). */
internal val SetEditorCapsuleHeight = GymSpacing.MinimumTouch
/** Step buttons are this wide whenever the value fits and give way down to the minimum when it does not. */
private val SetEditorStepButtonWidth = 36.dp
private val SetEditorStepButtonMinWidth = 28.dp
private val SetEditorTrashSize = GymSpacing.MinimumTouch
/** The weight capsule gets this share against 1 for reps so "102.5 kg" fits at 360dp. */
private const val SetEditorWeightCapsuleShare = 1.4f
private val SetEditorValueFontSize = 17.sp

/**
 * The one set editor: a `− 12 kg +` weight capsule and a `− 4 +` reps capsule, equal width, same
 * height and style, side by side, with an optional trash button at the end (a 48dp target,
 * error tint). The weight value is tappable for keyboard entry; the step comes from [weightStepPlan]
 * ([allowedWeights] empty means the default 2.5 kg). At large font scales the capsules stack and
 * the trash button stays beside them. Used by the active workout's upcoming sets and the saved
 * workout's set editor so both read the same.
 */
@Composable
internal fun SetEditorCapsules(
    number: Int,
    weightInput: String,
    repsInput: String,
    allowedWeights: List<Double>,
    enabled: Boolean,
    onWeightChanged: (String) -> Unit,
    onRepsChanged: (String) -> Unit,
    modifier: Modifier = Modifier,
    deleteDescription: String? = null,
    onDelete: (() -> Unit)? = null,
    weightError: Boolean = false,
    repsError: Boolean = false
) {
    val secondary = MaterialTheme.colorScheme.onSurfaceVariant
    val format = rememberDecimalFormat()
    val plan = weightStepPlan(weightForStepping(FocusedNumberField.effective(weightInput)), allowedWeights)
    val minusDelta = format.format(plan.minus.delta)
    val plusDelta = format.format(plan.plus.delta)
    val reps = FocusedNumberField.effective(repsInput).trim().toIntOrNull()
    val repsDescription = formattedStringResource(R.string.active_workout_reps_field_cd, number)
    val weightCapsule: @Composable (Modifier) -> Unit = { capsuleModifier ->
        SetValueCapsule(
            modifier = capsuleModifier,
            isError = weightError,
            minusEnabled = enabled && plan.minus.canMove,
            onMinus = { onWeightChanged(VoiceWorkoutDraftParser.formatWeight(plan.minus.target)) },
            minusDescription = formattedStringResource(R.string.active_workout_decrease_weight, minusDelta),
            plusEnabled = enabled && plan.plus.canMove,
            onPlus = { onWeightChanged(VoiceWorkoutDraftParser.formatWeight(plan.plus.target)) },
            plusDescription = formattedStringResource(R.string.active_workout_increase_weight, plusDelta)
        ) {
            SetWeightField(
                value = weightInput,
                onValueChange = onWeightChanged,
                enabled = enabled,
                description = formattedStringResource(R.string.active_workout_weight_field_cd, number),
                // Long values (100 kg and up with a decimal) shrink a little rather than clip the unit.
                fontSize = if (weightInput.length > 4) 16.sp else SetEditorValueFontSize
            )
            Text(
                text = stringResource(R.string.active_workout_unit_kg),
                style = MaterialTheme.typography.labelMedium,
                color = secondary,
                maxLines = 1,
                softWrap = false,
                modifier = Modifier.clearAndSetSemantics {}
            )
        }
    }
    val repsCapsule: @Composable (Modifier) -> Unit = { capsuleModifier ->
        SetValueCapsule(
            modifier = capsuleModifier,
            isError = repsError,
            minusEnabled = enabled && canStepReps(reps, -1),
            onMinus = { onRepsChanged(steppedReps(reps, -1).toString()) },
            minusDescription = stringResource(R.string.active_workout_decrease_reps),
            plusEnabled = enabled && canStepReps(reps, 1),
            onPlus = { onRepsChanged(steppedReps(reps, 1).toString()) },
            plusDescription = stringResource(R.string.active_workout_increase_reps)
        ) {
            SetRepsField(
                value = repsInput,
                onValueChange = onRepsChanged,
                enabled = enabled,
                description = repsDescription,
                // 3-digit reps shrink a little (and the step buttons narrow) rather than clip.
                fontSize = if (repsInput.length > 2) 16.sp else SetEditorValueFontSize,
                textAlign = TextAlign.Center,
                minHeight = SetEditorCapsuleHeight
            )
        }
    }
    Row(
        modifier = modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        // Weight is wider than reps; stacked at large font scales, like the current-set capsules.
        if (LocalConfiguration.current.fontScale >= 1.3f) {
            Column(
                modifier = Modifier.weight(1f),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                weightCapsule(Modifier.fillMaxWidth())
                repsCapsule(Modifier.fillMaxWidth())
            }
        } else {
            Row(
                modifier = Modifier.weight(1f),
                horizontalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                weightCapsule(Modifier.weight(SetEditorWeightCapsuleShare))
                repsCapsule(Modifier.weight(1f))
            }
        }
        if (onDelete != null && deleteDescription != null) {
            SetEditorDeleteButton(
                description = deleteDescription,
                enabled = enabled,
                onClick = onDelete
            )
        }
    }
}

/**
 * One capsule of the set editor: step button, centred [content], step button. The step buttons are
 * [SetEditorStepButtonWidth] wide when the value fits and narrow to [SetEditorStepButtonMinWidth] on
 * narrow capsules, so the value and its unit are never clipped.
 */
@Composable
private fun SetValueCapsule(
    modifier: Modifier,
    isError: Boolean = false,
    minusEnabled: Boolean,
    onMinus: () -> Unit,
    minusDescription: String,
    plusEnabled: Boolean,
    onPlus: () -> Unit,
    plusDescription: String,
    content: @Composable RowScope.() -> Unit
) {
    Layout(
        modifier = modifier
            .background(MaterialTheme.colorScheme.surfaceVariant, CircleShape)
            .then(
                if (isError) {
                    Modifier.border(2.dp, MaterialTheme.colorScheme.error, CircleShape)
                } else {
                    Modifier
                }
            ),
        content = {
            // The value comes first so the step buttons sit above it: where a wide value reaches under a
            // button's 48dp target, the button wins the edge and the value keeps its centre.
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(2.dp, Alignment.CenterHorizontally),
                content = content
            )
            StepButton(
                icon = Icons.Default.Remove,
                text = null,
                enabled = minusEnabled,
                onClick = onMinus,
                description = minusDescription,
                minWidth = SetEditorStepButtonMinWidth,
                minHeight = SetEditorCapsuleHeight,
                edge = StepButtonEdge.Start
            )
            StepButton(
                icon = Icons.Default.Add,
                text = null,
                enabled = plusEnabled,
                onClick = onPlus,
                description = plusDescription,
                minWidth = SetEditorStepButtonMinWidth,
                minHeight = SetEditorCapsuleHeight,
                edge = StepButtonEdge.End
            )
        }
    ) { measurables, constraints ->
        val minStep = SetEditorStepButtonMinWidth.roundToPx()
        val maxStep = SetEditorStepButtonWidth.roundToPx()
        val total = if (constraints.hasBoundedWidth) constraints.maxWidth else Int.MAX_VALUE / 2
        val value = measurables[0].measure(
            Constraints(maxWidth = (total - 2 * minStep).coerceAtLeast(0))
        )
        // The visible end zone, as before: 28 to 36dp, giving way to the value. It sizes the value's room only.
        val step = ((total - value.width) / 2).coerceIn(minStep, maxStep)
        val height = maxOf(SetEditorCapsuleHeight.roundToPx(), value.height)
            .coerceIn(constraints.minHeight, constraints.maxHeight.coerceAtLeast(constraints.minHeight))
        // The touch target is a full 48dp wide (never more than half the capsule), whatever the visible zone is.
        val touch = setEditorStepTouchWidthPx(
            total = total,
            targetPx = GymSpacing.MinimumTouch.roundToPx(),
            visiblePx = step
        )
        val stepConstraints = Constraints.fixed(touch, height)
        val minus = measurables[1].measure(stepConstraints)
        val plus = measurables[2].measure(stepConstraints)
        val width = if (constraints.hasBoundedWidth) constraints.maxWidth else 2 * step + value.width
        layout(width, height) {
            value.placeRelative(
                step + (width - 2 * step - value.width) / 2,
                (height - value.height) / 2
            )
            minus.placeRelative(0, 0)
            plus.placeRelative(width - touch, 0)
        }
    }
}

/**
 * The width of one end step button of a set editor capsule: the full [targetPx] (48dp) touch target,
 * at least the [visiblePx] zone, never more than half of [total] so the two buttons never overlap.
 */
internal fun setEditorStepTouchWidthPx(total: Int, targetPx: Int, visiblePx: Int): Int =
    maxOf(targetPx, visiblePx).coerceAtMost((total / 2).coerceAtLeast(0))

/** Visible delete for a set: error-tinted trash in a 48dp target, named for TalkBack. */
@Composable
private fun SetEditorDeleteButton(
    description: String,
    enabled: Boolean,
    onClick: () -> Unit
) {
    val error = MaterialTheme.colorScheme.error
    IconButton(
        onClick = onClick,
        enabled = enabled,
        modifier = Modifier.size(SetEditorTrashSize)
    ) {
        Icon(
            imageVector = GymIcons.Trash,
            contentDescription = description,
            tint = if (enabled) error else error.copy(alpha = 0.38f)
        )
    }
}

/** One entry of a recorded set's long-press menu / TalkBack actions (Undo, Delete set). */
internal data class SetRowAction(
    val label: String,
    val destructive: Boolean = false,
    val onClick: () -> Unit
)

/**
 * A recorded set: one line — check, "60 kg × 8", optional record badge, and an optional [trailing]
 * block (the active workout's rest countdown) that wraps under the summary when it does not fit.
 * When [actions] is not empty, a long-press menu / accessibility actions run them (Undo and
 * Delete set on the active workout). [inlineAction] is an optional always-visible control (the active
 * workout's Undo button) shown at the end of the summary line, outside the row's merged semantics.
 * [modifier] is applied inside the row padding.
 */
@Composable
internal fun RecordedSetRow(
    summary: String,
    description: String,
    isPersonalRecord: Boolean,
    modifier: Modifier = Modifier,
    actions: List<SetRowAction> = emptyList(),
    inlineAction: (@Composable () -> Unit)? = null,
    trailing: (@Composable () -> Unit)? = null,
    isBestSet: Boolean = false
) {
    val canAct = actions.isNotEmpty()
    val haptics = rememberGymHaptics()
    var menuOpen by remember { mutableStateOf(false) }
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = PlainSetRowPadding)
            .then(modifier)
            .longPressRipple(enabled = canAct) {
                haptics.perform(GymHapticEvent.LongPress)
                menuOpen = true
            }
    ) {
        AdaptiveTrailingRow(
            modifier = Modifier.fillMaxWidth(),
            leading = {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(4.dp)
                ) {
                    Row(
                        modifier = Modifier
                            .weight(1f, fill = false)
                            .heightIn(min = GymSpacing.MinimumTouch)
                            .clearAndSetSemantics {
                                contentDescription = description
                                if (canAct) {
                                    customActions = actions.map { action ->
                                        CustomAccessibilityAction(action.label) {
                                            menuOpen = false
                                            action.onClick()
                                            true
                                        }
                                    }
                                }
                            },
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Box(
                            modifier = Modifier
                                .size(22.dp)
                                .background(MaterialTheme.colorScheme.secondary.copy(alpha = 0.18f), CircleShape),
                            contentAlignment = Alignment.Center
                        ) {
                            Icon(
                                imageVector = Icons.Default.CheckCircle,
                                contentDescription = null,
                                tint = MaterialTheme.colorScheme.secondary,
                                modifier = Modifier.size(18.dp)
                            )
                        }
                        Text(
                            text = summary,
                            style = MaterialTheme.typography.titleSmall.tabularDigits(),
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            maxLines = 1
                        )
                        if (isPersonalRecord) {
                            PersonalRecordBadge()
                        } else if (isBestSet) {
                            BestSetBadge()
                        }
                    }
                    inlineAction?.invoke()
                }
            },
            trailing = trailing
        )
        if (canAct) {
            DropdownMenu(expanded = menuOpen, onDismissRequest = { menuOpen = false }) {
                actions.forEach { action ->
                    DropdownMenuItem(
                        text = {
                            Text(
                                text = action.label,
                                color = if (action.destructive) {
                                    MaterialTheme.colorScheme.error
                                } else {
                                    MaterialTheme.colorScheme.onSurface
                                }
                            )
                        },
                        onClick = {
                            menuOpen = false
                            action.onClick()
                        }
                    )
                }
            }
        }
    }
}

/**
 * [leading] at the start and [trailing] at the end of one line when both fit, otherwise
 * [trailing] on its own line under [leading] (large font sizes).
 */
@Composable
internal fun AdaptiveTrailingRow(
    modifier: Modifier,
    leading: @Composable () -> Unit,
    trailing: (@Composable () -> Unit)?
) {
    Layout(
        content = {
            leading()
            trailing?.invoke()
        },
        modifier = modifier
    ) { measurables, constraints ->
        val gap = 8.dp.roundToPx()
        val loose = constraints.copy(minWidth = 0, minHeight = 0)
        val lead = measurables[0].measure(loose)
        val trail = measurables.getOrNull(1)?.measure(loose)
        val width = constraints.maxWidth
        if (trail == null) {
            layout(width, lead.height) { lead.placeRelative(0, 0) }
        } else if (lead.width + gap + trail.width <= width) {
            val height = maxOf(lead.height, trail.height)
            layout(width, height) {
                lead.placeRelative(0, (height - lead.height) / 2)
                trail.placeRelative(width - trail.width, (height - trail.height) / 2)
            }
        } else {
            layout(width, lead.height + trail.height) {
                lead.placeRelative(0, 0)
                trail.placeRelative(0, lead.height)
            }
        }
    }
}

@Composable
internal fun rememberDecimalFormat(): NumberFormat {
    val locale = LocalConfiguration.current.locales[0]
    return remember(locale) {
        NumberFormat.getNumberInstance(locale).apply { maximumFractionDigits = 3 }
    }
}

/** "60 kg × 8": editable weight and reps (plain text, underline only while focused). */
@Composable
internal fun SetValueLine(
    number: Int,
    weightInput: String,
    repsInput: String,
    enabled: Boolean,
    onWeightChanged: (String) -> Unit,
    onRepsChanged: (String) -> Unit
) {
    val secondary = MaterialTheme.colorScheme.onSurfaceVariant
    val valueStyle = TextStyle(
        fontSize = 30.sp,
        fontWeight = FontWeight.SemiBold
    ).tabularDigits()
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.Bottom,
        horizontalArrangement = Arrangement.Center
    ) {
        SetWeightField(
            value = weightInput,
            onValueChange = onWeightChanged,
            enabled = enabled,
            description = formattedStringResource(R.string.active_workout_weight_field_cd, number),
            fontSize = 30.sp
        )
        Text(
            text = stringResource(R.string.active_workout_unit_kg),
            fontSize = 15.sp,
            color = secondary,
            modifier = Modifier
                .padding(start = 4.dp, bottom = 6.dp)
                // The field's description already ends in the unit, so TalkBack must not read it twice.
                .clearAndSetSemantics {}
        )
        Text(
            text = "×",
            style = valueStyle,
            color = secondary,
            modifier = Modifier
                .padding(start = 4.dp)
                .clearAndSetSemantics {}
        )
        SetRepsField(
            value = repsInput,
            onValueChange = onRepsChanged,
            enabled = enabled,
            description = formattedStringResource(R.string.active_workout_reps_field_cd, number),
            fontSize = 30.sp,
            // Start-aligned so the caret room sits after the digits and the gap after "×" stays put.
            textAlign = TextAlign.Start,
            modifier = Modifier.padding(start = 4.dp)
        )
    }
}

/** Shows '.' and ',' as the locale's decimal separator; one-to-one, so cursor offsets are unchanged. */
internal class DecimalSeparatorTransformation(locale: java.util.Locale) : VisualTransformation {
    private val separator = DecimalFormatSymbols.getInstance(locale).decimalSeparator

    override fun filter(text: AnnotatedString): TransformedText = TransformedText(
        AnnotatedString(text.text.replace('.', separator).replace(',', separator)),
        OffsetMapping.Identity
    )
}

@Composable
internal fun SetWeightField(
    value: String,
    onValueChange: (String) -> Unit,
    enabled: Boolean,
    description: String,
    fontSize: TextUnit
) {
    // Typed '.' or ',' both show as the app language's separator; the stored text is untouched.
    val locale = LocalConfiguration.current.locales[0]
    val decimalSeparatorTransformation = remember(locale) { DecimalSeparatorTransformation(locale) }
    SetNumberField(
        value = value,
        onValueChange = onValueChange,
        enabled = enabled,
        description = description,
        fontSize = fontSize,
        textAlign = TextAlign.End,
        keyboardType = KeyboardType.Decimal,
        visualTransformation = decimalSeparatorTransformation,
        commit = ::resolveWeightFieldCommit,
        normalize = { _, text, start, end -> normalizeWeightEdit(text, start, end) }
    )
}

/** The reps counterpart of [SetWeightField]: whole numbers up to [WorkoutDataLimits.MAX_REPS]. */
@Composable
private fun SetRepsField(
    value: String,
    onValueChange: (String) -> Unit,
    enabled: Boolean,
    description: String,
    fontSize: TextUnit,
    textAlign: TextAlign,
    modifier: Modifier = Modifier,
    minHeight: Dp = Dp.Unspecified
) {
    SetNumberField(
        value = value,
        onValueChange = onValueChange,
        enabled = enabled,
        description = description,
        fontSize = fontSize,
        textAlign = textAlign,
        keyboardType = KeyboardType.Number,
        visualTransformation = VisualTransformation.None,
        commit = ::resolveRepsFieldCommit,
        normalize = ::normalizeRepsEdit,
        modifier = modifier,
        minHeight = minHeight
    )
}

/**
 * The one number field holding keyboard focus. A button tap moves no focus, so an action that reads or
 * reorders inputs calls [commit] first: it synchronously hands the field's committed text (the pre-edit
 * value for a cleared field) to its owner, before the action itself runs.
 */
internal object FocusedNumberField {
    private var owner: Any? = null
    private var commitAction: (() -> Unit)? = null
    private var blankRestore by mutableStateOf<String?>(null)

    fun publish(token: Any, restore: String?, commit: () -> Unit) {
        owner = token
        commitAction = commit
        blankRestore = restore
    }

    fun release(token: Any) {
        if (owner !== token) return
        owner = null
        commitAction = null
        blankRestore = null
    }

    fun commit() {
        commitAction?.invoke()
    }

    /** [input] as [commit] would leave it: blank only while being edited, so it stands for the pre-edit value. */
    fun effective(input: String): String = if (input.isBlank()) blankRestore ?: input else input
}

/**
 * Inline numeric value: plain text until focused, then underlined with the whole value selected.
 * When the field loses focus or leaves composition, its text is replaced by what [commit] returns for
 * it, given the value to restore (see [NumberFieldFocus]).
 */
@OptIn(ExperimentalFoundationApi::class, FlowPreview::class)
@Composable
private fun SetNumberField(
    value: String,
    onValueChange: (String) -> Unit,
    enabled: Boolean,
    description: String,
    fontSize: TextUnit,
    textAlign: TextAlign,
    keyboardType: KeyboardType,
    visualTransformation: VisualTransformation,
    commit: (text: String, lastValid: String?) -> String,
    normalize: (previous: String, text: String, selectionStart: Int, selectionEnd: Int) -> NormalizedWeightEdit,
    modifier: Modifier = Modifier,
    minHeight: Dp = Dp.Unspecified
) {
    val focusManager = LocalFocusManager.current
    val interaction = remember { MutableInteractionSource() }
    val focused by interaction.collectIsFocusedAsState()
    // Non-null from focus gain until the commit: a field left blank or unparseable reverts to the
    // value it had then instead of becoming 0.
    val focus = remember { arrayOfNulls<NumberFieldFocus>(1) }
    focus[0] = focus[0]?.observed(value) ?: if (focused) NumberFieldFocus(value) else null
    val currentValue by rememberUpdatedState(value)
    val currentOnValueChange by rememberUpdatedState(onValueChange)
    fun commitFocus() {
        val session = focus[0] ?: return
        focus[0] = null
        val committed = commit(currentValue, session.restoreTo)
        if (committed != currentValue) currentOnValueChange(committed)
    }
    LaunchedEffect(focused) {
        if (!focused) commitFocus()
    }
    // Removed while focused (voice line, scroll): no focus loss arrives. [onValueChange] is this
    // set's own callback; where it is index based, a removed row's index no longer exists.
    val token = remember { Any() }
    SideEffect {
        if (focused) {
            FocusedNumberField.publish(token, focus[0]?.restoreTo?.takeIf { value.isBlank() }, ::commitFocus)
        } else {
            FocusedNumberField.release(token)
        }
    }
    DisposableEffect(Unit) {
        onDispose {
            commitFocus()
            FocusedNumberField.release(token)
        }
    }
    val primary = MaterialTheme.colorScheme.primary
    val style = TextStyle(
        fontSize = fontSize,
        fontWeight = FontWeight.SemiBold,
        color = MaterialTheme.colorScheme.onSurface,
        textAlign = textAlign
    ).tabularDigits()
    val placeholderColor = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.5f)
    // Keep the focused field fully above the keyboard: wait until the keyboard's height stops
    // changing (the list resizes with it), then scroll the field plus some margin into view.
    val bringIntoView = remember { BringIntoViewRequester() }
    val imeDensity = LocalDensity.current
    val imeInsets = WindowInsets.ime
    var fieldSize by remember { mutableStateOf(IntSize.Zero) }
    LaunchedEffect(focused) {
        if (!focused) return@LaunchedEffect
        var keyboardShown = false
        snapshotFlow { imeInsets.getBottom(imeDensity) }
            .distinctUntilChanged()
            .debounce(250)
            .collect { imeBottom ->
                if (imeBottom <= 0) {
                    // Keyboard dismissed (Back): editing is over, so a blank field gets its value back.
                    if (keyboardShown) focusManager.clearFocus()
                    return@collect
                }
                keyboardShown = true
                val margin = with(imeDensity) { 40.dp.toPx() }
                bringIntoView.bringIntoView(
                    Rect(0f, -margin, fieldSize.width.toFloat(), fieldSize.height + margin)
                )
            }
    }
    // Fit the width to the measured text: at least one digit, at most six, plus room for the caret.
    val measurer = rememberTextMeasurer()
    val density = LocalDensity.current
    val fieldWidth = remember(value, style, density) {
        val text = value.ifEmpty { "0" }
        val digit = measurer.measure("0", style, maxLines = 1).size.width
        val widest = measurer.measure("0".repeat(6), style, maxLines = 1).size.width
        val measured = measurer.measure(text, style, maxLines = 1).size.width
        with(density) { measured.coerceIn(digit, widest).toDp() + 6.dp }
    }
    // Tapping the field selects the whole value so the first digits replace it ("0" then "60" is
    // 60, not 006). The text always comes from [value]; only the selection and IME composition are
    // kept here, and leading zeros are stripped as the text changes.
    var fieldState by remember { mutableStateOf(TextFieldValue(value, TextRange(value.length))) }
    var selectAllUntil by remember { mutableLongStateOf(0L) }
    LaunchedEffect(focused) {
        if (focused) {
            fieldState = fieldState.copy(selection = TextRange(0, currentValue.length))
            selectAllUntil = SystemClock.uptimeMillis() + SELECT_ALL_ON_FOCUS_WINDOW_MS
        } else {
            selectAllUntil = 0L
        }
    }
    BasicTextField(
        value = fieldState.copy(text = value),
        onValueChange = { edit ->
            if (edit.text == currentValue && edit.selection.collapsed && SystemClock.uptimeMillis() < selectAllUntil) {
                // The tap that focused the field is placing the caret: keep the select-all instead.
                fieldState = fieldState.copy(selection = TextRange(0, currentValue.length))
            } else {
                val normalized = normalize(currentValue, edit.text, edit.selection.start, edit.selection.end)
                fieldState = TextFieldValue(
                    text = normalized.text,
                    selection = TextRange(normalized.selectionStart, normalized.selectionEnd),
                    composition = if (normalized.text == edit.text) edit.composition else null
                )
                selectAllUntil = 0L
                if (normalized.text != currentValue) {
                    focus[0] = (focus[0] ?: NumberFieldFocus(currentValue)).typed(normalized.text)
                    currentOnValueChange(normalized.text)
                }
            }
        },
        enabled = enabled,
        singleLine = true,
        textStyle = style,
        cursorBrush = SolidColor(primary),
        keyboardOptions = KeyboardOptions(
            keyboardType = keyboardType,
            imeAction = ImeAction.Done
        ),
        keyboardActions = KeyboardActions(onDone = { focusManager.clearFocus() }),
        visualTransformation = visualTransformation,
        interactionSource = interaction,
        modifier = modifier
            .width(fieldWidth)
            .onSizeChanged { fieldSize = it }
            .bringIntoViewRequester(bringIntoView)
            .semantics { contentDescription = description },
        decorationBox = { innerTextField ->
            val alignment = when (textAlign) {
                TextAlign.Start -> Alignment.CenterStart
                TextAlign.Center -> Alignment.Center
                else -> Alignment.CenterEnd
            }
            // [minHeight] grows the tap target only; the underline stays right under the digits.
            Box(modifier = Modifier.heightIn(min = minHeight), contentAlignment = alignment) {
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .drawBehind {
                            if (focused) {
                                val stroke = 1.5.dp.toPx()
                                drawLine(
                                    color = primary,
                                    start = Offset(0f, size.height - stroke / 2f),
                                    end = Offset(size.width, size.height - stroke / 2f),
                                    strokeWidth = stroke
                                )
                            }
                        },
                    contentAlignment = alignment
                ) {
                    if (value.isEmpty()) {
                        Text(text = "0", style = style.copy(color = placeholderColor))
                    }
                    innerTextField()
                }
            }
        }
    )
}

/** How long after focus a collapsed caret placement is read as the focusing tap and overridden by select-all. */
private const val SELECT_ALL_ON_FOCUS_WINDOW_MS = 400L

/** Weight and reps step capsules side by side (stacked at large font scales). */
@Composable
internal fun SetStepCapsules(
    weightInput: String,
    repsInput: String,
    allowedWeights: List<Double>,
    enabled: Boolean,
    format: NumberFormat,
    onWeightChanged: (String) -> Unit,
    onRepsChanged: (String) -> Unit
) {
    val plan = weightStepPlan(weightForStepping(FocusedNumberField.effective(weightInput)), allowedWeights)
    val reps = FocusedNumberField.effective(repsInput).trim().toIntOrNull()
    val minusDelta = format.format(plan.minus.delta)
    val plusDelta = format.format(plan.plus.delta)
    val weightValue = weightForStepping(weightInput)?.let { format.format(it) } ?: weightInput
    val stepWeightTo = { side: WeightStepSide ->
        onWeightChanged(VoiceWorkoutDraftParser.formatWeight(side.target))
    }
    val weightCapsule: @Composable (Modifier) -> Unit = { modifier ->
        StepCapsule(
            modifier = modifier,
            minusText = "−$minusDelta",
            minusIcon = null,
            minusEnabled = enabled && plan.minus.canMove,
            onMinus = { stepWeightTo(plan.minus) },
            centerLabel = stringResource(R.string.active_workout_step_weight_center),
            plusText = "+$plusDelta",
            plusIcon = null,
            plusEnabled = enabled && plan.plus.canMove,
            onPlus = { stepWeightTo(plan.plus) },
            label = stringResource(R.string.active_workout_step_weight_label),
            value = formattedStringResource(R.string.active_workout_step_weight_value, weightValue),
            decreaseActionLabel = formattedStringResource(R.string.active_workout_decrease_weight, minusDelta),
            increaseActionLabel = formattedStringResource(R.string.active_workout_increase_weight, plusDelta)
        )
    }
    val repsCapsule: @Composable (Modifier) -> Unit = { modifier ->
        StepCapsule(
            modifier = modifier,
            minusText = null,
            minusIcon = Icons.Default.Remove,
            minusEnabled = enabled && canStepReps(reps, -1),
            onMinus = { onRepsChanged(steppedReps(reps, -1).toString()) },
            centerLabel = stringResource(R.string.active_workout_step_reps_center),
            plusText = null,
            plusIcon = Icons.Default.Add,
            plusEnabled = enabled && canStepReps(reps, 1),
            onPlus = { onRepsChanged(steppedReps(reps, 1).toString()) },
            label = stringResource(R.string.active_workout_step_reps_label),
            value = repsInput,
            decreaseActionLabel = stringResource(R.string.active_workout_decrease_reps),
            increaseActionLabel = stringResource(R.string.active_workout_increase_reps)
        )
    }
    // Two equal columns; a single column at large font scales, like Dynamic Type accessibility sizes.
    if (LocalConfiguration.current.fontScale >= 1.5f) {
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            weightCapsule(Modifier.fillMaxWidth())
            repsCapsule(Modifier.fillMaxWidth())
        }
    } else {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            weightCapsule(Modifier.weight(1f))
            repsCapsule(Modifier.weight(1f))
        }
    }
}

/**
 * Slim (34dp) capsule with a step button at each end (each a full 48dp target) and a small
 * centre label. The whole capsule is one accessibility element with increase/decrease actions.
 */
@Composable
internal fun StepCapsule(
    modifier: Modifier,
    minusText: String?,
    minusIcon: ImageVector?,
    minusEnabled: Boolean,
    onMinus: () -> Unit,
    centerLabel: String,
    plusText: String?,
    plusIcon: ImageVector?,
    plusEnabled: Boolean,
    onPlus: () -> Unit,
    label: String,
    value: String,
    decreaseActionLabel: String,
    increaseActionLabel: String,
    emphasizeCenter: Boolean = false
) {
    Box(
        modifier = modifier
            .heightIn(min = GymSpacing.MinimumTouch)
            .clearAndSetSemantics {
                contentDescription = label
                stateDescription = value
                customActions = listOf(
                    CustomAccessibilityAction(decreaseActionLabel) {
                        if (minusEnabled) {
                            onMinus()
                            true
                        } else {
                            false
                        }
                    },
                    CustomAccessibilityAction(increaseActionLabel) {
                        if (plusEnabled) {
                            onPlus()
                            true
                        } else {
                            false
                        }
                    }
                )
            },
        contentAlignment = Alignment.Center
    ) {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(34.dp)
                .background(MaterialTheme.colorScheme.surface, CircleShape)
        )
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically
        ) {
            StepButton(icon = minusIcon, text = minusText, enabled = minusEnabled, onClick = onMinus)
            Text(
                text = centerLabel,
                style = if (emphasizeCenter) {
                    MaterialTheme.typography.titleSmall
                } else {
                    MaterialTheme.typography.labelSmall
                },
                color = if (emphasizeCenter) {
                    MaterialTheme.colorScheme.onSurface
                } else {
                    MaterialTheme.colorScheme.onSurfaceVariant
                },
                maxLines = 1,
                textAlign = TextAlign.Center,
                modifier = Modifier.weight(1f)
            )
            StepButton(icon = plusIcon, text = plusText, enabled = plusEnabled, onClick = onPlus)
        }
    }
}

/**
 * One step button of a weight/reps stepper. A tap is one step ([onClick], which already clamps to the
 * allowed range and weights). Holding it repeats [onClick] on the [StepperHoldRepeat] schedule and
 * releasing stops at once; the click that follows a hold that repeated is dropped, so the release is
 * not an extra step. Every step ticks (`SEGMENT_TICK`, `SEGMENT_FREQUENT_TICK` while repeating).
 */
@Composable
internal fun StepButton(
    icon: ImageVector?,
    text: String?,
    enabled: Boolean,
    onClick: () -> Unit,
    description: String? = null,
    minWidth: Dp = GymSpacing.MinimumTouch,
    minHeight: Dp = GymSpacing.MinimumTouch,
    edge: StepButtonEdge = StepButtonEdge.Center
) {
    val tint = MaterialTheme.colorScheme.primary.copy(alpha = if (enabled) 1f else 0.38f)
    val haptics = rememberGymHaptics()
    // The latest step function: after each repeat the caller recomposes with the next target.
    val currentOnClick by rememberUpdatedState(onClick)
    val interactionSource = remember { MutableInteractionSource() }
    var heldAndRepeated by remember { mutableStateOf(false) }
    Box(
        modifier = Modifier
            .defaultMinSize(minWidth = minWidth, minHeight = minHeight)
            .pressScale(interactionSource)
            // An end button of a capsule: a round press area that matches the capsule's end cap.
            .then(if (edge == StepButtonEdge.Center) Modifier else Modifier.clip(CircleShape))
            .pointerInput(enabled) {
                heldAndRepeated = false
                if (!enabled) return@pointerInput
                // Watches the press without consuming it, so the clickable below keeps tap, ripple and semantics.
                awaitEachGesture {
                    awaitFirstDown(requireUnconsumed = false)
                    heldAndRepeated = false
                    var elapsedMs = 0.0
                    var nextStepAtMs = StepperHoldRepeat.nextStepAtMs(null)
                    while (true) {
                        val wait = (nextStepAtMs - elapsedMs).roundToLong().coerceAtLeast(1L)
                        // null: still held when the wait ran out; 1: lifted; 2: cancelled (scroll, left the button).
                        val ended = withTimeoutOrNull(wait) { if (waitForUpOrCancellation() != null) 1 else 2 }
                        if (ended == 2) heldAndRepeated = false
                        if (ended != null) break
                        elapsedMs = nextStepAtMs
                        nextStepAtMs = StepperHoldRepeat.nextStepAtMs(nextStepAtMs)
                        heldAndRepeated = true
                        haptics.stepperTick(repeating = true)
                        currentOnClick()
                    }
                }
            }
            .clickable(
                interactionSource = interactionSource,
                indication = LocalIndication.current,
                enabled = enabled,
                role = Role.Button,
                onClick = {
                    if (heldAndRepeated) {
                        heldAndRepeated = false
                    } else {
                        haptics.stepperTick(repeating = false)
                        currentOnClick()
                    }
                }
            )
            .then(
                if (description != null) {
                    Modifier.semantics { contentDescription = description }
                } else {
                    Modifier
                }
            ),
        contentAlignment = when (edge) {
            StepButtonEdge.Center -> Alignment.Center
            StepButtonEdge.Start -> Alignment.CenterStart
            StepButtonEdge.End -> Alignment.CenterEnd
        }
    ) {
        // The glyph keeps the place it had in the old narrow button: near the capsule's outer edge.
        val glyphInset = when (edge) {
            StepButtonEdge.Center -> Modifier
            StepButtonEdge.Start -> Modifier.padding(start = StepButtonGlyphInset)
            StepButtonEdge.End -> Modifier.padding(end = StepButtonGlyphInset)
        }
        if (icon != null) {
            Icon(
                imageVector = icon,
                contentDescription = null,
                tint = tint,
                modifier = glyphInset.size(20.dp)
            )
        } else if (text != null) {
            Text(
                text = text,
                style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Bold),
                color = tint,
                maxLines = 1,
                modifier = glyphInset.padding(horizontal = 4.dp)
            )
        }
    }
}

/**
 * Where a [StepButton] sits in its capsule. [Center] is a free-standing button; [Start] and [End] are the
 * capsule's end buttons, whose glyph stays near the outer edge while the touch target is a full 48dp.
 */
internal enum class StepButtonEdge { Center, Start, End }

private val StepButtonGlyphInset = 6.dp

@Composable
internal fun PersonalRecordBadge() {
    Surface(
        shape = RoundedCornerShape(percent = 50),
        // Accent fill with white text on every client (the pale dark-theme primary would not carry white).
        color = brandFillColor(),
        contentColor = Color.White
    ) {
        Row(
            modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp)
        ) {
            Icon(
                imageVector = Icons.Default.EmojiEvents,
                contentDescription = null,
                modifier = Modifier.size(14.dp)
            )
            Text(
                text = stringResource(R.string.active_workout_personal_record),
                style = MaterialTheme.typography.labelSmall,
                maxLines = 1
            )
        }
    }
}

/** Neutral tonal "Best" tag for the strongest set of a past workout; same size as [PersonalRecordBadge]. */
@Composable
internal fun BestSetBadge() {
    val tone = MaterialTheme.colorScheme.onSurfaceVariant
    Surface(
        shape = RoundedCornerShape(percent = 50),
        color = tone.copy(alpha = 0.12f),
        contentColor = tone
    ) {
        Row(
            modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp)
        ) {
            Icon(
                imageVector = Icons.Default.Star,
                contentDescription = null,
                modifier = Modifier.size(14.dp)
            )
            Text(
                text = stringResource(R.string.workout_detail_best_set_label),
                style = MaterialTheme.typography.labelSmall,
                maxLines = 1
            )
        }
    }
}
