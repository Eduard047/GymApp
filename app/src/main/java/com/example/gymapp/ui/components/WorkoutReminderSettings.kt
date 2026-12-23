package com.example.gymapp.ui.components

import android.Manifest
import android.content.pm.PackageManager
import android.content.res.Resources
import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TimePicker
import androidx.compose.material3.rememberTimePickerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.example.gymapp.GymApplication
import com.example.gymapp.R
import com.example.gymapp.auth.databaseName
import com.example.gymapp.service.workoutRemindersCanPost
import com.example.gymapp.ui.screens.openAppNotificationSettings
import com.example.gymapp.ui.theme.GymSpacing
import com.example.gymapp.util.TimeOfDayFormat
import com.example.gymapp.util.TrainingProgramStore
import com.example.gymapp.util.WorkoutReminderSettings
import com.example.gymapp.util.initialWorkoutReminderSettings
import com.example.gymapp.util.orderedWeekdays
import com.example.gymapp.util.toggledWorkoutReminderWeekdays
import com.example.gymapp.util.trainingProfileAccountKey
import com.example.gymapp.util.workoutReminderDayLabel
import java.time.Instant
import java.time.LocalTime
import java.time.ZoneId
import java.time.format.TextStyle
import java.time.temporal.WeekFields

/**
 * "Workout reminders" group of the training settings sheet. The choice is saved per account or
 * local profile and applied immediately; it is never part of the training profile or sync.
 */
@Composable
internal fun WorkoutReminderSettingsGroup(workoutsPerWeek: Int) {
    val context = LocalContext.current
    val app = context.applicationContext as? GymApplication ?: return
    val authState by app.cloudAuthManager.authState.collectAsStateWithLifecycle()
    val session = authState.session ?: return
    val ownerKey = trainingProfileAccountKey(session) ?: return
    val controller = app.workoutReminders

    var settings by remember(ownerKey) { mutableStateOf(controller.settings(ownerKey)) }
    var denied by rememberSaveable(ownerKey) { mutableStateOf(false) }
    var canPost by remember { mutableStateOf(workoutRemindersCanPost(context)) }
    var pickingTime by rememberSaveable(ownerKey) { mutableStateOf(false) }

    // Permission can change in system settings while this sheet stays open.
    val lifecycleOwner = LocalLifecycleOwner.current
    DisposableEffect(lifecycleOwner) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_RESUME) canPost = workoutRemindersCanPost(context)
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose { lifecycleOwner.lifecycle.removeObserver(observer) }
    }

    fun save(updated: WorkoutReminderSettings) {
        if (controller.save(ownerKey, updated)) settings = controller.settings(ownerKey)
    }

    fun enable() {
        denied = false
        save(
            settings?.copy(enabled = true) ?: initialWorkoutReminderSettings(
                program = TrainingProgramStore(app, session.databaseName()).load(),
                workoutsPerWeek = workoutsPerWeek,
                now = Instant.now(),
                zone = ZoneId.systemDefault()
            )
        )
    }

    val permissionLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestPermission()
    ) { granted ->
        canPost = workoutRemindersCanPost(context)
        if (granted && canPost) enable() else denied = true
    }

    val enabled = settings?.enabled == true

    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        TrainingSettingsSectionTitle(stringResource(R.string.workout_reminders_title))
        AppPanel(
            modifier = Modifier.fillMaxWidth(),
            containerColor = MaterialTheme.colorScheme.surfaceVariant
        ) {
            Column(modifier = Modifier.padding(horizontal = GymSpacing.Large, vertical = 2.dp)) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = 48.dp)
                        .toggleable(value = enabled, role = Role.Switch) { on ->
                            if (!on) {
                                denied = false
                                settings?.let { save(it.copy(enabled = false)) }
                                return@toggleable
                            }
                            canPost = workoutRemindersCanPost(context)
                            when {
                                canPost -> enable()
                                Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                                    ContextCompat.checkSelfPermission(
                                        context,
                                        Manifest.permission.POST_NOTIFICATIONS
                                    ) != PackageManager.PERMISSION_GRANTED ->
                                    permissionLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
                                else -> denied = true
                            }
                        }
                        .padding(vertical = 8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(GymSpacing.Small)
                ) {
                    Text(
                        text = stringResource(R.string.workout_reminders_toggle),
                        style = MaterialTheme.typography.bodyLarge,
                        modifier = Modifier.weight(1f)
                    )
                    Switch(checked = enabled, onCheckedChange = null, colors = gymSwitchColors())
                }
            }
        }
        val current = settings
        if (current != null && current.enabled) {
            Text(
                text = stringResource(R.string.workout_reminders_days),
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(horizontal = GymSpacing.XSmall)
            )
            ReminderWeekdays(selected = current.weekdays) { day ->
                val days = toggledWorkoutReminderWeekdays(current.weekdays, day)
                if (days != current.weekdays) save(current.copy(weekdays = days))
            }
            AppPanel(
                modifier = Modifier.fillMaxWidth(),
                containerColor = MaterialTheme.colorScheme.surfaceVariant
            ) {
                Box(modifier = Modifier.padding(horizontal = GymSpacing.Large, vertical = 2.dp)) {
                    ReminderTimeRow(current.hour, current.minute) { pickingTime = true }
                }
            }
        }
        Text(
            text = stringResource(R.string.workout_reminders_footer),
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.padding(horizontal = GymSpacing.XSmall)
        )
        if (!canPost && (enabled || denied)) {
            Column(modifier = Modifier.padding(horizontal = GymSpacing.XSmall)) {
                Text(
                    text = stringResource(R.string.workout_reminders_notifications_off),
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurface
                )
                TextButton(
                    onClick = { openAppNotificationSettings(context) },
                    modifier = Modifier.heightIn(min = 48.dp)
                ) {
                    Text(stringResource(R.string.workout_reminders_open_settings))
                }
            }
        }
    }

    val current = settings
    if (pickingTime && current != null) {
        ReminderTimeDialog(
            hour = current.hour,
            minute = current.minute,
            onDismiss = { pickingTime = false },
            onConfirm = { hour, minute ->
                pickingTime = false
                save(current.copy(hour = hour, minute = minute))
            }
        )
    }
}

@Composable
private fun ReminderTimeRow(hour: Int, minute: Int, onClick: () -> Unit) {
    val context = LocalContext.current
    val locale = LocalConfiguration.current.locales[0]
    val formatted = TimeOfDayFormat.formatTime(
        timestamp = LocalTime.of(hour, minute).toSecondOfDay() * 1000L,
        locale = locale,
        is24Hour = TimeOfDayFormat.systemUses24Hour(context),
        zoneId = ZoneId.of("UTC")
    )
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 48.dp)
            .clickable(role = Role.Button, onClick = onClick),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(GymSpacing.Small)
    ) {
        Text(
            text = stringResource(R.string.workout_reminders_time),
            style = MaterialTheme.typography.bodyLarge,
            modifier = Modifier.weight(1f)
        )
        Text(
            text = formatted,
            style = MaterialTheme.typography.bodyLarge,
            color = MaterialTheme.colorScheme.primary
        )
    }
}

/** Seven toggles starting with the phone region's first weekday; large text wraps to two rows. */
@Composable
private fun ReminderWeekdays(selected: Set<Int>, onToggle: (Int) -> Unit) {
    val locale = LocalConfiguration.current.locales[0]
    // The in-app language carries no region, so the week start follows the phone.
    val systemLocale = Resources.getSystem().configuration.locales[0]
    val days = orderedWeekdays(WeekFields.of(systemLocale).firstDayOfWeek)
    val perRow = if (LocalDensity.current.fontScale > 1.3f) 4 else 7
    Column(verticalArrangement = Arrangement.spacedBy(GymSpacing.Small)) {
        days.chunked(perRow).forEach { row ->
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(GymSpacing.XSmall)
            ) {
                row.forEach { day ->
                    val isSelected = day.value in selected
                    val fullName = day.getDisplayName(TextStyle.FULL_STANDALONE, locale)
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .heightIn(min = 48.dp)
                            .clip(RoundedCornerShape(999.dp))
                            .background(
                                if (isSelected) {
                                    MaterialTheme.colorScheme.primary.copy(alpha = 0.16f)
                                } else {
                                    MaterialTheme.colorScheme.surfaceVariant
                                }
                            )
                            .toggleable(value = isSelected, role = Role.Checkbox) { onToggle(day.value) }
                            .semantics { contentDescription = fullName },
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = workoutReminderDayLabel(day, locale),
                            style = MaterialTheme.typography.labelLarge,
                            fontWeight = if (isSelected) FontWeight.SemiBold else FontWeight.Normal,
                            color = if (isSelected) {
                                MaterialTheme.colorScheme.primary
                            } else {
                                MaterialTheme.colorScheme.onSurface
                            },
                            maxLines = 1,
                            overflow = TextOverflow.Clip,
                            modifier = Modifier.clearAndSetSemantics {}
                        )
                    }
                }
                repeat(perRow - row.size) { Spacer(Modifier.weight(1f)) }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun ReminderTimeDialog(
    hour: Int,
    minute: Int,
    onDismiss: () -> Unit,
    onConfirm: (Int, Int) -> Unit
) {
    val state = rememberTimePickerState(
        initialHour = hour,
        initialMinute = minute,
        is24Hour = TimeOfDayFormat.systemUses24Hour(LocalContext.current)
    )
    GymAlertDialog(
        onDismissRequest = onDismiss,
        title = stringResource(R.string.workout_reminders_time),
        confirmButton = {
            GymAlertDialogButton(onClick = { onConfirm(state.hour, state.minute) }) {
                Text(stringResource(R.string.action_ok))
            }
        },
        dismissButton = {
            GymAlertDialogButton(onClick = onDismiss, role = GymAlertDialogButtonRole.Cancel) {
                Text(stringResource(R.string.action_cancel))
            }
        },
        text = {
            Box(modifier = Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
                TimePicker(state = state)
            }
        }
    )
}
