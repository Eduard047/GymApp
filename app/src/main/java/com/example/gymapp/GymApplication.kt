package com.example.gymapp

import android.app.Application
import android.content.Context
import com.example.gymapp.analytics.ConversionAnalytics
import com.example.gymapp.auth.AccountSession
import com.example.gymapp.auth.CloudAccountDeletionJournal
import com.example.gymapp.auth.CloudAuthManager
import com.example.gymapp.auth.LocalDatabaseBindingStore
import com.example.gymapp.auth.PendingLocalProfileDeletion
import com.example.gymapp.auth.databaseName
import com.example.gymapp.auth.recoverPendingLocalProfileDeletion
import com.example.gymapp.auth.recoverPendingCloudAccountDeletion
import com.example.gymapp.data.database.GymDatabase
import com.example.gymapp.data.repository.GymRepository
import com.example.gymapp.data.repository.LiveWorkoutSidecarStore
import com.example.gymapp.data.repository.SharedWorkoutInbox
import com.example.gymapp.garmin.GarminSyncManager
import com.example.gymapp.push.AndroidPushManager
import com.example.gymapp.push.PushNavigationInbox
import com.example.gymapp.sync.CloudSyncBaselineStore
import com.example.gymapp.sync.WorkoutCloudSyncStateStore
import com.example.gymapp.sync.CloudSyncStatusStore
import com.example.gymapp.ui.components.GymToastController
import com.example.gymapp.ui.media.ExerciseMediaStore
import com.example.gymapp.ui.screens.clearPrivateBackupShareArtifacts
import com.example.gymapp.util.HapticsPreference
import com.example.gymapp.util.KeepScreenOnPreference
import com.example.gymapp.util.LanguageManager
import com.example.gymapp.util.RestTimerController
import com.example.gymapp.util.TrainingGuidanceManager
import com.example.gymapp.util.TrainingProfileManager
import com.example.gymapp.wearsync.PhoneWearSyncManager
import java.io.File
import java.util.concurrent.ConcurrentHashMap
import android.util.Log
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineExceptionHandler
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.collect
import kotlinx.coroutines.launch

class GymApplication : Application() {
    private val repositories = ConcurrentHashMap<String, GymRepository>()
    private val localDatabaseBindingStore by lazy { LocalDatabaseBindingStore(this) }
    private val cloudAccountDeletionJournal by lazy { CloudAccountDeletionJournal(this) }
    private val liveWorkoutSidecarStore by lazy { LiveWorkoutSidecarStore(this) }
    private val applicationScope = CoroutineScope(
        SupervisorJob() + Dispatchers.Main.immediate + CoroutineExceptionHandler { _, error ->
            Log.e(TAG, "Unhandled application background failure", error)
        }
    )
    val legacyRepository: GymRepository by lazy { repositoryFor(null) }
    val cloudAuthManager: CloudAuthManager by lazy {
        CloudAuthManager(
            context = this,
            localDatabaseMaterializerOverride = ::materializeLocalDatabaseForAuthentication,
            localDatabaseRollbackOverride = ::rollbackNewLocalDatabaseForAuthentication
        )
    }
    val languageManager: LanguageManager by lazy { LanguageManager(this) }
    val conversionAnalytics: ConversionAnalytics by lazy { ConversionAnalytics(this) }
    val hapticsPreference: HapticsPreference by lazy { HapticsPreference(this) }
    val keepScreenOnPreference: KeepScreenOnPreference by lazy { KeepScreenOnPreference(this) }
    val restEndAlertPreference: com.example.gymapp.util.RestEndAlertPreference by lazy {
        com.example.gymapp.util.RestEndAlertPreference(this)
    }
    val trainingProfileManager: TrainingProfileManager by lazy { TrainingProfileManager(this) }
    val trainingGuidanceManager: TrainingGuidanceManager by lazy { TrainingGuidanceManager(this) }
    val restTimerController: RestTimerController by lazy { RestTimerController(this) }
    val garminSyncManager: GarminSyncManager by lazy { GarminSyncManager(this) }
    internal val phoneWearSyncManager: PhoneWearSyncManager by lazy { PhoneWearSyncManager(this) }
    internal val sharedWorkoutInbox = SharedWorkoutInbox()
    /** App-level toast queue; the Activity posts to it and the root `GymToastHost` draws it. */
    internal val toastController = GymToastController()
    internal val pushNavigationInbox = PushNavigationInbox()
    internal val activeWorkoutOpenInbox = com.example.gymapp.service.ActiveWorkoutOpenInbox()
    internal val workoutReminders: com.example.gymapp.service.WorkoutReminderController by lazy {
        com.example.gymapp.service.WorkoutReminderController(this, applicationScope)
    }
    internal val homeWidget: com.example.gymapp.widget.HomeWidgetController by lazy {
        com.example.gymapp.widget.HomeWidgetController(this, applicationScope)
    }
    internal val pushManager: AndroidPushManager by lazy {
        AndroidPushManager(this, cloudAuthManager, pushNavigationInbox)
    }

    override fun onCreate() {
        super.onCreate()
        hapticsPreference
        val authManager = cloudAuthManager
        val profileManager = trainingProfileManager
        val guidanceManager = trainingGuidanceManager
        val timerController = restTimerController
        val garminManager = garminSyncManager
        val nativePushManager = pushManager
        val reminders = workoutReminders
        val pendingAccountDeletions = cloudAccountDeletionJournal.pending()
        val pendingLocalProfileDeletion = authManager.pendingLocalProfileDeletion()
        applicationScope.launch(start = CoroutineStart.UNDISPATCHED) {
            var notificationAccountKey: String? = null
            var hasNotificationAccount = false
            authManager.authState.collect { state ->
                runGuarded("active workout notification") {
                    val nextKey = com.example.gymapp.util.restTimerAccountKey(state.session)
                    if (com.example.gymapp.service.shouldClearActiveWorkoutNotification(
                            notificationAccountKey,
                            hasNotificationAccount,
                            nextKey
                        )
                    ) {
                        com.example.gymapp.service.ActiveWorkoutNotifier.cancel(this@GymApplication)
                        // A tap still waiting (signed out / password update) belongs to the old account.
                        activeWorkoutOpenInbox.clear()
                    }
                    notificationAccountKey = nextKey
                    hasNotificationAccount = true
                }
                // Corrupt prefs or IO in one manager must not kill the collector (and the process).
                runGuarded("profile switchAccount") { profileManager.switchAccount(state.session) }
                runGuarded("guidance switchAccount") { guidanceManager.switchAccount(state.session) }
                runGuarded("timer switchAccount") { timerController.switchAccount(state.session) }
            }
        }
        if (pendingAccountDeletions.isNotEmpty()) {
            applicationScope.launch(Dispatchers.IO) {
                val baselineStore = CloudSyncBaselineStore(this@GymApplication)
                val workoutSyncStateStore = WorkoutCloudSyncStateStore(this@GymApplication)
                val syncStatusStore = CloudSyncStatusStore(this@GymApplication)
                pendingAccountDeletions.forEach { record ->
                    recoverPendingCloudAccountDeletion(
                        record = record,
                        clearRoom = {
                            repositoryForDatabaseNames(
                                logicalDatabaseName = record.databaseName,
                                physicalDatabaseName = record.databaseName
                            ).clearAllAccountData()
                        },
                        clearBaseline = {
                            val baselineCleared = baselineStore.clear(record.userId)
                            val mergeStateCleared = workoutSyncStateStore.clear(record.userId)
                            baselineCleared && mergeStateCleared
                        },
                        clearTrainingProfile = {
                            val profileCleared = profileManager.clearAccountByDatabaseName(
                                record.databaseName
                            )
                            val guidanceCleared = guidanceManager.clearAccountByDatabaseName(
                                record.databaseName
                            )
                            val programCleared = com.example.gymapp.util.TrainingProgramStore(
                                this@GymApplication,
                                record.databaseName
                            ).clear()
                            val remindersCleared = reminders.store.clear(record.databaseName)
                            val widgetCleared = homeWidget.eraseOwner(record.databaseName)
                            profileCleared && guidanceCleared && programCleared && remindersCleared &&
                                widgetCleared
                        },
                        clearSyncStatus = { syncStatusStore.clear(record.userId) },
                        clearCustomMedia = {
                            ExerciseMediaStore.clearOwner(
                                this@GymApplication,
                                record.databaseName
                            )
                        },
                        clearBackupShares = {
                            clearPrivateBackupShareArtifacts(
                                File(cacheDir, "backup-share"),
                                record.databaseName
                            )
                        },
                        clearRestTimers = {
                            timerController.clearAccount(
                                record.databaseName,
                                record.sessionGeneration
                            )
                        },
                        clearLiveState = {
                            clearCloudAccountLiveState(record.userId)
                        },
                        clearGarminState = {
                            garminManager.clearCloudAccountLocalState(
                                record.userId,
                                record.sessionGeneration
                            )
                        },
                        clearJournal = cloudAccountDeletionJournal::clear,
                        clearWearState = {
                            runGuarded("deleted account wear cleanup") {
                                if (!phoneWearSyncManager.forgetDeletedCloudAccount(record.userId)) {
                                    Log.w(TAG, "Deleted account wear cleanup not committed")
                                }
                            }
                        }
                    )
                }
            }
        }
        pendingLocalProfileDeletion?.let { record ->
            applicationScope.launch(Dispatchers.IO) {
                clearPendingLocalProfileDeletion(record)
            }
        }
        runGuarded("workout reminders") { reminders.start() }
        // After the account collector above: the training profile has switched before this runs.
        runGuarded("home widget") { homeWidget.start() }
        garminManager.initialize()
        phoneWearSyncManager.initialize()
        nativePushManager.initialize()
        runGuarded("conversion analytics") { conversionAnalytics.applyStoredChoice() }
    }

    private inline fun runGuarded(step: String, block: () -> Unit) {
        try {
            block()
        } catch (cancellation: CancellationException) {
            throw cancellation
        } catch (error: Exception) {
            Log.e(TAG, "Account switch step failed: $step", error)
        }
    }

    fun repositoryFor(session: AccountSession?): GymRepository {
        val logicalDatabaseName = session?.databaseName() ?: "gym_database"
        val physicalDatabaseName = when (session) {
            is AccountSession.Local -> localDatabaseBindingStore.physicalDatabaseName(session)
            else -> logicalDatabaseName
        }
        val repository = repositoryForDatabaseNames(logicalDatabaseName, physicalDatabaseName)
        repository.bindLiveWorkoutReservationGuard(
            sidecarStore = liveWorkoutSidecarStore.takeIf { session is AccountSession.Cloud },
            userId = (session as? AccountSession.Cloud)?.userId
        )
        if (session is AccountSession.Local) {
            // Force Room to create/open the exact journal-bound file before clearing the
            // durable one-shot creation marker. A process death before this point resumes
            // only through the matching auth + saved-profile identity on the next launch.
            repository.openDatabaseForAccountActivation()
            check(localDatabaseBindingStore.finalizeMaterializedSession(session)) {
                "The local database activation journal could not be finalized."
            }
        }
        return repository
    }

    suspend fun deleteCurrentLocalProfile(expectedSession: AccountSession.Local): Boolean =
        kotlinx.coroutines.withContext(Dispatchers.IO) {
            val record = cloudAuthManager.prepareLocalProfileDeletion(expectedSession)
            clearPendingLocalProfileDeletion(record)
        }

    internal fun clearCloudAccountLiveState(userId: String): Boolean {
        val liveCleared = liveWorkoutSidecarStore.clearCloudAccountLocalState(userId)
        val socialRequestsCleared =
            cloudAuthManager.clearCloudAccountSocialWorkoutRequestState(userId)
        return liveCleared && socialRequestsCleared
    }

    private fun clearPendingLocalProfileDeletion(
        record: PendingLocalProfileDeletion
    ): Boolean = recoverPendingLocalProfileDeletion(
        record = record,
        // Sidecar cleanup is intentionally part of this durable retry pipeline.
        // prepareLocalProfileDeletion never destroys it before auth is signed out.
        clearLiveSidecar = {
            cloudAuthManager.clearPendingLocalProfileDeletionSidecar(record)
        },
        clearDatabase = { captured ->
            repositories.remove(captured.logicalDatabaseName)
            GymDatabase.closeInstance(captured.physicalDatabaseName)
            deleteDatabase(captured.physicalDatabaseName) ||
                !getDatabasePath(captured.physicalDatabaseName).exists()
        },
        clearTrainingProfile = { owner ->
            val profileCleared = trainingProfileManager.clearAccountByDatabaseName(owner)
            val programCleared = com.example.gymapp.util.TrainingProgramStore(this, owner).clear()
            val remindersCleared = workoutReminders.store.clear(owner)
            val widgetCleared = homeWidget.eraseOwner(owner)
            profileCleared && programCleared && remindersCleared && widgetCleared
        },
        clearTrainingGuidance = trainingGuidanceManager::clearAccountByDatabaseName,
        clearCustomMedia = { owner -> ExerciseMediaStore.clearOwner(this, owner) },
        clearBackupShares = { owner ->
            clearPrivateBackupShareArtifacts(File(cacheDir, "backup-share"), owner)
        },
        clearRestTimers = restTimerController::clearLocalAccount,
        finalizeIdentity = cloudAuthManager::finalizeLocalProfileDeletion,
        clearWatchState = { owner ->
            // Best-effort and independent: a failure of one never skips the other.
            runGuarded("deleted profile garmin cleanup") {
                if (!garminSyncManager.clearLocalProfileLocalState(owner)) {
                    Log.w(TAG, "Deleted profile Garmin cleanup not committed")
                }
            }
            runGuarded("deleted profile wear cleanup") {
                if (!phoneWearSyncManager.forgetDeletedLocalProfile(owner)) {
                    Log.w(TAG, "Deleted profile wear cleanup not committed")
                }
            }
        }
    )

    private fun materializeLocalDatabaseForAuthentication(databaseName: String): Boolean =
        runCatching {
            repositoryForDatabaseNames(databaseName, databaseName).openDatabaseForAccountActivation()
            getDatabasePath(databaseName).isFile
        }.getOrDefault(false)

    private fun rollbackNewLocalDatabaseForAuthentication(databaseName: String): Boolean {
        repositories.remove(databaseName)
        GymDatabase.closeInstance(databaseName)
        return deleteDatabase(databaseName) || !getDatabasePath(databaseName).exists()
    }

    private fun repositoryForDatabaseNames(
        logicalDatabaseName: String,
        physicalDatabaseName: String
    ): GymRepository = repositories.computeIfAbsent(logicalDatabaseName) {
        GymRepository(GymDatabase.getInstance(this, physicalDatabaseName))
    }

    private companion object {
        const val TAG = "GymApplication"
    }
}

val Context.gymApplication: GymApplication
    get() = applicationContext as GymApplication
