package com.example.gymapp

import android.content.BroadcastReceiver
import android.content.Intent
import android.content.res.Configuration
import android.os.Build
import android.os.Bundle
import com.example.gymapp.util.AppLanguageSignal
import com.example.gymapp.util.CurrentDaySignal
import android.util.Log
import androidx.activity.compose.setContent
import androidx.appcompat.app.AppCompatActivity
import androidx.core.view.WindowCompat
import androidx.lifecycle.lifecycleScope
import com.example.gymapp.auth.AuthCallbackKind
import com.example.gymapp.auth.authErrorText
import com.example.gymapp.data.repository.IncomingSharedWorkoutUrl
import com.example.gymapp.data.repository.SharedWorkoutLink
import com.example.gymapp.data.repository.SharedWorkoutOfferResult
import com.example.gymapp.navigation.GymAppRoot
import com.example.gymapp.service.ACTION_OPEN_WORKOUT_REMINDER
import com.example.gymapp.service.isOpenActiveWorkoutAction
import com.example.gymapp.service.isStartWorkoutShortcutAction
import com.example.gymapp.service.shouldRequestStartWorkoutShortcut
import com.example.gymapp.service.shouldRequestOpenActiveWorkout
import com.example.gymapp.ui.theme.GymAppTheme
import com.example.gymapp.uiaudit.UiAuditHooks
import kotlinx.coroutines.launch

class MainActivity : AppCompatActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        // Leave the launch theme (pre-12 window-background mark) before the decor is built.
        setTheme(R.style.Theme_GymApp)
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            // The in-app splash continues the platform splash at the same mark, size and
            // color, so skip the system's zoom/fade exit and hand off with no motion.
            splashScreen.setOnExitAnimationListener { it.remove() }
        }

        val app = application as GymApplication
        runCatching {
            app.languageManager.applySavedLanguage()
        }.onFailure { throwable ->
            Log.e("MainActivity", "Failed to apply saved language", throwable)
        }
        AppLanguageSignal.refresh()

        handleIncomingIntent(intent, restoredInstance = savedInstanceState != null)
        UiAuditHooks.handleIntent(this, intent)

        configureEdgeToEdge()
        setContent {
            GymAppTheme {
                GymAppRoot(
                    repositoryProvider = app::repositoryFor,
                    authManager = app.cloudAuthManager,
                    languageManager = app.languageManager,
                    restTimerController = app.restTimerController,
                    sharedWorkoutInbox = app.sharedWorkoutInbox,
                    pushManager = app.pushManager,
                    conversionAnalytics = app.conversionAnalytics,
                    pushNavigationInbox = app.pushNavigationInbox,
                    activeWorkoutOpenInbox = app.activeWorkoutOpenInbox
                )
            }
        }
    }

    private fun configureEdgeToEdge() {
        WindowCompat.setDecorFitsSystemWindows(window, false)
        val isDarkTheme =
            resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK ==
                Configuration.UI_MODE_NIGHT_YES
        WindowCompat.getInsetsController(window, window.decorView).run {
            isAppearanceLightStatusBars = !isDarkTheme
            isAppearanceLightNavigationBars = !isDarkTheme
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIncomingIntent(intent)
        UiAuditHooks.handleIntent(this, intent)
    }

    private var currentDayReceiver: BroadcastReceiver? = null

    override fun onStart() {
        super.onStart()
        currentDayReceiver = CurrentDaySignal.register(this)
        (application as GymApplication).workoutReminders.onActivityStarted()
        (application as GymApplication).homeWidget.invalidate()
    }

    override fun onStop() {
        currentDayReceiver?.let { CurrentDaySignal.unregister(this, it) }
        currentDayReceiver = null
        (application as GymApplication).workoutReminders.onActivityStopped()
        super.onStop()
    }

    override fun onResume() {
        super.onResume()
        CurrentDaySignal.refresh()
        (application as GymApplication).pushManager.refreshSystemState()
    }

    private fun handleIncomingIntent(intent: Intent?, restoredInstance: Boolean = false) {
        if (isOpenActiveWorkoutAction(intent?.action)) {
            // Notification tap: the root UI opens the active workout if one exists. A
            // recreated instance (rotation, language/theme change) replays the same launch
            // intent and must not re-open the screen the user already left.
            if (shouldRequestOpenActiveWorkout(intent?.action, restoredInstance)) {
                (application as GymApplication).activeWorkoutOpenInbox.request()
            }
            return
        }
        if (intent?.action == ACTION_OPEN_WORKOUT_REMINDER) {
            // Same replay guard as above: recreation must not jump back to Today.
            if (!restoredInstance) {
                (application as GymApplication).activeWorkoutOpenInbox.requestToday()
            }
            return
        }
        if (isStartWorkoutShortcutAction(intent?.action)) {
            // Launcher shortcut: routed by the root UI (active workout / editor / plain launch).
            if (shouldRequestStartWorkoutShortcut(intent?.action, restoredInstance)) {
                (application as GymApplication).activeWorkoutOpenInbox.requestStartShortcut()
            }
            return
        }
        if (intent != null && intent.action?.startsWith(PUSH_TAP_ACTION_PREFIX) == true) {
            val app = application as GymApplication
            app.pushManager.consumeNotificationTap(intent)?.let(app.pushNavigationInbox::offer)
            return
        }
        val uri = intent?.data
        if (uri != null) {
            when (
                val sharedWorkout = SharedWorkoutLink.parseIncomingUrl(
                    rawUrl = uri.toString(),
                    customScheme = BuildConfig.AUTH_CALLBACK_SCHEME
                )
            ) {
                IncomingSharedWorkoutUrl.NotSharedWorkout -> Unit
                IncomingSharedWorkoutUrl.InvalidSharedWorkout -> {
                    intent.data = null
                    (application as GymApplication).toastController
                        .post(getString(R.string.message_shared_workout_invalid))
                    return
                }
                is IncomingSharedWorkoutUrl.Valid -> {
                    // Do not retain a potentially large attacker-controlled template URI on the
                    // exported Activity. The bounded immutable plan is handed to the UI instead.
                    intent.data = null
                    val app = application as GymApplication
                    if (app.sharedWorkoutInbox.offer(sharedWorkout.plan) == SharedWorkoutOfferResult.Busy) {
                        app.toastController.post(getString(R.string.message_shared_workout_preview_busy))
                    }
                    return
                }
            }
        }
        handleAuthRedirect(intent)
    }

    private fun handleAuthRedirect(intent: Intent?) {
        val uri = intent?.data ?: return
        val productionHttpsCallback = uri.scheme.equals("https", ignoreCase = true) &&
            uri.host.equals("gymapptracker.com", ignoreCase = true) &&
            uri.port == -1 && uri.userInfo == null &&
            uri.path == "/auth/android-callback.html"
        val nonProductionCallback = BuildConfig.APPLICATION_ID != "com.setforge.gymapp" &&
            uri.scheme == BuildConfig.AUTH_CALLBACK_SCHEME &&
            uri.host == "auth" && uri.path == "/callback"
        if (!productionHttpsCallback && !nonProductionCallback) {
            return
        }
        // Do not retain token-bearing implicit callback data on the Activity intent.
        intent.data = null

        val app = application as GymApplication
        app.cloudAuthManager.setLoading(true)
        lifecycleScope.launch {
            runCatching {
                app.cloudAuthManager.completeAuthCallback(uri)
            }.onSuccess { result ->
                val messageResource = when (result.kind) {
                    AuthCallbackKind.PasswordRecovery ->
                        R.string.auth_recovery_verified
                    AuthCallbackKind.EmailConfirmation ->
                        R.string.auth_message_email_confirmed
                }
                app.toastController.post(getString(messageResource))
            }.onFailure { throwable ->
                app.cloudAuthManager.setMessage(
                    authErrorText(throwable, R.string.auth_message_callback_failed)
                )
            }
        }
    }
}

private const val PUSH_TAP_ACTION_PREFIX = "com.setforge.gymapp.action.PUSH_TAP."
