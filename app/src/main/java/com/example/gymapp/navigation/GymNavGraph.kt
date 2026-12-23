package com.example.gymapp.navigation

import com.example.gymapp.util.TrainingProfile
import androidx.compose.runtime.mutableIntStateOf
import androidx.activity.result.contract.ActivityResultContracts
import androidx.activity.compose.rememberLauncherForActivityResult
import android.os.Build
import android.Manifest
import android.content.Intent
import android.net.Uri
import android.provider.DocumentsContract
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleOut
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.calculateEndPadding
import androidx.compose.foundation.layout.calculateStartPadding
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.windowInsetsTopHeight
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.material3.TopAppBarScrollBehavior
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.runtime.CompositionLocalProvider
import com.example.gymapp.ui.components.AppleBackButton
import com.example.gymapp.ui.components.AppleNavigationBar
import com.example.gymapp.ui.components.AppleTabBar
import com.example.gymapp.ui.components.AppleTabItem
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.hideFromAccessibility
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.LifecycleResumeEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.example.gymapp.widget.homeWidgetTitleKey
import androidx.navigation.NavBackStackEntry
import androidx.navigation.NavType
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.currentBackStackEntryAsState
import androidx.navigation.compose.rememberNavController
import androidx.navigation.navArgument
import com.example.gymapp.R
import com.example.gymapp.auth.AccountSession
import com.example.gymapp.auth.CloudAccountDeletionSessionDisposition
import com.example.gymapp.auth.CloudAuthManager
import com.example.gymapp.auth.PasswordReauthenticationRequiredException
import com.example.gymapp.auth.SocialFriend
import com.example.gymapp.auth.activeCloudSessionFor
import com.example.gymapp.analytics.ConversionAnalytics
import com.example.gymapp.auth.authErrorText
import com.example.gymapp.auth.databaseName
import com.example.gymapp.auth.hasAnotherBoundedPage
import com.example.gymapp.auth.requiresEmailConfirmation
import com.example.gymapp.auth.shouldRetireCloudAccountDeletionJournal
import com.example.gymapp.data.repository.BackupOwner
import com.example.gymapp.data.repository.canonicalWorkoutPayloadDigest
import com.example.gymapp.data.repository.currentDiagnosticsContext
import com.example.gymapp.gymApplication
import com.example.gymapp.data.repository.GymRepository
import com.example.gymapp.data.repository.LiveWorkoutDraftSendReceipt
import com.example.gymapp.data.repository.LiveWorkoutSidecarStore
import com.example.gymapp.data.repository.PendingSharedWorkout
import com.example.gymapp.data.repository.SharedWorkoutInbox
import com.example.gymapp.data.repository.SharedWorkoutLink
import com.example.gymapp.data.repository.SharedWorkoutPlan
import com.example.gymapp.data.repository.handOffFirstWorkoutNavigation
import com.example.gymapp.data.repository.handOffSkippedFirstWorkoutNavigation
import com.example.gymapp.push.AndroidPushManager
import com.example.gymapp.push.PushNavigationInbox
import com.example.gymapp.push.PushNavigationTarget
import com.example.gymapp.push.SocialPushType
import com.example.gymapp.push.matchesSession
import com.example.gymapp.ui.components.FIRST_RUN_TUTORIAL_STEPS
import com.example.gymapp.ui.components.FIRST_RUN_TUTORIAL_VERSION
import com.example.gymapp.ui.components.AnalyticsConsentDialog
import com.example.gymapp.ui.components.FirstRunTutorialOverlay
import com.example.gymapp.ui.components.TutorialAnchorRegistry
import com.example.gymapp.ui.components.TutorialTarget
import com.example.gymapp.ui.components.tutorialAnchor
import com.example.gymapp.ui.screens.AddWorkoutScreen
import com.example.gymapp.ui.components.ContinueWorkoutBar
import com.example.gymapp.ui.components.GymToastDuration
import com.example.gymapp.ui.components.GymToastHost
import com.example.gymapp.ui.components.GymToastResult
import com.example.gymapp.ui.components.gymDrillEnter
import com.example.gymapp.ui.components.gymGlassSource
import com.example.gymapp.ui.components.gymDrillExit
import com.example.gymapp.ui.components.gymDrillPopEnter
import com.example.gymapp.ui.components.gymDrillPopExit
import com.example.gymapp.ui.components.gymTabEnter
import com.example.gymapp.ui.components.gymTabExit
import com.example.gymapp.ui.components.rememberGymHazeState
import com.example.gymapp.ui.components.rememberReduceMotion
import com.example.gymapp.ui.components.LocalGymToastController
import com.example.gymapp.ui.components.shouldShowContinueWorkoutBar
import com.example.gymapp.ui.screens.ActiveWorkoutFinishAction
import com.example.gymapp.ui.screens.ActiveWorkoutOverflowMenu
import com.example.gymapp.ui.screens.ActiveWorkoutScreen
import com.example.gymapp.ui.screens.ActiveWorkoutToolbarState
import com.example.gymapp.ui.screens.AppIntroSplash
import com.example.gymapp.ui.screens.AuthScreen
import com.example.gymapp.ui.screens.CLOUD_SYNC_CONFLICT_BACKUP_FILE_NAME
import com.example.gymapp.ui.screens.CloudSyncConflictDialog
import com.example.gymapp.ui.screens.writeCloudSyncConflictBackup
import com.example.gymapp.ui.screens.clearPrivateBackupShareArtifacts
import com.example.gymapp.ui.screens.ExerciseListScreen
import com.example.gymapp.ui.screens.FriendDetailScreen
import com.example.gymapp.ui.screens.FriendWorkoutPickerSheet
import com.example.gymapp.ui.screens.ExerciseProgressScreen
import com.example.gymapp.ui.screens.GymBackground
import com.example.gymapp.ui.screens.MissionsScreen
import com.example.gymapp.ui.screens.ProfileScreen
import com.example.gymapp.ui.screens.FinishedLiveWorkoutDialog
import com.example.gymapp.ui.screens.ProgressHubScreen
import com.example.gymapp.ui.screens.RanksScreen
import com.example.gymapp.ui.screens.retainedDraftSummary
import com.example.gymapp.review.ReviewPromptRequester
import com.example.gymapp.ui.screens.PostWorkoutSummaryScreen
import com.example.gymapp.ui.screens.PasswordUpdateScreen
import com.example.gymapp.ui.screens.WorkoutDetailScreen
import com.example.gymapp.ui.screens.WorkoutListScreen
import com.example.gymapp.ui.screens.WorkoutShareSheet
import com.example.gymapp.ui.screens.shareWorkoutUrl
import com.example.gymapp.ui.viewmodel.AddWorkoutViewModel
import com.example.gymapp.ui.viewmodel.HealthDataViewModel
import com.example.gymapp.ui.viewmodel.WearWatchViewModel
import com.example.gymapp.ui.viewmodel.ActiveWorkoutViewModel
import com.example.gymapp.ui.viewmodel.activeWorkoutFocus
import com.example.gymapp.ui.viewmodel.ExerciseListViewModel
import com.example.gymapp.ui.viewmodel.ExerciseProgressViewModel
import com.example.gymapp.ui.viewmodel.FriendsViewModel
import com.example.gymapp.ui.viewmodel.FriendsUiState
import com.example.gymapp.ui.viewmodel.LiveWorkoutUiState
import com.example.gymapp.ui.viewmodel.LiveWorkoutDraftSendRequest
import com.example.gymapp.ui.viewmodel.LiveWorkoutViewModel
import com.example.gymapp.ui.viewmodel.RepeatLastWorkoutStart
import com.example.gymapp.ui.viewmodel.PostWorkoutSummaryViewModel
import com.example.gymapp.ui.viewmodel.RetainedWorkoutDraftFingerprint
import com.example.gymapp.ui.viewmodel.durableDigest
import com.example.gymapp.ui.viewmodel.WorkoutDetailViewModel
import com.example.gymapp.ui.viewmodel.WorkoutListSurface
import com.example.gymapp.ui.viewmodel.WorkoutListViewModel
import com.example.gymapp.ui.viewmodel.TodayFriendTapAction
import com.example.gymapp.ui.viewmodel.TodayFriendEntryState
import com.example.gymapp.ui.viewmodel.TodayFriendChoice
import com.example.gymapp.ui.screens.ProfileFocusRequest
import com.example.gymapp.ui.media.ExerciseMediaStore
import com.example.gymapp.auth.FriendGhost
import com.example.gymapp.auth.loadFriendGhosts
import com.example.gymapp.sync.PhoneSyncClient
import com.example.gymapp.sync.ActivityOnlyWorkoutCloudBaseline
import com.example.gymapp.sync.ActivityOnlyWorkoutReadResult
import com.example.gymapp.sync.ActivityOnlyWorkoutSyncDeferredException
import com.example.gymapp.sync.CloudSnapshotApplyDecision
import com.example.gymapp.sync.CloudSyncConflictSnapshot
import com.example.gymapp.sync.CloudSyncBaselineStore
import com.example.gymapp.sync.CloudSyncPhase
import com.example.gymapp.sync.CloudSyncStatusStore
import com.example.gymapp.sync.CloudSyncUiStatus
import com.example.gymapp.sync.attachSharedCloudExtensions
import com.example.gymapp.sync.cloudSnapshotApplyDecision
import com.example.gymapp.sync.cloudSyncUiStatus
import com.example.gymapp.sync.isCanonicalSharedCloudEnvelope
import com.example.gymapp.sync.isSharedCloudStateCandidate
import com.example.gymapp.sync.prepareSharedCloudState
import com.example.gymapp.sync.syncActivityOnlyWorkoutSidecar
import com.example.gymapp.sync.workoutDurationSyncItems
import com.example.gymapp.sync.runCurrentCloudSyncConflictAction
import com.example.gymapp.sync.WorkoutCloudMerge
import com.example.gymapp.sync.WorkoutCloudSyncState
import com.example.gymapp.sync.WorkoutCloudSyncStateStore
import com.example.gymapp.sync.WorkoutLocalChangeTracker
import com.example.gymapp.sync.WorkoutMergeCore
import com.example.gymapp.sync.WorkoutMergeException
import com.example.gymapp.sync.workoutMergeCoreFromCloudState
import com.example.gymapp.sync.workoutMergeExerciseIdentity
import com.example.gymapp.uiaudit.UiAuditHooks
import com.example.gymapp.util.AppLanguage
import com.example.gymapp.util.LanguageManager
import com.example.gymapp.util.LocalizedText
import com.example.gymapp.util.FirstRunTutorialCompletion
import com.example.gymapp.util.RestTimerController
import com.example.gymapp.util.restTimerAccountKey
import com.example.gymapp.service.ActiveWorkoutNotifier
import com.example.gymapp.service.activeWorkoutNotificationContent
import com.example.gymapp.service.isLiveWorkout
import com.example.gymapp.service.notificationExercises
import com.example.gymapp.util.asString
import kotlinx.coroutines.FlowPreview
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.debounce
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.collect
import kotlinx.coroutines.flow.onEach
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.io.File
import java.net.ConnectException
import java.net.NoRouteToHostException
import java.net.SocketException
import java.net.SocketTimeoutException
import java.net.UnknownHostException
import java.security.MessageDigest
import java.util.UUID
import com.example.gymapp.util.formattedStringResource
import com.example.gymapp.util.formattedPluralStringResource

private class ActivityOnlyWorkoutRpcUnavailableException : IllegalStateException(
    "Activity-only workout RPC is unavailable."
)

internal fun shouldEnableCloudAutosave(
    pullSucceeded: Boolean,
    canonicalRoundTripSafe: Boolean,
    pulledSession: AccountSession.Cloud,
    activeSession: AccountSession?
): Boolean = pullSucceeded &&
    canonicalRoundTripSafe &&
    isSameCloudSessionGeneration(pulledSession, activeSession)

/**
 * Logout uploads the pending autosave first only while autosave is armed for the exact session
 * that is still active and has an unsent change. A conflict or failed save disarms autosave
 * (the pull generation is cleared), so logout then never uploads over unresolved remote data.
 */
internal fun shouldFlushCloudAutosaveBeforeLogout(
    session: AccountSession.Cloud,
    activeSession: AccountSession?,
    autosaveArmedGeneration: String?,
    syncPhase: CloudSyncPhase?,
    authLoading: Boolean
): Boolean = !authLoading &&
    syncPhase == CloudSyncPhase.Pending &&
    autosaveArmedGeneration == session.sessionGeneration &&
    isSameCloudSessionGeneration(session, activeSession)

internal fun isSameCloudSessionGeneration(
    expected: AccountSession.Cloud,
    active: AccountSession?
): Boolean = active is AccountSession.Cloud &&
    active.userId == expected.userId &&
    active.sessionGeneration == expected.sessionGeneration

internal suspend fun runConfirmedAccountDeletionLocalCleanup(
    clearRoom: suspend () -> Unit,
    clearBaseline: () -> Boolean,
    clearTrainingProfile: () -> Boolean,
    clearTrainingGuidance: () -> Boolean = { true },
    clearSyncStatus: () -> Boolean = { true },
    clearCustomMedia: () -> Boolean = { true },
    clearBackupShares: () -> Boolean = { true },
    clearRestTimers: () -> Boolean = { true },
    clearLiveState: () -> Boolean = { true },
    clearGarminState: () -> Boolean = { true }
): Int {
    var failures = 0
    if (runCatching { clearRoom() }.isFailure) failures += 1
    if (runCatching { check(clearBaseline()) }.isFailure) failures += 1
    if (runCatching { check(clearTrainingProfile()) }.isFailure) failures += 1
    if (runCatching { check(clearTrainingGuidance()) }.isFailure) failures += 1
    if (runCatching { check(clearSyncStatus()) }.isFailure) failures += 1
    if (runCatching { check(clearCustomMedia()) }.isFailure) failures += 1
    if (runCatching { check(clearBackupShares()) }.isFailure) failures += 1
    if (runCatching { check(clearRestTimers()) }.isFailure) failures += 1
    if (runCatching { check(clearLiveState()) }.isFailure) failures += 1
    if (runCatching { check(clearGarminState()) }.isFailure) failures += 1
    return failures
}

internal fun accountActionsEnabled(
    authLoading: Boolean,
    deletionInProgress: Boolean
): Boolean = !authLoading && !deletionInProgress

internal fun shouldInitializeMissingRemoteState(localProjectionEmpty: Boolean): Boolean =
    localProjectionEmpty

internal fun shouldSeedCatalogAfterCloudPull(canonicalRoundTripSafe: Boolean): Boolean =
    canonicalRoundTripSafe

internal fun canAcceptSocialWorkoutInvite(activeWorkoutExists: Boolean): Boolean =
    !activeWorkoutExists

internal fun shouldConsumeAcceptedSocialWorkout(appliedToDraft: Boolean): Boolean =
    appliedToDraft

internal fun shouldPreserveBottomTabState(destination: AppDestination): Boolean =
    destination != AppDestination.Workouts

/**
 * A language change rebuilds the navigation graph (see [GymAppRoot]), which would drop the user
 * back on the start destination. Returns the bottom-tab route to reopen afterwards, or null when
 * the start destination (or a non-tab screen) is already the right place to land.
 */
internal fun languageChangeReturnRoute(currentRoute: String?, isBottomTabRoute: Boolean): String? =
    currentRoute?.takeIf { isBottomTabRoute && it != AppDestination.Workouts.route }

internal data class FriendWorkoutPickerBinding(
    val userId: String,
    val sessionGeneration: String,
    val profileId: String,
    val friendshipId: String,
    val friendshipRevision: Int
)

internal data class LiveWorkoutDraftTarget(
    val binding: FriendWorkoutPickerBinding,
    val displayName: String,
    val draftBindingId: String
)

internal data class LiveWorkoutDraftSendSnapshot(
    val target: LiveWorkoutDraftTarget,
    val draftFingerprint: RetainedWorkoutDraftFingerprint
)

internal fun liveWorkoutDraftSendStillMatches(
    snapshot: LiveWorkoutDraftSendSnapshot,
    currentTarget: LiveWorkoutDraftTarget?,
    currentDraftFingerprint: RetainedWorkoutDraftFingerprint
): Boolean = shouldClearSuccessfulLiveWorkoutDraftTarget(snapshot, currentTarget) &&
    snapshot.draftFingerprint == currentDraftFingerprint

internal fun shouldClearSuccessfulLiveWorkoutDraftTarget(
    snapshot: LiveWorkoutDraftSendSnapshot,
    currentTarget: LiveWorkoutDraftTarget?
): Boolean = currentTarget != null &&
    snapshot.target.binding == currentTarget.binding &&
    snapshot.target.draftBindingId == currentTarget.draftBindingId

internal fun isFriendWorkoutPickerBindingCurrent(
    binding: FriendWorkoutPickerBinding,
    activeSession: AccountSession?,
    currentProfileId: String?,
    currentFriendshipId: String?,
    currentFriendshipRevision: Int?
): Boolean = activeSession is AccountSession.Cloud &&
    activeSession.userId == binding.userId &&
    activeSession.sessionGeneration == binding.sessionGeneration &&
    currentProfileId == binding.profileId &&
    currentFriendshipId == binding.friendshipId &&
    currentFriendshipRevision == binding.friendshipRevision

internal fun resolveLiveWorkoutFriendFromFreshDashboard(
    target: LiveWorkoutDraftTarget,
    activeSession: AccountSession?,
    freshFriends: List<SocialFriend>
): SocialFriend? = freshFriends.singleOrNull { friend ->
    isFriendWorkoutPickerBindingCurrent(
        binding = target.binding,
        activeSession = activeSession,
        currentProfileId = friend.profileId,
        currentFriendshipId = friend.friendshipId,
        currentFriendshipRevision = friend.friendshipRevision
    )
}

internal fun shouldResumeRetainedWorkoutDraft(
    hasEditorDraft: Boolean,
    hasLiveTarget: Boolean
): Boolean = hasEditorDraft || hasLiveTarget

internal fun restoreLiveWorkoutDraftTarget(
    hasTarget: Boolean,
    draftBindingId: String?,
    userId: String?,
    sessionGeneration: String?,
    profileId: String?,
    friendshipId: String?,
    friendshipRevision: Int?,
    displayName: String?
): LiveWorkoutDraftTarget? {
    if (!hasTarget) return null
    val restoredDraftBindingId = draftBindingId?.takeIf { candidate ->
        runCatching { UUID.fromString(candidate).toString() == candidate }.getOrDefault(false)
    } ?: return null
    val restoredUserId = userId?.takeIf { it.isNotBlank() } ?: return null
    val restoredSessionGeneration = sessionGeneration?.takeIf { it.isNotBlank() } ?: return null
    val restoredProfileId = profileId?.takeIf { it.isNotBlank() } ?: return null
    val restoredFriendshipId = friendshipId?.takeIf { it.isNotBlank() } ?: return null
    val restoredFriendshipRevision = friendshipRevision?.takeIf { it >= 1 } ?: return null
    val restoredDisplayName = displayName?.takeIf { it.isNotBlank() } ?: return null
    return LiveWorkoutDraftTarget(
        binding = FriendWorkoutPickerBinding(
            userId = restoredUserId,
            sessionGeneration = restoredSessionGeneration,
            profileId = restoredProfileId,
            friendshipId = restoredFriendshipId,
            friendshipRevision = restoredFriendshipRevision
        ),
        displayName = restoredDisplayName,
        draftBindingId = restoredDraftBindingId
    )
}

internal enum class LiveWorkoutDraftReceiptAction {
    AwaitAuthoritativeRoom,
    ConsumeUnchangedDraft,
    UnbindAndPreserveChangedDraft,
    ClearReceiptOnly
}

internal fun confirmedLiveWorkoutDraftReceiptAction(
    receipt: LiveWorkoutDraftSendReceipt,
    inbox: com.example.gymapp.auth.LiveWorkoutInbox,
    hasSavedTarget: Boolean,
    target: LiveWorkoutDraftTarget?,
    currentDraftDigest: String
): LiveWorkoutDraftReceiptAction {
    val roomId = receipt.roomId
        ?: return LiveWorkoutDraftReceiptAction.AwaitAuthoritativeRoom
    val authoritativeRoom = inbox.rooms.singleOrNull { room ->
        room.roomId == roomId &&
            room.role == "owner" &&
            room.status in setOf("waiting", "ready", "active") &&
            room.memberState in setOf("joined", "finished") &&
            room.peer.profileId == receipt.recipientProfileId
    } ?: return LiveWorkoutDraftReceiptAction.AwaitAuthoritativeRoom
    check(authoritativeRoom.roomId == roomId)
    if (hasSavedTarget && target == null) {
        return LiveWorkoutDraftReceiptAction.AwaitAuthoritativeRoom
    }
    if (target == null) return LiveWorkoutDraftReceiptAction.ClearReceiptOnly
    val exactTarget = target.draftBindingId == receipt.draftBindingId &&
        target.binding.userId == receipt.userId &&
        target.binding.sessionGeneration == receipt.sessionGeneration &&
        target.binding.profileId == receipt.recipientProfileId &&
        target.binding.friendshipId == receipt.recipientFriendshipId &&
        target.binding.friendshipRevision == receipt.recipientFriendshipRevision
    if (!exactTarget) return LiveWorkoutDraftReceiptAction.ClearReceiptOnly
    return if (currentDraftDigest == receipt.draftFingerprint) {
        LiveWorkoutDraftReceiptAction.ConsumeUnchangedDraft
    } else {
        LiveWorkoutDraftReceiptAction.UnbindAndPreserveChangedDraft
    }
}

internal fun pushNavigationDestination(target: PushNavigationTarget): AppDestination = when (target) {
    is PushNavigationTarget.Social,
    is PushNavigationTarget.Live -> AppDestination.Profile
}

internal sealed interface SocialPushTargetResolution {
    data object AwaitingAuthoritativeRefresh : SocialPushTargetResolution
    data object GenericSocialFallback : SocialPushTargetResolution
    data class FocusSocialObject(
        val target: PushNavigationTarget.Social
    ) : SocialPushTargetResolution
    data class OpenFriend(val profileId: String) : SocialPushTargetResolution
}

internal data class PendingSocialPushResolution(
    val inboxEntryId: Long,
    val target: PushNavigationTarget.Social,
    val minimumDashboardGeneration: Long,
    val minimumInboxGeneration: Long
)

internal data class PendingLivePushResolution(
    val inboxEntryId: Long,
    val target: PushNavigationTarget.Live,
    val minimumInboxGeneration: Long
)

internal sealed interface LivePushTargetResolution {
    data object AwaitingAuthoritativeRefresh : LivePushTargetResolution
    data object GenericSocialFallback : LivePushTargetResolution
    data class FocusLiveRoom(val roomId: String) : LivePushTargetResolution
}

internal fun resolveLivePushTarget(
    target: PushNavigationTarget.Live,
    state: LiveWorkoutUiState,
    minimumInboxGeneration: Long = 0L
): LivePushTargetResolution {
    if (state.isLoading || (
            state.inboxRefreshGeneration < minimumInboxGeneration && state.error == null
            )
    ) {
        return LivePushTargetResolution.AwaitingAuthoritativeRefresh
    }
    if (state.inboxRefreshGeneration < minimumInboxGeneration) {
        return LivePushTargetResolution.GenericSocialFallback
    }
    val inbox = state.inbox ?: return LivePushTargetResolution.GenericSocialFallback
    val exactInvitation = inbox.invitations.any {
        it.roomId == target.roomId && it.roomRevision >= target.roomRevision
    }
    val exactRoom = inbox.rooms.any {
        it.roomId == target.roomId && it.roomRevision >= target.roomRevision
    }
    return if (exactInvitation || exactRoom) {
        LivePushTargetResolution.FocusLiveRoom(target.roomId)
    } else {
        LivePushTargetResolution.GenericSocialFallback
    }
}

internal fun resolveSocialPushTarget(
    target: PushNavigationTarget.Social,
    state: FriendsUiState,
    minimumDashboardGeneration: Long = 0L,
    minimumInboxGeneration: Long = 0L
): SocialPushTargetResolution = when (target.type) {
    SocialPushType.FriendRequestReceived -> {
        val dashboard = state.dashboard
        if (state.isDashboardLoading || (
                state.dashboardRefreshGeneration < minimumDashboardGeneration &&
                    state.error == null
                )
        ) {
            SocialPushTargetResolution.AwaitingAuthoritativeRefresh
        } else if (state.dashboardRefreshGeneration < minimumDashboardGeneration) {
            SocialPushTargetResolution.GenericSocialFallback
        } else if (dashboard == null) {
            SocialPushTargetResolution.GenericSocialFallback
        } else if (dashboard.incoming.any {
                it.friendshipId == target.objectId &&
                    it.friendshipRevision >= target.objectRevision
            }
        ) {
            SocialPushTargetResolution.FocusSocialObject(target)
        } else {
            SocialPushTargetResolution.GenericSocialFallback
        }
    }

    SocialPushType.FriendRequestAccepted -> {
        val dashboard = state.dashboard
        if (state.isDashboardLoading || (
                state.dashboardRefreshGeneration < minimumDashboardGeneration &&
                    state.error == null
                )
        ) {
            SocialPushTargetResolution.AwaitingAuthoritativeRefresh
        } else if (state.dashboardRefreshGeneration < minimumDashboardGeneration) {
            SocialPushTargetResolution.GenericSocialFallback
        } else if (dashboard == null) {
            SocialPushTargetResolution.GenericSocialFallback
        } else {
            dashboard.friends.firstOrNull {
                it.friendshipId == target.objectId &&
                    it.friendshipRevision >= target.objectRevision
            }
                ?.let { SocialPushTargetResolution.OpenFriend(it.profileId) }
                ?: SocialPushTargetResolution.GenericSocialFallback
        }
    }

    SocialPushType.WorkoutInviteReceived,
    SocialPushType.WorkoutInviteAccepted -> {
        val inbox = state.workoutInbox
        if (state.isInboxLoading || (
                state.inboxRefreshGeneration < minimumInboxGeneration && state.error == null
                )
        ) {
            SocialPushTargetResolution.AwaitingAuthoritativeRefresh
        } else if (state.inboxRefreshGeneration < minimumInboxGeneration) {
            SocialPushTargetResolution.GenericSocialFallback
        } else if (inbox == null) {
            SocialPushTargetResolution.GenericSocialFallback
        } else if (inbox.incoming.any {
                it.inviteId == target.objectId && it.inviteRevision >= target.objectRevision
            } || inbox.outgoing.any {
                it.inviteId == target.objectId && it.inviteRevision >= target.objectRevision
            }
        ) {
            SocialPushTargetResolution.FocusSocialObject(target)
        } else if (inbox.hasAnotherBoundedPage()) {
            SocialPushTargetResolution.AwaitingAuthoritativeRefresh
        } else {
            SocialPushTargetResolution.GenericSocialFallback
        }
    }
}

internal enum class FirstRunTutorialMode {
    Automatic,
    Replay
}

internal fun tutorialDestinationForStep(stepIndex: Int): AppDestination = when (
    FIRST_RUN_TUTORIAL_STEPS.getOrNull(stepIndex)?.target
) {
    TutorialTarget.TodayFocus,
    TutorialTarget.TodayPrimaryAction -> AppDestination.Workouts
    TutorialTarget.NavigationExercises -> AppDestination.Exercises
    TutorialTarget.NavigationProgress -> AppDestination.Progress
    TutorialTarget.NavigationProfile -> AppDestination.Profile
    null -> AppDestination.Workouts
}

internal fun tutorialDestinationAfterDismissal(
    completion: FirstRunTutorialCompletion
): AppDestination? = when (completion) {
    FirstRunTutorialCompletion.Completed,
    FirstRunTutorialCompletion.Skipped -> null
}

internal fun canPresentAutomaticTutorial(
    shouldRunForAccount: Boolean,
    hasSession: Boolean,
    isStableWorkoutsRoot: Boolean,
    authenticationInProgress: Boolean,
    introVisible: Boolean,
    hasPendingExternalTarget: Boolean,
    hasActiveWorkout: Boolean,
    hasLiveReservationOrRoom: Boolean,
    hasBlockingDialog: Boolean,
    accountTransitionInProgress: Boolean
): Boolean = shouldRunForAccount &&
    hasSession &&
    isStableWorkoutsRoot &&
    !authenticationInProgress &&
    !introVisible &&
    !hasPendingExternalTarget &&
    !hasActiveWorkout &&
    !hasLiveReservationOrRoom &&
    !hasBlockingDialog &&
    !accountTransitionInProgress

internal fun canRequestTutorialReplay(
    authenticationInProgress: Boolean,
    hasPendingExternalTarget: Boolean,
    hasActiveWorkout: Boolean,
    hasLiveReservationOrRoom: Boolean,
    hasBlockingDialog: Boolean,
    accountTransitionInProgress: Boolean
): Boolean = !authenticationInProgress &&
    !hasPendingExternalTarget &&
    !hasActiveWorkout &&
    !hasLiveReservationOrRoom &&
    !hasBlockingDialog &&
    !accountTransitionInProgress

internal fun pendingSocialWorkoutInviteBadgeCount(
    inboxCount: Int?,
    dashboardCount: Int?
): Int = inboxCount ?: dashboardCount ?: 0

internal fun shouldRefreshSocialSurfacesOnResume(hasObservedInitialResume: Boolean): Boolean =
    hasObservedInitialResume

internal enum class WorkoutInviteSendFeedback {
    Idle,
    Sending,
    Succeeded,
    Failed
}

internal fun workoutInviteSendFeedback(
    trackedProfileId: String?,
    actionsInFlight: Set<String>,
    hasNotice: Boolean,
    hasError: Boolean
): WorkoutInviteSendFeedback {
    val profileId = trackedProfileId ?: return WorkoutInviteSendFeedback.Idle
    if ("send-workout-$profileId" in actionsInFlight) return WorkoutInviteSendFeedback.Sending
    return when {
        hasError -> WorkoutInviteSendFeedback.Failed
        hasNotice -> WorkoutInviteSendFeedback.Succeeded
        else -> WorkoutInviteSendFeedback.Idle
    }
}

internal enum class CloudSyncRetryMode {
    Pull,
    ResumeAutosave
}

internal fun isRetryableCloudSyncMessage(message: LocalizedText?): Boolean =
    message?.resourceId in setOf(
        R.string.auth_error_connection,
        R.string.auth_error_cloud_unavailable,
        R.string.cloud_sync_load_failed,
        R.string.cloud_sync_conflict,
        R.string.cloud_sync_save_failed,
        R.string.cloud_sync_account_changed,
        R.string.cloud_sync_baseline_failed,
        R.string.cloud_sync_round_trip_failed,
        R.string.cloud_sync_resolution_failed
    )

/** Automatic reload-and-merge rounds after a stale cloud write before the user is asked. */
private const val MAX_STALE_CLOUD_SAVE_RETRIES = 3

internal fun cloudSyncRetryModeForSaveFailure(message: LocalizedText): CloudSyncRetryMode =
    if (message.resourceId == R.string.cloud_sync_conflict) {
        CloudSyncRetryMode.Pull
    } else {
        CloudSyncRetryMode.ResumeAutosave
    }

/** Automatic upload retries after a transient network failure before the user is left to retry. */
private const val MAX_CLOUD_AUTO_RETRY_ATTEMPTS = 5

/** True for offline, timeout, lost-connection and DNS failures (not TLS, HTTP or data errors). */
internal fun isTransientNetworkFailure(throwable: Throwable): Boolean {
    var current: Throwable? = throwable
    var depth = 0
    while (current != null && depth < 6) {
        if (
            current is UnknownHostException ||
            current is SocketTimeoutException ||
            current is ConnectException ||
            current is NoRouteToHostException ||
            current is SocketException
        ) {
            return true
        }
        current = current.cause?.takeIf { it !== current }
        depth += 1
    }
    return false
}

/**
 * Delay before the next automatic cloud upload or pull retry, or null when none should run. Mirrors iOS:
 * 5 s, 30 s, then every 120 s, at most [MAX_CLOUD_AUTO_RETRY_ATTEMPTS] attempts, and only for a
 * transient connection failure ([networkFailure] or the plain connection message). Conflicts,
 * account changes, baseline problems and auth errors never retry on their own.
 */
internal fun cloudAutoRetryDelayMillis(
    message: LocalizedText,
    attempt: Int,
    networkFailure: Boolean = false
): Long? {
    if (attempt < 0 || attempt >= MAX_CLOUD_AUTO_RETRY_ATTEMPTS) return null
    val transient = when (message.resourceId) {
        R.string.auth_error_connection -> true
        R.string.cloud_sync_save_failed, R.string.cloud_sync_load_failed -> networkFailure
        else -> false
    }
    if (!transient) return null
    return when (attempt) {
        0 -> 5_000L
        1 -> 30_000L
        else -> 120_000L
    }
}

internal fun accountUiIsolationKey(
    session: AccountSession?,
    needsPasswordUpdate: Boolean
): String {
    val identity = when (session) {
        null -> "signed-out"
        is AccountSession.Cloud -> "cloud:${session.userId}:${session.sessionGeneration}"
        is AccountSession.Local -> "local:${session.databaseName()}"
    } + ":password-update=$needsPasswordUpdate"
    return MessageDigest.getInstance("SHA-256")
        .digest(identity.toByteArray(Charsets.UTF_8))
        .joinToString(separator = "") { byte -> "%02x".format(byte) }
}

internal fun isCanonicalAndroidCloudEnvelope(root: JSONObject, activeUserId: String): Boolean =
    isCanonicalSharedCloudEnvelope(root, activeUserId)

@OptIn(ExperimentalMaterial3Api::class, FlowPreview::class)
@Composable
internal fun GymAppRoot(
    repositoryProvider: (AccountSession?) -> GymRepository,
    authManager: CloudAuthManager,
    languageManager: LanguageManager,
    restTimerController: RestTimerController,
    sharedWorkoutInbox: SharedWorkoutInbox,
    pushManager: AndroidPushManager,
    pushNavigationInbox: PushNavigationInbox,
    activeWorkoutOpenInbox: com.example.gymapp.service.ActiveWorkoutOpenInbox,
    conversionAnalytics: ConversionAnalytics
) {
    val authState by authManager.authState.collectAsStateWithLifecycle()
    val uiIsolationKey = accountUiIsolationKey(
        session = authState.session,
        needsPasswordUpdate = authState.needsPasswordUpdate
    )
    val selectedLanguage by languageManager.selectedLanguage.collectAsStateWithLifecycle()
    // A new account generation gets a new controller and graph identity. Navigation Compose can
    // otherwise retain equal-route back-stack entries and their repository-bound ViewModelStores.
    // Language is part of the identity too: retained ViewModels can contain already-formatted
    // labels, so keeping them across a locale switch produces a mixed-language screen.
    val navController = key(uiIsolationKey, selectedLanguage) { rememberNavController() }
    UiAuditHooks.RouteEffect(navController)
    val navBackStackEntry by navController.currentBackStackEntryAsState()
    val currentRoute = navBackStackEntry?.destination?.route
    // One-shot marker: the tab to reopen once the graph is rebuilt for a new language. Saved so it
    // also survives the activity recreation that the locale change triggers.
    var languageReturnRoute by rememberSaveable { mutableStateOf<String?>(null) }
    LaunchedEffect(navController) {
        val route = languageReturnRoute ?: return@LaunchedEffect
        languageReturnRoute = null
        runCatching {
            navController.navigate(route) {
                popUpTo(navController.graph.startDestinationId) { saveState = false }
                launchSingleTop = true
            }
        }
    }
    val onLanguageSelected: (AppLanguage) -> Unit = { language ->
        if (language != languageManager.currentLanguage()) {
            languageReturnRoute = languageChangeReturnRoute(
                currentRoute = currentRoute,
                isBottomTabRoute = AppDestination.bottomTabs.any { it.route == currentRoute }
            )
        }
        languageManager.setLanguage(language)
    }
    val repository = remember(uiIsolationKey) { repositoryProvider(authState.session) }
    val activeWorkoutFlow = remember(repository) { repository.observeActiveWorkout() }
    val activeWorkout by activeWorkoutFlow.collectAsStateWithLifecycle(initialValue = null)
    val pendingSharedWorkout by sharedWorkoutInbox.pending.collectAsStateWithLifecycle()
    val pendingPushNavigation by pushNavigationInbox.pending.collectAsStateWithLifecycle()
    val pushUiState by pushManager.uiState.collectAsStateWithLifecycle()
    val coroutineScope = key(uiIsolationKey) { rememberCoroutineScope() }
    val accountDeletionScope = rememberCoroutineScope()
    val applicationContext = LocalContext.current.applicationContext
    val gymApplication = remember(applicationContext) { applicationContext.gymApplication }
    val trainingProfile by gymApplication.trainingProfileManager.profile.collectAsStateWithLifecycle()
    val updateTrainingProfile: (TrainingProfile) -> Unit = { profile ->
        gymApplication.trainingProfileManager.updateProfile(profile)
    }
    val trainingGuidanceManager = gymApplication.trainingGuidanceManager
    val tutorialProgress by trainingGuidanceManager.tutorialProgress.collectAsStateWithLifecycle()
    val tutorialAnchors = remember(uiIsolationKey) { TutorialAnchorRegistry() }
    var tutorialMode by remember(uiIsolationKey) {
        mutableStateOf<FirstRunTutorialMode?>(null)
    }
    var tutorialStepIndex by remember(uiIsolationKey) { mutableStateOf(0) }
    var pendingTutorialStepIndex by remember(uiIsolationKey) { mutableStateOf<Int?>(null) }
    var tutorialAccountBinding by remember(uiIsolationKey) { mutableStateOf<String?>(null) }
    var tutorialReplayRequested by remember(uiIsolationKey) { mutableStateOf(false) }
    var tutorialCompletionSaveFailed by remember(uiIsolationKey) { mutableStateOf(false) }
    val activeTutorialAnchors = tutorialAnchors.takeIf { tutorialMode != null }
    var pendingExactSocialPush by remember(uiIsolationKey) {
        mutableStateOf<PendingSocialPushResolution?>(null)
    }
    var focusedSocialPush by remember(uiIsolationKey) {
        mutableStateOf<PushNavigationTarget.Social?>(null)
    }
    var pendingExactLivePush by remember(uiIsolationKey) {
        mutableStateOf<PendingLivePushResolution?>(null)
    }
    var focusedLivePushRoomId by remember(uiIsolationKey) { mutableStateOf<String?>(null) }
    val cloudSyncBaselineStore = remember(applicationContext) {
        CloudSyncBaselineStore(applicationContext)
    }
    val cloudSyncStatusStore = remember(applicationContext) {
        CloudSyncStatusStore(applicationContext)
    }
    val workoutCloudSyncStateStore = remember(applicationContext) {
        WorkoutCloudSyncStateStore(applicationContext)
    }
    val workoutLocalChangeTracker = remember(uiIsolationKey) { WorkoutLocalChangeTracker() }
    var staleCloudSaveRetries by key(uiIsolationKey) {
        remember { mutableStateOf(0) }
    }
    var cloudAutoRetryAttempts by key(uiIsolationKey) {
        remember { mutableStateOf(0) }
    }
    var cloudAutoRetryDelayMs by key(uiIsolationKey) {
        remember { mutableStateOf<Long?>(null) }
    }
    // Which action the pending delayed retry performs: re-run the pull or re-arm autosave.
    var cloudAutoRetryMode by key(uiIsolationKey) {
        remember { mutableStateOf<CloudSyncRetryMode?>(null) }
    }
    // Set just before an automatic pull retry so the pull keeps the attempt counter (cap stays
    // effective); manual, session-start and stale-write pulls leave it false and reset the counter.
    var automaticPullRetryPending by key(uiIsolationKey) {
        remember { mutableStateOf(false) }
    }
    var cloudSyncStatus by key(uiIsolationKey) {
        val userId = (authState.session as? AccountSession.Cloud)?.userId
        remember {
            mutableStateOf(
                userId?.let {
                    CloudSyncUiStatus(
                        phase = CloudSyncPhase.Checking,
                        lastSuccessAt = cloudSyncStatusStore.readLastSuccess(it)
                    )
                }
            )
        }
    }
    var sharedCloudExtensions by key(uiIsolationKey) {
        // Extensions are populated only by a successfully validated pull. Automatic upload is
        // never enabled before that pull, so a process restart cannot drop another client's
        // namespace: the current remote row is fetched and its CAS revision is rebound first.
        remember { mutableStateOf<JSONObject?>(null) }
    }
    var showIntro by rememberSaveable { mutableStateOf(!UiAuditHooks.isActive) }
    var accountDeletionInProgress by remember { mutableStateOf(false) }
    var passwordReauthenticationRequired by key(uiIsolationKey) {
        remember { mutableStateOf(false) }
    }
    var passwordChangeSuccessVersion by key(uiIsolationKey) {
        remember { mutableStateOf(0L) }
    }
    var cloudPullGeneration by key(uiIsolationKey) {
        remember { mutableStateOf<String?>(null) }
    }
    var activityOnlyCloudBaseline by key(uiIsolationKey) {
        // The exact canonical item set is also durable in the account-specific Room database;
        // this state only arms autosave after a successful owner-private RPC reconciliation.
        remember { mutableStateOf<ActivityOnlyWorkoutCloudBaseline?>(null) }
    }
    var cloudSyncRetryVersion by key(uiIsolationKey) {
        remember { mutableStateOf(0) }
    }
    var cloudSyncRetryMode by key(uiIsolationKey) {
        remember { mutableStateOf<CloudSyncRetryMode?>(null) }
    }
    var cloudSyncConflict by key(uiIsolationKey) {
        remember { mutableStateOf<CloudSyncConflictSnapshot?>(null) }
    }
    var showCloudSyncConflictDialog by key(uiIsolationKey) {
        remember { mutableStateOf(false) }
    }
    var cloudConflictResolutionInProgress by key(uiIsolationKey) {
        remember { mutableStateOf(false) }
    }
    var cloudSyncConflictNoticeVersion by key(uiIsolationKey) {
        remember { mutableStateOf(0) }
    }
    var approvedSharedWorkout by key(uiIsolationKey) {
        // Consent must never survive process death: SharedWorkoutInbox is process-local and its
        // generation counter restarts, so a restored approval could apply an old or new link.
        // The inbox item is consumed at the moment of approval, so a plan that is never applied
        // (user backs out, navigation fails) can no longer keep every later link "busy".
        remember { mutableStateOf<PendingSharedWorkout?>(null) }
    }
    var profileFocusRequest by key(uiIsolationKey) {
        remember { mutableStateOf<ProfileFocusRequest?>(null) }
    }
    var preferredShareFriendProfileId by key(uiIsolationKey) {
        remember { mutableStateOf<String?>(null) }
    }
    var addWorkoutEditorInteractionLocked by key(uiIsolationKey) {
        remember { mutableStateOf(false) }
    }
    var hasSavedLiveWorkoutDraftTarget by key(uiIsolationKey) {
        rememberSaveable { mutableStateOf(false) }
    }
    var savedLiveWorkoutDraftBindingId by key(uiIsolationKey) {
        rememberSaveable { mutableStateOf<String?>(null) }
    }
    var savedLiveWorkoutDraftUserId by key(uiIsolationKey) {
        rememberSaveable { mutableStateOf<String?>(null) }
    }
    var savedLiveWorkoutDraftSessionGeneration by key(uiIsolationKey) {
        rememberSaveable { mutableStateOf<String?>(null) }
    }
    var savedLiveWorkoutDraftProfileId by key(uiIsolationKey) {
        rememberSaveable { mutableStateOf<String?>(null) }
    }
    var savedLiveWorkoutDraftFriendshipId by key(uiIsolationKey) {
        rememberSaveable { mutableStateOf<String?>(null) }
    }
    var savedLiveWorkoutDraftFriendshipRevision by key(uiIsolationKey) {
        rememberSaveable { mutableStateOf<Int?>(null) }
    }
    var savedLiveWorkoutDraftDisplayName by key(uiIsolationKey) {
        rememberSaveable { mutableStateOf<String?>(null) }
    }
    val liveWorkoutDraftTarget = restoreLiveWorkoutDraftTarget(
        hasTarget = hasSavedLiveWorkoutDraftTarget,
        draftBindingId = savedLiveWorkoutDraftBindingId,
        userId = savedLiveWorkoutDraftUserId,
        sessionGeneration = savedLiveWorkoutDraftSessionGeneration,
        profileId = savedLiveWorkoutDraftProfileId,
        friendshipId = savedLiveWorkoutDraftFriendshipId,
        friendshipRevision = savedLiveWorkoutDraftFriendshipRevision,
        displayName = savedLiveWorkoutDraftDisplayName
    )
    val setLiveWorkoutDraftTarget: (LiveWorkoutDraftTarget?) -> Unit = { target ->
        if (target == null) {
            // Clear the marker first so a partially saved clear can never expose a LIVE draft as
            // an ordinary solo workout after recreation.
            hasSavedLiveWorkoutDraftTarget = false
            savedLiveWorkoutDraftBindingId = null
            savedLiveWorkoutDraftUserId = null
            savedLiveWorkoutDraftSessionGeneration = null
            savedLiveWorkoutDraftProfileId = null
            savedLiveWorkoutDraftFriendshipId = null
            savedLiveWorkoutDraftFriendshipRevision = null
            savedLiveWorkoutDraftDisplayName = null
        } else {
            // Populate every exact account/friendship field before publishing the marker. If a
            // restore is incomplete, the editor remains in disabled LIVE mode and fails closed.
            savedLiveWorkoutDraftBindingId = target.draftBindingId
            savedLiveWorkoutDraftUserId = target.binding.userId
            savedLiveWorkoutDraftSessionGeneration = target.binding.sessionGeneration
            savedLiveWorkoutDraftProfileId = target.binding.profileId
            savedLiveWorkoutDraftFriendshipId = target.binding.friendshipId
            savedLiveWorkoutDraftFriendshipRevision = target.binding.friendshipRevision
            savedLiveWorkoutDraftDisplayName = target.displayName
            hasSavedLiveWorkoutDraftTarget = true
        }
    }
    // One app-level toast queue (owned by the Application so the Activity can post to it too). A new
    // account identity starts without the previous account's toast.
    val toastController = gymApplication.toastController
    DisposableEffect(uiIsolationKey) { onDispose { toastController.clear() } }
    // Height of the floating tab bar (including its insets), so the toast host sits above it.
    var tabBarHeightPx by remember { mutableIntStateOf(0) }
    // The blur source for the glass tab bar and toast: the app content behind them.
    val glassState = rememberGymHazeState()

    LaunchedEffect(Unit) {
        delay(1400)
        showIntro = false
    }

    // A preview staged for a signed-in account must not survive sign-out or an account switch, or it
    // would keep refusing every new link as busy. A link opened while signed out is kept for login.
    var sharedWorkoutIsolationKey by remember { mutableStateOf(uiIsolationKey) }
    var sharedWorkoutHadSession by remember { mutableStateOf(authState.session != null) }
    LaunchedEffect(uiIsolationKey) {
        if (sharedWorkoutIsolationKey != uiIsolationKey && sharedWorkoutHadSession) {
            sharedWorkoutInbox.clear()
        }
        sharedWorkoutIsolationKey = uiIsolationKey
        sharedWorkoutHadSession = authState.session != null
    }

    val activeWorkoutBlocksSharedImport = stringResource(
        R.string.message_shared_workout_active_workout
    )
    val discardSharedLinkLabel = stringResource(R.string.action_discard_shared_link)
    val liveWorkoutBlockedMessage = stringResource(R.string.live_workout_active_blocked)
    LaunchedEffect(
        uiIsolationKey,
        pendingSharedWorkout?.id,
        activeWorkout != null,
        authState.session != null
    ) {
        val pending = pendingSharedWorkout ?: return@LaunchedEffect
        if (authState.session == null || activeWorkout == null) return@LaunchedEffect
        val result = toastController.show(
            message = activeWorkoutBlocksSharedImport,
            actionLabel = discardSharedLinkLabel,
            duration = GymToastDuration.Indefinite
        )
        if (result == GymToastResult.ActionPerformed) {
            sharedWorkoutInbox.consume(pending.id)
        }
    }

    val isBottomTabRoute = AppDestination.bottomTabs.any { it.route == currentRoute }
    val hasInContentRootHeader = currentRoute == AppDestination.Workouts.route ||
        currentRoute == AppDestination.Exercises.route
    // Only a root tab with a bar title (Progress, Profile) still uses the collapsing M3 bar; pushed screens
    // get the fixed AppleNavigationBar, which has no scroll offset to coordinate.
    // A pushed Profile screen (Watches, Friends, Support) has its own inline title: no large tab title above it.
    var profileSubScreenOpen by remember { mutableStateOf(false) }
    val showsProfileSubScreen = currentRoute == AppDestination.Profile.route && profileSubScreenOpen
    val hasCollapsingTopAppBar = isBottomTabRoute && !hasInContentRootHeader && !showsProfileSubScreen
    val cloudSession = (authState.session as? AccountSession.Cloud)
        ?.takeUnless { authState.needsPasswordUpdate }
    val rootGraphRoute = remember(uiIsolationKey) { "gym-root-$uiIsolationKey" }
    val rootGraphEntry = remember(navBackStackEntry, rootGraphRoute) {
        runCatching { navController.getBackStackEntry(rootGraphRoute) }.getOrNull()
    }
    val friendsViewModel = rootGraphEntry?.let { owner ->
        viewModel<FriendsViewModel>(
            viewModelStoreOwner = owner,
            key = "friends",
            factory = FriendsViewModel.factory(authManager, cloudSession)
        )
    }
    val friendsState = friendsViewModel?.uiState?.collectAsStateWithLifecycle()?.value
    val liveWorkoutViewModel = rootGraphEntry?.let { owner ->
        viewModel<LiveWorkoutViewModel>(
            viewModelStoreOwner = owner,
            key = "live-workout",
            factory = LiveWorkoutViewModel.factory(
                context = applicationContext,
                repository = repository,
                authManager = authManager,
                session = cloudSession
            )
        )
    }
    // Health Connect import state of the signed-in account (Profile card + foreground auto-import).
    val healthDataViewModel = rootGraphEntry?.takeIf { authState.session != null }?.let { owner ->
        viewModel<HealthDataViewModel>(
            viewModelStoreOwner = owner,
            key = "health-data",
            factory = HealthDataViewModel.factory(
                context = applicationContext,
                repository = repository,
                language = languageManager::currentLanguage,
                isAccountActive = {
                    val current = authManager.authState.value
                    current.session != null && accountUiIsolationKey(
                        session = current.session,
                        needsPasswordUpdate = current.needsPasswordUpdate
                    ) == uiIsolationKey
                }
            )
        )
    }
    val healthDataState = healthDataViewModel?.state?.collectAsStateWithLifecycle()?.value
    // Wear OS watch link (Watches card + Profile status). The pin is per phone, not per account.
    val wearWatchViewModel = rootGraphEntry?.takeIf { authState.session != null }?.let { owner ->
        viewModel<WearWatchViewModel>(
            viewModelStoreOwner = owner,
            key = "wear-watch",
            factory = WearWatchViewModel.factory(applicationContext.gymApplication)
        )
    }
    val wearWatchState = wearWatchViewModel?.state?.collectAsStateWithLifecycle()?.value
    val rootDraftSyncClient = remember(applicationContext) {
        PhoneSyncClient(applicationContext)
    }
    val rootAddWorkoutViewModel = rootGraphEntry?.let { owner ->
        viewModel<AddWorkoutViewModel>(
            viewModelStoreOwner = owner,
            key = "add_workout_draft",
            factory = AddWorkoutViewModel.factory(
                repository = repository,
                syncClient = rootDraftSyncClient,
                trainingProfileManager = gymApplication.trainingProfileManager
            )
        )
    }
    val liveWorkoutSidecarStore = remember(applicationContext) {
        LiveWorkoutSidecarStore(applicationContext)
    }
    val liveWorkoutState = liveWorkoutViewModel?.liveUiState
        ?.collectAsStateWithLifecycle()
        ?.value
        ?: LiveWorkoutUiState(isCloudAccount = cloudSession != null)

    LaunchedEffect(
        uiIsolationKey,
        cloudSession?.sessionGeneration,
        liveWorkoutState.inboxRefreshGeneration,
        hasSavedLiveWorkoutDraftTarget,
        savedLiveWorkoutDraftBindingId,
        savedLiveWorkoutDraftUserId,
        savedLiveWorkoutDraftSessionGeneration,
        savedLiveWorkoutDraftProfileId,
        savedLiveWorkoutDraftFriendshipId,
        savedLiveWorkoutDraftFriendshipRevision,
        rootAddWorkoutViewModel
    ) {
        val session = cloudSession ?: return@LaunchedEffect
        val draftViewModel = rootAddWorkoutViewModel ?: return@LaunchedEffect
        if (liveWorkoutState.inboxRefreshGeneration <= 0L) return@LaunchedEffect
        val inbox = liveWorkoutState.inbox ?: return@LaunchedEffect
        val receipt = runCatching { liveWorkoutSidecarStore.draftSend(session) }
            .getOrNull()
            ?: return@LaunchedEffect
        when (confirmedLiveWorkoutDraftReceiptAction(
            receipt = receipt,
            inbox = inbox,
            hasSavedTarget = hasSavedLiveWorkoutDraftTarget,
            target = liveWorkoutDraftTarget,
            currentDraftDigest = draftViewModel.retainedDraftDurableDigest()
        )) {
            LiveWorkoutDraftReceiptAction.AwaitAuthoritativeRoom -> Unit
            LiveWorkoutDraftReceiptAction.ConsumeUnchangedDraft -> {
                draftViewModel.discardDraftIfDigestMatches(receipt.draftFingerprint)
                setLiveWorkoutDraftTarget(null)
            }
            LiveWorkoutDraftReceiptAction.UnbindAndPreserveChangedDraft -> {
                setLiveWorkoutDraftTarget(null)
            }
            LiveWorkoutDraftReceiptAction.ClearReceiptOnly -> {
                liveWorkoutSidecarStore.clearDraftSend(
                    session = session,
                    expectedDraftBindingId = receipt.draftBindingId,
                    expectedOperationId = receipt.operationId,
                    expectedRoomId = receipt.roomId
                )
            }
        }
    }

    LaunchedEffect(
        uiIsolationKey,
        pendingPushNavigation?.id,
        cloudSession?.sessionGeneration,
        friendsViewModel,
        liveWorkoutViewModel
    ) {
        val pending = pendingPushNavigation ?: return@LaunchedEffect
        val navigation = pending.navigation
        if (cloudSession == null ||
            !navigation.matchesSession(cloudSession) ||
            !pushManager.isNavigationBoundToCurrentSession(navigation)
        ) {
            pushNavigationInbox.consume(pending.id)
            return@LaunchedEffect
        }
        when (val target = navigation.target) {
            is PushNavigationTarget.Social -> {
                val social = friendsViewModel ?: return@LaunchedEffect
                val state = social.uiState.value
                pendingExactSocialPush = PendingSocialPushResolution(
                    inboxEntryId = pending.id,
                    target = target,
                    minimumDashboardGeneration = state.dashboardRefreshGeneration + 1L,
                    minimumInboxGeneration = state.inboxRefreshGeneration + 1L
                )
                pendingExactLivePush = null
                focusedSocialPush = null
                focusedLivePushRoomId = null
                social.refreshAll()
                liveWorkoutViewModel?.refresh()
            }
            is PushNavigationTarget.Live -> {
                val live = liveWorkoutViewModel ?: return@LaunchedEffect
                val state = live.liveUiState.value
                pendingExactLivePush = PendingLivePushResolution(
                    inboxEntryId = pending.id,
                    target = target,
                    minimumInboxGeneration = state.inboxRefreshGeneration + 1L
                )
                pendingExactSocialPush = null
                focusedSocialPush = null
                focusedLivePushRoomId = null
                friendsViewModel?.refreshAll()
                live.refresh()
            }
        }
        navController.navigate(pushNavigationDestination(navigation.target).route) {
            launchSingleTop = true
        }
    }
    LaunchedEffect(pendingExactSocialPush, friendsState) {
        val pending = pendingExactSocialPush ?: return@LaunchedEffect
        val state = friendsState ?: return@LaunchedEffect
        when (
            val resolution = resolveSocialPushTarget(
                target = pending.target,
                state = state,
                minimumDashboardGeneration = pending.minimumDashboardGeneration,
                minimumInboxGeneration = pending.minimumInboxGeneration
            )
        ) {
            SocialPushTargetResolution.AwaitingAuthoritativeRefresh -> {
                if (pending.target.type in setOf(
                        SocialPushType.WorkoutInviteReceived,
                        SocialPushType.WorkoutInviteAccepted
                    ) && state.workoutInbox?.hasAnotherBoundedPage() == true &&
                    !state.isInboxLoading
                ) {
                    friendsViewModel?.loadMoreWorkoutInvites()
                }
            }
            SocialPushTargetResolution.GenericSocialFallback -> {
                focusedSocialPush = null
                navController.navigate(AppDestination.Profile.route) { launchSingleTop = true }
                pushNavigationInbox.consume(pending.inboxEntryId)
                pendingExactSocialPush = null
            }
            is SocialPushTargetResolution.FocusSocialObject -> {
                focusedSocialPush = resolution.target
                navController.navigate(AppDestination.Profile.route) { launchSingleTop = true }
                pushNavigationInbox.consume(pending.inboxEntryId)
                pendingExactSocialPush = null
            }
            is SocialPushTargetResolution.OpenFriend -> {
                focusedSocialPush = null
                navController.navigate(AppDestination.friendDetailRoute(resolution.profileId)) {
                    launchSingleTop = true
                }
                pushNavigationInbox.consume(pending.inboxEntryId)
                pendingExactSocialPush = null
            }
        }
    }
    LaunchedEffect(pendingExactLivePush, liveWorkoutState) {
        val pending = pendingExactLivePush ?: return@LaunchedEffect
        when (
            val resolution = resolveLivePushTarget(
                target = pending.target,
                state = liveWorkoutState,
                minimumInboxGeneration = pending.minimumInboxGeneration
            )
        ) {
            LivePushTargetResolution.AwaitingAuthoritativeRefresh -> Unit
            LivePushTargetResolution.GenericSocialFallback -> {
                focusedLivePushRoomId = null
                navController.navigate(AppDestination.Profile.route) { launchSingleTop = true }
                pushNavigationInbox.consume(pending.inboxEntryId)
                pendingExactLivePush = null
            }
            is LivePushTargetResolution.FocusLiveRoom -> {
                focusedLivePushRoomId = resolution.roomId
                navController.navigate(AppDestination.Profile.route) { launchSingleTop = true }
                pushNavigationInbox.consume(pending.inboxEntryId)
                pendingExactLivePush = null
            }
        }
    }
    val expectedTutorialBinding = authState.session?.let(trainingGuidanceManager::accountBinding)
    val tutorialAccountTransitionInProgress = expectedTutorialBinding == null ||
        trainingGuidanceManager.activeBinding != expectedTutorialBinding
    val tutorialHasLiveReservationOrRoom =
        liveWorkoutState.activeRoomId != null ||
            liveWorkoutState.inbox?.rooms.orEmpty().isNotEmpty() ||
            liveWorkoutState.actionsInFlight.isNotEmpty()
    val tutorialHasPendingExternalTarget = pendingSharedWorkout != null ||
        pendingPushNavigation != null ||
        pendingExactSocialPush != null ||
        pendingExactLivePush != null
    val tutorialHasBlockingDialog = showCloudSyncConflictDialog ||
        cloudConflictResolutionInProgress || accountDeletionInProgress
    val tutorialRootIsSafe = canPresentAutomaticTutorial(
        shouldRunForAccount = !UiAuditHooks.isActive,
        hasSession = authState.session != null,
        isStableWorkoutsRoot = currentRoute == AppDestination.Workouts.route,
        authenticationInProgress = authState.isLoading || authState.needsPasswordUpdate,
        introVisible = showIntro,
        hasPendingExternalTarget = tutorialHasPendingExternalTarget,
        hasActiveWorkout = activeWorkout != null,
        hasLiveReservationOrRoom = tutorialHasLiveReservationOrRoom,
        hasBlockingDialog = tutorialHasBlockingDialog,
        accountTransitionInProgress = tutorialAccountTransitionInProgress
    )
    LaunchedEffect(
        uiIsolationKey,
        tutorialProgress,
        tutorialRootIsSafe,
        tutorialMode,
        expectedTutorialBinding
    ) {
        val binding = expectedTutorialBinding ?: return@LaunchedEffect
        if (tutorialMode != null || tutorialReplayRequested || !tutorialRootIsSafe ||
            !trainingGuidanceManager.shouldRunAutomaticTutorial(
                FIRST_RUN_TUTORIAL_VERSION,
                binding
            )
        ) {
            return@LaunchedEffect
        }
        // Let the first Workouts layout and its anchors settle before moving accessibility focus.
        delay(300)
        if (trainingGuidanceManager.activeBinding == binding &&
            trainingGuidanceManager.shouldRunAutomaticTutorial(
                FIRST_RUN_TUTORIAL_VERSION,
                binding
            )
        ) {
            tutorialAccountBinding = binding
            tutorialStepIndex = 0
            pendingTutorialStepIndex = null
            tutorialCompletionSaveFailed = false
            tutorialMode = FirstRunTutorialMode.Automatic
        }
    }
    LaunchedEffect(
        uiIsolationKey,
        tutorialReplayRequested,
        tutorialRootIsSafe,
        expectedTutorialBinding
    ) {
        if (!tutorialReplayRequested || !tutorialRootIsSafe) return@LaunchedEffect
        val binding = expectedTutorialBinding ?: return@LaunchedEffect
        delay(300)
        if (trainingGuidanceManager.activeBinding == binding) {
            tutorialAccountBinding = binding
            tutorialStepIndex = 0
            pendingTutorialStepIndex = null
            tutorialCompletionSaveFailed = false
            tutorialMode = FirstRunTutorialMode.Replay
            tutorialReplayRequested = false
        }
    }
    LaunchedEffect(
        tutorialMode,
        tutorialHasPendingExternalTarget,
        activeWorkout != null,
        tutorialHasLiveReservationOrRoom,
        tutorialHasBlockingDialog,
        tutorialAccountTransitionInProgress
    ) {
        if (tutorialMode != null && (
                tutorialHasPendingExternalTarget || activeWorkout != null ||
                    tutorialHasLiveReservationOrRoom || tutorialHasBlockingDialog ||
                    tutorialAccountTransitionInProgress
                )
        ) {
            tutorialMode = null
            tutorialAccountBinding = null
            pendingTutorialStepIndex = null
            tutorialCompletionSaveFailed = false
        }
    }
    fun showTutorialStep(stepIndex: Int) {
        tutorialCompletionSaveFailed = false
        val safeIndex = stepIndex.coerceIn(FIRST_RUN_TUTORIAL_STEPS.indices)
        val destination = tutorialDestinationForStep(safeIndex)
        if (currentRoute == destination.route) {
            pendingTutorialStepIndex = null
            tutorialStepIndex = safeIndex
        } else {
            pendingTutorialStepIndex = safeIndex
            val preserveState = shouldPreserveBottomTabState(destination)
            navController.navigate(destination.route) {
                popUpTo(navController.graph.startDestinationId) {
                    saveState = preserveState
                }
                launchSingleTop = true
                restoreState = preserveState
            }
        }
    }
    LaunchedEffect(currentRoute, pendingTutorialStepIndex, tutorialMode) {
        val pendingStep = pendingTutorialStepIndex ?: return@LaunchedEffect
        if (tutorialMode == null ||
            currentRoute != tutorialDestinationForStep(pendingStep).route
        ) {
            return@LaunchedEffect
        }
        // Wait for the destination to place its target before moving the dialog focus/halo.
        delay(32)
        tutorialStepIndex = pendingStep
        pendingTutorialStepIndex = null
    }
    BackHandler(enabled = tutorialMode != null) {
        if (tutorialStepIndex > 0) showTutorialStep(tutorialStepIndex - 1)
    }
    val finishTutorial: (FirstRunTutorialCompletion) -> Unit = { completion ->
        when (tutorialMode) {
            FirstRunTutorialMode.Replay -> {
                tutorialMode = null
                tutorialAccountBinding = null
                pendingTutorialStepIndex = null
                tutorialCompletionSaveFailed = false
            }
            FirstRunTutorialMode.Automatic -> {
                val binding = tutorialAccountBinding
                if (binding != null && trainingGuidanceManager.recordTutorialCompletion(
                        version = FIRST_RUN_TUTORIAL_VERSION,
                        completion = completion,
                        expectedAccountBinding = binding
                    )
                ) {
                    tutorialMode = null
                    tutorialAccountBinding = null
                    pendingTutorialStepIndex = null
                    tutorialCompletionSaveFailed = false
                } else {
                    tutorialCompletionSaveFailed = true
                }
            }
            null -> Unit
        }
    }
    val dismissTutorial: (FirstRunTutorialCompletion) -> Unit = { completion ->
        tutorialDestinationAfterDismissal(completion)?.let { destination ->
            navController.navigate(destination.route) { launchSingleTop = true }
        }
        finishTutorial(completion)
    }
    val workoutInviteBadgeCount = (pendingSocialWorkoutInviteBadgeCount(
        inboxCount = friendsState?.workoutInbox?.pendingIncomingCount,
        dashboardCount = friendsState?.dashboard?.pendingWorkoutInviteCount
    ) + liveWorkoutState.inbox?.invitations.orEmpty().size).coerceAtMost(99)
    val lifecycleOwner = LocalLifecycleOwner.current
    DisposableEffect(lifecycleOwner, friendsViewModel, liveWorkoutViewModel, healthDataViewModel) {
        var hasObservedInitialResume = false
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_RESUME) {
                // Only runs for an account that connected Health Connect; never asks for permissions.
                healthDataViewModel?.importOnForeground()
                if (shouldRefreshSocialSurfacesOnResume(hasObservedInitialResume)) {
                    friendsViewModel?.refreshAll()
                    liveWorkoutViewModel?.refresh()
                }
                // ViewModel init already loads the background badge/inbox surfaces. LifecycleRegistry
                // can synchronously replay ON_RESUME when this observer is attached to a resumed
                // owner, so only later foreground resumes need another canonical refresh.
                hasObservedInitialResume = true
            }
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose { lifecycleOwner.lifecycle.removeObserver(observer) }
    }
    LaunchedEffect(friendsState?.acceptedWorkout?.inviteId, activeWorkout != null) {
        if (friendsState?.acceptedWorkout != null && activeWorkout == null) {
            setLiveWorkoutDraftTarget(null)
            navController.navigate(AppDestination.AddWorkout.route) {
                launchSingleTop = true
            }
        }
    }
    val pendingOpenActiveWorkout by activeWorkoutOpenInbox.pending.collectAsStateWithLifecycle()
    LaunchedEffect(
        pendingOpenActiveWorkout,
        activeWorkout != null,
        authState.session != null,
        authState.needsPasswordUpdate,
        navController
    ) {
        val requestId = pendingOpenActiveWorkout ?: return@LaunchedEffect
        val step = com.example.gymapp.service.openActiveWorkoutStep(
            hasSession = authState.session != null,
            needsPasswordUpdate = authState.needsPasswordUpdate,
            hasActiveWorkout = activeWorkout != null
        )
        when (step) {
            // No NavHost is shown (signed out / password update): keep the request until it is.
            com.example.gymapp.service.OpenActiveWorkoutStep.WaitForAccount -> Unit
            com.example.gymapp.service.OpenActiveWorkoutStep.Navigate -> {
                runCatching {
                    navController.navigate(AppDestination.ActiveWorkout.route) {
                        launchSingleTop = true
                    }
                }
                activeWorkoutOpenInbox.consume(requestId)
            }
            com.example.gymapp.service.OpenActiveWorkoutStep.WaitForWorkout -> {
                // The workout may still be loading after a cold start; give up if none appears.
                kotlinx.coroutines.delay(com.example.gymapp.service.OPEN_ACTIVE_WORKOUT_GRACE_MILLIS)
                activeWorkoutOpenInbox.consume(requestId)
            }
        }
    }
    val pendingOpenToday by activeWorkoutOpenInbox.todayPending.collectAsStateWithLifecycle()
    LaunchedEffect(
        pendingOpenToday,
        authState.session != null,
        authState.needsPasswordUpdate,
        navController
    ) {
        val requestId = pendingOpenToday ?: return@LaunchedEffect
        // No NavHost is shown yet: keep the workout reminder tap until it is.
        if (authState.session == null || authState.needsPasswordUpdate) return@LaunchedEffect
        // On a cold start the graph is not set yet; the app opens on Today anyway.
        runCatching {
            navController.navigate(AppDestination.Workouts.route) {
                popUpTo(navController.graph.startDestinationId) { saveState = false }
                launchSingleTop = true
            }
        }
        activeWorkoutOpenInbox.consumeToday(requestId)
    }
    val pendingStartShortcut by activeWorkoutOpenInbox.startShortcutPending
        .collectAsStateWithLifecycle()
    val rootAddWorkoutDraftState = rootAddWorkoutViewModel?.uiState
        ?.collectAsStateWithLifecycle()
        ?.value
    // Same predicate the Today screen uses in resumeRetainedWorkoutEditor.
    val shortcutHasRetainedDraft = shouldResumeRetainedWorkoutDraft(
        hasEditorDraft = rootAddWorkoutDraftState != null &&
            (rootAddWorkoutDraftState.isDirty ||
                rootAddWorkoutDraftState.exerciseDrafts.isNotEmpty() ||
                rootAddWorkoutDraftState.note.isNotBlank()),
        hasLiveTarget = hasSavedLiveWorkoutDraftTarget
    )
    LaunchedEffect(
        pendingStartShortcut,
        activeWorkout != null,
        authState.session != null,
        shortcutHasRetainedDraft
    ) {
        val requestId = pendingStartShortcut ?: return@LaunchedEffect
        val route = com.example.gymapp.service.startWorkoutShortcutRoute(
            hasSession = authState.session != null,
            hasActiveWorkout = activeWorkout != null,
            hasRetainedDraft = shortcutHasRetainedDraft
        )
        when (route) {
            com.example.gymapp.service.StartWorkoutShortcutRoute.OpenApp -> {
                // Signed out (or the session is still restoring): keep it briefly, then drop it.
                kotlinx.coroutines.delay(com.example.gymapp.service.OPEN_ACTIVE_WORKOUT_GRACE_MILLIS)
                activeWorkoutOpenInbox.consumeStartShortcut(requestId)
            }
            com.example.gymapp.service.StartWorkoutShortcutRoute.OpenActiveWorkout -> {
                runCatching {
                    navController.navigate(AppDestination.ActiveWorkout.route) {
                        launchSingleTop = true
                    }
                }
                activeWorkoutOpenInbox.consumeStartShortcut(requestId)
            }
            com.example.gymapp.service.StartWorkoutShortcutRoute.ResumeRetainedEditor -> {
                // In-progress plan: reopen the editor untouched (never reset or re-prepared).
                runCatching {
                    navController.navigate(AppDestination.AddWorkout.route) {
                        launchSingleTop = true
                    }
                }
                activeWorkoutOpenInbox.consumeStartShortcut(requestId)
            }
            com.example.gymapp.service.StartWorkoutShortcutRoute.OpenWorkoutEditor -> {
                // The draft flow starts empty on a cold launch; re-keying on it cancels this wait.
                kotlinx.coroutines.delay(com.example.gymapp.service.START_WORKOUT_SHORTCUT_SETTLE_MILLIS)
                runCatching {
                    navController.navigate(AppDestination.AddWorkout.route) {
                        launchSingleTop = true
                    }
                }
                activeWorkoutOpenInbox.consumeStartShortcut(requestId)
            }
        }
    }
    LaunchedEffect(liveWorkoutState.shouldOpenActiveWorkout, activeWorkout != null) {
        if (liveWorkoutState.shouldOpenActiveWorkout && activeWorkout != null) {
            navController.navigate(AppDestination.ActiveWorkout.route) {
                launchSingleTop = true
            }
            liveWorkoutViewModel?.consumeActiveWorkoutNavigation()
        }
    }

    liveWorkoutState.snapshot?.takeIf {
        it.room.roomId == liveWorkoutState.readOnlyRoomId &&
            it.self.state == "finished" && liveWorkoutState.error == null &&
            liveWorkoutState.isCloudAccount
    }?.let { snapshot ->
        FinishedLiveWorkoutDialog(
            snapshot = snapshot,
            onRefresh = { liveWorkoutViewModel?.refreshRoom(snapshot.room.roomId) },
            onDismiss = { liveWorkoutViewModel?.closeReadOnlyRoom() }
        )
    }

    fun updateCloudSyncPhase(
        session: AccountSession.Cloud,
        phase: CloudSyncPhase,
        errorReason: LocalizedText? = null
    ) {
        if (isSameCloudSessionGeneration(session, authManager.authState.value.session)) {
            cloudSyncStatus = cloudSyncUiStatus(
                phase = phase,
                lastSuccessAt = cloudSyncStatusStore.readLastSuccess(session.userId),
                errorReason = errorReason
            )
        }
    }

    fun recordCloudSyncSuccess(session: AccountSession.Cloud) {
        check(isSameCloudSessionGeneration(session, authManager.authState.value.session)) {
            "Cloud account changed while recording synchronization status."
        }
        val timestamp = System.currentTimeMillis()
        check(cloudSyncStatusStore.writeLastSuccess(session.userId, timestamp)) {
            "Could not persist the last successful synchronization time."
        }
        cloudSyncStatus = CloudSyncUiStatus(CloudSyncPhase.Synced, timestamp)
        staleCloudSaveRetries = 0
        cloudAutoRetryAttempts = 0
        cloudAutoRetryDelayMs = null
        cloudAutoRetryMode = null
        automaticPullRetryPending = false
    }

    /**
     * Keeps the exact core behind the sync baseline digest so a later divergence can be merged
     * workout by workout. Journal entries up to [forgetChangesThrough] are already in the cloud;
     * null keeps every entry because the cloud does not hold this device's changes yet.
     */
    fun recordWorkoutMergeBaseline(
        session: AccountSession.Cloud,
        core: WorkoutMergeCore,
        digest: String,
        forgetChangesThrough: Long?
    ) {
        val journal = workoutCloudSyncStateStore.read(session.userId)
            ?.localChangedAt
            .orEmpty()
            .filterValues { changedAt -> forgetChangesThrough == null || changedAt > forgetChangesThrough }
        // Without a stored baseline the next divergence falls back to the whole-history choice.
        runCatching { WorkoutCloudSyncState(session.userId, digest, core, journal) }
            .getOrNull()
            ?.let(workoutCloudSyncStateStore::write)
    }

    suspend fun recordWorkoutMergeBaselineFromState(
        session: AccountSession.Cloud,
        state: JSONObject,
        digest: String,
        forgetChangesThrough: Long?
    ) {
        val core = try {
            withContext(Dispatchers.Default) { workoutMergeCoreFromCloudState(state) }
        } catch (cancellation: CancellationException) {
            throw cancellation
        } catch (_: Exception) {
            null
        }
        if (core != null) {
            recordWorkoutMergeBaseline(session, core, digest, forgetChangesThrough)
        } else {
            workoutCloudSyncStateStore.read(session.userId)?.let { stored ->
                workoutCloudSyncStateStore.write(stored.copy(baselineDigest = null, baseline = null))
            }
        }
    }

    /** Records when each workout changed on this device, for the newer-wins rule. */
    fun stampLocalWorkoutChanges(session: AccountSession.Cloud, current: WorkoutMergeCore) {
        val previous = workoutLocalChangeTracker.lastSeen
        workoutLocalChangeTracker.lastSeen = current
        if (previous == null) return
        val changed = WorkoutCloudMerge.changedSessionStarts(previous, current)
        if (changed.isEmpty()) return
        val stored = workoutCloudSyncStateStore.read(session.userId)
            ?: WorkoutCloudSyncState(session.userId, null, null, emptyMap())
        workoutCloudSyncStateStore.write(stored.withChanges(changed, System.currentTimeMillis()))
    }

    /**
     * When this device and the cloud both changed since the last agreed baseline, merges them
     * workout by workout and applies the result to Room. Returns false when no exact baseline is
     * stored or the histories cannot be matched by start time, so the caller keeps the
     * whole-history choice. Autosave then uploads the merged history.
     */
    suspend fun mergeDivergedWorkoutHistories(
        session: AccountSession.Cloud,
        remoteState: JSONObject,
        remoteDigest: String,
        lastSyncedDigest: String?
    ): Boolean {
        val stored = workoutCloudSyncStateStore.read(session.userId) ?: return false
        val base = stored.baseline ?: return false
        if (lastSyncedDigest == null || stored.baselineDigest != lastSyncedDigest) return false
        val remoteCore = withContext(Dispatchers.Default) {
            workoutMergeCoreFromCloudState(remoteState)
        }
        return workoutLocalChangeTracker.mutex.withLock {
            val (localState, localCore) = repository.getWorkoutMergeSnapshot()
            stampLocalWorkoutChanges(session, localCore)
            val journal = workoutCloudSyncStateStore.read(session.userId)?.localChangedAt
                ?: stored.localChangedAt
            // Without a known row time the cloud copy wins ties.
            val remoteRowUpdatedAt = authManager.loadedRemoteStateRevisionMillis(session)
                ?: Long.MAX_VALUE
            val result = try {
                withContext(Dispatchers.Default) {
                    WorkoutCloudMerge.merge(
                        base = base,
                        local = localCore,
                        remote = remoteCore,
                        localChangedAt = journal,
                        remoteRowUpdatedAt = remoteRowUpdatedAt,
                        exerciseIdentity = ::workoutMergeExerciseIdentity
                    )
                }
            } catch (_: WorkoutMergeException) {
                return@withLock false
            }
            check(isSameCloudSessionGeneration(session, authManager.authState.value.session)) {
                "Cloud account changed while confirming the sync baseline."
            }
            repository.applyWorkoutCloudMerge(result.merged, localState)
            workoutLocalChangeTracker.lastSeen = repository.getWorkoutMergeSnapshot().second
            // The cloud still holds the remote copy until autosave uploads the merged history.
            recordWorkoutMergeBaseline(session, remoteCore, remoteDigest, forgetChangesThrough = null)
            check(cloudSyncBaselineStore.write(session.userId, remoteDigest)) {
                "Could not persist the cloud sync baseline. Automatic upload is paused."
            }
            true
        }
    }

    suspend fun syncActivityOnlyFromBaseline(
        session: AccountSession.Cloud,
        baseline: ActivityOnlyWorkoutCloudBaseline?,
        forceRemoteRead: Boolean = false
    ): ActivityOnlyWorkoutCloudBaseline {
        check(isSameCloudSessionGeneration(session, authManager.authState.value.session)) {
            "Cloud account changed before activity-only synchronization."
        }
        val synced = syncActivityOnlyWorkoutSidecar(
            ownerUserId = session.userId,
            baseline = baseline,
            readLocal = repository::getActivityOnlyWorkoutSnapshot,
            reconcileLocal = repository::reconcileActivityOnlyWorkoutSidecar,
            readRemote = {
                when (val result = authManager.loadActivityOnlyWorkouts(session)) {
                    is ActivityOnlyWorkoutReadResult.Available -> result.snapshot
                    ActivityOnlyWorkoutReadResult.Unavailable ->
                        throw ActivityOnlyWorkoutRpcUnavailableException()
                }
            },
            writeRemote = { revision, requestId, items ->
                authManager.syncActivityOnlyWorkouts(
                    session = session,
                    expectedRevision = revision,
                    requestId = requestId,
                    items = items
                )
            },
            readJournal = repository::getActivityOnlyWorkoutSyncJournal,
            persistJournal = repository::persistActivityOnlyWorkoutSyncJournal,
            clearJournal = repository::clearActivityOnlyWorkoutSyncJournal,
            persistBaseline = { confirmed ->
                check(confirmed.ownerUserId == session.userId &&
                    isSameCloudSessionGeneration(
                        session,
                        authManager.authState.value.session
                    )) {
                    "Cloud account changed while persisting activity-only baseline."
                }
                repository.persistActivityOnlyWorkoutSyncBaseline(confirmed.toRecord())
            },
            forceRemoteRead = forceRemoteRead
        )
        check(isSameCloudSessionGeneration(session, authManager.authState.value.session)) {
            "Cloud account changed during activity-only synchronization."
        }
        return synced
    }

    suspend fun pullAndSyncActivityOnly(
        session: AccountSession.Cloud
    ): ActivityOnlyWorkoutCloudBaseline? {
        check(isSameCloudSessionGeneration(session, authManager.authState.value.session)) {
            "Cloud account changed before loading activity-only history."
        }
        val durableBaseline = repository.getActivityOnlyWorkoutSyncBaseline(session.userId)
            ?.let(ActivityOnlyWorkoutCloudBaseline::fromRecord)
        return try {
            syncActivityOnlyFromBaseline(
                session = session,
                baseline = durableBaseline,
                forceRemoteRead = true
            )
        } catch (throwable: Throwable) {
            if (throwable is ActivityOnlyWorkoutRpcUnavailableException ||
                throwable is ActivityOnlyWorkoutSyncDeferredException
            ) null else throw throwable
        }
    }

    LaunchedEffect(uiIsolationKey) {
        if (authState.session is AccountSession.Local) {
            repository.seedBuiltInExercises()
            repository.seedDefaultExerciseMuscleMappings()
        }
    }

    LaunchedEffect(cloudSession?.sessionGeneration, cloudSyncRetryVersion) {
        val session = cloudSession ?: return@LaunchedEffect
        updateCloudSyncPhase(session, CloudSyncPhase.Checking)
        cloudPullGeneration = null
        activityOnlyCloudBaseline = null
        cloudSyncRetryMode = null
        // Manual sync, "Sync now" and session start all land here: drop any pending auto retry.
        // An automatic pull retry keeps the attempt counter so the cap still ends the retries.
        val automaticPullRetry = automaticPullRetryPending
        automaticPullRetryPending = false
        if (!automaticPullRetry) cloudAutoRetryAttempts = 0
        cloudAutoRetryDelayMs = null
        cloudAutoRetryMode = null
        val pullResult = runCatching {
            var pullConfirmedWithoutUpload = false
            val remoteState = authManager.loadRemoteState(session)
            val canonicalRoundTripSafe = if (remoteState != null && remoteState.length() > 0) {
                val preparedSharedState = if (isSharedCloudStateCandidate(remoteState)) {
                    withContext(Dispatchers.Default) {
                        prepareSharedCloudState(remoteState, session.userId)
                    }
                } else {
                    null
                }
                if (preparedSharedState == null) {
                    // Legacy cross-client rows remain readable, but they never arm an automatic
                    // write-back. Import them into the reviewed device snapshot, then require an
                    // explicit choice before publishing the canonical replacement.
                    repository.importBackupJsonObject(
                        remoteState,
                        activeUserId = session.userId,
                        activeRemote = true
                    )
                    val importedLocalState = repository.getCloudWorkoutProjectionState()
                    cloudSyncConflict = CloudSyncConflictSnapshot(
                        userId = session.userId,
                        sessionGeneration = session.sessionGeneration,
                        localDigest = importedLocalState.digest,
                        remoteDigest = null,
                        remoteExists = true
                    )
                    updateCloudSyncPhase(session, CloudSyncPhase.Conflict)
                    showCloudSyncConflictDialog = true
                    false
                } else {
                    sharedCloudExtensions = preparedSharedState.extensions
                    val remoteDigest = preparedSharedState.workoutDigest
                    // Stamps newer than the local read are edits the baseline does not cover.
                    val localReadAt = System.currentTimeMillis()
                    val localState = repository.getCloudWorkoutProjectionState()
                    val lastSyncedDigest = cloudSyncBaselineStore.read(session.userId)
                    when (cloudSnapshotApplyDecision(
                        localDigest = localState.digest,
                        remoteDigest = remoteDigest,
                        lastSyncedDigest = lastSyncedDigest,
                        localProjectionEmpty = localState.isEmpty
                    )) {
                        CloudSnapshotApplyDecision.Conflict -> if (
                            try {
                                mergeDivergedWorkoutHistories(
                                    session = session,
                                    remoteState = remoteState,
                                    remoteDigest = remoteDigest,
                                    lastSyncedDigest = lastSyncedDigest
                                )
                            } catch (cancellation: CancellationException) {
                                throw cancellation
                            } catch (_: Exception) {
                                false
                            }
                        ) {
                            // Both sides changed and were merged workout by workout; autosave
                            // uploads the merged history under the cached revision.
                            true
                        } else {
                            cloudSyncConflict = CloudSyncConflictSnapshot(
                                userId = session.userId,
                                sessionGeneration = session.sessionGeneration,
                                localDigest = localState.digest,
                                remoteDigest = remoteDigest,
                                remoteExists = true
                            )
                            updateCloudSyncPhase(session, CloudSyncPhase.Conflict)
                            showCloudSyncConflictDialog = true
                            false
                        }

                        CloudSnapshotApplyDecision.AlreadyCurrent -> {
                            check(isSameCloudSessionGeneration(
                                session,
                                authManager.authState.value.session
                            )) { "Cloud account changed while confirming the sync baseline." }
                            check(cloudSyncBaselineStore.write(session.userId, checkNotNull(remoteDigest))) {
                                "Could not persist the cloud sync baseline. Automatic upload is paused."
                            }
                            recordWorkoutMergeBaselineFromState(
                                session = session,
                                state = remoteState,
                                digest = remoteDigest,
                                forgetChangesThrough = localReadAt
                            )
                            check(isSameCloudSessionGeneration(
                                session,
                                authManager.authState.value.session
                            )) { "Cloud account changed while confirming the sync baseline." }
                            pullConfirmedWithoutUpload = true
                            true
                        }

                        CloudSnapshotApplyDecision.ReplaceAuthoritatively -> {
                            workoutLocalChangeTracker.mutex.withLock {
                                ExerciseMediaStore.preservePhotosAcrossReplace(
                                    context = applicationContext,
                                    ownerKey = session.databaseName(),
                                    loadExercises = repository::getExercisesForMediaRemap
                                ) {
                                    repository.replaceWithBackupJsonObject(
                                        root = remoteState,
                                        expectedLocalState = localState,
                                        activeUserId = session.userId,
                                        activeRemote = true
                                    )
                                }
                                workoutLocalChangeTracker.lastSeen =
                                    repository.getWorkoutMergeSnapshot().second
                            }
                            val replacedReadAt = System.currentTimeMillis()
                            val replacedState = repository.getCloudWorkoutProjectionState()
                            check(replacedState.digest == remoteDigest) {
                                "Cloud state did not round-trip safely. Automatic upload is paused."
                            }
                            check(isSameCloudSessionGeneration(
                                session,
                                authManager.authState.value.session
                            )) { "Cloud account changed while confirming the sync baseline." }
                            check(cloudSyncBaselineStore.write(session.userId, replacedState.digest)) {
                                "Could not persist the cloud sync baseline. Automatic upload is paused."
                            }
                            recordWorkoutMergeBaselineFromState(
                                session = session,
                                state = remoteState,
                                digest = replacedState.digest,
                                forgetChangesThrough = replacedReadAt
                            )
                            check(isSameCloudSessionGeneration(
                                session,
                                authManager.authState.value.session
                            )) { "Cloud account changed while confirming the sync baseline." }
                            pullConfirmedWithoutUpload = true
                            true
                        }

                        CloudSnapshotApplyDecision.UploadLocal -> {
                            check(isSameCloudSessionGeneration(
                                session,
                                authManager.authState.value.session
                            )) { "Cloud account changed while resuming local upload." }
                            // The remote digest is still the last confirmed baseline, so the
                            // account-specific Room state is the only changed side. The revision
                            // cached by loadRemoteState keeps the resumed upload compare-and-swap
                            // protected if another device writes before it reaches the server.
                            true
                        }
                    }
                }
            } else {
                sharedCloudExtensions = null
                // Missing remote state may initialize only a genuinely empty account database.
                // A non-empty projection could be stale data from a deleted remote row.
                val localState = repository.getCloudWorkoutProjectionState()
                shouldInitializeMissingRemoteState(localState.isEmpty).also { safeToInitialize ->
                    if (!safeToInitialize) {
                        cloudSyncConflict = CloudSyncConflictSnapshot(
                            userId = session.userId,
                            sessionGeneration = session.sessionGeneration,
                            localDigest = localState.digest,
                            remoteDigest = null,
                            remoteExists = false
                        )
                        updateCloudSyncPhase(session, CloudSyncPhase.Conflict)
                        showCloudSyncConflictDialog = true
                    }
                }
            }
            if (canonicalRoundTripSafe) {
                activityOnlyCloudBaseline = pullAndSyncActivityOnly(session)
                if (pullConfirmedWithoutUpload) recordCloudSyncSuccess(session)
            }
            canonicalRoundTripSafe
        }
        pullResult.onFailure { throwable ->
            if (throwable is CancellationException) throw throwable
            if (isSameCloudSessionGeneration(session, authManager.authState.value.session)) {
                val loadMessage = authErrorText(throwable, R.string.cloud_sync_load_failed)
                updateCloudSyncPhase(session, CloudSyncPhase.Error, loadMessage)
                cloudSyncRetryMode = CloudSyncRetryMode.Pull
                cloudAutoRetryDelayMillis(
                    message = loadMessage,
                    attempt = cloudAutoRetryAttempts,
                    networkFailure = isTransientNetworkFailure(throwable)
                )?.let { delayMs ->
                    // Transient network failure during the pull / stale-write reconcile: retry the
                    // pull on the same bounded schedule instead of waiting for the user.
                    cloudAutoRetryAttempts += 1
                    cloudAutoRetryMode = CloudSyncRetryMode.Pull
                    cloudAutoRetryDelayMs = delayMs
                }
                authManager.setMessage(loadMessage)
            }
        }
        pullResult.onSuccess { canonicalRoundTripSafe ->
            cloudAutoRetryAttempts = 0
            if (shouldSeedCatalogAfterCloudPull(canonicalRoundTripSafe) &&
                isSameCloudSessionGeneration(session, authManager.authState.value.session)
            ) {
                // A conflict must not mutate the reviewed local snapshot. Seed only after a safe
                // pull or after the user explicitly resolves the conflict below.
                repository.seedBuiltInExercises()
                repository.seedDefaultExerciseMuscleMappings()
                cloudSyncConflict = null
                showCloudSyncConflictDialog = false
                if (authManager.authState.value.message?.resourceId == R.string.cloud_sync_conflict) {
                    authManager.setMessage(null, isError = false)
                }
            }
            if (!canonicalRoundTripSafe &&
                isSameCloudSessionGeneration(session, authManager.authState.value.session)
            ) {
                cloudSyncRetryMode = if (cloudSyncConflict == null) {
                    CloudSyncRetryMode.Pull
                } else {
                    null
                }
                authManager.setMessage(
                    LocalizedText(R.string.cloud_sync_conflict)
                )
                updateCloudSyncPhase(
                    session,
                    if (cloudSyncConflict == null) CloudSyncPhase.Error else CloudSyncPhase.Conflict,
                    LocalizedText(R.string.cloud_sync_conflict)
                )
            }
        }
        val activeSession = authManager.authState.value.session as? AccountSession.Cloud
        if (shouldEnableCloudAutosave(
                pullSucceeded = pullResult.isSuccess,
                canonicalRoundTripSafe = pullResult.getOrDefault(false),
                pulledSession = session,
                activeSession = activeSession
            )
        ) {
            cloudPullGeneration = session.sessionGeneration
        }
    }

    // Serializes the debounced autosave and the logout flush, so they never race two CAS writes.
    val cloudAutosaveMutex = remember { Mutex() }

    suspend fun uploadCloudAutosaveSnapshot(session: AccountSession.Cloud) {
        val owner = BackupOwner(
            accountId = session.userId,
            userId = session.userId,
            email = session.email,
            remote = true
        )
        val snapshotTakenAt = System.currentTimeMillis()
        val canonicalState = repository.buildCloudBackupJson(owner = owner)
        val state = attachSharedCloudExtensions(
            canonicalCore = canonicalState,
            extensions = sharedCloudExtensions
        )
        val stateDigest = withContext(Dispatchers.Default) {
            checkNotNull(canonicalWorkoutPayloadDigest(state))
        }
        val stats = repository.getSyncProfileStats()
        authManager.saveRemoteState(
            session = session,
            state = state,
            xp = stats.xp,
            level = stats.level,
            workouts = stats.workouts,
            workoutDurations = workoutDurationSyncItems(canonicalState)
        )
        // The server has committed this snapshot. Record both baselines even if the caller is
        // cancelled now (for example the bounded logout flush), so the next sign-in does not take
        // the conflict path for a write that already landed. Only local work runs here.
        withContext(NonCancellable) {
            check(isSameCloudSessionGeneration(
                session,
                authManager.authState.value.session
            )) { "Cloud account changed while confirming the sync baseline." }
            check(cloudSyncBaselineStore.write(session.userId, stateDigest)) {
                "Could not persist the cloud sync baseline. Automatic upload is paused."
            }
            recordWorkoutMergeBaselineFromState(
                session = session,
                state = state,
                digest = stateDigest,
                forgetChangesThrough = snapshotTakenAt
            )
        }
        activityOnlyCloudBaseline?.let { baseline ->
            activityOnlyCloudBaseline = syncActivityOnlyFromBaseline(
                session = session,
                baseline = baseline
            )
        }
        check(isSameCloudSessionGeneration(
            session,
            authManager.authState.value.session
        )) { "Cloud account changed while confirming the sync baseline." }
        recordCloudSyncSuccess(session)
    }

    /**
     * Logout's best-effort final upload (iOS parity). It waits for an in-flight autosave, then
     * re-checks under the lock, so a save that already succeeded or failed is not repeated. The
     * caller bounds it with a timeout and signs out whatever happens here.
     */
    suspend fun flushCloudAutosaveBeforeLogout(session: AccountSession.Cloud) {
        cloudAutosaveMutex.withLock {
            if (shouldFlushCloudAutosaveBeforeLogout(
                    session = session,
                    activeSession = authManager.authState.value.session,
                    autosaveArmedGeneration = cloudPullGeneration,
                    syncPhase = cloudSyncStatus?.phase,
                    authLoading = authManager.authState.value.isLoading
                )
            ) {
                uploadCloudAutosaveSnapshot(session)
            }
        }
    }

    LaunchedEffect(cloudSession?.sessionGeneration, cloudPullGeneration) {
        val session = cloudSession ?: return@LaunchedEffect
        if (cloudPullGeneration != session.sessionGeneration) return@LaunchedEffect
        combine(
            repository.observeSessions(),
            repository.observeExercises(),
            repository.observeExerciseMuscleMappings(),
            repository.observeActivityOnlyWorkoutFingerprint()
        ) { sessions, exercises, mappings, activityOnlyFingerprint ->
            listOf(
                sessions.size.toString(),
                exercises.size.toString(),
                mappings.size.toString(),
                activityOnlyFingerprint
            )
        }
            .onEach { updateCloudSyncPhase(session, CloudSyncPhase.Pending) }
            .debounce(1_500)
            .collect {
                if (authManager.authState.value.isLoading) return@collect
                cloudAutosaveMutex.withLock {
                    runCatching {
                        uploadCloudAutosaveSnapshot(session)
                    }.onFailure { throwable ->
                        if (throwable is CancellationException) throw throwable
                        cloudPullGeneration = null
                        if (isSameCloudSessionGeneration(
                                session,
                                authManager.authState.value.session
                            )
                        ) {
                            val message = authErrorText(throwable, R.string.cloud_sync_save_failed)
                            if (message.resourceId == R.string.cloud_sync_conflict &&
                                staleCloudSaveRetries < MAX_STALE_CLOUD_SAVE_RETRIES
                            ) {
                                // Another device wrote first: reload the row, merge it workout by
                                // workout against the stored baseline, and upload again.
                                staleCloudSaveRetries += 1
                                cloudSyncRetryVersion += 1
                                return@onFailure
                            }
                            cloudSyncRetryMode = cloudSyncRetryModeForSaveFailure(message)
                            if (cloudSyncRetryMode == CloudSyncRetryMode.ResumeAutosave) {
                                cloudAutoRetryDelayMillis(
                                    message = message,
                                    attempt = cloudAutoRetryAttempts,
                                    networkFailure = isTransientNetworkFailure(throwable)
                                )?.let { delayMs ->
                                    cloudAutoRetryAttempts += 1
                                    cloudAutoRetryMode = CloudSyncRetryMode.ResumeAutosave
                                    cloudAutoRetryDelayMs = delayMs
                                }
                            }
                            updateCloudSyncPhase(
                                session,
                                if (message.resourceId == R.string.cloud_sync_conflict) {
                                    CloudSyncPhase.Conflict
                                } else {
                                    CloudSyncPhase.Error
                                },
                                message
                            )
                            authManager.setMessage(message)
                        }
                    }
                }
            }
    }

    // Re-arms autosave or re-runs the pull after a transient network failure; cancelled by a session change (key) or
    // by any manual action that clears the pending delay.
    LaunchedEffect(cloudSession?.sessionGeneration, cloudAutoRetryDelayMs) {
        val session = cloudSession ?: return@LaunchedEffect
        val delayMs = cloudAutoRetryDelayMs ?: return@LaunchedEffect
        delay(delayMs)
        cloudAutoRetryDelayMs = null
        val active = authManager.authState.value.session as? AccountSession.Cloud
        if (active == null || !isSameCloudSessionGeneration(session, active)) return@LaunchedEffect
        // The user (toast action) or a full pull may already have taken over.
        val retryMode = cloudAutoRetryMode
        cloudAutoRetryMode = null
        if (retryMode == null ||
            cloudPullGeneration != null ||
            cloudSyncRetryMode != retryMode
        ) {
            return@LaunchedEffect
        }
        cloudSyncRetryMode = null
        if (isRetryableCloudSyncMessage(authManager.authState.value.message)) {
            authManager.setMessage(null, isError = false)
        }
        when (retryMode) {
            CloudSyncRetryMode.Pull -> {
                automaticPullRetryPending = true
                cloudSyncRetryVersion += 1
            }
            CloudSyncRetryMode.ResumeAutosave -> cloudPullGeneration = active.sessionGeneration
        }
    }

    LaunchedEffect(cloudSession?.sessionGeneration) {
        val session = cloudSession ?: return@LaunchedEffect
        workoutLocalChangeTracker.lastSeen = null
        combine(
            repository.observeSessions(),
            repository.observeExercises()
        ) { sessions, exercises -> sessions.size + exercises.size }
            .debounce(1_000)
            .collect {
                try {
                    workoutLocalChangeTracker.mutex.withLock {
                        if (!isSameCloudSessionGeneration(session, authManager.authState.value.session)) {
                            return@withLock
                        }
                        stampLocalWorkoutChanges(session, repository.getWorkoutMergeSnapshot().second)
                    }
                } catch (cancellation: CancellationException) {
                    throw cancellation
                } catch (_: Exception) {
                    // A missed stamp only makes the cloud copy win a divergent edit.
                }
            }
    }

    var workoutNotificationPermissionGeneration by remember { mutableIntStateOf(0) }
    val workoutNotificationPermissionLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestPermission()
    ) { granted ->
        if (granted) workoutNotificationPermissionGeneration++
    }

    LaunchedEffect(uiIsolationKey, workoutNotificationPermissionGeneration) {
        // The ongoing "active workout" notification, Android's counterpart of the iOS Live
        // Activity. It follows the workout and its rest timer and clears when the workout ends.
        val session = authManager.authState.value.session ?: return@LaunchedEffect
        val accountKey = restTimerAccountKey(session) ?: return@LaunchedEffect
        combine(
            repository.observeActiveWorkout(),
            restTimerController.activeWorkoutTimerSnapshot
        ) { details, timer -> details to timer }
            .collectLatest { (details, timer) ->
                if (details == null) {
                    ActiveWorkoutNotifier.cancel(applicationContext)
                    return@collectLatest
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                    ActiveWorkoutNotifier.shouldRequestPermission(applicationContext)
                ) {
                    ActiveWorkoutNotifier.markPermissionRequested(applicationContext)
                    workoutNotificationPermissionLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
                }
                val restEndsAt = timer
                    ?.takeIf { it.accountKey == accountKey && it.sessionStartedAt == details.activeWorkout.startedAt }
                    ?.restEndsAt
                val live = withContext(Dispatchers.IO) { isLiveWorkout(applicationContext, session, details) }
                fun post() = ActiveWorkoutNotifier.show(
                    applicationContext,
                    activeWorkoutNotificationContent(
                        sessionStartedAt = details.activeWorkout.startedAt,
                        revision = details.activeWorkout.revision,
                        exercises = details.notificationExercises(),
                        restEndsAt = restEndsAt,
                        nowMillis = System.currentTimeMillis(),
                        isLiveWorkout = live
                    )
                )
                post()
                val untilRestEnds = (restEndsAt ?: 0L) - System.currentTimeMillis()
                if (untilRestEnds > 0L) {
                    // Switch from the countdown back to the next set once the rest is over.
                    delay(untilRestEnds + 500L)
                    post()
                }
            }
    }

    var cloudConflictBackupInProgress by key(uiIsolationKey) { remember { mutableStateOf(false) } }
    val cloudConflictBackupLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.CreateDocument("application/json")
    ) { uri ->
        if (uri == null) {
            cloudConflictBackupInProgress = false
        } else {
            // The backup is exported here, not held across the picker: the activity can be
            // recreated while the picker is open, which would leave an empty document behind.
            val conflict = cloudSyncConflict
            val session = cloudSession
            cloudConflictBackupInProgress = true
            coroutineScope.launch {
                var saved = false
                try {
                    saved = runCatching {
                        check(
                            conflict != null && session != null &&
                                conflict.userId == session.userId &&
                                conflict.sessionGeneration == session.sessionGeneration &&
                                isSameCloudSessionGeneration(
                                    session,
                                    authManager.authState.value.session
                                )
                        )
                        // Same manual-backup JSON as the Account sheet export, of this phone only.
                        val json = repository.exportBackupJson(
                            includeDiagnostics = false,
                            owner = BackupOwner(
                                accountId = session.userId,
                                userId = session.userId,
                                email = session.email,
                                remote = true
                            )
                        )
                        withContext(Dispatchers.IO) {
                            writeCloudSyncConflictBackup(json) {
                                applicationContext.contentResolver.openOutputStream(uri, "wt")
                            }
                        }
                    }.getOrElse { throwable ->
                        if (throwable is CancellationException) throw throwable
                        false
                    }
                } finally {
                    cloudConflictBackupInProgress = false
                    if (!saved) {
                        // Never leave an empty file the user could mistake for a real backup.
                        withContext(NonCancellable + Dispatchers.IO) {
                            runCatching {
                                DocumentsContract.deleteDocument(
                                    applicationContext.contentResolver,
                                    uri
                                )
                            }
                        }
                    }
                }
                authManager.setMessage(
                    LocalizedText(
                        if (saved) R.string.cloud_sync_conflict_backup_saved
                        else R.string.backup_export_failed
                    ),
                    isError = !saved
                )
            }
        }
    }
    val backupBeforeCloudSyncChoice: () -> Unit = backup@{
        if (cloudConflictBackupInProgress || cloudConflictResolutionInProgress) return@backup
        val conflict = cloudSyncConflict ?: return@backup
        val session = cloudSession ?: return@backup
        if (conflict.userId != session.userId ||
            conflict.sessionGeneration != session.sessionGeneration
        ) return@backup
        cloudConflictBackupInProgress = true
        cloudConflictBackupLauncher.launch(CLOUD_SYNC_CONFLICT_BACKUP_FILE_NAME)
    }

    val resolveCloudSyncConflict: (Boolean) -> Unit = resolve@{ useCloudVersion ->
        if (cloudConflictResolutionInProgress) return@resolve
        val conflict = cloudSyncConflict ?: return@resolve
        val session = cloudSession ?: return@resolve
        if (conflict.userId != session.userId ||
            conflict.sessionGeneration != session.sessionGeneration
        ) return@resolve

        cloudConflictResolutionInProgress = true
        coroutineScope.launch {
            val result = runCatching {
                check(isSameCloudSessionGeneration(
                    session,
                    authManager.authState.value.session
                )) { "Cloud account changed while confirming the sync baseline." }

                // Reload immediately before the choice so the cached server revision can protect
                // a local upload and both reviewed digests can be checked again.
                val remoteState = authManager.loadRemoteState(session)
                    ?.takeIf { it.length() > 0 }
                val preparedRemote = remoteState?.let { candidate ->
                    if (isSharedCloudStateCandidate(candidate)) {
                        withContext(Dispatchers.Default) {
                            prepareSharedCloudState(candidate, session.userId)
                        }
                    } else {
                        null
                    }
                }
                sharedCloudExtensions = preparedRemote?.extensions
                val remoteDigest = preparedRemote?.workoutDigest
                val localState = repository.getCloudWorkoutProjectionState()

                runCurrentCloudSyncConflictAction(
                    conflict = conflict,
                    userId = session.userId,
                    sessionGeneration = session.sessionGeneration,
                    localDigest = localState.digest,
                    remoteDigest = remoteDigest,
                    remoteExists = remoteState != null
                ) {
                    if (useCloudVersion) {
                        val acceptedRemote = checkNotNull(remoteState) {
                            "Cloud data changed on another device. Reload it before syncing again."
                        }
                        val acceptedPrepared = checkNotNull(preparedRemote) {
                            "Cloud state did not round-trip safely. Automatic upload is paused."
                        }
                        val acceptedDigest = acceptedPrepared.workoutDigest
                        workoutLocalChangeTracker.mutex.withLock {
                            ExerciseMediaStore.preservePhotosAcrossReplace(
                                context = applicationContext,
                                ownerKey = session.databaseName(),
                                loadExercises = repository::getExercisesForMediaRemap
                            ) {
                                repository.replaceWithBackupJsonObject(
                                    root = acceptedRemote,
                                    expectedLocalState = localState,
                                    activeUserId = session.userId,
                                    activeRemote = true
                                )
                            }
                            workoutLocalChangeTracker.lastSeen =
                                repository.getWorkoutMergeSnapshot().second
                        }
                        val replacedReadAt = System.currentTimeMillis()
                        val replacedState = repository.getCloudWorkoutProjectionState()
                        check(replacedState.digest == acceptedDigest) {
                            "Cloud state did not round-trip safely. Automatic upload is paused."
                        }
                        check(isSameCloudSessionGeneration(
                            session,
                            authManager.authState.value.session
                        )) { "Cloud account changed while confirming the sync baseline." }
                        check(cloudSyncBaselineStore.write(session.userId, acceptedDigest)) {
                            "Could not persist the cloud sync baseline. Automatic upload is paused."
                        }
                        recordWorkoutMergeBaselineFromState(
                            session = session,
                            state = acceptedRemote,
                            digest = acceptedDigest,
                            forgetChangesThrough = replacedReadAt
                        )
                    } else {
                        val owner = BackupOwner(
                            accountId = session.userId,
                            userId = session.userId,
                            email = session.email,
                            remote = true
                        )
                        // Edits made while the upload is in flight are not in the uploaded state.
                        val snapshotTakenAt = System.currentTimeMillis()
                        val canonicalLocalBackup = repository.buildCloudBackupJson(owner = owner)
                        val localBackup = attachSharedCloudExtensions(
                            canonicalCore = canonicalLocalBackup,
                            extensions = sharedCloudExtensions
                        )
                        val localDigest = withContext(Dispatchers.Default) {
                            checkNotNull(canonicalWorkoutPayloadDigest(localBackup))
                        }
                        check(localDigest == localState.digest) {
                            "Local workout data changed while cloud state was loading. Automatic replacement is paused."
                        }
                        val stats = repository.getSyncProfileStats()
                        check(isSameCloudSessionGeneration(
                            session,
                            authManager.authState.value.session
                        )) { "Cloud account changed while confirming the sync baseline." }
                        authManager.saveRemoteState(
                            session = session,
                            state = localBackup,
                            xp = stats.xp,
                            level = stats.level,
                            workouts = stats.workouts,
                            workoutDurations = workoutDurationSyncItems(canonicalLocalBackup)
                        )
                        check(isSameCloudSessionGeneration(
                            session,
                            authManager.authState.value.session
                        )) { "Cloud account changed while confirming the sync baseline." }
                        check(cloudSyncBaselineStore.write(session.userId, localDigest)) {
                            "Could not persist the cloud sync baseline. Automatic upload is paused."
                        }
                        recordWorkoutMergeBaselineFromState(
                            session = session,
                            state = localBackup,
                            digest = localDigest,
                            forgetChangesThrough = snapshotTakenAt
                        )
                    }
                    // Apply additive public-catalog migrations only after the selected version is
                    // safely accepted; autosave will then publish the additive change if needed.
                    repository.seedBuiltInExercises()
                    repository.seedDefaultExerciseMuscleMappings()
                    activityOnlyCloudBaseline = pullAndSyncActivityOnly(session)
                    recordCloudSyncSuccess(session)
                }
            }

            result.exceptionOrNull()?.let { throwable ->
                if (throwable is CancellationException) throw throwable
            }
            cloudConflictResolutionInProgress = false
            result.onSuccess {
                if (isSameCloudSessionGeneration(
                        session,
                        authManager.authState.value.session
                    )
                ) {
                    cloudSyncConflict = null
                    showCloudSyncConflictDialog = false
                    cloudSyncRetryMode = null
                    cloudPullGeneration = session.sessionGeneration
                    authManager.setMessage(
                        LocalizedText(
                            if (useCloudVersion) R.string.cloud_sync_used_cloud
                            else R.string.cloud_sync_kept_device
                        ),
                        isError = false
                    )
                }
            }.onFailure { throwable ->
                if (isSameCloudSessionGeneration(
                        session,
                        authManager.authState.value.session
                    )
                ) {
                    cloudSyncConflict = null
                    showCloudSyncConflictDialog = false
                    cloudPullGeneration = null
                    cloudSyncRetryMode = CloudSyncRetryMode.Pull
                    val resolutionMessage =
                        authErrorText(throwable, R.string.cloud_sync_resolution_failed)
                    updateCloudSyncPhase(session, CloudSyncPhase.Error, resolutionMessage)
                    authManager.setMessage(resolutionMessage)
                }
            }
        }
    }

    val titleRes = when {
        currentRoute == AppDestination.Workouts.route -> R.string.title_workouts
        currentRoute == AppDestination.Missions.route -> R.string.title_missions
        currentRoute == AppDestination.Exercises.route -> R.string.title_exercises
        currentRoute == AppDestination.Progress.route -> R.string.title_progress
        currentRoute == AppDestination.Profile.route -> R.string.title_profile
        currentRoute?.startsWith("friend/") == true -> R.string.friend_details_title
        currentRoute == AppDestination.Ranks.route -> R.string.title_ranks
        currentRoute?.startsWith(AppDestination.AddWorkout.route) == true -> R.string.title_workout_plan
        currentRoute == AppDestination.ActiveWorkout.route -> R.string.active_workout_title
        currentRoute?.startsWith("workout_detail/") == true -> R.string.title_workout_detail
        currentRoute?.startsWith("post_workout_summary/") == true -> R.string.title_post_workout_summary
        else -> R.string.app_name
    }
    val topAppBarScrollBehavior = TopAppBarDefaults.enterAlwaysScrollBehavior()
    val activeWorkoutToolbarState = remember { ActiveWorkoutToolbarState() }
    val isActiveWorkoutRoute = currentRoute == AppDestination.ActiveWorkout.route

    CompositionLocalProvider(LocalGymToastController provides toastController) {
    key(uiIsolationKey, selectedLanguage) {
        GymBackground {
            Box(modifier = Modifier.fillMaxSize()) {
            if (authState.needsPasswordUpdate) {
                PasswordUpdateScreen(
                    uiState = authState,
                    onUpdatePassword = { password ->
                        coroutineScope.launch {
                            authManager.setLoading(true)
                            runCatching {
                                authManager.updatePassword(password)
                            }.onFailure { throwable ->
                                authManager.setMessage(
                                    authErrorText(
                                        throwable,
                                        R.string.auth_password_update_failed
                                    )
                                )
                            }
                        }
                    },
                    onCancel = authManager::logout,
                    modifier = Modifier.fillMaxSize()
                )
                return@Box
            }

            if (authState.session == null) {
                AuthScreen(
                    uiState = authState,
                    selectedLanguage = selectedLanguage,
                    onLanguageSelected = languageManager::setLanguage,
                    onLogin = { email, password ->
                        coroutineScope.launch {
                            authManager.setLoading(true)
                            runCatching {
                                authManager.login(email, password)
                                authManager.setMessage(null)
                            }.onFailure { throwable ->
                                if (requiresEmailConfirmation(throwable)) {
                                    authManager.showEmailConfirmation(email)
                                } else {
                                    authManager.setMessage(
                                        authErrorText(throwable, R.string.auth_message_login_failed)
                                    )
                                }
                            }
                        }
                    },
                    onSignUp = { email, password, displayName ->
                        coroutineScope.launch {
                            authManager.setLoading(true)
                            runCatching {
                                val session = authManager.signUp(email, password, displayName)
                                // The account request succeeded (confirmation may still be pending).
                                conversionAnalytics.logSignUp()
                                if (session == null) {
                                    authManager.showEmailConfirmation(email)
                                    return@runCatching
                                }
                                authManager.setMessage(null)
                            }.onFailure { throwable ->
                                authManager.setMessage(
                                    authErrorText(throwable, R.string.auth_message_signup_failed)
                                )
                            }
                        }
                    },
                    onResendConfirmation = { email ->
                        coroutineScope.launch {
                            authManager.setLoading(true)
                            runCatching {
                                authManager.resendSignUpConfirmation(email)
                                authManager.setMessage(
                                    LocalizedText(R.string.auth_message_confirmation_sent),
                                    isError = false
                                )
                            }.onFailure { throwable ->
                                authManager.setMessage(
                                    authErrorText(
                                        throwable,
                                        R.string.auth_message_confirmation_failed
                                    )
                                )
                            }
                        }
                    },
                    onDismissEmailConfirmation = authManager::dismissEmailConfirmation,
                    onPasswordReset = { email ->
                        coroutineScope.launch {
                            authManager.setLoading(true)
                            runCatching {
                                authManager.requestPasswordReset(email)
                                authManager.setMessage(
                                    LocalizedText(R.string.auth_message_password_reset_sent),
                                    isError = false
                                )
                            }.onFailure { throwable ->
                                authManager.setMessage(
                                    authErrorText(
                                        throwable,
                                        R.string.auth_message_password_reset_failed
                                    )
                                )
                            }
                        }
                    },
                    savedLocalProfiles = authManager.savedLocalProfiles(),
                    onContinueLocal = { displayName, resumeExisting ->
                        authManager.setLoading(true)
                        runCatching {
                            authManager.setLocal(displayName, resumeExisting)
                        }.onFailure { throwable ->
                            authManager.setMessage(
                                authErrorText(
                                    throwable,
                                    R.string.auth_message_local_profile_failed
                                )
                            )
                        }
                    },
                    modifier = Modifier.fillMaxSize()
                )
                AnimatedVisibility(
                    visible = showIntro,
                    enter = EnterTransition.None,
                    exit = fadeOut(tween(280)) + scaleOut(targetScale = 1.015f, animationSpec = tween(280))
                ) {
                    AppIntroSplash()
                }
                return@Box
            }

            val signedInMessage = authState.message?.asString()
            val retryLabel = stringResource(R.string.action_retry)
            val resolveLabel = stringResource(R.string.cloud_sync_resolve_action)
            val closeLabel = stringResource(R.string.action_close)
            LaunchedEffect(
                signedInMessage,
                authState.messageIsError,
                authState.message?.resourceId,
                cloudSyncConflict,
                cloudSyncConflictNoticeVersion,
                currentRoute
            ) {
                if (signedInMessage == null) {
                    cloudSyncRetryMode = null
                    toastController.dismissCurrent()
                    return@LaunchedEffect
                }
                val retryMode = cloudSyncRetryMode
                val conflictShownInProfile =
                    currentRoute == AppDestination.Profile.route &&
                        authState.message?.resourceId == R.string.cloud_sync_conflict
                if (conflictShownInProfile) {
                    toastController.dismissCurrent()
                    return@LaunchedEffect
                }
                val resolvableConflict =
                    authState.message?.resourceId == R.string.cloud_sync_conflict &&
                        cloudSyncConflict != null
                val retryable = retryMode != null &&
                    isRetryableCloudSyncMessage(authState.message)
                val result = toastController.show(
                    message = signedInMessage,
                    actionLabel = when {
                        resolvableConflict -> resolveLabel
                        retryable -> retryLabel
                        authState.messageIsError -> closeLabel
                        else -> null
                    },
                    duration = if (authState.messageIsError) {
                        GymToastDuration.Indefinite
                    } else {
                        GymToastDuration.Auto
                    }
                )
                if (result == GymToastResult.ActionPerformed) {
                    if (resolvableConflict) {
                        showCloudSyncConflictDialog = true
                        return@LaunchedEffect
                    }
                    if (retryable) {
                        when (retryMode) {
                            CloudSyncRetryMode.Pull -> cloudSyncRetryVersion += 1
                            CloudSyncRetryMode.ResumeAutosave -> {
                                cloudAutoRetryAttempts = 0
                                cloudAutoRetryDelayMs = null
                                cloudAutoRetryMode = null
                                cloudPullGeneration =
                                    (authManager.authState.value.session as? AccountSession.Cloud)
                                        ?.sessionGeneration
                            }
                        }
                    }
                    cloudSyncRetryMode = null
                    authManager.setMessage(null, isError = false)
                } else if (!authState.messageIsError) {
                    cloudSyncRetryMode = null
                    authManager.setMessage(null, isError = false)
                }
            }

            val discardActiveWorkoutFailed = stringResource(R.string.active_workout_discard_failed)
            // One discard path for the Today focus card and the resume bar.
            val discardActiveWorkout: () -> Unit = {
                activeWorkout?.activeWorkout?.revision?.let { activeRevision ->
                    coroutineScope.launch {
                        val discarded = runCatching {
                            repository.discardActiveWorkout(activeRevision)
                        }.getOrNull() == com.example.gymapp.data.repository.DiscardActiveWorkoutResult.Discarded
                        if (discarded) {
                            runCatching { restTimerController.stop() }
                        } else {
                            toastController.show(discardActiveWorkoutFailed)
                        }
                    }
                }
            }
            val resumeBarFocus = remember(activeWorkout) { activeWorkoutFocus(activeWorkout) }
            val showsContinueWorkoutBar = resumeBarFocus != null && shouldShowContinueWorkoutBar(
                hasActiveWorkout = activeWorkout != null,
                isActiveWorkoutRoute = isActiveWorkoutRoute,
                isTodayRoute = currentRoute == AppDestination.Workouts.route
            )

            // The Exercises list draws under the floating tab bar and pads its last item instead.
            val scrollsUnderTabBar = currentRoute == AppDestination.Exercises.route
            Scaffold(
                modifier = Modifier
                    .fillMaxSize()
                    .then(
                        // With no bar on screen its scroll offset limit is never measured, so
                        // the connection would swallow list scrolling.
                        if (hasCollapsingTopAppBar) {
                            Modifier.nestedScroll(topAppBarScrollBehavior.nestedScrollConnection)
                        } else {
                            Modifier
                        }
                    )
                    .semantics {
                        if (tutorialMode != null) hideFromAccessibility()
                    },
                containerColor = Color.Transparent,
                contentColor = MaterialTheme.colorScheme.onBackground,
                topBar = {
                    AppTopBar(
                        titleRes = titleRes,
                        isRootDestination = isBottomTabRoute,
                        showRootTitle = !hasInContentRootHeader && !showsProfileSubScreen,
                        interactionsEnabled = currentRoute?.startsWith(
                            AppDestination.AddWorkout.route
                        ) != true || !addWorkoutEditorInteractionLocked,
                        onBack = {
                            if (currentRoute?.startsWith(AppDestination.AddWorkout.route) != true ||
                                !addWorkoutEditorInteractionLocked
                            ) {
                                navController.navigateUp()
                            }
                        },
                        backContentDescriptionRes = when {
                            isActiveWorkoutRoute -> R.string.active_workout_minimize
                            currentRoute?.startsWith(AppDestination.AddWorkout.route) == true ->
                                R.string.action_close
                            else -> null
                        },
                        backHintRes = if (isActiveWorkoutRoute) {
                            R.string.active_workout_minimize_hint
                        } else {
                            null
                        },
                        actions = if (isActiveWorkoutRoute &&
                            (activeWorkoutToolbarState.showsOverflow || activeWorkoutToolbarState.showsFinish)
                        ) {
                            {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    if (activeWorkoutToolbarState.showsFinish) {
                                        ActiveWorkoutFinishAction(activeWorkoutToolbarState)
                                    }
                                    if (activeWorkoutToolbarState.showsOverflow) {
                                        ActiveWorkoutOverflowMenu(activeWorkoutToolbarState)
                                    }
                                }
                            }
                        } else {
                            null
                        },
                        scrollBehavior = topAppBarScrollBehavior
                    )
                },
                bottomBar = {
                    if (isBottomTabRoute) {
                        // Docked tab bar. Glass only where content really scrolls under it (Exercises); below
                        // API 31 or with battery saver it stays the solid screen background with its hairline.
                        AppleTabBar(
                            modifier = Modifier.onSizeChanged { tabBarHeightPx = it.height },
                            glassState = if (scrollsUnderTabBar) glassState else null,
                            tabs = AppDestination.bottomTabs.map { tab ->
                                val tabWorkoutInviteCount = if (tab == AppDestination.Profile) {
                                    workoutInviteBadgeCount
                                } else {
                                    0
                                }
                                val tutorialTarget = when (tab) {
                                    AppDestination.Exercises -> TutorialTarget.NavigationExercises
                                    AppDestination.Progress -> TutorialTarget.NavigationProgress
                                    AppDestination.Profile -> TutorialTarget.NavigationProfile
                                    else -> null
                                }
                                val (outlineIcon, filledIcon) = tab.tabIcons()
                                AppleTabItem(
                                    selected = currentRoute == tab.route,
                                    label = stringResource(tab.labelRes),
                                    outlineIcon = outlineIcon,
                                    filledIcon = filledIcon,
                                    badgeCount = tabWorkoutInviteCount,
                                    badgeDescription = if (tabWorkoutInviteCount > 0) {
                                        formattedPluralStringResource(
                                            R.plurals.workout_invites_pending_count,
                                            tabWorkoutInviteCount,
                                            tabWorkoutInviteCount
                                        )
                                    } else {
                                        null
                                    },
                                    modifier = if (tutorialTarget != null && activeTutorialAnchors != null) {
                                        Modifier.tutorialAnchor(activeTutorialAnchors, tutorialTarget)
                                    } else {
                                        Modifier
                                    },
                                    onClick = {
                                        // Workouts is the retained start destination. Saving
                                        // Profile while popping to it maps that saved entry to
                                        // Workouts; restoring in the same navigate call then puts
                                        // Profile straight back on top and makes Home look inert.
                                        val preserveState = shouldPreserveBottomTabState(tab)
                                        navController.navigate(tab.route) {
                                            popUpTo(navController.graph.startDestinationId) {
                                                saveState = preserveState
                                            }
                                            launchSingleTop = true
                                            restoreState = preserveState
                                        }
                                    }
                                )
                            }
                        )
                    }
                }
            ) { innerPadding ->
                val layoutDirection = LocalLayoutDirection.current
                val tabBarInset = innerPadding.calculateBottomPadding()
                val appliedPadding = PaddingValues(
                    start = innerPadding.calculateStartPadding(layoutDirection),
                    top = innerPadding.calculateTopPadding(),
                    end = innerPadding.calculateEndPadding(layoutDirection),
                    bottom = if (scrollsUnderTabBar) 0.dp else tabBarInset
                )
                Column(
                    modifier = Modifier
                        .fillMaxSize()
                        .gymGlassSource(glassState)
                        .padding(appliedPadding)
                        // A screen's imePadding() then adds only the keyboard height above the nav bar.
                        .consumeWindowInsets(appliedPadding)
                ) {
                    if (showsContinueWorkoutBar && resumeBarFocus != null) {
                        ContinueWorkoutBar(
                            completedSets = resumeBarFocus.completedSets,
                            totalSets = resumeBarFocus.totalSets,
                            onContinue = {
                                navController.navigate(AppDestination.ActiveWorkout.route) {
                                    launchSingleTop = true
                                }
                            }
                        )
                    }
                Box(modifier = Modifier.weight(1f).fillMaxWidth()) {
                    val reduceNavMotion = rememberReduceMotion()
                    // Switching between bottom tabs crossfades; a screen pushed from a tab (or popped back) slides.
                    val isTabSwitch: (NavBackStackEntry, NavBackStackEntry) -> Boolean = { from, to ->
                        val tabRoutes = AppDestination.bottomTabs.map { it.route }
                        from.destination.route in tabRoutes && to.destination.route in tabRoutes
                    }
                    NavHost(
                        navController = navController,
                        startDestination = AppDestination.Workouts.route,
                        route = rootGraphRoute,
                        modifier = Modifier.fillMaxSize(),
                        enterTransition = {
                            if (isTabSwitch(initialState, targetState)) gymTabEnter() else gymDrillEnter(reduceNavMotion)
                        },
                        exitTransition = {
                            if (isTabSwitch(initialState, targetState)) gymTabExit() else gymDrillExit(reduceNavMotion)
                        },
                        popEnterTransition = {
                            if (isTabSwitch(initialState, targetState)) gymTabEnter() else gymDrillPopEnter(reduceNavMotion)
                        },
                        popExitTransition = {
                            if (isTabSwitch(initialState, targetState)) gymTabExit() else gymDrillPopExit(reduceNavMotion)
                        }
                    ) {
                        composable(route = AppDestination.Workouts.route) { backStackEntry ->
                            val application = applicationContext.gymApplication
                            val viewModel: WorkoutListViewModel = viewModel(
                                factory = WorkoutListViewModel.factory(
                                    repository = repository,
                                    trainingProfileManager = application.trainingProfileManager,
                                    trainingGuidanceManager = application.trainingGuidanceManager
                                )
                            )
                            val draftSyncClient = remember(applicationContext) {
                                PhoneSyncClient(applicationContext)
                            }
                            val addWorkoutDraftViewModelOwner = remember(
                                backStackEntry,
                                rootGraphRoute
                            ) {
                                navController.getBackStackEntry(rootGraphRoute)
                            }
                            val addWorkoutDraftViewModel: AddWorkoutViewModel = viewModel(
                                viewModelStoreOwner = addWorkoutDraftViewModelOwner,
                                key = "add_workout_draft",
                                factory = AddWorkoutViewModel.factory(
                                    repository = repository,
                                    syncClient = draftSyncClient,
                                    trainingProfileManager = application.trainingProfileManager
                                )
                            )
                            val uiState by viewModel.uiState.collectAsStateWithLifecycle()
                            val addWorkoutDraftUiState by addWorkoutDraftViewModel.uiState
                                .collectAsStateWithLifecycle()
                            val focusForToday = remember(activeWorkout) {
                                activeWorkoutFocus(activeWorkout)
                            }
                            val hasRetainedWorkoutDraft = shouldResumeRetainedWorkoutDraft(
                                hasEditorDraft = addWorkoutDraftUiState.isDirty ||
                                    addWorkoutDraftUiState.exerciseDrafts.isNotEmpty() ||
                                    addWorkoutDraftUiState.note.isNotBlank(),
                                hasLiveTarget = hasSavedLiveWorkoutDraftTarget
                            )
                            // The widget names the next workout exactly as this card does.
                            LifecycleResumeEffect(
                                authState.session,
                                uiState.isLoading,
                                uiState.todayPlan,
                                uiState.hasCompletedWorkoutToday,
                                uiState.showFirstWorkoutActivation,
                                uiState.weeklyTrainingSummary.days,
                                hasRetainedWorkoutDraft
                            ) {
                                if (!uiState.isLoading && uiState.loadError == null) {
                                    // The first-workout card stands in for the main card and names none.
                                    val firstWorkoutCard =
                                        uiState.showFirstWorkoutActivation && activeWorkout == null
                                    application.homeWidget.publishTodayTitle(
                                        authState.session,
                                        if (firstWorkoutCard) {
                                            null
                                        } else {
                                            homeWidgetTitleKey(
                                                hasCompletedToday = uiState.hasCompletedWorkoutToday,
                                                decision = uiState.todayPlan?.rhythm?.decision,
                                                focus = uiState.todayPlan?.focus,
                                                continuesSavedPlan = hasRetainedWorkoutDraft
                                            )
                                        }
                                    )
                                }
                                onPauseOrDispose {}
                            }
                            // Ignores repeat taps while a direct start is still running, so an
                            // Unavailable result cannot repeat into the editor twice.
                            var repeatLastWorkoutInFlight by remember { mutableStateOf(false) }
                            val resumeRetainedWorkoutEditor: () -> Boolean = {
                                val shouldResume = activeWorkout == null &&
                                    hasRetainedWorkoutDraft
                                if (shouldResume) {
                                    navController.navigate(AppDestination.AddWorkout.route) {
                                        launchSingleTop = true
                                    }
                                }
                                shouldResume
                            }

                            LaunchedEffect(cloudSession?.sessionGeneration) {
                                // The "С другом" pill needs the friends list and invitations
                                // before Profile has ever been opened.
                                if (cloudSession != null && friendsState?.dashboard == null) {
                                    friendsViewModel?.refreshDashboard()
                                }
                                liveWorkoutViewModel?.refresh()
                            }

                            WorkoutListScreen(
                                uiState = uiState,
                                onSessionClick = { sessionId ->
                                    navController.navigate(AppDestination.workoutDetailRoute(sessionId))
                                },
                                onPreviousMonth = viewModel::previousMonth,
                                onCurrentMonth = viewModel::currentMonth,
                                onNextMonth = viewModel::nextMonth,
                                onPreviousWeek = viewModel::previousWeek,
                                onCurrentWeek = viewModel::currentWeek,
                                onNextWeek = viewModel::nextWeek,
                                onHistoryPeriodSelected = viewModel::selectHistoryPeriod,
                                onMuscleMapPeriodSelected = viewModel::selectMuscleMapPeriod,
                                onMuscleSelected = viewModel::selectMuscle,
                                onAddWorkout = {
                                    navController.navigate(
                                        if (activeWorkout == null) {
                                            AppDestination.AddWorkout.route
                                        } else {
                                            AppDestination.ActiveWorkout.route
                                        }
                                    )
                                },
                                onRepeatLastWorkout = {
                                    if (!repeatLastWorkoutInFlight &&
                                        !resumeRetainedWorkoutEditor()
                                    ) {
                                        repeatLastWorkoutInFlight = true
                                        coroutineScope.launch {
                                            try {
                                                when (viewModel.startRepeatLastWorkout()) {
                                                    RepeatLastWorkoutStart.Started ->
                                                        navController.navigate(
                                                            AppDestination.ActiveWorkout.route
                                                        ) {
                                                            launchSingleTop = true
                                                        }
                                                    // A live-room reservation can own the slot with
                                                    // no local workout to open: show the live-workout
                                                    // block message instead of an empty route.
                                                    RepeatLastWorkoutStart.AlreadyActive ->
                                                        if (shouldOpenActiveWorkoutAfterBlockedStart(
                                                                repository.observeActiveWorkout()
                                                                    .first() != null
                                                            )
                                                        ) {
                                                            navController.navigate(
                                                                AppDestination.ActiveWorkout.route
                                                            ) {
                                                                launchSingleTop = true
                                                            }
                                                        } else {
                                                            coroutineScope.launch {
                                                                toastController.show(
                                                                    liveWorkoutBlockedMessage
                                                                )
                                                            }
                                                        }
                                                    // Nothing to start directly (data limit, removed
                                                    // exercise): hand the repeat to the editor, which
                                                    // shows what needs fixing.
                                                    RepeatLastWorkoutStart.Unavailable -> {
                                                        addWorkoutDraftViewModel.repeatLastWorkout()
                                                        navController.navigate(
                                                            AppDestination.AddWorkout.route
                                                        ) {
                                                            launchSingleTop = true
                                                        }
                                                    }
                                                }
                                            } finally {
                                                repeatLastWorkoutInFlight = false
                                            }
                                        }
                                    }
                                },
                                onStartPlan = { launchToken ->
                                    if (!resumeRetainedWorkoutEditor()) {
                                        coroutineScope.launch {
                                            if (viewModel.startRecommendedPlan(launchToken)) {
                                                navController.navigate(
                                                    AppDestination.ActiveWorkout.route
                                                ) {
                                                    launchSingleTop = true
                                                }
                                            } else {
                                                viewModel.refreshTodayPlan()
                                            }
                                        }
                                    }
                                },
                                onOpenPlan = { launchToken ->
                                    if (!resumeRetainedWorkoutEditor()) {
                                        coroutineScope.launch {
                                            val plan = viewModel.resolveLaunchPlan(launchToken)
                                            if (plan != null) {
                                                setLiveWorkoutDraftTarget(null)
                                                navController.navigate(
                                                    AppDestination.addWorkoutRoute(launchToken)
                                                )
                                            } else {
                                                viewModel.refreshTodayPlan()
                                            }
                                        }
                                    }
                                },
                                onStartFirstWorkout = { goal, days, effort ->
                                    if (!resumeRetainedWorkoutEditor()) {
                                        val token = viewModel.buildFirstWorkoutLaunch(
                                            goal,
                                            days,
                                            effort
                                        )
                                        if (token != null) {
                                            coroutineScope.launch {
                                                if (viewModel.startFirstWorkoutPlan(token)) {
                                                    navController.navigate(
                                                        AppDestination.ActiveWorkout.route
                                                    ) {
                                                        launchSingleTop = true
                                                    }
                                                } else {
                                                    viewModel.cancelFirstWorkoutLaunch(token)
                                                    viewModel.refreshTodayPlan()
                                                }
                                            }
                                        }
                                    }
                                },
                                onEditFirstWorkout = { goal, days, effort ->
                                    if (!resumeRetainedWorkoutEditor()) {
                                        val token = viewModel.buildFirstWorkoutLaunch(
                                            goal,
                                            days,
                                            effort
                                        )
                                        handOffFirstWorkoutNavigation(
                                            token = token,
                                            open = { launchToken ->
                                                setLiveWorkoutDraftTarget(null)
                                                navController.navigate(
                                                    AppDestination.addWorkoutRoute(launchToken)
                                                )
                                            },
                                            cancel = viewModel::cancelFirstWorkoutLaunch
                                        )
                                    }
                                },
                                onSkipFirstWorkout = {
                                    val previousDismissed =
                                        viewModel.isFirstWorkoutActivationDismissed()
                                    handOffSkippedFirstWorkoutNavigation(
                                        previousDismissed = previousDismissed,
                                        persistDismissed = { dismissed ->
                                            if (dismissed) {
                                                viewModel.dismissFirstWorkoutActivation()
                                            } else {
                                                viewModel.restoreFirstWorkoutActivationDismissal(
                                                    dismissed
                                                )
                                            }
                                        },
                                        open = {
                                            if (!resumeRetainedWorkoutEditor()) {
                                                setLiveWorkoutDraftTarget(null)
                                                navController.navigate(
                                                    AppDestination.AddWorkout.route
                                                )
                                            }
                                        }
                                    )
                                },
                                hasRetainedWorkoutDraft = hasRetainedWorkoutDraft,
                                retainedDraftSummary = retainedDraftSummary(
                                    addWorkoutDraftUiState.exerciseDrafts
                                ),
                                activeWorkoutFocus = focusForToday,
                                friendEntryState = TodayFriendEntryState.from(
                                    isCloudAccount = cloudSession != null,
                                    friendCount = friendsState?.dashboard?.friends?.size ?: 0,
                                    pendingInvitationCount = liveWorkoutState.inbox?.invitations?.size ?: 0,
                                    hasBlockingLiveWorkout = liveWorkoutState.activeRoomId != null ||
                                        liveWorkoutState.inbox?.rooms?.any { room ->
                                            room.status in setOf("waiting", "ready", "active")
                                        } == true
                                ),
                                trainingProfile = trainingProfile,
                                onTrainingProfileChange = updateTrainingProfile,
                                friendChoices = friendsState?.dashboard?.friends.orEmpty().map { friend ->
                                    TodayFriendChoice(friend.profileId, friend.displayName)
                                },
                                onFriendEntryAction = { action ->
                                    val focus = when (action) {
                                        TodayFriendTapAction.OpenAccount -> ProfileFocusRequest.Account
                                        TodayFriendTapAction.OpenFriends -> ProfileFocusRequest.Friends
                                        TodayFriendTapAction.OpenInvites -> ProfileFocusRequest.Invites
                                        else -> null
                                    }
                                    if (focus != null) {
                                        profileFocusRequest = focus
                                        navController.navigate(AppDestination.Profile.route) {
                                            launchSingleTop = true
                                        }
                                    } else if (action == TodayFriendTapAction.BlockedBySoloWorkout) {
                                        coroutineScope.launch {
                                            toastController.show(
                                                applicationContext.getString(R.string.today_friend_hint_blocked)
                                            )
                                        }
                                    }
                                },
                                onTrainWithFriend = { choice ->
                                    // The same path as "Live workout" on a friend's page.
                                    val friend = friendsState?.dashboard?.friends
                                        ?.firstOrNull { it.profileId == choice.profileId }
                                    val session = cloudSession
                                    when {
                                        activeWorkout != null -> coroutineScope.launch {
                                            toastController.show(
                                                applicationContext.getString(R.string.live_workout_active_blocked)
                                            )
                                        }
                                        session == null || friend == null -> coroutineScope.launch {
                                            toastController.show(
                                                applicationContext.getString(R.string.live_workout_start_failed)
                                            )
                                        }
                                        else -> {
                                            setLiveWorkoutDraftTarget(LiveWorkoutDraftTarget(
                                                binding = FriendWorkoutPickerBinding(
                                                    userId = session.userId,
                                                    sessionGeneration = session.sessionGeneration,
                                                    profileId = friend.profileId,
                                                    friendshipId = friend.friendshipId,
                                                    friendshipRevision = friend.friendshipRevision
                                                ),
                                                displayName = friend.displayName,
                                                draftBindingId = UUID.randomUUID().toString()
                                            ))
                                            preferredShareFriendProfileId = friend.profileId
                                            navController.navigate(AppDestination.AddWorkout.route) {
                                                launchSingleTop = true
                                            }
                                        }
                                    }
                                },
                                onDiscardActiveWorkout = discardActiveWorkout,
                                onCancelRetainedPlan = {
                                    addWorkoutDraftViewModel.discardDraft()
                                    setLiveWorkoutDraftTarget(null)
                                },
                                onRetryLoad = viewModel::retryLoad,
                                tutorialAnchors = activeTutorialAnchors,
                                modifier = Modifier.fillMaxSize()
                            )
                        }

                        composable(route = AppDestination.Missions.route) {
                            val application = applicationContext.gymApplication
                            val viewModel: WorkoutListViewModel = viewModel(
                                factory = WorkoutListViewModel.factory(
                                    repository,
                                    application.trainingProfileManager,
                                    application.trainingGuidanceManager,
                                    surface = WorkoutListSurface.Missions
                                )
                            )
                            val uiState by viewModel.uiState.collectAsStateWithLifecycle()

                            MissionsScreen(
                                uiState = uiState,
                                onOpenRanks = {
                                    navController.navigate(AppDestination.Ranks.route) {
                                        launchSingleTop = true
                                    }
                                },
                                onRetryLoad = viewModel::retryLoad,
                                modifier = Modifier.fillMaxSize()
                            )
                        }

                        composable(route = AppDestination.Ranks.route) {
                            val application = applicationContext.gymApplication
                            val viewModel: WorkoutListViewModel = viewModel(
                                factory = WorkoutListViewModel.factory(
                                    repository,
                                    application.trainingProfileManager,
                                    application.trainingGuidanceManager,
                                    surface = WorkoutListSurface.Ranks
                                )
                            )
                            val uiState by viewModel.uiState.collectAsStateWithLifecycle()

                            RanksScreen(
                                uiState = uiState,
                                onRetryLoad = viewModel::retryLoad,
                                modifier = Modifier.fillMaxSize()
                            )
                        }

                        composable(
                            route = AppDestination.ADD_WORKOUT_ROUTE_PATTERN,
                            arguments = listOf(
                                navArgument(AppDestination.ADD_WORKOUT_LAUNCH_ARGUMENT) {
                                    type = NavType.StringType
                                    defaultValue = ""
                                }
                            )
                        ) { backStackEntry ->
                            val context = LocalContext.current
                            val syncClient = remember(context) { PhoneSyncClient(context) }
                            val application = context.gymApplication
                            val launchToken = remember(backStackEntry, uiIsolationKey) {
                                val encoded = backStackEntry.arguments
                                    ?.getString(AppDestination.ADD_WORKOUT_LAUNCH_ARGUMENT)
                                    .orEmpty()
                                backStackEntry.arguments?.remove(
                                    AppDestination.ADD_WORKOUT_LAUNCH_ARGUMENT
                                )
                                encoded.takeIf(String::isNotEmpty)
                            }
                            val launchPlanHandoff: suspend (
                                String,
                                (com.example.gymapp.data.repository.SmartWorkoutLaunchPlan) -> Boolean,
                                (com.example.gymapp.data.repository.SmartWorkoutLaunchPlan) -> Boolean
                            ) -> Boolean =
                                remember(backStackEntry, uiIsolationKey) {
                                    val workoutsEntry = runCatching {
                                        navController.getBackStackEntry(AppDestination.Workouts.route)
                                    }.getOrNull()
                                    if (workoutsEntry == null) {
                                        { _, _, _ -> false }
                                    } else {
                                        val sourceViewModel: WorkoutListViewModel =
                                            androidx.lifecycle.ViewModelProvider(
                                                workoutsEntry,
                                                WorkoutListViewModel.factory(
                                                    repository,
                                                    application.trainingProfileManager,
                                                    application.trainingGuidanceManager
                                                )
                                            )[WorkoutListViewModel::class.java]
                                        sourceViewModel::handOffLaunchPlan
                                    }
                            }
                            val addWorkoutViewModelOwner = remember(
                                backStackEntry,
                                rootGraphRoute
                            ) {
                                navController.getBackStackEntry(rootGraphRoute)
                            }
                            val viewModel: AddWorkoutViewModel = viewModel(
                                viewModelStoreOwner = addWorkoutViewModelOwner,
                                key = "add_workout_draft",
                                factory = AddWorkoutViewModel.factory(
                                    repository = repository,
                                    syncClient = syncClient,
                                    trainingProfileManager = application.trainingProfileManager
                                )
                            )
                            LaunchedEffect(launchToken) {
                                launchToken?.let { token ->
                                    viewModel.openLaunchPlan(token, launchPlanHandoff)
                                }
                            }
                            val uiState by viewModel.uiState.collectAsStateWithLifecycle()
                            val smartCoachPlanNote = stringResource(R.string.smart_coach_plan_note)
                            val sharedWorkoutImported = stringResource(
                                R.string.message_shared_workout_imported
                            )
                            val sharedWorkoutImportFailed = stringResource(
                                R.string.message_shared_workout_import_failed
                            )
                            val shareWorkoutChooserTitle = stringResource(
                                R.string.action_share_workout
                            )
                            val shareWorkoutFailed = stringResource(
                                R.string.message_share_workout_failed
                            )
                            val workoutInviteSent = stringResource(R.string.workout_invite_sent)
                            val workoutInviteSendFailed = stringResource(
                                R.string.workout_invite_send_failed
                            )
                            val liveWorkoutInviteSendFailed = stringResource(
                                R.string.live_workout_send_failed
                            )
                            var workoutPlanToShare by remember {
                                mutableStateOf<SharedWorkoutPlan?>(null)
                            }
                            var workoutInviteSendProfileId by remember {
                                mutableStateOf<String?>(null)
                            }
                            var liveWorkoutInviteSendProfileId by remember {
                                mutableStateOf<String?>(null)
                            }
                            var liveWorkoutDraftSendSnapshot by remember {
                                mutableStateOf<LiveWorkoutDraftSendSnapshot?>(null)
                            }
                            var liveWorkoutInviteValidationProfileId by remember {
                                mutableStateOf<String?>(null)
                            }
                            val liveWorkoutNoticeText = liveWorkoutState.notice?.asString()
                            val liveWorkoutErrorText = liveWorkoutState.error?.asString()
                            val approvedPlan = approvedSharedWorkout
                            val acceptedSocialWorkout = friendsState?.acceptedWorkout
                            val selectedLiveWorkoutFriend = liveWorkoutDraftTarget?.let { target ->
                                friendsState?.dashboard?.friends
                                    ?.firstOrNull { friend ->
                                        friend.profileId == target.binding.profileId &&
                                            isFriendWorkoutPickerBindingCurrent(
                                                binding = target.binding,
                                                activeSession = cloudSession,
                                                currentProfileId = friend.profileId,
                                                currentFriendshipId = friend.friendshipId,
                                                currentFriendshipRevision =
                                                    friend.friendshipRevision
                                            )
                                    }
                            }

                            LaunchedEffect(Unit) {
                                friendsViewModel?.refreshAll()
                                liveWorkoutViewModel?.refresh()
                            }

                            val workoutInviteNotice = friendsState?.notice?.asString()
                            val workoutInviteError = friendsState?.error?.asString()
                            val workoutInviteFeedback = workoutInviteSendFeedback(
                                trackedProfileId = workoutInviteSendProfileId,
                                actionsInFlight = friendsState?.actionsInFlight.orEmpty(),
                                hasNotice = workoutInviteNotice != null,
                                hasError = workoutInviteError != null
                            )
                            LaunchedEffect(
                                workoutInviteFeedback,
                                workoutInviteNotice,
                                workoutInviteError
                            ) {
                                when (workoutInviteFeedback) {
                                    WorkoutInviteSendFeedback.Succeeded -> {
                                        workoutPlanToShare = null
                                        workoutInviteSendProfileId = null
                                        preferredShareFriendProfileId = null
                                        friendsViewModel?.clearMessages()
                                        toastController.show(
                                            workoutInviteNotice ?: workoutInviteSent
                                        )
                                    }
                                    WorkoutInviteSendFeedback.Failed -> {
                                        workoutInviteSendProfileId = null
                                        friendsViewModel?.clearMessages()
                                        toastController.show(
                                            workoutInviteError ?: workoutInviteSendFailed
                                        )
                                    }
                                    WorkoutInviteSendFeedback.Idle,
                                    WorkoutInviteSendFeedback.Sending -> Unit
                                }
                            }

                            LaunchedEffect(
                                liveWorkoutInviteSendProfileId,
                                liveWorkoutState.actionsInFlight,
                                liveWorkoutNoticeText,
                                liveWorkoutErrorText
                            ) {
                                val profileId = liveWorkoutInviteSendProfileId
                                    ?: return@LaunchedEffect
                                if ("send-$profileId" in liveWorkoutState.actionsInFlight) {
                                    return@LaunchedEffect
                                }
                                val message = liveWorkoutNoticeText ?: liveWorkoutErrorText
                                    ?: return@LaunchedEffect
                                if (liveWorkoutState.notice?.resourceId ==
                                    R.string.live_workout_invite_sent
                                ) {
                                    val sendSnapshot = liveWorkoutDraftSendSnapshot
                                    val successfulTargetStillBound = sendSnapshot != null &&
                                        shouldClearSuccessfulLiveWorkoutDraftTarget(
                                            snapshot = sendSnapshot,
                                            currentTarget = liveWorkoutDraftTarget
                                        )
                                    if (sendSnapshot != null &&
                                        liveWorkoutDraftSendStillMatches(
                                            snapshot = sendSnapshot,
                                            currentTarget = liveWorkoutDraftTarget,
                                            currentDraftFingerprint =
                                                viewModel.retainedDraftFingerprint()
                                        )
                                    ) {
                                        viewModel.discardDraftIfUnchanged(
                                            sendSnapshot.draftFingerprint
                                        )
                                    }
                                    workoutPlanToShare = null
                                    preferredShareFriendProfileId = null
                                    if (successfulTargetStillBound) {
                                        setLiveWorkoutDraftTarget(null)
                                    }
                                    liveWorkoutDraftSendSnapshot = null
                                    liveWorkoutInviteSendProfileId = null
                                    liveWorkoutViewModel?.clearMessages()
                                    navController.navigate(AppDestination.Profile.route) {
                                        popUpTo(backStackEntry.destination.id) {
                                            inclusive = true
                                        }
                                        launchSingleTop = true
                                    }
                                    coroutineScope.launch {
                                        toastController.show(message)
                                    }
                                    return@LaunchedEffect
                                }
                                liveWorkoutInviteSendProfileId = null
                                liveWorkoutDraftSendSnapshot = null
                                toastController.show(message)
                                liveWorkoutViewModel?.clearMessages()
                            }

                            DisposableEffect(Unit) {
                                // Leaving Add Workout without applying drops the approval.
                                onDispose { approvedSharedWorkout = null }
                            }
                            LaunchedEffect(approvedPlan?.id) {
                                val pending = approvedPlan ?: return@LaunchedEffect
                                val applied = viewModel.applySharedWorkoutPlan(pending.plan)
                                approvedSharedWorkout = null
                                toastController.show(
                                    if (applied) {
                                        sharedWorkoutImported
                                    } else {
                                        sharedWorkoutImportFailed
                                    }
                                )
                            }

                            LaunchedEffect(acceptedSocialWorkout?.inviteId, activeWorkout != null) {
                                val accepted = acceptedSocialWorkout ?: return@LaunchedEffect
                                if (activeWorkout != null) return@LaunchedEffect
                                val applied = viewModel.applySharedWorkoutPlan(accepted.plan)
                                if (shouldConsumeAcceptedSocialWorkout(applied)) {
                                    friendsViewModel?.consumeAcceptedWorkout(accepted.inviteId)
                                }
                                toastController.show(
                                    if (applied) sharedWorkoutImported else sharedWorkoutImportFailed
                                )
                            }

                            LaunchedEffect(uiState.activeWorkoutStarted) {
                                if (uiState.activeWorkoutStarted) {
                                    // AlreadyActive from a live-room reservation leaves no local
                                    // workout to open: keep the editor and explain the block.
                                    val hasLocalWorkout = repository.observeActiveWorkout()
                                        .first() != null
                                    if (shouldOpenActiveWorkoutAfterBlockedStart(hasLocalWorkout)) {
                                        navController.navigate(AppDestination.ActiveWorkout.route) {
                                            popUpTo(backStackEntry.destination.id) {
                                                inclusive = true
                                            }
                                        }
                                        viewModel.consumeActiveWorkoutStarted()
                                    } else {
                                        viewModel.consumeActiveWorkoutStarted()
                                        toastController.show(liveWorkoutBlockedMessage)
                                    }
                                }
                            }

                            AddWorkoutScreen(
                                uiState = uiState,
                                exerciseMediaOwnerKey = checkNotNull(authState.session).databaseName(),
                                onWorkoutDateSelected = viewModel::updateWorkoutDate,
                                onApplyVoiceWorkout = { drafts, replace ->
                                    viewModel.applyVoiceWorkoutDrafts(drafts, replace)
                                },
                                onNoteChange = viewModel::updateNote,
                                onTrainingSplitSelected = viewModel::updateTrainingSplit,
                                onWorkoutsPerWeekSelected = viewModel::updateWorkoutsPerWeek,
                                onTrainingGoalSelected = viewModel::updateTrainingGoal,
                                onCalorieModeSelected = viewModel::updateCalorieMode,
                                onSmartWorkoutEffortSelected = viewModel::updateSmartWorkoutEffort,
                                onGenerateSmartWorkout = {
                                    viewModel.generateSmartWorkout(smartCoachPlanNote)
                                },
                                onOpenSmartAlternatives = viewModel::openSmartWorkoutAlternatives,
                                onCloseSmartAlternatives = viewModel::closeSmartWorkoutAlternatives,
                                onApplySmartAlternative = viewModel::applySmartWorkoutAlternative,
                                onAddExerciseWithSelection = viewModel::addExerciseDraftWithExercise,
                                onCreateExercise = viewModel::createExerciseForPicker,
                                onClearPlan = { viewModel.clearWorkoutPlan() },
                                onRemoveExerciseDraft = viewModel::removeExerciseDraft,
                                onMoveExerciseDraft = viewModel::moveExerciseDraft,
                                onMoveExerciseDraftTo = viewModel::moveExerciseDraftTo,
                                onExerciseSelected = viewModel::updateExerciseSelection,
                                onAddSet = viewModel::addSet,
                                onRemoveSet = viewModel::removeSet,
                                onSetWeightChanged = viewModel::updateSetWeight,
                                onSetRepsChanged = viewModel::updateSetReps,
                                onApplyLastWeightToSet = viewModel::applyLastWeightToSet,
                                onCopyPreviousSet = viewModel::copyPreviousSet,
                                onDuplicateSet = viewModel::duplicateSet,
                                onApplySetToAllSets = viewModel::applySetToAllSets,
                                removedExerciseUndoToken = viewModel.removedExerciseUndoToken
                                    .collectAsStateWithLifecycle().value,
                                onUndoRemoveExercise = viewModel::undoRemoveExerciseDraft,
                                onDiscardRemovedExerciseUndo = viewModel::discardRemovedExerciseUndo,
                                onApplyWorkoutRecommendation = viewModel::applyWorkoutRecommendation,
                                onRepeatLastWorkout = viewModel::repeatLastWorkout,
                                onApplyWorkoutPreset = viewModel::applyWorkoutPreset,
                                onOpenTemplatePicker = viewModel::openWorkoutTemplatePicker,
                                onCloseTemplatePicker = viewModel::closeWorkoutTemplatePicker,
                                onCopyWorkoutTemplate = viewModel::copyWorkoutTemplate,
                                onSyncPlanToWatch = viewModel::syncPlanToWatch,
                                garminWatchIsLite = applicationContext.gymApplication
                                    .garminSyncManager.deviceUiState
                                    .collectAsStateWithLifecycle().value.trustedWatchIsLite,
                                onShareWorkout = {
                                    val plan = viewModel.prepareSharedWorkoutPlan()
                                    if (plan == null) {
                                        coroutineScope.launch {
                                            toastController.show(shareWorkoutFailed)
                                        }
                                    } else {
                                        workoutPlanToShare = plan
                                    }
                                },
                                liveInviteTargetName = liveWorkoutDraftTarget?.displayName,
                                hasLiveInviteTarget = hasSavedLiveWorkoutDraftTarget,
                                isLiveInviteAvailable = selectedLiveWorkoutFriend != null &&
                                    activeWorkout == null &&
                                    liveWorkoutViewModel != null,
                                isLiveInviteSending =
                                    liveWorkoutInviteValidationProfileId != null ||
                                        liveWorkoutInviteSendProfileId != null ||
                                        selectedLiveWorkoutFriend?.let { friend ->
                                            "send-${friend.profileId}" in
                                                liveWorkoutState.actionsInFlight
                                        } == true,
                                onSendLiveInvite = sendLiveInvite@ {
                                    val target = liveWorkoutDraftTarget
                                        ?: return@sendLiveInvite
                                    val liveViewModel = liveWorkoutViewModel
                                    val expectedSession = cloudSession
                                    when {
                                        liveWorkoutInviteValidationProfileId != null ||
                                            liveWorkoutInviteSendProfileId != null -> Unit
                                        activeWorkout != null -> coroutineScope.launch {
                                            toastController.show(
                                                applicationContext.getString(
                                                    R.string.live_workout_active_blocked
                                                )
                                            )
                                        }
                                        liveViewModel == null || expectedSession == null ->
                                            coroutineScope.launch {
                                                toastController.show(
                                                    liveWorkoutInviteSendFailed
                                                )
                                            }
                                        else -> {
                                            liveWorkoutDraftSendSnapshot = null
                                            liveWorkoutInviteValidationProfileId =
                                                target.binding.profileId
                                            addWorkoutEditorInteractionLocked = true
                                            coroutineScope.launch {
                                                try {
                                                    val freshDashboard =
                                                        authManager.loadSocialDashboard(
                                                            expectedSession
                                                        )
                                                    val currentTarget =
                                                        restoreLiveWorkoutDraftTarget(
                                                            hasTarget =
                                                                hasSavedLiveWorkoutDraftTarget,
                                                            draftBindingId =
                                                                savedLiveWorkoutDraftBindingId,
                                                            userId = savedLiveWorkoutDraftUserId,
                                                            sessionGeneration =
                                                                savedLiveWorkoutDraftSessionGeneration,
                                                            profileId =
                                                                savedLiveWorkoutDraftProfileId,
                                                            friendshipId =
                                                                savedLiveWorkoutDraftFriendshipId,
                                                            friendshipRevision =
                                                                savedLiveWorkoutDraftFriendshipRevision,
                                                            displayName =
                                                                savedLiveWorkoutDraftDisplayName
                                                        )
                                                    val authoritativeFriend =
                                                        resolveLiveWorkoutFriendFromFreshDashboard(
                                                            target = target,
                                                            activeSession = authManager
                                                                .authState
                                                                .value
                                                                .session,
                                                            freshFriends = freshDashboard.friends
                                                        )
                                                    if (currentTarget != target ||
                                                        activeWorkout != null ||
                                                        authoritativeFriend == null
                                                    ) {
                                                        toastController.show(
                                                            liveWorkoutInviteSendFailed
                                                        )
                                                        return@launch
                                                    }
                                                    val plan = viewModel
                                                        .prepareSharedWorkoutPlan()
                                                    if (plan == null) {
                                                        toastController.show(
                                                            shareWorkoutFailed
                                                        )
                                                        return@launch
                                                    }
                                                    liveViewModel.clearMessages()
                                                    val draftFingerprint = viewModel
                                                        .retainedDraftFingerprint()
                                                    liveWorkoutDraftSendSnapshot =
                                                        LiveWorkoutDraftSendSnapshot(
                                                            target = target,
                                                            draftFingerprint = draftFingerprint
                                                        )
                                                    liveWorkoutInviteSendProfileId =
                                                        authoritativeFriend.profileId
                                                    liveViewModel.sendInvite(
                                                        authoritativeFriend,
                                                        plan,
                                                        LiveWorkoutDraftSendRequest(
                                                            draftBindingId = target.draftBindingId,
                                                            draftFingerprint = draftFingerprint
                                                                .durableDigest()
                                                        )
                                                    )
                                                } catch (cancelled: CancellationException) {
                                                    throw cancelled
                                                } catch (_: Throwable) {
                                                    liveWorkoutDraftSendSnapshot = null
                                                    liveWorkoutInviteSendProfileId = null
                                                    toastController.show(
                                                        liveWorkoutInviteSendFailed
                                                    )
                                                } finally {
                                                    if (liveWorkoutInviteValidationProfileId ==
                                                        target.binding.profileId
                                                    ) {
                                                        liveWorkoutInviteValidationProfileId = null
                                                    }
                                                }
                                            }
                                        }
                                    }
                                },
                                onStartWorkout = viewModel::startWorkout,
                                onNavigateToHistory = {
                                    navController.navigateUp()
                                },
                                onDiscardPlan = {
                                    viewModel.discardDraft()
                                    setLiveWorkoutDraftTarget(null)
                                    navController.navigateUp()
                                },
                                externalCloseRequestVersion = 0L,
                                onExternalCloseRequestHandled = {},
                                onDirtyStateChanged = {},
                                onInteractionLockChanged = { locked ->
                                    addWorkoutEditorInteractionLocked = locked
                                },
                                modifier = Modifier.fillMaxSize()
                            )

                            workoutPlanToShare?.let { plan ->
                                WorkoutShareSheet(
                                    friends = friendsState?.dashboard?.friends.orEmpty(),
                                    preferredFriendProfileId = preferredShareFriendProfileId,
                                    isCloudAccount = cloudSession != null,
                                    actionsInFlight = friendsState?.actionsInFlight.orEmpty(),
                                    liveActionsInFlight = liveWorkoutState.actionsInFlight,
                                    onShareLink = {
                                        val didOpenShareSheet = runCatching {
                                            shareWorkoutUrl(
                                                context = context,
                                                url = SharedWorkoutLink.buildUrl(plan.exercises),
                                                chooserTitle = shareWorkoutChooserTitle
                                            )
                                        }.isSuccess
                                        if (didOpenShareSheet) {
                                            workoutPlanToShare = null
                                        } else {
                                            coroutineScope.launch {
                                                toastController.show(shareWorkoutFailed)
                                            }
                                        }
                                    },
                                    onSendToFriend = { friend ->
                                        val socialViewModel = friendsViewModel
                                        if (socialViewModel == null) {
                                            coroutineScope.launch {
                                                toastController.show(
                                                    workoutInviteSendFailed
                                                )
                                            }
                                        } else {
                                            socialViewModel.clearMessages()
                                            workoutInviteSendProfileId = friend.profileId
                                            socialViewModel.sendWorkoutInvite(friend.profileId, plan)
                                        }
                                    },
                                    onStartLiveWithFriend = { friend ->
                                        val liveViewModel = liveWorkoutViewModel
                                        if (liveViewModel == null) {
                                            coroutineScope.launch {
                                                toastController.show(
                                                    workoutInviteSendFailed
                                                )
                                            }
                                        } else {
                                            liveViewModel.clearMessages()
                                            liveWorkoutInviteSendProfileId = friend.profileId
                                            liveViewModel.sendInvite(friend, plan)
                                        }
                                    },
                                    onDismiss = { workoutPlanToShare = null }
                                )
                            }
                        }

                        composable(route = AppDestination.ActiveWorkout.route) {
                            val viewModel: ActiveWorkoutViewModel = viewModel(
                                factory = ActiveWorkoutViewModel.factory(
                                    repository = repository,
                                    restTimerController = restTimerController,
                                    timerAccountKey = checkNotNull(
                                        restTimerAccountKey(authState.session)
                                    ),
                                    liveSync = liveWorkoutViewModel,
                                    currentTrainingProfile = { applicationContext.gymApplication.trainingProfileManager.profile.value },
                                    onWorkoutFinished = conversionAnalytics::onWorkoutFinished
                                )
                            )
                            val uiState by viewModel.uiState.collectAsStateWithLifecycle()

                            // Typed-but-unrecorded set values are saved when the screen stops
                            // (minimize, app switch), not only after the typing pause.
                            val activeWorkoutLifecycleOwner = LocalLifecycleOwner.current
                            DisposableEffect(activeWorkoutLifecycleOwner, viewModel) {
                                val observer = LifecycleEventObserver { _, event ->
                                    if (event == Lifecycle.Event.ON_STOP) viewModel.flushPendingDrafts()
                                }
                                activeWorkoutLifecycleOwner.lifecycle.addObserver(observer)
                                onDispose { activeWorkoutLifecycleOwner.lifecycle.removeObserver(observer) }
                            }

                            LaunchedEffect(
                                uiState.finishedSessionId,
                                uiState.wasDiscarded,
                                uiState.isMissing
                            ) {
                                val finishedSessionId = uiState.finishedSessionId
                                when {
                                    finishedSessionId != null -> {
                                        navController.navigate(
                                            AppDestination.postWorkoutSummaryRoute(finishedSessionId)
                                        ) {
                                            popUpTo(AppDestination.ActiveWorkout.route) {
                                                inclusive = true
                                            }
                                        }
                                        viewModel.consumeNavigation()
                                    }
                                    uiState.wasDiscarded || uiState.isMissing -> {
                                        navController.navigate(AppDestination.Workouts.route) {
                                            popUpTo(AppDestination.ActiveWorkout.route) {
                                                inclusive = true
                                            }
                                            launchSingleTop = true
                                        }
                                        viewModel.consumeNavigation()
                                    }
                                }
                            }

                            val ghostSession = authState.session as? AccountSession.Cloud
                            val friendGhosts by produceState(
                                initialValue = emptyMap<String, FriendGhost>(),
                                ghostSession?.sessionGeneration,
                                uiState.startedAt
                            ) {
                                // Friends' latest results load once per workout; any failure
                                // simply shows no friend lines.
                                value = emptyMap()
                                val session = ghostSession ?: return@produceState
                                if (uiState.startedAt <= 0L) return@produceState
                                value = loadFriendGhosts(authManager, session)
                            }

                            val addExerciseCatalog by viewModel.addExerciseCatalog
                                .collectAsStateWithLifecycle()
                            ActiveWorkoutScreen(
                                uiState = uiState,
                                exerciseMediaOwnerKey = checkNotNull(authState.session).databaseName(),
                                onSetWeightChanged = viewModel::updateSetWeight,
                                onSetRepsChanged = viewModel::updateSetReps,
                                onSaveExercise = viewModel::saveExercise,
                                onAddSet = viewModel::addSet,
                                onSkipRemainingSets = viewModel::skipRemainingSets,
                                onDeleteSet = viewModel::deleteSet,
                                onRestoreDeletedSet = viewModel::restoreDeletedPendingSet,
                                onDeletedPendingSetOffered = viewModel::consumeDeletedPendingSet,
                                onRemoveExercise = viewModel::removeExercise,
                                onMoveExercise = viewModel::moveExercise,
                                onMoveExerciseTo = viewModel::moveExerciseTo,
                                onUpdateNote = viewModel::updateNote,
                                addExerciseCatalog = addExerciseCatalog,
                                onAddExercise = viewModel::addExercise,
                                onReplaceExercise = viewModel::replaceExercise,
                                onCreateExercise = viewModel::createExerciseForPicker,
                                onRecordSet = viewModel::recordSet,
                                onUndoSet = viewModel::undoSet,
                                onUndoRecordedBatch = viewModel::undoRecordedBatch,
                                onPreviewAdaptation = viewModel::previewAdaptation,
                                onApplyAdaptation = viewModel::applyAdaptation,
                                onDismissAdaptation = viewModel::dismissAdaptation,
                                onAdjustRestTimer = viewModel::adjustRestTimer,
                                onStopRestTimer = viewModel::stopRestTimer,
                                onFinishWorkout = viewModel::finishWorkout,
                                onRecordRemainingAndFinish = viewModel::recordRemainingAndFinish,
                                onDiscardWorkout = viewModel::discardWorkout,
                                onDismissMessage = viewModel::dismissMessage,
                                onKeepBothAfterWatchOverlap = viewModel::keepBothAfterWatchOverlap,
                                onDiscardAfterWatchOverlap = viewModel::discardAfterWatchOverlap,
                                onDismissWatchOverlapPrompt = viewModel::dismissWatchOverlapPrompt,
                                friendGhosts = friendGhosts,
                                toolbarState = activeWorkoutToolbarState,
                                modifier = Modifier.fillMaxSize()
                            )
                        }

                        composable(
                            route = AppDestination.PostWorkoutSummary.route,
                            arguments = listOf(
                                navArgument("sessionId") { type = NavType.LongType }
                            )
                        ) { backStackEntry ->
                            val sessionId = backStackEntry.arguments?.getLong("sessionId") ?: return@composable
                            val viewModel: PostWorkoutSummaryViewModel = viewModel(
                                key = "post_workout_summary_$sessionId",
                                factory = PostWorkoutSummaryViewModel.factory(
                                    repository = repository,
                                    sessionId = sessionId,
                                    trainingGuidanceManager = applicationContext.gymApplication
                                        .trainingGuidanceManager,
                                    trainingProfileManager = applicationContext.gymApplication
                                        .trainingProfileManager
                                )
                            )
                            val uiState by viewModel.uiState.collectAsStateWithLifecycle()
                            val summaryContext = LocalContext.current

                            PostWorkoutSummaryScreen(
                                uiState = uiState,
                                exerciseMediaOwnerKey = checkNotNull(authState.session).databaseName(),
                                onViewWorkout = {
                                    navController.navigate(AppDestination.workoutDetailRoute(sessionId)) {
                                        popUpTo(AppDestination.PostWorkoutSummary.route) {
                                            inclusive = true
                                        }
                                    }
                                },
                                onDone = {
                                    val returnedToWorkouts = navController.popBackStack(
                                        AppDestination.Workouts.route,
                                        inclusive = false
                                    )
                                    if (!returnedToWorkouts) {
                                        navController.navigate(AppDestination.Workouts.route) {
                                            popUpTo(navController.graph.startDestinationId) {
                                                saveState = true
                                            }
                                            launchSingleTop = true
                                            restoreState = true
                                        }
                                    }
                                    // Native review prompt: only from this Done tap, after navigating back.
                                    val reviewWorkoutCount = uiState.workoutCount
                                    val reviewLoggedSets = uiState.setCount
                                    coroutineScope.launch {
                                        delay(600)
                                        ReviewPromptRequester.maybeRequest(
                                            context = summaryContext,
                                            savedWorkoutCount = reviewWorkoutCount,
                                            loggedSetsInWorkout = reviewLoggedSets
                                        )
                                    }
                                },
                                onFeedbackSelected = viewModel::selectFeedback,
                                modifier = Modifier.fillMaxSize()
                            )
                        }

                        composable(
                            route = AppDestination.WorkoutDetail.route,
                            arguments = listOf(
                                navArgument("sessionId") { type = NavType.LongType }
                            )
                        ) { backStackEntry ->
                            val sessionId = backStackEntry.arguments?.getLong("sessionId") ?: return@composable
                            val context = LocalContext.current
                            val viewModel: WorkoutDetailViewModel = viewModel(
                                key = "workout_detail_$sessionId",
                                factory = WorkoutDetailViewModel.factory(
                                    repository = repository,
                                    sessionId = sessionId
                                )
                            )
                            val uiState by viewModel.uiState.collectAsStateWithLifecycle()
                            var workoutPlanToShare by remember {
                                mutableStateOf<SharedWorkoutPlan?>(null)
                            }
                            var workoutInviteSendProfileId by remember {
                                mutableStateOf<String?>(null)
                            }
                            var liveWorkoutInviteSendProfileId by remember {
                                mutableStateOf<String?>(null)
                            }
                            val shareWorkoutChooserTitle = stringResource(
                                R.string.action_share_workout
                            )
                            val shareWorkoutFailed = stringResource(
                                R.string.message_share_workout_failed
                            )
                            val workoutInviteSent = stringResource(R.string.workout_invite_sent)
                            val workoutInviteSendFailed = stringResource(
                                R.string.workout_invite_send_failed
                            )
                            val workoutInviteNotice = friendsState?.notice?.asString()
                            val workoutInviteError = friendsState?.error?.asString()
                            val workoutInviteFeedback = workoutInviteSendFeedback(
                                trackedProfileId = workoutInviteSendProfileId,
                                actionsInFlight = friendsState?.actionsInFlight.orEmpty(),
                                hasNotice = workoutInviteNotice != null,
                                hasError = workoutInviteError != null
                            )
                            val liveWorkoutNoticeText = liveWorkoutState.notice?.asString()
                            val liveWorkoutErrorText = liveWorkoutState.error?.asString()

                            LaunchedEffect(Unit) {
                                friendsViewModel?.refreshAll()
                                liveWorkoutViewModel?.refresh()
                            }
                            LaunchedEffect(
                                workoutInviteFeedback,
                                workoutInviteNotice,
                                workoutInviteError
                            ) {
                                when (workoutInviteFeedback) {
                                    WorkoutInviteSendFeedback.Succeeded -> {
                                        workoutPlanToShare = null
                                        workoutInviteSendProfileId = null
                                        preferredShareFriendProfileId = null
                                        friendsViewModel?.clearMessages()
                                        toastController.show(
                                            workoutInviteNotice ?: workoutInviteSent
                                        )
                                    }
                                    WorkoutInviteSendFeedback.Failed -> {
                                        workoutInviteSendProfileId = null
                                        friendsViewModel?.clearMessages()
                                        toastController.show(
                                            workoutInviteError ?: workoutInviteSendFailed
                                        )
                                    }
                                    WorkoutInviteSendFeedback.Idle,
                                    WorkoutInviteSendFeedback.Sending -> Unit
                                }
                            }
                            LaunchedEffect(
                                liveWorkoutInviteSendProfileId,
                                liveWorkoutState.actionsInFlight,
                                liveWorkoutNoticeText,
                                liveWorkoutErrorText
                            ) {
                                val profileId = liveWorkoutInviteSendProfileId
                                    ?: return@LaunchedEffect
                                if ("send-$profileId" in liveWorkoutState.actionsInFlight) {
                                    return@LaunchedEffect
                                }
                                val message = liveWorkoutNoticeText ?: liveWorkoutErrorText
                                    ?: return@LaunchedEffect
                                if (liveWorkoutNoticeText != null) {
                                    workoutPlanToShare = null
                                    preferredShareFriendProfileId = null
                                }
                                liveWorkoutInviteSendProfileId = null
                                toastController.show(message)
                                liveWorkoutViewModel?.clearMessages()
                            }

                            WorkoutDetailScreen(
                                uiState = uiState,
                                exerciseMediaOwnerKey = checkNotNull(authState.session).databaseName(),
                                events = viewModel.events,
                                onAddExerciseToWorkout = viewModel::addExerciseToWorkout,
                                onCreateExercise = viewModel::createExerciseForPicker,
                                onAddSet = viewModel::addSet,
                                onDeleteSet = viewModel::requestDeleteSet,
                                onConfirmDeleteSet = viewModel::confirmSetDeletion,
                                onDismissDeleteSet = viewModel::dismissSetDeletion,
                                onUndoStagedRemoval = viewModel::undoStagedRemoval,
                                onDeleteSession = viewModel::deleteSession,
                                onSessionDeleted = { navController.popBackStack() },
                                onUpdateSet = viewModel::updateSet,
                                onRemoveExercise = viewModel::removeExercise,
                                onUpdateSessionDetails = viewModel::updateSessionDetails,
                                onShareWorkout = { workoutPlanToShare = it },
                                modifier = Modifier.fillMaxSize()
                            )

                            workoutPlanToShare?.let { plan ->
                                WorkoutShareSheet(
                                    friends = friendsState?.dashboard?.friends.orEmpty(),
                                    preferredFriendProfileId = preferredShareFriendProfileId,
                                    isCloudAccount = cloudSession != null,
                                    actionsInFlight = friendsState?.actionsInFlight.orEmpty(),
                                    liveActionsInFlight = liveWorkoutState.actionsInFlight,
                                    onShareLink = {
                                        val didOpenShareSheet = runCatching {
                                            shareWorkoutUrl(
                                                context = context,
                                                url = SharedWorkoutLink.buildUrl(plan.exercises),
                                                chooserTitle = shareWorkoutChooserTitle
                                            )
                                        }.isSuccess
                                        if (didOpenShareSheet) {
                                            workoutPlanToShare = null
                                        } else {
                                            coroutineScope.launch {
                                                toastController.show(shareWorkoutFailed)
                                            }
                                        }
                                    },
                                    onSendToFriend = { friend ->
                                        val socialViewModel = friendsViewModel
                                        if (socialViewModel == null) {
                                            coroutineScope.launch {
                                                toastController.show(
                                                    workoutInviteSendFailed
                                                )
                                            }
                                        } else {
                                            socialViewModel.clearMessages()
                                            workoutInviteSendProfileId = friend.profileId
                                            socialViewModel.sendWorkoutInvite(friend.profileId, plan)
                                        }
                                    },
                                    onStartLiveWithFriend = { friend ->
                                        val liveViewModel = liveWorkoutViewModel
                                        if (liveViewModel == null) {
                                            coroutineScope.launch {
                                                toastController.show(
                                                    workoutInviteSendFailed
                                                )
                                            }
                                        } else {
                                            liveViewModel.clearMessages()
                                            liveWorkoutInviteSendProfileId = friend.profileId
                                            liveViewModel.sendInvite(friend, plan)
                                        }
                                    },
                                    onDismiss = { workoutPlanToShare = null }
                                )
                            }
                        }

                        composable(route = AppDestination.Exercises.route) {
                            val viewModel: ExerciseListViewModel = viewModel(
                                factory = ExerciseListViewModel.factory(
                                    repository,
                                    authManager,
                                    deleteCustomExerciseMedia = { owner, exerciseId ->
                                        ExerciseMediaStore.deleteCustom(
                                            applicationContext,
                                            owner,
                                            exerciseId
                                        )
                                    }
                                )
                            )
                            val uiState by viewModel.uiState.collectAsStateWithLifecycle()

                            ExerciseListScreen(
                                uiState = uiState,
                                exerciseMediaOwnerKey = checkNotNull(authState.session).databaseName(),
                                onNameChange = viewModel::updateNewExerciseName,
                                onAddExercise = viewModel::addExercise,
                                onExerciseClick = viewModel::openExerciseHistory,
                                onStartRenameExercise = viewModel::startRenameExercise,
                                onRenameExerciseNameChange = viewModel::updateEditingExerciseName,
                                onSaveRenameExercise = viewModel::saveRenameExercise,
                                onDismissRenameExercise = viewModel::closeRenameExercise,
                                onDeleteExercise = viewModel::requestDeleteExercise,
                                onConfirmDeleteExercise = viewModel::confirmExerciseDeletion,
                                onDismissDeleteExercise = viewModel::dismissExerciseDeletion,
                                onEditExerciseMapping = viewModel::openExerciseMapping,
                                onToggleExerciseMappingMuscle = viewModel::toggleExerciseMappingMuscle,
                                onSaveExerciseMapping = viewModel::saveExerciseMapping,
                                onUseAutomaticExerciseMapping = viewModel::useAutomaticExerciseMapping,
                                onDismissExerciseMapping = viewModel::closeExerciseMapping,
                                onEditExerciseLoadProfile = viewModel::openExerciseLoadProfile,
                                onExerciseLoadDirectionChange = viewModel::updateExerciseLoadDirection,
                                onExerciseLoadWeightsChange = viewModel::updateExerciseLoadWeights,
                                onApplyExerciseLoadPreset = viewModel::applyExerciseLoadPreset,
                                onSaveExerciseLoadProfile = viewModel::saveExerciseLoadProfile,
                                onClearExerciseLoadProfile = viewModel::clearExerciseLoadProfile,
                                onDismissExerciseLoadProfile = viewModel::closeExerciseLoadProfile,
                                onDismissHistory = viewModel::closeExerciseHistory,
                                onToggleFavorite = viewModel::toggleFavorite,
                                onRetryLoad = viewModel::retryLoad,
                                onStartWorkout = {
                                    navController.navigate(
                                        if (activeWorkout != null) AppDestination.ActiveWorkout.route else AppDestination.AddWorkout.route
                                    )
                                },
                                modifier = Modifier.fillMaxSize(),
                                bottomContentInset = tabBarInset
                            )
                        }

                        composable(route = AppDestination.Progress.route) {
                            val progressViewModel: ExerciseProgressViewModel = viewModel(
                                key = "progress_exercises",
                                factory = ExerciseProgressViewModel.factory(repository)
                            )
                            val exerciseProgressState by
                                progressViewModel.uiState.collectAsStateWithLifecycle()
                            val overviewViewModel: WorkoutListViewModel = viewModel(
                                key = "progress_overview",
                                factory = WorkoutListViewModel.factory(
                                    repository = repository,
                                    trainingProfileManager = gymApplication.trainingProfileManager,
                                    trainingGuidanceManager = trainingGuidanceManager,
                                    surface = WorkoutListSurface.Progress
                                )
                            )
                            val overviewState by
                                overviewViewModel.uiState.collectAsStateWithLifecycle()

                            val weeklyHistory by remember(repository) { repository.observeAllExerciseHistory() }
                                .collectAsStateWithLifecycle(initialValue = emptyList())
                            val programSessions by remember(repository) { repository.observeSessions() }
                                .collectAsStateWithLifecycle(initialValue = emptyList())
                            val weeklyProfile by gymApplication.trainingProfileManager.profile.collectAsStateWithLifecycle()
                            ProgressHubScreen(
                                weeklyHistory = weeklyHistory,
                                weeklyTarget = weeklyProfile.workoutsPerWeek,
                                trainingProfile = weeklyProfile,
                                onTrainingProfileChange = updateTrainingProfile,
                                onOpenWorkout = { navController.navigate(AppDestination.workoutDetailRoute(it)) },
                                programOwnerKey = checkNotNull(authState.session).databaseName(),
                                programSessions = programSessions,
                                programProfile = weeklyProfile,
                                onPrepareProgramWorkout = {
                                    if (activeWorkout == null && !hasSavedLiveWorkoutDraftTarget) rootAddWorkoutViewModel?.prepareProgramWorkout()
                                    navController.navigate(if (activeWorkout != null) AppDestination.ActiveWorkout.route else AppDestination.AddWorkout.route)
                                },
                                overviewState = overviewState,
                                exerciseState = exerciseProgressState,
                                exerciseMediaOwnerKey = checkNotNull(authState.session).databaseName(),
                                onSelectExercise = progressViewModel::selectExercise,
                                onPreviousExerciseMonth = progressViewModel::previousMonth,
                                onCurrentExerciseMonth = progressViewModel::currentMonth,
                                onNextExerciseMonth = progressViewModel::nextMonth,
                                onShowLatestExerciseMonth = progressViewModel::showLatestDataMonth,
                                onPreviousOverviewMonth = overviewViewModel::previousMonth,
                                onCurrentOverviewMonth = overviewViewModel::currentMonth,
                                onNextOverviewMonth = overviewViewModel::nextMonth,
                                onMuscleMapPeriodSelected =
                                    overviewViewModel::selectMuscleMapPeriod,
                                onMuscleSelected = overviewViewModel::selectMuscle,
                                onOpenRanks = {
                                    navController.navigate(AppDestination.Ranks.route)
                                },
                                onRetryOverviewLoad = overviewViewModel::retryLoad,
                                onStartWorkout = {
                                    navController.navigate(
                                        if (activeWorkout != null) AppDestination.ActiveWorkout.route else AppDestination.AddWorkout.route
                                    )
                                },
                                modifier = Modifier.fillMaxSize()
                            )
                        }

                        composable(route = AppDestination.Profile.route) {
                            val profileViewModel: ExerciseListViewModel = viewModel(
                                key = "profile_account_tools",
                                factory = ExerciseListViewModel.factory(
                                    repository,
                                    authManager,
                                    deleteCustomExerciseMedia = { owner, exerciseId ->
                                        ExerciseMediaStore.deleteCustom(
                                            applicationContext,
                                            owner,
                                            exerciseId
                                        )
                                    }
                                )
                            )
                            val profileState by
                                profileViewModel.uiState.collectAsStateWithLifecycle()
                            val socialState = friendsState ?: FriendsUiState(
                                isCloudAccount = cloudSession != null
                            )
                            LaunchedEffect(Unit) {
                                friendsViewModel?.refreshAll()
                                liveWorkoutViewModel?.refresh()
                                healthDataViewModel?.refresh()
                                wearWatchViewModel?.refresh()
                            }

                            ProfileScreen(
                                accountState = profileState,
                                backupShareOwnerKey = checkNotNull(authState.session).databaseName(),
                                pushUiState = pushUiState,
                                onEnablePush = pushManager::enable,
                                onDisablePush = pushManager::disable,
                                onOpenPushSettings = pushManager::openNotificationSettings,
                                friendsState = socialState,
                                liveWorkoutState = liveWorkoutState,
                                onRefreshFriends = {
                                    friendsViewModel?.refreshAll()
                                    liveWorkoutViewModel?.refresh()
                                },
                                onSendFriendRequest = { code ->
                                    friendsViewModel?.sendFriendRequest(code)
                                },
                                onAcceptFriendRequest = { request ->
                                    friendsViewModel?.acceptFriendRequest(request)
                                },
                                onDeclineFriendRequest = { request ->
                                    friendsViewModel?.declineFriendRequest(request)
                                },
                                onCancelFriendRequest = { request ->
                                    friendsViewModel?.cancelFriendRequest(request)
                                },
                                onOpenFriend = { friend ->
                                    navController.navigate(
                                        AppDestination.friendDetailRoute(friend.profileId)
                                    )
                                },
                                onBlockProfile = { profileId ->
                                    friendsViewModel?.blockProfile(profileId)
                                },
                                onUnblockProfile = { profile ->
                                    friendsViewModel?.unblockProfile(profile)
                                },
                                onUpdatePrivacy = { privacy, shareWorkoutDetails ->
                                    friendsViewModel?.updatePrivacy(
                                        privacy,
                                        shareWorkoutDetails
                                    )
                                },
                                onAcceptWorkoutInvite = { invite ->
                                    if (!canAcceptSocialWorkoutInvite(activeWorkout != null)) {
                                        coroutineScope.launch {
                                            toastController.show(
                                                applicationContext.getString(
                                                    R.string.workout_invite_active_blocked
                                                )
                                            )
                                        }
                                    } else {
                                        friendsViewModel?.acceptWorkoutInvite(invite)
                                    }
                                },
                                onDeclineWorkoutInvite = { invite ->
                                    friendsViewModel?.declineWorkoutInvite(invite)
                                },
                                onReuseWorkoutInvite = { invite ->
                                    if (!canAcceptSocialWorkoutInvite(activeWorkout != null)) {
                                        coroutineScope.launch {
                                            toastController.show(
                                                applicationContext.getString(
                                                    R.string.workout_invite_active_blocked
                                                )
                                            )
                                        }
                                    } else {
                                        friendsViewModel?.reuseAcceptedWorkoutInvite(invite)
                                    }
                                },
                                onCancelWorkoutInvite = { invite ->
                                    friendsViewModel?.cancelWorkoutInvite(
                                        invite.inviteId,
                                        invite.inviteRevision
                                    )
                                },
                                onLoadMoreWorkoutInvites = {
                                    friendsViewModel?.loadMoreWorkoutInvites()
                                },
                                onClearFriendsMessages = {
                                    friendsViewModel?.clearMessages()
                                },
                                onAcceptLiveInvitation = { invitation ->
                                    if (activeWorkout == null) {
                                        liveWorkoutViewModel?.acceptInvitation(invitation)
                                    } else {
                                        coroutineScope.launch {
                                            toastController.show(
                                                applicationContext.getString(
                                                    R.string.live_workout_active_blocked
                                                )
                                            )
                                        }
                                    }
                                },
                                onDeclineLiveInvitation = { invitation ->
                                    liveWorkoutViewModel?.declineInvitation(invitation)
                                },
                                onCloseLiveRoom = { room ->
                                    liveWorkoutViewModel?.cancelOrLeaveRoom(room)
                                },
                                onOpenLiveRoom = { room ->
                                    liveWorkoutViewModel?.refreshRoom(room.roomId, openWorkout = true)
                                },
                                onClearLiveMessages = {
                                    liveWorkoutViewModel?.clearMessages()
                                },
                                focusedSocialPush = focusedSocialPush,
                                focusedLiveRoomId = focusedLivePushRoomId,
                                focusRequest = profileFocusRequest,
                                onFocusRequestHandled = { profileFocusRequest = null },
                                trainingProfile = trainingProfile,
                                onTrainingProfileChange = updateTrainingProfile,
                                cloudSyncStatus = cloudSyncStatus,
                                onSyncNow = {
                                    cloudSession?.let { session ->
                                        updateCloudSyncPhase(session, CloudSyncPhase.Checking)
                                        cloudSyncRetryMode = CloudSyncRetryMode.Pull
                                        cloudSyncRetryVersion += 1
                                    }
                                },
                                cloudSyncChoiceRequired =
                                    cloudSyncConflict != null ||
                                        authState.message?.resourceId ==
                                            R.string.cloud_sync_conflict,
                                cloudSyncChoiceReady = cloudSyncConflict != null,
                                onReviewCloudSync = {
                                    if (cloudSyncConflict != null) {
                                        showCloudSyncConflictDialog = true
                                    } else {
                                        cloudSyncRetryMode = CloudSyncRetryMode.Pull
                                        cloudSyncRetryVersion += 1
                                    }
                                },
                                onExportBackup = profileViewModel::exportBackup,
                                onExportDiagnostics = {
                                    profileViewModel.exportDiagnostics(
                                        currentDiagnosticsContext(
                                            cloudSyncEnabled = cloudSession != null,
                                            hasSuccessfulSync =
                                                cloudSyncStatus?.lastSuccessAt != null,
                                            hasError =
                                                cloudSyncStatus?.phase == CloudSyncPhase.Error
                                        )
                                    )
                                },
                                onClearBackup = profileViewModel::clearBackupJson,
                                onOpenImport = profileViewModel::openImport,
                                onShowTutorial = {
                                    if (canRequestTutorialReplay(
                                            authenticationInProgress = authState.isLoading ||
                                                authState.needsPasswordUpdate,
                                            hasPendingExternalTarget =
                                                tutorialHasPendingExternalTarget,
                                            hasActiveWorkout = activeWorkout != null,
                                            hasLiveReservationOrRoom =
                                                tutorialHasLiveReservationOrRoom,
                                            hasBlockingDialog = tutorialHasBlockingDialog,
                                            accountTransitionInProgress =
                                                tutorialAccountTransitionInProgress
                                        )
                                    ) {
                                        tutorialMode = null
                                        tutorialAccountBinding = null
                                        tutorialReplayRequested = true
                                        navController.navigate(AppDestination.Workouts.route) {
                                            popUpTo(navController.graph.startDestinationId) {
                                                saveState = false
                                            }
                                            launchSingleTop = true
                                            restoreState = false
                                        }
                                    } else {
                                        coroutineScope.launch {
                                            toastController.show(
                                                applicationContext.getString(
                                                    R.string.tutorial_replay_unavailable
                                                )
                                            )
                                        }
                                    }
                                },
                                onCloseImport = profileViewModel::closeImport,
                                onImportJsonChange = profileViewModel::updateImportJson,
                                onImportFile = profileViewModel::loadImportFile,
                                onImportBackup = profileViewModel::importBackup,
                                onLogout = {
                                    if (accountActionsEnabled(
                                            authLoading = authState.isLoading,
                                            deletionInProgress = accountDeletionInProgress
                                        )
                                    ) {
                                        val logoutSession = cloudSession
                                        profileViewModel.logout(
                                            flushPendingCloudSave = logoutSession?.let { session ->
                                                suspend { flushCloudAutosaveBeforeLogout(session) }
                                            }
                                        )
                                    }
                                },
                                isAccountActionLoading = !accountActionsEnabled(
                                    authLoading = authState.isLoading,
                                    deletionInProgress = accountDeletionInProgress
                                ),
                                passwordReauthenticationRequired =
                                    passwordReauthenticationRequired,
                                passwordChangeSuccessVersion =
                                    passwordChangeSuccessVersion,
                                onChangePassword = changePassword@ {
                                        currentPassword,
                                        newPassword,
                                        nonce ->
                                    if (!accountActionsEnabled(
                                            authLoading = authState.isLoading,
                                            deletionInProgress = accountDeletionInProgress
                                        )
                                    ) {
                                        return@changePassword
                                    }
                                    val capturedSession = authManager.authState.value.session
                                        as? AccountSession.Cloud ?: return@changePassword
                                    coroutineScope.launch {
                                        authManager.setLoading(true)
                                        runCatching {
                                            authManager.changePassword(
                                                currentPassword = currentPassword,
                                                newPassword = newPassword,
                                                nonce = nonce
                                            )
                                            passwordReauthenticationRequired = false
                                            passwordChangeSuccessVersion += 1L
                                        }.onFailure { throwable ->
                                            if (activeCloudSessionFor(
                                                    authManager.authState.value.session,
                                                    capturedSession
                                                ) != null
                                            ) {
                                                if (throwable is
                                                    PasswordReauthenticationRequiredException
                                                ) {
                                                    passwordReauthenticationRequired = true
                                                    authManager.setMessage(
                                                        LocalizedText(
                                                            R.string
                                                                .account_password_verification_code_sent
                                                        ),
                                                        isError = false
                                                    )
                                                } else {
                                                    authManager.setMessage(
                                                        authErrorText(
                                                            throwable,
                                                            R.string
                                                                .account_change_password_failed
                                                        )
                                                    )
                                                }
                                            }
                                        }
                                    }
                                },
                                onDeleteCloudAccount = deleteAccount@ { currentPassword ->
                                    if (!accountActionsEnabled(
                                            authLoading = authState.isLoading,
                                            deletionInProgress = accountDeletionInProgress
                                        )
                                    ) {
                                        return@deleteAccount
                                    }
                                    val capturedSession = authManager.authState.value.session
                                        as? AccountSession.Cloud ?: return@deleteAccount
                                    val capturedRepository = repository
                                    accountDeletionInProgress = true
                                    authManager.setLoading(true)
                                    accountDeletionScope.launch {
                                        runCatching {
                                            withContext(NonCancellable) {
                                                val deletedSession = authManager.deleteCloudAccount(
                                                    capturedSession,
                                                    currentPassword
                                                )
                                                var cleanupFailures =
                                                    runConfirmedAccountDeletionLocalCleanup(
                                                        clearRoom = {
                                                            capturedRepository.clearAllAccountData()
                                                        },
                                                        clearBaseline = {
                                                            val baselineCleared = cloudSyncBaselineStore.clear(
                                                                deletedSession.userId
                                                            )
                                                            val mergeStateCleared = workoutCloudSyncStateStore.clear(
                                                                deletedSession.userId
                                                            )
                                                            baselineCleared && mergeStateCleared
                                                        },
                                                        clearTrainingProfile = {
                                                            val profileCleared = applicationContext.gymApplication
                                                                .trainingProfileManager
                                                                .clearAccount(deletedSession)
                                                            val programCleared = com.example.gymapp.util.TrainingProgramStore(
                                                                applicationContext,
                                                                deletedSession.databaseName()
                                                            ).clear()
                                                            val remindersCleared = applicationContext.gymApplication
                                                                .workoutReminders
                                                                .store
                                                                .clear(deletedSession.databaseName())
                                                            val widgetCleared = applicationContext.gymApplication
                                                                .homeWidget
                                                                .eraseOwner(deletedSession.databaseName())
                                                            profileCleared && programCleared && remindersCleared &&
                                                                widgetCleared
                                                        },
                                                        clearTrainingGuidance = {
                                                            applicationContext.gymApplication
                                                                .trainingGuidanceManager
                                                                .clearAccount(deletedSession)
                                                        },
                                                        clearSyncStatus = {
                                                            cloudSyncStatusStore.clear(
                                                                deletedSession.userId
                                                            )
                                                        },
                                                        clearCustomMedia = {
                                                            ExerciseMediaStore.clearOwner(
                                                                applicationContext,
                                                                deletedSession.databaseName()
                                                            )
                                                        },
                                                        clearBackupShares = {
                                                            clearPrivateBackupShareArtifacts(
                                                                File(
                                                                    applicationContext.cacheDir,
                                                                    "backup-share"
                                                                ),
                                                                deletedSession.databaseName()
                                                            )
                                                        },
                                                        clearRestTimers = {
                                                            applicationContext.gymApplication
                                                                .restTimerController
                                                                .clearAccount(deletedSession)
                                                        },
                                                        clearLiveState = {
                                                            applicationContext.gymApplication
                                                                .clearCloudAccountLiveState(
                                                                    deletedSession.userId
                                                                )
                                                        },
                                                        clearGarminState = {
                                                            applicationContext.gymApplication
                                                                .garminSyncManager
                                                                .clearCloudAccountLocalState(
                                                                    deletedSession.userId,
                                                                    deletedSession
                                                                        .sessionGeneration
                                                                )
                                                        }
                                                    )
                                                val completion = authManager
                                                    .completeCloudAccountDeletion(deletedSession)
                                                if (shouldRetireCloudAccountDeletionJournal(
                                                        completion,
                                                        cleanupFailures
                                                    )
                                                ) {
                                                    if (!authManager
                                                            .clearPendingCloudAccountDeletion(
                                                                deletedSession
                                                            )
                                                    ) {
                                                        cleanupFailures += 1
                                                    }
                                                } else if (cleanupFailures == 0 &&
                                                    completion.disposition !=
                                                    CloudAccountDeletionSessionDisposition
                                                        .PreserveDifferentSession
                                                ) {
                                                    cleanupFailures += 1
                                                }
                                                if (cleanupFailures > 0 &&
                                                    completion.disposition !=
                                                    CloudAccountDeletionSessionDisposition
                                                        .PreserveDifferentSession
                                                ) {
                                                    authManager.setMessage(
                                                        LocalizedText(
                                                            R.string
                                                                .account_delete_local_cleanup_failed
                                                        )
                                                    )
                                                }
                                            }
                                        }.onFailure { throwable ->
                                            if (activeCloudSessionFor(
                                                    authManager.authState.value.session,
                                                    capturedSession
                                                ) != null
                                            ) {
                                                authManager.setMessage(
                                                    authErrorText(
                                                        throwable,
                                                        R.string.account_delete_failed
                                                    )
                                                )
                                            }
                                        }
                                        accountDeletionInProgress = false
                                    }
                                },
                                localProfileName = (authState.session as? AccountSession.Local)
                                    ?.displayName,
                                onDeleteLocalProfile = deleteLocalProfile@ {
                                    if (!accountActionsEnabled(
                                            authLoading = authState.isLoading,
                                            deletionInProgress = accountDeletionInProgress
                                        )
                                    ) {
                                        return@deleteLocalProfile
                                    }
                                    val capturedSession = authManager.authState.value.session
                                        as? AccountSession.Local ?: return@deleteLocalProfile
                                    accountDeletionInProgress = true
                                    accountDeletionScope.launch {
                                        runCatching {
                                            withContext(NonCancellable) {
                                                applicationContext.gymApplication
                                                    .deleteCurrentLocalProfile(capturedSession)
                                            }
                                        }.onSuccess { completed ->
                                            if (!completed &&
                                                authManager.authState.value.session == null
                                            ) {
                                                authManager.setMessage(
                                                    LocalizedText(
                                                        R.string.local_profile_delete_cleanup_pending
                                                    )
                                                )
                                            }
                                        }.onFailure { throwable ->
                                            val current = authManager.authState.value.session
                                            if (current == capturedSession || current == null) {
                                                authManager.setMessage(
                                                    authErrorText(
                                                        throwable,
                                                        R.string.local_profile_delete_failed
                                                    )
                                                )
                                            }
                                        }
                                        accountDeletionInProgress = false
                                    }
                                },
                                garminDeviceState = applicationContext.gymApplication
                                    .garminSyncManager.deviceUiState
                                    .collectAsStateWithLifecycle().value,
                                onRefreshGarminDevices = {
                                    applicationContext.gymApplication.garminSyncManager
                                        .refreshGarminDevices()
                                },
                                // The result goes back to the Watches screen, which shows it on the card.
                                onResetGarminPairing = {
                                    applicationContext.gymApplication.garminSyncManager
                                        .resetSecureGarminPairing()
                                },
                                onSubScreenOpenChanged = { profileSubScreenOpen = it },
                                onPairGarminDevice = { deviceId ->
                                    applicationContext.gymApplication.garminSyncManager
                                        .pairWatch(deviceId)
                                },
                                selectedLanguage = selectedLanguage,
                                onLanguageSelected = onLanguageSelected,
                                healthDataState = healthDataState,
                                onHealthPermissionRequestFinished = {
                                    healthDataViewModel?.onPermissionRequestFinished()
                                },
                                onHealthImportNow = { healthDataViewModel?.importNow() },
                                onHealthDisconnect = { healthDataViewModel?.disconnect() },
                                healthConnectSettingsIntent = {
                                    healthDataViewModel?.healthConnectSettingsIntent()
                                },
                                onRefreshHealthData = { healthDataViewModel?.refresh() },
                                wearWatchState = wearWatchState,
                                onRefreshWearWatch = { wearWatchViewModel?.refresh() },
                                onUnlinkWearWatch = { wearWatchViewModel?.unlink() },
                                onRetryLoad = profileViewModel::retryLoad,
                                modifier = Modifier.fillMaxSize()
                            )
                        }

                        composable(
                            route = AppDestination.FriendDetail.route,
                            arguments = listOf(
                                navArgument("profileId") { type = NavType.StringType }
                            )
                        ) { backStackEntry ->
                            val profileId = backStackEntry.arguments?.getString("profileId")
                                .orEmpty()
                            val context = LocalContext.current
                            val socialState = friendsState ?: FriendsUiState(
                                isCloudAccount = cloudSession != null
                            )
                            val friend = socialState.dashboard?.friends
                                ?.firstOrNull { it.profileId == profileId }
                            val savedWorkoutSessions by remember(repository) {
                                repository.observeSessions()
                            }.collectAsStateWithLifecycle(initialValue = emptyList())
                            var friendShareBinding by remember(uiIsolationKey, profileId) {
                                mutableStateOf<FriendWorkoutPickerBinding?>(null)
                            }
                            var selectedFriendWorkoutId by remember(uiIsolationKey, profileId) {
                                mutableStateOf<Long?>(null)
                            }
                            var workoutPlanToShare by remember(uiIsolationKey, profileId) {
                                mutableStateOf<SharedWorkoutPlan?>(null)
                            }
                            var workoutInviteSendProfileId by remember(uiIsolationKey, profileId) {
                                mutableStateOf<String?>(null)
                            }
                            var liveWorkoutInviteSendProfileId by remember(
                                uiIsolationKey,
                                profileId
                            ) {
                                mutableStateOf<String?>(null)
                            }
                            val shareWorkoutChooserTitle = stringResource(
                                R.string.action_share_workout
                            )
                            val shareWorkoutFailed = stringResource(
                                R.string.message_share_workout_failed
                            )
                            val workoutInviteSent = stringResource(R.string.workout_invite_sent)
                            val workoutInviteSendFailed = stringResource(
                                R.string.workout_invite_send_failed
                            )
                            val currentFriendShareBinding = if (cloudSession != null && friend != null) {
                                FriendWorkoutPickerBinding(
                                    userId = cloudSession.userId,
                                    sessionGeneration = cloudSession.sessionGeneration,
                                    profileId = friend.profileId,
                                    friendshipId = friend.friendshipId,
                                    friendshipRevision = friend.friendshipRevision
                                )
                            } else {
                                null
                            }
                            val workoutInviteNotice = friendsState?.notice?.asString()
                            val workoutInviteError = friendsState?.error?.asString()
                            val workoutInviteFeedback = workoutInviteSendFeedback(
                                trackedProfileId = workoutInviteSendProfileId,
                                actionsInFlight = friendsState?.actionsInFlight.orEmpty(),
                                hasNotice = workoutInviteNotice != null,
                                hasError = workoutInviteError != null
                            )
                            val liveWorkoutNoticeText = liveWorkoutState.notice?.asString()
                            val liveWorkoutErrorText = liveWorkoutState.error?.asString()

                            LaunchedEffect(profileId, friend?.friendshipRevision) {
                                if (friend != null) friendsViewModel?.openFriend(profileId)
                            }
                            LaunchedEffect(currentFriendShareBinding, friendShareBinding) {
                                if (friendShareBinding != null &&
                                    friendShareBinding != currentFriendShareBinding
                                ) {
                                    friendShareBinding = null
                                    selectedFriendWorkoutId = null
                                    workoutPlanToShare = null
                                    workoutInviteSendProfileId = null
                                    liveWorkoutInviteSendProfileId = null
                                }
                            }
                            LaunchedEffect(
                                workoutInviteFeedback,
                                workoutInviteNotice,
                                workoutInviteError
                            ) {
                                when (workoutInviteFeedback) {
                                    WorkoutInviteSendFeedback.Succeeded -> {
                                        friendShareBinding = null
                                        workoutPlanToShare = null
                                        workoutInviteSendProfileId = null
                                        friendsViewModel?.clearMessages()
                                        toastController.show(
                                            workoutInviteNotice ?: workoutInviteSent
                                        )
                                    }
                                    WorkoutInviteSendFeedback.Failed -> {
                                        workoutInviteSendProfileId = null
                                        friendsViewModel?.clearMessages()
                                        toastController.show(
                                            workoutInviteError ?: workoutInviteSendFailed
                                        )
                                    }
                                    WorkoutInviteSendFeedback.Idle,
                                    WorkoutInviteSendFeedback.Sending -> Unit
                                }
                            }
                            LaunchedEffect(
                                liveWorkoutInviteSendProfileId,
                                liveWorkoutState.actionsInFlight,
                                liveWorkoutNoticeText,
                                liveWorkoutErrorText
                            ) {
                                val trackedProfileId = liveWorkoutInviteSendProfileId
                                    ?: return@LaunchedEffect
                                if ("send-$trackedProfileId" in liveWorkoutState.actionsInFlight) {
                                    return@LaunchedEffect
                                }
                                val message = liveWorkoutNoticeText ?: liveWorkoutErrorText
                                    ?: return@LaunchedEffect
                                if (liveWorkoutNoticeText != null) {
                                    friendShareBinding = null
                                    workoutPlanToShare = null
                                }
                                liveWorkoutInviteSendProfileId = null
                                toastController.show(message)
                                liveWorkoutViewModel?.clearMessages()
                            }
                            DisposableEffect(profileId) {
                                onDispose { friendsViewModel?.closeFriend() }
                            }

                            FriendDetailScreen(
                                friend = friend,
                                details = socialState.selectedFriendDetails.takeIf {
                                    socialState.selectedProfileId == profileId
                                },
                                friendWorkouts = socialState.friendWorkouts.takeIf {
                                    socialState.selectedProfileId == profileId
                                }.orEmpty(),
                                friendWorkoutActivityRevision =
                                    socialState.friendWorkoutActivityRevision.takeIf {
                                        socialState.selectedProfileId == profileId
                                    },
                                friendWorkoutDetailsAvailable =
                                    socialState.selectedProfileId == profileId &&
                                        socialState.friendWorkoutDetailsAvailable,
                                isLoading = socialState.isDetailsLoading,
                                error = socialState.error,
                                actionInFlight = friend?.let {
                                    "friend-${it.friendshipId}" in socialState.actionsInFlight ||
                                        "profile-${it.profileId}" in socialState.actionsInFlight
                                } == true,
                                onRetry = { friendsViewModel?.openFriend(profileId) },
                                onChooseWorkout = { target ->
                                    val binding = currentFriendShareBinding
                                    if (binding != null &&
                                        target.profileId == binding.profileId &&
                                        target.friendshipId == binding.friendshipId &&
                                        target.friendshipRevision == binding.friendshipRevision &&
                                        cloudSession != null &&
                                        authManager.isLiveSessionActive(cloudSession)
                                    ) {
                                        friendShareBinding = binding
                                        selectedFriendWorkoutId = null
                                        workoutPlanToShare = null
                                    } else {
                                        coroutineScope.launch {
                                            toastController.show(shareWorkoutFailed)
                                        }
                                    }
                                },
                                onBuildLiveWorkout = {
                                    when {
                                        activeWorkout != null -> coroutineScope.launch {
                                            toastController.show(
                                                applicationContext.getString(
                                                    R.string.live_workout_active_blocked
                                                )
                                            )
                                        }
                                        currentFriendShareBinding == null || friend == null ->
                                            coroutineScope.launch {
                                                toastController.show(shareWorkoutFailed)
                                            }
                                        else -> {
                                            setLiveWorkoutDraftTarget(LiveWorkoutDraftTarget(
                                                binding = currentFriendShareBinding,
                                                displayName = friend.displayName,
                                                draftBindingId = UUID.randomUUID().toString()
                                            ))
                                            preferredShareFriendProfileId = profileId
                                            navController.navigate(AppDestination.AddWorkout.route) {
                                                launchSingleTop = true
                                            }
                                        }
                                    }
                                },
                                onRemove = { target ->
                                    friendsViewModel?.removeFriend(target)
                                    navController.popBackStack()
                                },
                                onBlock = { target ->
                                    friendsViewModel?.blockProfile(target.profileId)
                                    navController.popBackStack()
                                },
                                modifier = Modifier.fillMaxSize()
                            )

                            friendShareBinding
                                ?.takeIf { workoutPlanToShare == null }
                                ?.let { binding ->
                                    FriendWorkoutPickerSheet(
                                        friendName = friend?.displayName.orEmpty(),
                                        sessions = savedWorkoutSessions,
                                        inFlightSessionId = selectedFriendWorkoutId,
                                        onSelect = pickerSelect@ { sessionSummary ->
                                            if (selectedFriendWorkoutId != null) {
                                                return@pickerSelect
                                            }
                                            val expectedSession = cloudSession
                                            val socialViewModel = friendsViewModel
                                            val currentFriend = socialViewModel
                                                ?.uiState
                                                ?.value
                                                ?.dashboard
                                                ?.friends
                                                ?.firstOrNull {
                                                    it.profileId == binding.profileId
                                                }
                                            if (expectedSession == null ||
                                                socialViewModel == null ||
                                                !authManager.isLiveSessionActive(expectedSession) ||
                                                !isFriendWorkoutPickerBindingCurrent(
                                                    binding = binding,
                                                    activeSession = authManager.authState.value.session,
                                                    currentProfileId = currentFriend?.profileId,
                                                    currentFriendshipId = currentFriend
                                                        ?.friendshipId,
                                                    currentFriendshipRevision = currentFriend
                                                        ?.friendshipRevision
                                                )
                                            ) {
                                                friendShareBinding = null
                                                workoutPlanToShare = null
                                                coroutineScope.launch {
                                                    toastController.show(
                                                        shareWorkoutFailed
                                                    )
                                                }
                                                return@pickerSelect
                                            }
                                            selectedFriendWorkoutId = sessionSummary.session.id
                                            coroutineScope.launch {
                                                try {
                                                    val details = repository.getWorkoutTemplate(
                                                        sessionSummary.session.id
                                                    ) ?: error("Saved workout is unavailable.")
                                                    val plan = SharedWorkoutLink.planFromSession(
                                                        details
                                                    )
                                                    val latestFriend = socialViewModel
                                                        .uiState
                                                        .value
                                                        .dashboard
                                                        ?.friends
                                                        ?.firstOrNull {
                                                            it.profileId == binding.profileId
                                                        }
                                                    check(
                                                        authManager.isLiveSessionActive(
                                                            expectedSession
                                                        )
                                                    )
                                                    check(
                                                        isFriendWorkoutPickerBindingCurrent(
                                                            binding = binding,
                                                            activeSession = authManager
                                                                .authState
                                                                .value
                                                                .session,
                                                            currentProfileId = latestFriend
                                                                ?.profileId,
                                                            currentFriendshipId = latestFriend
                                                                ?.friendshipId,
                                                            currentFriendshipRevision = latestFriend
                                                                ?.friendshipRevision
                                                        )
                                                    )
                                                    if (friendShareBinding == binding) {
                                                        workoutPlanToShare = plan
                                                    }
                                                } catch (cancelled: CancellationException) {
                                                    throw cancelled
                                                } catch (_: Throwable) {
                                                    if (friendShareBinding == binding) {
                                                        friendShareBinding = null
                                                        workoutPlanToShare = null
                                                    }
                                                    if (isSameCloudSessionGeneration(
                                                            expectedSession,
                                                            authManager.authState.value.session
                                                        )
                                                    ) {
                                                        toastController.show(
                                                            shareWorkoutFailed
                                                        )
                                                    }
                                                } finally {
                                                    if (friendShareBinding == binding) {
                                                        selectedFriendWorkoutId = null
                                                    }
                                                }
                                            }
                                        },
                                        onDismiss = {
                                            friendShareBinding = null
                                            selectedFriendWorkoutId = null
                                        }
                                    )
                                }

                            workoutPlanToShare?.let { plan ->
                                val binding = friendShareBinding ?: return@let
                                WorkoutShareSheet(
                                    friends = listOfNotNull(friend),
                                    preferredFriendProfileId = binding.profileId,
                                    isCloudAccount = cloudSession != null,
                                    actionsInFlight = friendsState?.actionsInFlight.orEmpty(),
                                    liveActionsInFlight = liveWorkoutState.actionsInFlight,
                                    onShareLink = {
                                        val didOpenShareSheet = runCatching {
                                            shareWorkoutUrl(
                                                context = context,
                                                url = SharedWorkoutLink.buildUrl(plan.exercises),
                                                chooserTitle = shareWorkoutChooserTitle
                                            )
                                        }.isSuccess
                                        if (didOpenShareSheet) {
                                            friendShareBinding = null
                                            workoutPlanToShare = null
                                        } else {
                                            coroutineScope.launch {
                                                toastController.show(
                                                    shareWorkoutFailed
                                                )
                                            }
                                        }
                                    },
                                    onSendToFriend = sendCopy@ { target ->
                                        val expectedSession = cloudSession
                                        val socialViewModel = friendsViewModel
                                        val latestFriend = socialViewModel
                                            ?.uiState
                                            ?.value
                                            ?.dashboard
                                            ?.friends
                                            ?.firstOrNull { it.profileId == binding.profileId }
                                        if (expectedSession == null ||
                                            socialViewModel == null ||
                                            target.profileId != binding.profileId ||
                                            target.friendshipId != binding.friendshipId ||
                                            target.friendshipRevision != binding.friendshipRevision ||
                                            !authManager.isLiveSessionActive(expectedSession) ||
                                            !isFriendWorkoutPickerBindingCurrent(
                                                binding,
                                                authManager.authState.value.session,
                                                latestFriend?.profileId,
                                                latestFriend?.friendshipId,
                                                latestFriend?.friendshipRevision
                                            )
                                        ) {
                                            friendShareBinding = null
                                            workoutPlanToShare = null
                                            coroutineScope.launch {
                                                toastController.show(
                                                    shareWorkoutFailed
                                                )
                                            }
                                            return@sendCopy
                                        }
                                        socialViewModel.clearMessages()
                                        workoutInviteSendProfileId = target.profileId
                                        socialViewModel.sendWorkoutInvite(
                                            target.profileId,
                                            plan
                                        )
                                    },
                                    onStartLiveWithFriend = sendLive@ { target ->
                                        val expectedSession = cloudSession
                                        val liveViewModel = liveWorkoutViewModel
                                        val latestFriend = friendsViewModel
                                            ?.uiState
                                            ?.value
                                            ?.dashboard
                                            ?.friends
                                            ?.firstOrNull { it.profileId == binding.profileId }
                                        if (expectedSession == null ||
                                            liveViewModel == null ||
                                            target.profileId != binding.profileId ||
                                            target.friendshipId != binding.friendshipId ||
                                            target.friendshipRevision != binding.friendshipRevision ||
                                            !authManager.isLiveSessionActive(expectedSession) ||
                                            !isFriendWorkoutPickerBindingCurrent(
                                                binding,
                                                authManager.authState.value.session,
                                                latestFriend?.profileId,
                                                latestFriend?.friendshipId,
                                                latestFriend?.friendshipRevision
                                            )
                                        ) {
                                            friendShareBinding = null
                                            workoutPlanToShare = null
                                            coroutineScope.launch {
                                                toastController.show(
                                                    shareWorkoutFailed
                                                )
                                            }
                                            return@sendLive
                                        }
                                        liveViewModel.clearMessages()
                                        liveWorkoutInviteSendProfileId = target.profileId
                                        liveViewModel.sendInvite(target, plan)
                                    },
                                    onDismiss = {
                                        friendShareBinding = null
                                        workoutPlanToShare = null
                                    }
                                )
                            }
                        }
                    }
                }
                }
            }

            val conflict = cloudSyncConflict
            if (showCloudSyncConflictDialog && conflict != null) {
                CloudSyncConflictDialog(
                    cloudVersionAvailable = conflict.remoteDigest != null,
                    cloudVersionNeedsRepair =
                        conflict.remoteExists && conflict.remoteDigest == null,
                    resolving = cloudConflictResolutionInProgress,
                    backingUp = cloudConflictBackupInProgress,
                    onBackupFirst = backupBeforeCloudSyncChoice,
                    onKeepDeviceVersion = { resolveCloudSyncConflict(false) },
                    onUseCloudVersion = { resolveCloudSyncConflict(true) },
                    onDismiss = {
                        showCloudSyncConflictDialog = false
                        cloudSyncConflictNoticeVersion += 1
                    }
                )
            }

            pendingSharedWorkout
                ?.takeIf {
                    authState.session != null &&
                        !authState.needsPasswordUpdate &&
                        activeWorkout == null
                }
                ?.let { pending ->
                    SharedWorkoutPreviewDialog(
                        exerciseNames = pending.plan.exercises.map { it.name },
                        exerciseCount = pending.plan.exerciseCount,
                        setCount = pending.plan.setCount,
                        onOpenInApp = {
                            if (sharedWorkoutInbox.consume(pending.id)) {
                                approvedSharedWorkout = pending
                                setLiveWorkoutDraftTarget(null)
                                navController.navigate(AppDestination.AddWorkout.route) {
                                    launchSingleTop = true
                                }
                            }
                        },
                        onOpenOnWeb = {
                            val webUrl = SharedWorkoutLink.buildWebFallbackUrl(pending.plan)
                            val opened = runCatching {
                                applicationContext.startActivity(
                                    Intent(Intent.ACTION_VIEW, Uri.parse(webUrl)).apply {
                                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                    }
                                )
                            }.isSuccess
                            if (opened) {
                                sharedWorkoutInbox.consume(pending.id)
                            } else {
                                coroutineScope.launch {
                                    toastController.show(
                                        message = applicationContext.getString(
                                            R.string.message_shared_workout_open_web_failed
                                        )
                                    )
                                }
                            }
                        },
                        onDismiss = {
                            sharedWorkoutInbox.consume(pending.id)
                        }
                    )
                }

            AnimatedVisibility(
                visible = showIntro,
                enter = EnterTransition.None,
                exit = fadeOut(tween(280)) + scaleOut(targetScale = 1.015f, animationSpec = tween(280))
            ) {
                AppIntroSplash()
            }
            if (tutorialMode != null) {
                FirstRunTutorialOverlay(
                    stepIndex = tutorialStepIndex,
                    registry = tutorialAnchors,
                    showCompletionSaveError = tutorialCompletionSaveFailed,
                    onBack = {
                        if (tutorialStepIndex > 0) showTutorialStep(tutorialStepIndex - 1)
                    },
                    onNext = {
                        showTutorialStep(tutorialStepIndex + 1)
                    },
                    onSkip = {
                        dismissTutorial(FirstRunTutorialCompletion.Skipped)
                    },
                    onDone = { dismissTutorial(FirstRunTutorialCompletion.Completed) },
                    modifier = Modifier.fillMaxSize()
                )
            }
            }
            // Wait while the first-run tutorial is on screen or due, so two overlays never stack.
            val consentWaitsForTutorial = tutorialMode != null ||
                (!UiAuditHooks.isActive && expectedTutorialBinding != null &&
                    trainingGuidanceManager.shouldRunAutomaticTutorial(
                        FIRST_RUN_TUTORIAL_VERSION,
                        expectedTutorialBinding
                    ))
            AnalyticsConsentDialog(
                conversionAnalytics = conversionAnalytics,
                introVisible = showIntro,
                tutorialPending = consentWaitsForTutorial
            )
            // Mounted once, last: above content, the tab bar and the intro/tutorial layers. Sheets host
            // their own copy (GymModalBottomSheet) because they render in a separate window.
            val density = LocalDensity.current
            GymToastHost(
                controller = toastController,
                bottomOffset = if (isBottomTabRoute) {
                    with(density) { tabBarHeightPx.toDp() } + 8.dp
                } else {
                    0.dp
                },
                modifier = if (isBottomTabRoute) Modifier else Modifier.navigationBarsPadding().padding(bottom = 16.dp),
                glass = glassState
            )
        }
    }
    }
}

@Composable
private fun SharedWorkoutPreviewDialog(
    exerciseNames: List<String>,
    exerciseCount: Int,
    setCount: Int,
    onOpenInApp: () -> Unit,
    onOpenOnWeb: () -> Unit,
    onDismiss: () -> Unit
) {
    val visibleNames = exerciseNames.take(6).joinToString(separator = " • ")
    val hiddenCount = (exerciseNames.size - 6).coerceAtLeast(0)
    val extra = if (hiddenCount > 0) {
        "\n" + formattedPluralStringResource(R.plurals.shared_workout_more_exercises, hiddenCount, hiddenCount)
    } else {
        ""
    }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(text = stringResource(R.string.shared_workout_preview_title)) },
        text = {
            Text(
                text = formattedStringResource(
                    R.string.shared_workout_preview_summary,
                    formattedPluralStringResource(R.plurals.saved_workout_exercise_count, exerciseCount, exerciseCount),
                    formattedPluralStringResource(R.plurals.saved_workout_set_count, setCount, setCount)
                ) + "\n\n" + visibleNames + extra
            )
        },
        confirmButton = {
            TextButton(onClick = onOpenInApp) {
                Text(text = stringResource(R.string.action_open_shared_workout_in_app))
            }
        },
        dismissButton = {
            TextButton(onClick = onOpenOnWeb) {
                Text(text = stringResource(R.string.action_open_shared_workout_on_web))
            }
        }
    )
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun AppTopBar(
    titleRes: Int,
    isRootDestination: Boolean,
    showRootTitle: Boolean,
    interactionsEnabled: Boolean,
    onBack: () -> Unit,
    scrollBehavior: TopAppBarScrollBehavior,
    backContentDescriptionRes: Int? = null,
    backHintRes: Int? = null,
    actions: (@Composable () -> Unit)? = null
) {
    if (isRootDestination && !showRootTitle) {
        // The screen draws its own large title and the bar has no actions, so render only the
        // status-bar inset instead of an empty bar strip.
        Spacer(modifier = Modifier.windowInsetsTopHeight(WindowInsets.statusBars))
    } else if (isRootDestination) {
        TopAppBar(
            colors = TopAppBarDefaults.topAppBarColors(
                containerColor = Color.Transparent,
                scrolledContainerColor = Color.Transparent,
                titleContentColor = MaterialTheme.colorScheme.onBackground
            ),
            title = {
                Text(
                    text = stringResource(titleRes),
                    style = MaterialTheme.typography.headlineLarge
                )
            },
            scrollBehavior = scrollBehavior
        )
    } else {
        // Pushed screen: a fixed plain bar (accent chevron, centred 17sp title, plain trailing actions).
        // It does not collapse on scroll, so it does not take part in [scrollBehavior].
        AppleNavigationBar(
            title = stringResource(titleRes),
            leading = {
                AppleBackButton(
                    onClick = onBack,
                    contentDescription = stringResource(backContentDescriptionRes ?: R.string.cd_back),
                    enabled = interactionsEnabled,
                    // Announced as the action hint: the screen minimizes, the workout keeps running.
                    clickHint = backHintRes?.let { stringResource(it) }
                )
            },
            trailing = actions
        )
    }
}

/**
 * After an ordinary start came back `AlreadyActive`, the active-workout route only has something
 * to show when a local workout exists; a live-room reservation alone has none.
 */
internal fun shouldOpenActiveWorkoutAfterBlockedStart(hasLocalActiveWorkout: Boolean): Boolean =
    hasLocalActiveWorkout
