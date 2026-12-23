package com.example.gymapp.widget

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.pm.PackageManager
import android.util.Log
import com.example.gymapp.GymApplication
import com.example.gymapp.auth.AccountSession
import com.example.gymapp.ui.viewmodel.buildWeeklyTrainingSummary
import com.example.gymapp.util.AppLanguageSignal
import com.example.gymapp.util.CurrentDaySignal
import com.example.gymapp.util.trainingProfileAccountKey
import com.example.gymapp.util.withAppLanguage
import java.time.LocalDate
import java.time.ZoneId
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.FlowPreview
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.debounce
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

private const val DEBOUNCE_MILLIS = 500L
private const val TAG = "HomeWidget"

/**
 * Keeps the home-screen widget's snapshot in step with the active owner. Workout data is read and
 * watched only while a widget is placed; the next title comes from the Today screen.
 */
internal class HomeWidgetController(
    private val app: GymApplication,
    private val scope: CoroutineScope
) {
    private val store by lazy { HomeWidgetStore(app) }
    private val revision = MutableStateFlow(0L)

    @OptIn(FlowPreview::class)
    fun start() {
        // Undispatched on the main thread: another owner's snapshot is gone before any new UI.
        scope.launch(start = CoroutineStart.UNDISPATCHED) {
            app.cloudAuthManager.authState
                .map { it.session }
                .distinctUntilChanged()
                .collect { session ->
                    guarded("owner change") {
                        if (store.bind(trainingProfileAccountKey(session))) redrawLater()
                    }
                    revision.update { it + 1 }
                }
        }
        scope.launch(Dispatchers.IO) {
            revision.collectLatest {
                guardedSuspending("follow") {
                    val session = app.cloudAuthManager.authState.value.session ?: return@guardedSuspending
                    if (widgetIds().isEmpty()) return@guardedSuspending
                    val repository = app.repositoryFor(session)
                    combine(
                        repository.observeActiveWorkout().map { it != null },
                        repository.observeSessions(),
                        app.trainingProfileManager.profile,
                        AppLanguageSignal.tag,
                        CurrentDaySignal.state
                    ) { _, _, _, _, _ -> }
                        .debounce(DEBOUNCE_MILLIS)
                        .collect { refresh() }
                }
            }
        }
    }

    /** The app came to the front, or a widget was added: watch and write again. */
    fun invalidate() {
        revision.update { it + 1 }
    }

    /** The title Today's main card shows for [session]; kept even while no widget is placed. */
    fun publishTodayTitle(session: AccountSession?, titleKey: String?) {
        val owner = trainingProfileAccountKey(session) ?: return
        if (owner != trainingProfileAccountKey(app.cloudAuthManager.authState.value.session)) return
        scope.launch(Dispatchers.IO) {
            guarded("title") {
                val title = HomeWidgetTitle(
                    key = titleKey,
                    savedEpochDay = LocalDate.now().toEpochDay(),
                    todayOnly = homeWidgetTitleIsTodayOnly(titleKey)
                )
                if (store.writeTitle(owner, title)) redraw()
            }
        }
    }

    /** Profile or account deletion. */
    fun eraseOwner(databaseName: String): Boolean {
        val erased = store.eraseOwner(databaseName)
        redrawLater()
        return erased
    }

    /** Writes the week part from the app's data, then redraws. */
    suspend fun refresh() = withContext(Dispatchers.IO) {
        guardedSuspending("refresh") {
            val session = app.cloudAuthManager.authState.value.session
            val owner = trainingProfileAccountKey(session)
            val hasWidgets = widgetIds().isNotEmpty()
            // The profile follows the account on the main thread; never pair it with another owner.
            if (session != null && owner != null && hasWidgets &&
                app.trainingProfileManager.activeBinding == owner
            ) {
                val repository = app.repositoryFor(session)
                val summary = buildWeeklyTrainingSummary(
                    sessions = repository.observeSessions().first(),
                    targetTrainingDays = app.trainingProfileManager.profile.value.workoutsPerWeek,
                    nowMillis = System.currentTimeMillis(),
                    zoneId = ZoneId.systemDefault()
                )
                val week = HomeWidgetWeek(
                    trainedEpochDays = summary.days.filter { it.isCompleted }.map { it.date.toEpochDay() },
                    weeklyTarget = summary.targetTrainingDays,
                    active = repository.observeActiveWorkout().first() != null,
                    language = app.withAppLanguage().resources.configuration.locales[0].toLanguageTag()
                )
                if (store.writeWeek(owner, week)) redraw()
            }
        }
    }

    private fun redrawLater() {
        scope.launch(Dispatchers.IO) { redraw() }
    }

    /** Draws every placed widget from the snapshot and keeps the midnight redraw set up. */
    @Synchronized
    fun redraw() {
        guarded("redraw") {
            val ids = widgetIds()
            setTimeReceiverEnabled(ids.isNotEmpty())
            if (ids.isEmpty()) {
                cancelMidnightRedraw(app)
                return@guarded
            }
            val manager = AppWidgetManager.getInstance(app) ?: return@guarded
            val snapshot = store.read()
            ids.forEach { drawHomeWidget(app, manager, it, snapshot) }
            scheduleMidnightRedraw(app)
        }
    }

    private fun widgetIds(): IntArray = AppWidgetManager.getInstance(app)
        ?.getAppWidgetIds(ComponentName(app, HomeWidgetProvider::class.java))
        ?: IntArray(0)

    /** Only a user with a widget has the app started by a clock, zone or language change. */
    private fun setTimeReceiverEnabled(enabled: Boolean) {
        val receiver = ComponentName(app, HomeWidgetRedrawReceiver::class.java)
        val state = if (enabled) {
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED
        } else {
            PackageManager.COMPONENT_ENABLED_STATE_DEFAULT
        }
        if (app.packageManager.getComponentEnabledSetting(receiver) == state) return
        app.packageManager.setComponentEnabledSetting(receiver, state, PackageManager.DONT_KILL_APP)
    }

    private inline fun guarded(step: String, block: () -> Unit) {
        try {
            block()
        } catch (cancellation: CancellationException) {
            throw cancellation
        } catch (error: Exception) {
            Log.w(TAG, "Home widget step failed: $step", error)
        }
    }

    private suspend fun guardedSuspending(step: String, block: suspend () -> Unit) {
        try {
            block()
        } catch (cancellation: CancellationException) {
            throw cancellation
        } catch (error: Exception) {
            Log.w(TAG, "Home widget step failed: $step", error)
        }
    }
}
