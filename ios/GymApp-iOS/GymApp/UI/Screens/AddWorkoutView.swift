import CryptoKit
import Foundation
import SwiftUI

func makeWorkoutEditorDrafts(from plan: SmartWorkoutPlan) -> [WorkoutEditorExerciseDraft] {
    plan.exercises.map { item in
        WorkoutEditorExerciseDraft(
            id: item.exercise.id,
            exerciseID: item.exercise.id,
            sets: item.recommendation.sets.map {
                WorkoutEditorSetDraft(id: $0.id, recommendedSet: $0)
            },
            coachRecommendation: item.recommendation
        )
    }
}

func makeSharedWorkoutDraftURL(
    drafts: [WorkoutEditorExerciseDraft],
    exercises: [UUID: Exercise]
) throws -> URL {
    try SharedWorkoutLinkEncoder.makeURL(
        plan: makeSharedWorkoutDraftPlan(drafts: drafts, exercises: exercises)
    )
}

func makeSharedWorkoutDraftPlan(
    drafts: [WorkoutEditorExerciseDraft],
    exercises: [UUID: Exercise]
) throws -> SharedWorkoutPlan {
    guard !drafts.isEmpty,
          drafts.count <= SharedWorkoutLinkEncoder.maximumExercises else {
        throw SharedWorkoutLinkError.invalidExerciseCount
    }
    var totalSetCount = 0
    let sharedExercises = try drafts.map { draft -> SharedWorkoutPlanExercise in
        guard let exercise = exercises[draft.exerciseID] else {
            throw SharedWorkoutLinkError.missingExercise
        }
        guard !draft.sets.isEmpty,
              draft.sets.count <= SharedWorkoutLinkEncoder.maximumSetsPerExercise else {
            throw SharedWorkoutLinkError.invalidSetCount
        }
        totalSetCount += draft.sets.count
        guard totalSetCount <= SharedWorkoutLinkEncoder.maximumTotalSets else {
            throw SharedWorkoutLinkError.tooManySets
        }
        guard draft.sets.allSatisfy({
            $0.isReadyForSave && (1 ... 10_000).contains($0.reps)
        }) else { throw SharedWorkoutLinkError.invalidWeight }
        return SharedWorkoutPlanExercise(
            catalogKey: exercise.catalogKey,
            name: exercise.name,
            sets: draft.sets.map {
                SharedWorkoutPlanSet(weight: $0.weight, repetitions: $0.reps)
            }
        )
    }
    return try SharedWorkoutLinkValidator.validate(
        SharedWorkoutPlan(exercises: sharedExercises)
    )
}

struct GarminDraftSyncKey: Hashable, Sendable {
    let accountStorageKey: String
    let deviceID: String
    let title: String
    let startedAt: String
    let note: String
    let exercises: [GarminPlanExercise]
}

struct GarminDraftSubmission: Equatable, Sendable {
    let key: GarminDraftSyncKey
    let plan: GarminWorkoutPlan
    let clientRequestID: UUID
}

func makeGarminDraftSyncKey(
    accountStorageKey: String,
    deviceID: String,
    title: String,
    workoutDate: Date,
    note: String,
    drafts: [WorkoutEditorExerciseDraft],
    exercises: [UUID: Exercise]
) throws -> GarminDraftSyncKey {
    var totalSetCount = 0
    for draft in drafts {
        guard draft.sets.count <= GarminNewPlanDraftLimits.maximumTotalSets - totalSetCount else {
            throw GarminCloudError.planSetLimitExceeded
        }
        totalSetCount += draft.sets.count
    }
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let planExercises = try drafts.map { draft -> GarminPlanExercise in
        guard let exercise = exercises[draft.exerciseID] else {
            throw GarminCloudError.invalidPlan
        }
        guard !draft.sets.isEmpty,
              draft.sets.allSatisfy({
                  $0.isReadyForSave &&
                      (1 ... GarminPlanValidator.maximumReps).contains($0.reps)
              }) else {
            throw GarminCloudError.invalidPlan
        }
        return GarminPlanExercise(
            name: exercise.name,
            sets: draft.sets.enumerated().map { index, set in
                GarminPlanSet(weight: set.weight, reps: set.reps, orderIndex: index)
            }
        )
    }
    return GarminDraftSyncKey(
        accountStorageKey: accountStorageKey,
        deviceID: deviceID,
        title: title,
        startedAt: formatter.string(from: workoutDate),
        note: note,
        exercises: planExercises
    )
}

func prepareGarminDraftSubmission(
    existing: GarminDraftSubmission?,
    key: GarminDraftSyncKey,
    now: Date = Date(),
    makeRequestID: () -> UUID = UUID.init
) throws -> GarminDraftSubmission {
    if let existing, existing.key == key {
        _ = try GarminPlanValidator.validate(existing.plan)
        return existing
    }
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let plan = GarminWorkoutPlan(
        source: "gymapp-ios",
        version: 1,
        title: key.title,
        createdAt: formatter.string(from: now),
        startedAt: key.startedAt,
        note: key.note,
        exercises: key.exercises
    )
    _ = try GarminPlanValidator.validate(plan)
    return GarminDraftSubmission(
        key: key,
        plan: plan,
        clientRequestID: makeRequestID()
    )
}

@MainActor
struct AddWorkoutView: View {
    @ObservedObject private var store: WorkoutStore
    @ObservedObject private var activeWorkoutStore: ActiveWorkoutStore
    @ObservedObject private var garminCloud: GarminCloudService
    private let garminPhone: GarminPhoneSyncService?
    private let appleWatch: WatchConnectivityService?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var moveExerciseFeedbackTrigger = 0
    @State private var exerciseReorder = GymReorderCoordinator(spacing: 14)
    @State private var date = Date()
    @State private var dateIsExplicit = false
    @State private var note = ""
    @State private var profile = TrainingProfile()
    @State private var showsWeeklyTargetEditor = false
    @State private var selectedEffort: SmartWorkoutEffort = .auto
    @State private var latestSmartPlan: SmartWorkoutPlan?
    @State private var smartGeneratedDraftIDs = Set<UUID>()
    @State private var smartPlanIsStale = false
    @State private var drafts: [WorkoutEditorExerciseDraft] = []
    @State private var garminDraftSubmission: GarminDraftSubmission?
    @State private var showingExercisePicker = false
    /// Id of the draft most recently appended to the end of the plan, so the
    /// editor can scroll the new card into view.
    @State private var lastInsertedDraftID: UUID?
    @State private var showingPreviousPicker = false
    @State private var replacementRequest: SmartReplacementRequest?
    @State private var statusMessage: String?
    @State private var statusIsError = false
    /// The last removed exercise, restorable for a few seconds; view-lifetime only.
    @State private var pendingExerciseRemoval: PendingExerciseRemoval?
    @State private var isSaving = false
    @State private var showingShareChooser = false
    @State private var sharingPlan: SharedWorkoutPlan?
    @State private var shareFriends: [SocialFriendSummary] = []
    @State private var shareFriendsAreLoading = false
    @State private var sharingFriendID: String?
    @State private var shareChooserMessage: String?
    @State private var shareChooserMessageIsError = false
    @State private var secondaryOptionsExpanded = false
    @State private var showingDiscardConfirmation = false
    @State private var showingClearPlanConfirmation = false
    /// Smart Coach card is a single row until opened; view-lifetime only.
    @State private var smartCoachExpanded = false
    /// Set after a failed start/save so invalid set values get an error border;
    /// each border disappears as soon as its value is valid again.
    @State private var highlightsInvalidSets = false
    @State private var invalidScrollTargetID: UUID?
    @State private var invalidScrollToken = 0
    @State private var showingVoiceWorkoutDraft = false
    @State private var voiceTranscriptionService: any VoiceTranscriptionService

    @State private var baselinePlanSnapshot: PlanEditorSnapshot

    private let isCloudAccount: Bool
    private let onStarted: (UUID) -> Void
    private let onSaved: (UUID) -> Void
    private let onClose: () -> Void
    private let onDiscard: () -> Void
    private let onDraftChange: (WorkoutPlanEditorDraftState) -> Void
    private let onLiveInviteSent: () -> Void
    private let reportStatus: (String, Bool) -> Void
    private let loadSocialDashboard: (() async throws -> SocialDashboard)?
    private let sendSocialWorkoutInvite: ((String, SharedWorkoutPlan) async throws -> Void)?
    private let sendLiveWorkoutInvite:
        ((String, SharedWorkoutPlan, LiveWorkoutDraftSendRequest?) async throws -> Bool)?
    private let refreshSocialWorkoutInbox: (() async throws -> Void)?
    private let rejectsInitialState: Bool
    private let liveInviteRecipient: SocialFriendSummary?

    init(
        appState: AppState,
        activeWorkoutStore: ActiveWorkoutStore,
        liveWorkoutCoordinator: LiveWorkoutCoordinator? = nil,
        initialDrafts: [WorkoutExerciseDraft] = [],
        launchSeed: WorkoutLaunchSeed? = nil,
        launchSeedConsumerID: UUID? = nil,
        launchSeedDrafts: [WorkoutEditorExerciseDraft]? = nil,
        repeatsLatestWorkout: Bool = false,
        restoredDraft: WorkoutPlanEditorDraftState? = nil,
        liveInviteRecipient: SocialFriendSummary? = nil,
        voiceTranscriptionService: (any VoiceTranscriptionService)? = nil,
        onStarted: @escaping (UUID) -> Void,
        onSaved: @escaping (UUID) -> Void,
        onClose: @escaping () -> Void = {},
        onDiscard: @escaping () -> Void = {},
        onDraftChange: @escaping (WorkoutPlanEditorDraftState) -> Void = { _ in },
        onLiveInviteSent: @escaping () -> Void = {}
    ) {
        self.init(
            store: appState.workoutStore,
            activeWorkoutStore: activeWorkoutStore,
            garminCloud: appState.garminCloud,
            garminPhone: appState.garminPhoneSync,
            appleWatch: appState.watchSync,
            isCloudAccount: appState.auth.session?.cloud != nil,
            initialDrafts: initialDrafts,
            launchSeed: launchSeed,
            launchSeedConsumerID: launchSeedConsumerID,
            launchSeedDrafts: launchSeedDrafts,
            repeatsLatestWorkout: repeatsLatestWorkout,
            restoredDraft: restoredDraft,
            liveInviteRecipient: liveInviteRecipient,
            voiceTranscriptionService: voiceTranscriptionService,
            onStarted: onStarted,
            onSaved: onSaved,
            onClose: onClose,
            onDiscard: onDiscard,
            onDraftChange: onDraftChange,
            onLiveInviteSent: onLiveInviteSent,
            onStatus: { [weak appState] message, isError in
                appState?.show(message: message, isError: isError)
            },
            loadSocialDashboard: { try await appState.refreshSocialDashboard() },
            sendSocialWorkoutInvite: { profileID, plan in
                try await appState.sendWorkoutInvite(to: profileID, plan: plan)
            },
            sendLiveWorkoutInvite: liveWorkoutCoordinator.map { coordinator in
                { profileID, plan, draftRequest in
                    try await coordinator.sendInvite(
                        to: profileID,
                        plan: plan,
                        draftRequest: draftRequest
                    )
                }
            },
            refreshSocialWorkoutInbox: {
                _ = try await appState.refreshSocialWorkoutInbox()
            }
        )
    }

    init(
        store: WorkoutStore,
        activeWorkoutStore: ActiveWorkoutStore,
        garminCloud: GarminCloudService,
        garminPhone: GarminPhoneSyncService? = nil,
        appleWatch: WatchConnectivityService? = nil,
        isCloudAccount: Bool,
        initialDrafts: [WorkoutExerciseDraft] = [],
        launchSeed: WorkoutLaunchSeed? = nil,
        launchSeedConsumerID: UUID? = nil,
        launchSeedDrafts: [WorkoutEditorExerciseDraft]? = nil,
        repeatsLatestWorkout: Bool = false,
        restoredDraft: WorkoutPlanEditorDraftState? = nil,
        liveInviteRecipient: SocialFriendSummary? = nil,
        voiceTranscriptionService: (any VoiceTranscriptionService)? = nil,
        onStarted: @escaping (UUID) -> Void,
        onSaved: @escaping (UUID) -> Void,
        onClose: @escaping () -> Void = {},
        onDiscard: @escaping () -> Void = {},
        onDraftChange: @escaping (WorkoutPlanEditorDraftState) -> Void = { _ in },
        onLiveInviteSent: @escaping () -> Void = {},
        onStatus: @escaping (String, Bool) -> Void = { _, _ in },
        loadSocialDashboard: (() async throws -> SocialDashboard)? = nil,
        sendSocialWorkoutInvite: ((String, SharedWorkoutPlan) async throws -> Void)? = nil,
        sendLiveWorkoutInvite:
            ((String, SharedWorkoutPlan, LiveWorkoutDraftSendRequest?) async throws -> Bool)? = nil,
        refreshSocialWorkoutInbox: (() async throws -> Void)? = nil
    ) {
        _store = ObservedObject(wrappedValue: store)
        _activeWorkoutStore = ObservedObject(wrappedValue: activeWorkoutStore)
        _garminCloud = ObservedObject(wrappedValue: garminCloud)
        self.garminPhone = garminPhone
        self.appleWatch = appleWatch
        let storedProfile = TrainingProfileStore().load(
            accountStorageKey: store.accountStorageKey
        )
        let requestedRestoredDraft = restoredDraft
        let restoredDraft = requestedRestoredDraft.flatMap { draft in
            draft.belongs(to: store.accountStorageKey) ? draft : nil
        }
        let requestedLaunchSeed = restoredDraft == nil ? launchSeed : nil
        let launchSeed: WorkoutLaunchSeed? = requestedLaunchSeed.flatMap { seed -> WorkoutLaunchSeed? in
            guard WorkoutLaunchSeedUseGate.accepts(
                seed,
                consumerID: launchSeedConsumerID
            ), let launchSeedDrafts,
               !launchSeedDrafts.isEmpty,
               launchSeedDrafts == makeWorkoutEditorDrafts(from: seed.plan) else {
                return nil
            }
            return seed
        }
        let profile = restoredDraft?.profile ?? launchSeed?.profile ?? storedProfile
        let seededDrafts = launchSeed.map { _ in launchSeedDrafts ?? [] }
        let initialDateIsExplicit = restoredDraft?.dateIsExplicit ?? false
        // A default date goes stale when a retained draft is reopened later, so only a
        // back-logged date the user chose on purpose survives a restore.
        let initialDate = initialDateIsExplicit ? (restoredDraft?.date ?? Date()) : Date()
        // Today's one-tap repeat could not start directly: open the editor with the same repeat the
        // "Repeat latest" button applies, so its validation shows what needs fixing. The baseline
        // stays empty, so the repeated plan counts as an unsaved edit like the button's result.
        let repeatedWorkout = restoredDraft == nil && launchSeed == nil && repeatsLatestWorkout
            ? store.latestWorkoutTemplate : nil
        let initialNote = restoredDraft?.note ?? repeatedWorkout?.note ?? ""
        let initialEffort = restoredDraft?.selectedEffort ?? launchSeed?.requestedEffort ?? .auto
        let initialEditorDrafts = restoredDraft?.drafts ?? seededDrafts
            ?? repeatedWorkout.map(RepeatLastWorkout.editorDrafts(from:))
            ?? initialDrafts.map {
            exercise in
                WorkoutEditorExerciseDraft(
                    exerciseID: exercise.exerciseID,
                    sets: exercise.sets.map {
                        WorkoutEditorSetDraft(weight: $0.weight, reps: $0.reps)
                    }
                )
        }
        _date = State(initialValue: initialDate)
        _dateIsExplicit = State(initialValue: initialDateIsExplicit)
        _note = State(initialValue: initialNote)
        _profile = State(initialValue: profile)
        _selectedEffort = State(initialValue: initialEffort)
        _latestSmartPlan = State(initialValue: restoredDraft?.latestSmartPlan ?? launchSeed?.plan)
        _drafts = State(initialValue: initialEditorDrafts)
        _garminDraftSubmission = State(initialValue: nil)
        _smartGeneratedDraftIDs = State(
            initialValue: restoredDraft?.smartGeneratedDraftIDs
                ?? Set((seededDrafts ?? []).map(\.id))
        )
        _smartPlanIsStale = State(initialValue: restoredDraft?.smartPlanIsStale ?? false)
        self.isCloudAccount = isCloudAccount
        self.onStarted = onStarted
        self.onSaved = onSaved
        self.onClose = onClose
        self.onDiscard = onDiscard
        self.onDraftChange = onDraftChange
        self.onLiveInviteSent = onLiveInviteSent
        self.reportStatus = onStatus
        self.loadSocialDashboard = loadSocialDashboard
        self.sendSocialWorkoutInvite = sendSocialWorkoutInvite
        self.sendLiveWorkoutInvite = sendLiveWorkoutInvite
        self.refreshSocialWorkoutInbox = refreshSocialWorkoutInbox
        self.liveInviteRecipient = liveInviteRecipient ?? restoredDraft?.liveInviteRecipient
        _voiceTranscriptionService = State(
            initialValue: voiceTranscriptionService ?? makeVoiceTranscriptionService()
        )
        rejectsInitialState = (requestedRestoredDraft != nil && restoredDraft == nil)
            || (restoredDraft == nil && requestedLaunchSeed != nil && launchSeed == nil)
        _baselinePlanSnapshot = State(
            initialValue: restoredDraft?.baselinePlanSnapshot ?? PlanEditorSnapshot(
                date: initialDate,
                note: repeatedWorkout == nil ? initialNote : "",
                effort: initialEffort,
                drafts: repeatedWorkout == nil ? initialEditorDrafts : []
            )
        )
    }

    var body: some View {
        GymBackground {
            ScrollViewReader { scrollProxy in
                ScrollView {
                    LazyVStack(spacing: 14) {
                        Color.clear
                            .frame(height: 0)
                            .id("workout-plan-editor-top")

                        if let statusMessage {
                            GymStatusBanner(message: statusMessage, isError: statusIsError)
                        }

                        if let liveInviteRecipient {
                            directLiveRecipientPanel(liveInviteRecipient)
                        }
                        smartCoachPanel
                        editorSection
                        primaryWorkoutAction
                        secondaryOptions
                    }
                    .padding(.horizontal, GymTheme.screenHorizontalInset)
                    .padding(.vertical, 12)
                    .padding(.bottom, 28)
                }
                .scrollDismissesKeyboard(.interactively)
                .gymKeyboardDoneToolbar()
                .gymExerciseReorderContainer(
                    exerciseReorder,
                    ids: visibleDraftIDs,
                    isEnabled: visibleDraftIDs.count >= 2 && !isSaving,
                    onMove: { id, from, to in
                        moveDraftByDrag(id, from: from, to: to, visibleIDs: visibleDraftIDs)
                    }
                )
                .onChange(of: lastInsertedDraftID) { _, newID in
                    guard let newID else { return }
                    DispatchQueue.main.async {
                        withAnimation(GymMotion.animation(GymMotion.quick, reduceMotion: reduceMotion)) {
                            scrollProxy.scrollTo(newID, anchor: .center)
                        }
                    }
                }
                .onChange(of: drafts) { _, newDrafts in
                    guard highlightsInvalidSets,
                          !newDrafts.contains(where: { $0.sets.contains { !$0.isReadyForSave || !$0.hasValidReps } })
                    else { return }
                    highlightsInvalidSets = false
                }
                .onChange(of: invalidScrollToken) { _, _ in
                    guard let target = invalidScrollTargetID else { return }
                    DispatchQueue.main.async {
                        withAnimation(GymMotion.animation(GymMotion.quick, reduceMotion: reduceMotion)) {
                            scrollProxy.scrollTo(target, anchor: .center)
                        }
                    }
                }
                .onChange(of: drafts.isEmpty) { _, isEmpty in
                    guard isEmpty else { return }
                    DispatchQueue.main.async {
                        withAnimation(GymMotion.animation(GymMotion.quick, reduceMotion: reduceMotion)) {
                            scrollProxy.scrollTo("workout-plan-editor-top", anchor: .top)
                        }
                    }
                }
#if DEBUG
                .task {
                    guard QAAuditSeed.scroll == "garmin" else { return }
                    try? await Task.sleep(for: .milliseconds(1_800))
                    scrollProxy.scrollTo("qa-garmin-panel", anchor: .center)
                }
#endif
            }
        }
        .allowsHitTesting(!isSaving)
        .navigationTitle(
            gymText(
                liveInviteRecipient == nil ? "Workout plan" : "Live workout",
                liveInviteRecipient == nil ? "План тренування" : "Спільне тренування",
                liveInviteRecipient == nil ? "План тренировки" : "Совместная тренировка",
                languageCode: gymCurrentLanguageCode()
            )
        )
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(
                    gymText(
                        "Close",
                        "Закрити",
                        "Закрыть",
                        languageCode: gymCurrentLanguageCode()
                    ),
                    action: onClose
                )
                .disabled(isSaving)
            }
        }
        .interactiveDismissDisabled(isSaving || hasUnsavedPlanChanges)
        .confirmationDialog(
            gymText(
                "Discard plan changes?",
                "Відкинути зміни плану?",
                "Отменить изменения плана?",
                languageCode: gymCurrentLanguageCode()
            ),
            isPresented: $showingDiscardConfirmation,
            titleVisibility: .visible
        ) {
            Button(
                gymText(
                    "Discard changes",
                    "Відкинути зміни",
                    "Отменить изменения",
                    languageCode: gymCurrentLanguageCode()
                ),
                role: .destructive,
                action: onDiscard
            )
            Button(
                gymText(
                    "Keep editing",
                    "Продовжити редагування",
                    "Продолжить редактирование",
                    languageCode: gymCurrentLanguageCode()
                ),
                role: .cancel
            ) {}
        } message: {
            Text(gymText(
                "Your edits will be lost.",
                "Зміни буде втрачено.",
                "Изменения будут потеряны.",
                languageCode: gymCurrentLanguageCode()
            ))
        }
        .confirmationDialog(
            gymText(
                "Clear workout plan?",
                "Очистити план тренування?",
                "Очистить план тренировки?",
                languageCode: gymCurrentLanguageCode()
            ),
            isPresented: $showingClearPlanConfirmation,
            titleVisibility: .visible
        ) {
            Button(
                gymText(
                    "Clear plan",
                    "Очистити план",
                    "Очистить план",
                    languageCode: gymCurrentLanguageCode()
                ),
                role: .destructive,
                action: clearPlan
            )
            Button(
                gymText(
                    "Keep plan",
                    "Залишити план",
                    "Оставить план",
                    languageCode: gymCurrentLanguageCode()
                ),
                role: .cancel
            ) {}
        } message: {
            Text(gymText(
                "All exercises and sets will be removed.",
                "Усі вправи й підходи буде видалено.",
                "Все упражнения и подходы будут удалены.",
                languageCode: gymCurrentLanguageCode()
            ))
        }
        .sheet(isPresented: $showingVoiceWorkoutDraft) {
            VoiceWorkoutDraftSheet(
                exercises: store.exercises,
                existingDrafts: drafts,
                transcriptionService: voiceTranscriptionService,
                languageCode: gymCurrentLanguageCode(),
                onApply: applyVoiceWorkoutDraft
            )
            .gymSheetPresentation()
        }
        .sheet(isPresented: $showingExercisePicker) {
            ExercisePickerSheet(
                exercises: store.exercises,
                selectedExerciseIDs: Set(drafts.map(\.exerciseID)),
                exerciseMediaOwnerKey: store.accountStorageKey,
                muscleMappings: store.muscleMappings,
                sessionCounts: exerciseSessionCounts,
                historySnapshot: {
                    let inPlan = Set(drafts.map(\.exerciseID))
                    return ExercisePickerHistorySnapshot(
                        latestSessionDates: ExercisePickerFrequent.latestSessionDates(
                            from: store.allExerciseHistory()
                        ),
                        recentExerciseIDs: GymRecentExercises.ids(
                            workouts: store.workouts,
                            pickerIDs: Set(store.exercises.map(\.id)).subtracting(inPlan)
                        )
                    )
                },
                onSelect: addExercise,
                onCreate: { try store.addExercise(name: $0) }
            )
            .gymSheetPresentation()
        }
        .sheet(isPresented: $showingPreviousPicker) {
            PreviousWorkoutPicker(
                workouts: WorkoutStore.pickableWorkoutTemplates(from: store.workouts),
                exerciseName: exerciseName,
                onSelect: applyPreviousWorkout
            )
            .gymSheetPresentation()
        }
        .sheet(item: $replacementRequest) { request in
            SmartExerciseAlternativesSheet(
                alternatives: request.alternatives,
                exerciseMediaOwnerKey: store.accountStorageKey,
                onSelect: { applyAlternative($0, request: request) }
            )
            .gymSheetPresentation()
        }
        .sheet(isPresented: $showingShareChooser) {
            workoutShareChooser
                .gymSheetPresentation()
        }
        .onChange(of: profile) { _, newProfile in
            smartPlanIsStale = smartPlanIsStale || !smartGeneratedDraftIDs.isEmpty
            TrainingProfileStore().save(newProfile, accountStorageKey: store.accountStorageKey)
        }
        .onChange(of: selectedEffort) { _, _ in
            smartPlanIsStale = smartPlanIsStale || !smartGeneratedDraftIDs.isEmpty
        }
        .onChange(of: currentEditorDraftState) { _, draft in
            onDraftChange(draft)
        }
        .gymSensoryFeedback(.selection, trigger: moveExerciseFeedbackTrigger)
        .onAppear {
            onDraftChange(currentEditorDraftState)
#if DEBUG
            presentUIAuditRouteIfRequested()
            // QA audit (`-qaScroll garmin`): expands "More options" so the watch delivery panels show.
            if QAAuditSeed.scroll == "garmin" || QAAuditSeed.scroll == "bottom" { secondaryOptionsExpanded = true }
#endif
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if pendingExerciseRemoval != nil {
                exerciseUndoBar
            }
        }
        // Keyed by the removal, so a new removal restarts the 5 s window and
        // leaving the editor cancels it (the pending undo is discarded with the view).
        .task(id: pendingExerciseRemoval?.id) {
            guard let removal = pendingExerciseRemoval else { return }
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled, pendingExerciseRemoval?.id == removal.id else { return }
            pendingExerciseRemoval = nil
        }
        .task {
            guard !rejectsInitialState else {
                onDiscard()
                return
            }
            try? await refreshSocialWorkoutInbox?()
        }
    }

    private func directLiveRecipientPanel(_ friend: SocialFriendSummary) -> some View {
        GymPanel(highlighted: true) {
            VStack(alignment: .leading, spacing: 8) {
                Label(friend.displayName, systemImage: "person.2.wave.2.fill")
                    .font(.headline)
                Text(gymText(
                    "Build the plan here. The primary action sends it only as a frozen live invitation; it does not save or start a solo workout.",
                    "Складіть план тут. Основна дія надішле його лише як зафіксоване запрошення на спільне тренування — без збереження чи запуску одиночного тренування.",
                    "Составьте план здесь. Основное действие отправит его только как зафиксированное приглашение на совместную тренировку — без сохранения или запуска одиночной тренировки.",
                    languageCode: gymCurrentLanguageCode()
                ))
                .font(.subheadline)
                .foregroundStyle(GymTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var sessionDetails: some View {
        GymPanel {
            VStack(alignment: .leading, spacing: 14) {
                GymSectionTitle(
                    title: "Date and notes"
                )

                DatePicker(
                    "Workout date",
                    selection: Binding(
                        get: { date },
                        set: { picked in
                            date = picked
                            dateIsExplicit = isBackLoggedWorkoutDate(picked)
                        }
                    ),
                    in: ...Date(),
                    displayedComponents: [.date, .hourAndMinute]
                )
                    .datePickerStyle(.compact)
                    .accessibilityValue(
                        gymFormattedDate(date, date: .long, time: .shortened)
                    )

                Text(gymFormattedWeekday(date))
                    .font(.caption)
                    .foregroundStyle(GymTheme.textSecondary)
                    .accessibilityHidden(true)

                TextField("Notes (optional)", text: $note, axis: .vertical)
                    .lineLimit(2 ... 6)
                    .gymTextFieldChrome()
                    .accessibilityHint("Add context such as energy, technique, or the training plan")
            }
        }
    }

    private var templatePanel: some View {
        GymPanel(highlighted: true) {
            VStack(alignment: .leading, spacing: 13) {
                GymSectionTitle(
                    title: "Choose a training day"
                )

                ScrollView(.horizontal) {
                    HStack(spacing: 9) {
                        ForEach(WorkoutTemplatePreset.allCases) { preset in
                            Button {
                                applyTemplate(preset)
                            } label: {
                                Label(preset.title, systemImage: preset.systemImage)
                                    .font(.subheadline.weight(.semibold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 10)
                                    .background(GymTheme.primary.opacity(0.1), in: Capsule())
                            }
                            .accessibilityHint(
                                gymText(
                                    "Replaces the current editor with a \(preset.title) template",
                                    "Замінює вміст редактора шаблоном «\(preset.title)»",
                                    "Заменяет содержимое редактора шаблоном «\(preset.title)»",
                                    languageCode: gymCurrentLanguageCode()
                                )
                            )
                        }
                    }
                }
                .scrollIndicators(.hidden)

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) { previousActions }
                    VStack(spacing: 10) { previousActions }
                }
            }
        }
    }

    @ViewBuilder
    private var previousActions: some View {
        Button {
            guard let latest = store.latestWorkoutTemplate else {
                show("No previous workout is available yet.", error: true)
                return
            }
            applyPreviousWorkout(latest)
        } label: {
            Label("Repeat latest", systemImage: "repeat")
        }
        .buttonStyle(GymSecondaryButtonStyle())
        .disabled(store.latestWorkoutTemplate == nil)

        Button {
            showingPreviousPicker = true
        } label: {
            Label("Copy previous", systemImage: "doc.on.doc")
        }
        .buttonStyle(GymSecondaryButtonStyle())
        .disabled(store.workouts.isEmpty)
    }

    private var smartCoachPanel: some View {
        GymPanel(highlighted: true) {
            VStack(alignment: .leading, spacing: 12) {
                smartCoachHeader

                if smartCoachExpanded {
                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: 8),
                        GridItem(.flexible(), spacing: 8)
                    ],
                    spacing: 8
                ) {
                    ForEach(SmartWorkoutEffort.allCases) { effort in
                        Button {
                            selectedEffort = effort
                        } label: {
                            Text(effort.displayName)
                                .font(.subheadline.weight(.semibold))
                                .multilineTextAlignment(.center)
                                .lineLimit(2)
                                .minimumScaleFactor(0.82)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .padding(.horizontal, 8)
                                // Tinted selection, never a solid accent fill: neutral tile while idle.
                                .foregroundStyle(
                                    selectedEffort == effort ? GymTheme.primary : GymTheme.textPrimary
                                )
                                .background(
                                    selectedEffort == effort
                                        ? GymTheme.primary.opacity(0.16)
                                        : GymTheme.surfaceVariant,
                                    in: Capsule()
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selectedEffort == effort ? .isSelected : [])
                    }
                }

                if let latestSmartPlan {
                    VStack(alignment: .leading, spacing: 5) {
                        if smartPlanIsStale {
                            Label(
                                gymText(
                                    "Profile or effort changed. Regenerate before starting for updated targets.",
                                    "Профіль або зусилля змінено. Перегенеруйте план перед стартом.",
                                    "Профиль или нагрузка изменены. Пересоздайте план перед стартом.",
                                    languageCode: gymCurrentLanguageCode()
                                ),
                                systemImage: "exclamationmark.arrow.triangle.2.circlepath"
                            )
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(GymTheme.tertiary)
                        }
                        Label {
                            Text(
                                gymText(
                                    "\(latestSmartPlan.focus.displayName) · RIR \(latestSmartPlan.rirSummary)",
                                    "\(latestSmartPlan.focus.displayName) · RIR \(latestSmartPlan.rirSummary)",
                                    "\(latestSmartPlan.focus.displayName) · RIR \(latestSmartPlan.rirSummary)",
                                    languageCode: gymCurrentLanguageCode()
                                )
                            )
                        } icon: {
                            Image(systemName: "target")
                                .foregroundStyle(GymTheme.textSecondary)
                        }
                        .font(.subheadline.weight(.semibold))
                        if latestSmartPlan.requestedEffort != latestSmartPlan.appliedEffort {
                            Text(
                                gymText(
                                    "You chose \"\(latestSmartPlan.requestedEffort.displayName)\" → coach set \"\(latestSmartPlan.appliedEffort.displayName)\"",
                                    "Обрано «\(latestSmartPlan.requestedEffort.displayName)» → тренер поставив «\(latestSmartPlan.appliedEffort.displayName)»",
                                    "Выбрано «\(latestSmartPlan.requestedEffort.displayName)» → тренер поставил «\(latestSmartPlan.appliedEffort.displayName)»",
                                    languageCode: gymCurrentLanguageCode()
                                )
                            )
                            .font(.caption)
                            .foregroundStyle(GymTheme.textSecondary)
                        }
                        if let adjustment = latestSmartPlan.effortAdjustment {
                            Text(adjustment.displayText)
                                .font(.caption)
                                .foregroundStyle(GymTheme.textSecondary)
                        }
                    }
                    .padding(10)
                    .background(GymTheme.surfaceVariant.opacity(0.55), in: RoundedRectangle(cornerRadius: 14))
                }
                Button(action: applySmartCoach) {
                    Label(
                        smartPlanIsStale
                            ? gymText(
                                "Regenerate smart plan",
                                "Оновити розумний план",
                                "Обновить умный план",
                                languageCode: gymCurrentLanguageCode()
                            )
                            : gymText(
                                "Build smart workout",
                                "Створити розумне тренування",
                                "Создать умную тренировку",
                                languageCode: gymCurrentLanguageCode()
                            ),
                        systemImage: smartPlanIsStale ? "arrow.triangle.2.circlepath" : "sparkles"
                    )
                }
                .buttonStyle(GymPrimaryButtonStyle())
                .disabled(store.exercises.isEmpty)
                .accessibilityHint(
                    smartPlanIsStale
                        ? gymText(
                            "Updates generated rows while preserving rows you edited manually",
                            "Оновлює згенеровані рядки, зберігаючи внесені вручну зміни",
                            "Обновляет созданные строки, сохраняя внесённые вручную изменения",
                            languageCode: gymCurrentLanguageCode()
                        )
                        : gymText(
                            "Builds recommended exercises and sets",
                            "Створює рекомендовані вправи й підходи",
                            "Создаёт рекомендованные упражнения и подходы",
                            languageCode: gymCurrentLanguageCode()
                        )
                )
                }
            }
        }
        .sheet(isPresented: $showsWeeklyTargetEditor) {
            TrainingSettingsSheet(profile: $profile)
        }
    }

    /// One collapsed row: "Smart Coach" + the training-goal summary, an "edit"
    /// link for the settings sheet and a chevron that expands the effort chips and
    /// the build button.
    private var smartCoachHeader: some View {
        let languageCode = gymCurrentLanguageCode()
        let toggle = {
            withAnimation(GymMotion.animation(GymMotion.quick, reduceMotion: reduceMotion)) { smartCoachExpanded.toggle() }
        }
        let titleButton = Button(action: toggle) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Smart Coach")
                    .font(.headline)
                    .foregroundStyle(GymTheme.textPrimary)
                Text(TrainingSettingsSummaryRow(profile: profile, languageCode: languageCode, action: {}).summaryText)
                    .font(.subheadline)
                    .foregroundStyle(GymTheme.textSecondary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 4 : 2)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Smart Coach")
        .accessibilityValue(smartCoachExpanded
            ? gymText("Expanded", "Розгорнуто", "Развёрнуто", languageCode: languageCode)
            : gymText("Collapsed", "Згорнуто", "Свёрнуто", languageCode: languageCode))
        .accessibilityHint(gymText(
            "Shows or hides effort choices and the workout builder",
            "Показує або ховає вибір навантаження та створення тренування",
            "Показывает или скрывает выбор нагрузки и создание тренировки",
            languageCode: languageCode
        ))

        let editButton = Button {
            showsWeeklyTargetEditor = true
        } label: {
            Text(gymText("edit", "змінити", "изменить", languageCode: languageCode))
                .font(.subheadline)
                .foregroundStyle(GymTheme.primary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .frame(minWidth: 44, minHeight: 44)
        }
        .buttonStyle(.plain)

        let chevronButton = Button(action: toggle) {
            Image(systemName: smartCoachExpanded ? "chevron.up" : "chevron.down")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(GymTheme.textSecondary)
                .frame(width: 32, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHidden(true)

        // At accessibility sizes the edit link moves under the title row so the
        // title and summary keep the full width.
        return Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 6) {
                        titleButton
                        chevronButton
                    }
                    editButton
                }
            } else {
                HStack(spacing: 6) {
                    titleButton
                    editButton
                    chevronButton
                }
            }
        }
    }

    @ViewBuilder
    private var editorSection: some View {
        HStack(spacing: 10) {
            GymSectionTitle(
                title: "Exercises"
            )
            .layoutPriority(1)
            Spacer(minLength: 4)
            HStack(spacing: 8) {
                Button {
                    showingVoiceWorkoutDraft = true
                } label: {
                    Image(systemName: "mic.fill")
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(GymTheme.primary)
                        .frame(width: 44, height: 44)
                        .background(GymTheme.surfaceVariant, in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(gymText(
                    "Create workout plan by voice",
                    "Створити план тренування голосом",
                    "Создать план тренировки голосом",
                    languageCode: gymCurrentLanguageCode()
                ))
                .accessibilityHint(gymText(
                    "Dictates exercises, sets, repetitions, and weight locally",
                    "Диктує вправи, підходи, повторення і вагу локально",
                    "Диктует упражнения, подходы, повторы и вес локально",
                    languageCode: gymCurrentLanguageCode()
                ))
                if !drafts.isEmpty {
                    Button {
                        showingExercisePicker = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(GymTheme.primary)
                            .frame(width: 44, height: 44)
                            .background(GymTheme.surface, in: Circle())
                            .overlay { Circle().strokeBorder(GymTheme.primary.opacity(0.4), lineWidth: 1) }
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(gymText(
                        "Add exercise",
                        "Додати вправу",
                        "Добавить упражнение",
                        languageCode: gymCurrentLanguageCode()
                    ))

                    Menu {
                        Button(role: .destructive) {
                            showingClearPlanConfirmation = true
                        } label: {
                            Label(
                                gymText(
                                    "Clear plan",
                                    "Очистити план",
                                    "Очистить план",
                                    languageCode: gymCurrentLanguageCode()
                                ),
                                systemImage: "trash"
                            )
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.headline.weight(.semibold))
                            .foregroundStyle(GymTheme.primary)
                            .frame(width: 44, height: 44)
                            .background(GymTheme.surfaceVariant, in: Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(gymText(
                        "More options",
                        "Більше опцій",
                        "Ещё действия",
                        languageCode: gymCurrentLanguageCode()
                    ))
                }
            }
        }
        .padding(.horizontal, 4)
        .id("workout-plan-exercises-header")

        if drafts.isEmpty {
            Button {
                showingExercisePicker = true
            } label: {
                Label(
                    gymText(
                        "Add exercise",
                        "Додати вправу",
                        "Добавить упражнение",
                        languageCode: gymCurrentLanguageCode()
                    ),
                    systemImage: "plus"
                )
            }
            .buttonStyle(GymSecondaryButtonStyle())
        } else {
            let visibleDraftIDs = self.visibleDraftIDs
            let canDragReorder = visibleDraftIDs.count >= 2 && !isSaving
            ForEach(drafts) { item in
                if let exercise = store.exercise(id: item.exerciseID) {
                    let visibleIndex = visibleDraftIDs.firstIndex(of: item.id) ?? 0
                    WorkoutDraftExerciseCard(
                        draft: binding(for: item.id),
                        exerciseID: exercise.id,
                        exerciseMediaOwnerKey: store.accountStorageKey,
                        rawExerciseName: exercise.name,
                        exerciseCatalogKey: exercise.catalogKey,
                        lastWeight: store.lastWeight(exerciseID: exercise.id),
                        allowedWeights: exercise.machineLoadProfile?.allowedWeightsKg ?? [],
                        onShowSimilar: { showAlternatives(for: item.id) },
                        onDeleteExercise: {
                            if let index = drafts.firstIndex(where: { $0.id == item.id }) {
                                pendingExerciseRemoval = PendingExerciseRemoval(draft: drafts[index], index: index)
                            }
                            smartGeneratedDraftIDs.remove(item.id)
                            latestSmartPlan = nil
                            drafts.removeAll { $0.id == item.id }
                        },
                        onMoveUp: visibleIndex > 0
                            ? { moveDraft(item.id, toward: visibleDraftIDs[visibleIndex - 1]) } : nil,
                        onMoveDown: visibleIndex < visibleDraftIDs.count - 1
                            ? { moveDraft(item.id, toward: visibleDraftIDs[visibleIndex + 1]) } : nil,
                        reorderHandle: canDragReorder
                            ? GymReorderHandleSource(coordinator: exerciseReorder, id: item.id) : nil,
                        highlightsInvalid: highlightsInvalidSets,
                        onLimitReached: { show($0, error: true) }
                    )
                    .gymReorderable(exerciseReorder, id: item.id)
                    .id(item.id)
                }
            }

            // Same add flow as the header "+": a dashed footer after the list.
            GymDashedAddButton(
                title: gymText(
                    "+ Add exercise",
                    "+ Додати вправу",
                    "+ Добавить упражнение",
                    languageCode: gymCurrentLanguageCode()
                ),
                accessibilityLabelText: gymText(
                    "Add exercise",
                    "Додати вправу",
                    "Добавить упражнение",
                    languageCode: gymCurrentLanguageCode()
                ),
                action: { showingExercisePicker = true }
            )
        }
    }

    private func applyVoiceWorkoutDraft(_ voiceDrafts: [WorkoutEditorExerciseDraft], _ mode: VoiceWorkoutApplyMode) {
        switch mode {
        case .add:
            let merge = WorkoutEditorMerge.adding(voiceDrafts, to: drafts)
            drafts = merge.drafts
            if merge.hitExerciseCap {
                show(WorkoutEditorLimits.exerciseLimitMessage(), error: true)
            }
        case .replace:
            replaceDrafts(voiceDrafts)
        }
        latestSmartPlan = nil
        smartGeneratedDraftIDs.removeAll()
    }

    private var garminPanel: some View {
        Group {
            if let garminPhone {
                GarminPlanDeliveryPanel(phone: garminPhone, cloud: garminCloud,
                    isCloudAccount: isCloudAccount, isEmpty: drafts.isEmpty,
                    sendPhone: syncPlanToPhoneWatch, sendCloud: syncPlanToGarmin)
            } else {
                garminCloudPanel
            }
            if let appleWatch {
                // The helper sentence shows once: under the Garmin panel while it has a watch to send to,
                // otherwise under the Apple Watch panel.
                if let garminPhone {
                    GarminPhoneDeviceGate(phone: garminPhone) { hasPhoneWatch in
                        AppleWatchPlanPanel(watch: appleWatch, isEmpty: drafts.isEmpty,
                            showsHelper: !(hasPhoneWatch || (isCloudAccount && garminCloud.selectedDevice != nil)),
                            send: sendPlanToAppleWatch)
                    }
                } else {
                    AppleWatchPlanPanel(watch: appleWatch, isEmpty: drafts.isEmpty,
                        showsHelper: garminCloud.selectedDevice == nil, send: sendPlanToAppleWatch)
                }
            }
        }
    }

    private var garminCloudPanel: some View {
        GymPanel {
            VStack(alignment: .leading, spacing: 10) {
                Button(action: syncPlanToGarmin) {
                    Label(
                        gymText(
                            "Sync plan to Garmin",
                            "Синхронізувати план із Garmin",
                            "Синхронизировать план с Garmin",
                            languageCode: gymCurrentLanguageCode()
                        ),
                        systemImage: "applewatch.radiowaves.left.and.right"
                    )
                }
                .buttonStyle(GymSecondaryButtonStyle())
                .disabled(
                    drafts.isEmpty || garminCloud.isWorking || garminCloud.selectedDevice == nil
                )
                Text(
                    garminCloud.selectedDevice == nil
                        ? gymText(
                            "Connect a Garmin watch in Profile → Watches before syncing a plan.",
                            "Підключіть годинник Garmin у Профілі → Годинники перед синхронізацією плану.",
                            "Подключите часы Garmin в Профиле → Часы перед синхронизацией плана.",
                            languageCode: gymCurrentLanguageCode()
                        )
                        : GarminPlanDeliveryPanel.planHelper(languageCode: gymCurrentLanguageCode())
                )
                    .font(.caption)
                    .foregroundStyle(GymTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if garminCloud.isWorking {
                    ProgressView(gymText(
                        "Syncing plan…",
                        "Синхронізація плану…",
                        "Синхронизация плана…",
                        languageCode: gymCurrentLanguageCode()
                    ))
                }
            }
        }
    }

    @ViewBuilder
    private var primaryWorkoutAction: some View {
        if let liveInviteRecipient {
            Button(action: sendDirectLiveInvite) {
                if isSaving {
                    HStack(spacing: 10) {
                        ProgressView().tint(.white)
                        Text(gymText(
                            "Sending invitation…",
                            "Надсилаємо запрошення…",
                            "Отправляем приглашение…",
                            languageCode: gymCurrentLanguageCode()
                        ))
                    }
                } else {
                    Label(
                        gymText(
                            "Invite \(liveInviteRecipient.displayName) live",
                            "Запросити \(liveInviteRecipient.displayName) наживо",
                            "Пригласить \(liveInviteRecipient.displayName) в live",
                            languageCode: gymCurrentLanguageCode()
                        ),
                        systemImage: "person.2.wave.2.fill"
                    )
                }
            }
            .buttonStyle(GymPrimaryButtonStyle())
            .disabled(isSaving || drafts.isEmpty || activeWorkoutStore.draft != nil)
            .accessibilityHint(gymText(
                "Freezes this plan and sends a live invitation without saving or starting a solo workout",
                "Фіксує цей план і надсилає запрошення на спільне тренування без збереження чи запуску одиночного тренування",
                "Фиксирует этот план и отправляет приглашение на совместную тренировку без сохранения или запуска одиночной тренировки",
                languageCode: gymCurrentLanguageCode()
            ))
        } else {
            Button(action: startWorkout) {
                Label(
                    gymText(
                        "Start workout",
                        "Почати тренування",
                        "Начать тренировку",
                        languageCode: gymCurrentLanguageCode()
                    ),
                    systemImage: "play.circle.fill"
                )
            }
            .buttonStyle(GymPrimaryButtonStyle())
            .disabled(isSaving || drafts.isEmpty || activeWorkoutStore.draft != nil)
            .accessibilityHint(
                gymText(
                    "Saves this plan locally so sets can be recorded one by one",
                    "Зберігає цей план локально, щоб записувати підходи по одному",
                    "Сохраняет этот план локально, чтобы записывать подходы по одному",
                    languageCode: gymCurrentLanguageCode()
                )
            )
            if drafts.isEmpty {
                Text(
                    gymText(
                        "Add an exercise to start",
                        "Додайте вправу, щоб почати",
                        "Добавьте упражнение, чтобы начать",
                        languageCode: gymCurrentLanguageCode()
                    )
                )
                .font(.footnote)
                .foregroundStyle(GymTheme.textSecondary)
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
            }
        }
    }

    private var secondaryOptions: some View {
        GymPanel {
            DisclosureGroup(isExpanded: $secondaryOptionsExpanded) {
                LazyVStack(spacing: 12) {
                    sessionDetails
                    templatePanel

                    if isCloudAccount || garminPhone != nil, liveInviteRecipient == nil {
                        garminPanel
#if DEBUG
                            .id("qa-garmin-panel")
#endif
                    }

                    if liveInviteRecipient == nil {
                        shareDraftButton

                        Button(action: saveCompletedWorkout) {
                            if isSaving {
                                HStack(spacing: 10) {
                                    ProgressView().tint(.white)
                                    Text("Saving…")
                                }
                            } else {
                                Label("Save as completed workout", systemImage: "checkmark.circle.fill")
                            }
                        }
                        .buttonStyle(GymSecondaryButtonStyle())
                        .disabled(isSaving || drafts.isEmpty)
                        .accessibilityHint("Adds every planned row to history and summaries as completed")
                    }

                    Button(role: .destructive) {
                        showingDiscardConfirmation = true
                    } label: {
                        Label(
                            gymText(
                                "Discard draft",
                                "Відкинути чернетку",
                                "Удалить черновик",
                                languageCode: gymCurrentLanguageCode()
                            ),
                            systemImage: "trash"
                        )
                    }
                    .buttonStyle(GymSecondaryButtonStyle())
                    .disabled(isSaving)
                }
                .padding(.top, 12)
            } label: {
                Label(
                    gymText(
                        "More options",
                        "Додаткові параметри",
                        "Дополнительные параметры",
                        languageCode: gymCurrentLanguageCode()
                    ),
                    systemImage: "slider.horizontal.3"
                )
                .font(.headline)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : nil)
                .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 0.6 : 1)
            }
        }
    }

    @ViewBuilder
    private var shareDraftButton: some View {
        let languageCode = gymCurrentLanguageCode()
        Button(action: openWorkoutShareChooser) {
            Label(
                GarminWorkoutDetailCopy.shareWorkout(languageCode: languageCode),
                systemImage: "square.and.arrow.up"
            )
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(GymSecondaryButtonStyle())
        .disabled(isSaving || drafts.isEmpty)
        .accessibilityHint(
            t(
                "Choose a link, a separate copy, or a live workout with a friend",
                "Оберіть посилання, окрему копію або спільне тренування з другом",
                "Выберите ссылку, отдельную копию или совместную тренировку с другом"
            )
        )

        Text(GarminWorkoutDetailCopy.sharePrivacy(languageCode: languageCode))
            .font(.caption)
            .foregroundStyle(GymTheme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var workoutShareChooser: some View {
        NavigationStack {
            GymBackground {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        GymHeroPanel {
                            VStack(alignment: .leading, spacing: 8) {
                                Image(systemName: "person.2.wave.2.fill")
                                    .font(.title2.bold())
                                    .accessibilityHidden(true)
                                Text(
                                    t(
                                        "Send a link, a copy, or a live invite.",
                                        "Надішліть посилання, копію або запрошення наживо.",
                                        "Отправьте ссылку, копию или приглашение вживую."
                                    )
                                )
                                .font(.subheadline)
                                .foregroundStyle(GymTheme.onHeroSecondary)
                            }
                        }

                        if let shareChooserMessage {
                            GymStatusBanner(
                                message: shareChooserMessage,
                                isError: shareChooserMessageIsError
                            )
                        }

                        GymPanel(highlighted: true) {
                            VStack(alignment: .leading, spacing: 10) {
                                GymSectionTitle(
                                    title: t("Use another app", "Надіслати через інший застосунок", "Отправить через другое приложение"),
                                    supporting: t(
                                        "Works without adding a friend.",
                                        "Працює без додавання в друзі.",
                                        "Работает без добавления в друзья."
                                    )
                                )
                                if let shareURL = sharingPlanURL {
                                    ShareLink(
                                        item: shareURL,
                                        subject: Text(gymLocalized("GymApp workout")),
                                        message: Text(
                                            GarminWorkoutDetailCopy.shareMessage(
                                                languageCode: gymCurrentLanguageCode()
                                            )
                                        )
                                    ) {
                                        Label(
                                            t("Share link", "Поділитися посиланням", "Поделиться ссылкой"),
                                            systemImage: "link"
                                        )
                                        .frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(GymSecondaryButtonStyle())
                                }
                            }
                        }

                        GymPanel {
                            VStack(alignment: .leading, spacing: 10) {
                                GymSectionTitle(
                                    title: t("Copy or live", "Копія або наживо", "Копия или вживую"),
                                    supporting: t(
                                        "A copy is independent. Live shares one plan and set progress.",
                                        "Копія незалежна. Наживо — спільний план і прогрес підходів.",
                                        "Копия независима. Вживую — общий план и прогресс подходов."
                                    )
                                )

                                if !isCloudAccount || loadSocialDashboard == nil || sendSocialWorkoutInvite == nil {
                                    Text(
                                        t(
                                            "Sign in to a cloud account to send workouts directly to friends.",
                                            "Увійдіть в хмарний акаунт, щоб надсилати тренування друзям напряму.",
                                            "Войдите в облачный аккаунт, чтобы отправлять тренировки друзьям напрямую."
                                        )
                                    )
                                    .font(.subheadline)
                                    .foregroundStyle(GymTheme.textSecondary)
                                } else if shareFriendsAreLoading {
                                    HStack(spacing: 10) {
                                        ProgressView()
                                        Text(t("Loading friends…", "Завантажуємо друзів…", "Загружаем друзей…"))
                                    }
                                } else if shareFriends.isEmpty {
                                    Text(
                                        t(
                                            "No accepted friends yet. Add a friend from Profile, or use the link above.",
                                            "Ще немає прийнятих друзів. Додайте друга у Профілі або скористайтеся посиланням вище.",
                                            "Принятых друзей пока нет. Добавьте друга в Профиле или используйте ссылку выше."
                                        )
                                    )
                                    .font(.subheadline)
                                    .foregroundStyle(GymTheme.textSecondary)
                                } else {
                                    ForEach(shareFriends) { friend in
                                        VStack(alignment: .leading, spacing: 8) {
                                            HStack(spacing: 10) {
                                                Image(systemName: "person.crop.circle.fill")
                                                Text(friend.displayName)
                                                    .lineLimit(1)
                                                Spacer()
                                                if sharingFriendID == friend.profileID {
                                                    ProgressView()
                                                }
                                            }
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            HStack(spacing: 8) {
                                                Button {
                                                    Task { await sendWorkoutInvite(to: friend, live: false) }
                                                } label: {
                                                    Label(
                                                        t("Send copy", "Надіслати копію", "Отправить копию"),
                                                        systemImage: "doc.on.doc"
                                                    )
                                                }
                                                .buttonStyle(.bordered)

                                                Button {
                                                    Task { await sendWorkoutInvite(to: friend, live: true) }
                                                } label: {
                                                    Label(
                                                        t("Invite live", "Запросити наживо", "Пригласить вживую"),
                                                        systemImage: "wave.3.right.circle.fill"
                                                    )
                                                }
                                                .gymProminentButtonStyle()
                                                .disabled(sendLiveWorkoutInvite == nil)
                                            }
                                        }
                                        .padding(10)
                                        .background(GymTheme.surfaceVariant.opacity(0.55), in: RoundedRectangle(cornerRadius: 14))
                                        .disabled(sharingFriendID != nil)
                                    }
                                }

                                if isCloudAccount, !shareFriendsAreLoading {
                                    Button {
                                        Task { await loadShareFriends(force: true) }
                                    } label: {
                                        Label(
                                            t("Refresh friends", "Оновити друзів", "Обновить друзей"),
                                            systemImage: "arrow.clockwise"
                                        )
                                    }
                                    .buttonStyle(.bordered)
                                    .disabled(sharingFriendID != nil)
                                }
                            }
                        }

                        Text(
                            t(
                                "Only the plan is sent before acceptance. In live mode, completed set values and live progress are visible only to the two participants. Notes, Health data and account secrets stay private.",
                                "До прийняття надсилається лише план. У режимі спільного тренування значення виконаних підходів і прогрес бачать лише двоє учасників. Нотатки, дані Health і секрети акаунта залишаються приватними.",
                                "До принятия отправляется только план. В режиме совместной тренировки значения выполненных подходов и прогресс видят только двое участников. Заметки, данные Health и секреты аккаунта остаются приватными."
                            )
                        )
                        .font(.caption)
                        .foregroundStyle(GymTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, GymTheme.screenHorizontalInset)
                    .padding(.vertical, 12)
                    .padding(.bottom, 24)
                }
            }
            .navigationTitle(t("Share workout", "Поділитися тренуванням", "Поделиться тренировкой"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(t("Done", "Готово", "Готово")) {
                        showingShareChooser = false
                    }
                }
            }
        }
    }

    private var sharingPlanURL: URL? {
        guard let sharingPlan else { return nil }
        return try? SharedWorkoutLinkEncoder.makeURL(plan: sharingPlan)
    }

    private var sharedWorkoutExercisesByID: [UUID: Exercise] {
        var exercisesByID: [UUID: Exercise] = [:]
        for exercise in store.exercises {
            exercisesByID[exercise.id] = exercise
        }
        return exercisesByID
    }

    private func showDraftShareError() {
        do {
            _ = try makeSharedWorkoutDraftURL(
                drafts: drafts,
                exercises: sharedWorkoutExercisesByID
            )
        } catch SharedWorkoutLinkError.missingExercise {
            show(gymLocalized("One selected exercise no longer exists."), error: true)
        } catch SharedWorkoutLinkError.invalidWeight {
            show(
                gymText(
                    "Choose a working weight before sharing.",
                    "Оберіть робочу вагу перед поширенням.",
                    "Выберите рабочий вес перед отправкой.",
                    languageCode: gymCurrentLanguageCode()
                ),
                error: true
            )
        } catch SharedWorkoutLinkError.invalidRepetitions {
            show(gymLocalized("Repetitions must be at least one."), error: true)
        } catch {
            show(
                gymText(
                    "This plan cannot be shared. Use no more than 20 exercises, 12 sets per exercise, and 120 sets total.",
                    "Цим планом не можна поділитися. Використайте не більше 20 вправ, 12 підходів на вправу та 120 підходів загалом.",
                    "Этим планом нельзя поделиться. Используйте не больше 20 упражнений, 12 подходов на упражнение и 120 подходов всего.",
                    languageCode: gymCurrentLanguageCode()
                ),
                error: true
            )
        }
    }

    private func openWorkoutShareChooser() {
        do {
            sharingPlan = try makeSharedWorkoutDraftPlan(
                drafts: drafts,
                exercises: sharedWorkoutExercisesByID
            )
            shareChooserMessage = nil
            shareChooserMessageIsError = false
            showingShareChooser = true
            Task { await loadShareFriends(force: false) }
        } catch {
            showDraftShareError()
        }
    }

    private func loadShareFriends(force: Bool) async {
        guard isCloudAccount, let loadSocialDashboard else {
            shareFriends = []
            return
        }
        guard !shareFriendsAreLoading, force || shareFriends.isEmpty else { return }
        shareFriendsAreLoading = true
        if force {
            shareChooserMessage = nil
            shareChooserMessageIsError = false
        }
        defer { shareFriendsAreLoading = false }
        do {
            let dashboard = try await loadSocialDashboard()
            shareFriends = dashboard.friends.sorted {
                $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending
            }
        } catch {
            shareFriends = []
            shareChooserMessage = t(
                "Friends could not be loaded safely. You can still share a link.",
                "Не вдалося безпечно завантажити друзів. Посиланням усе ще можна поділитися.",
                "Не удалось безопасно загрузить друзей. Ссылкой всё ещё можно поделиться."
            )
            shareChooserMessageIsError = true
        }
    }

    private func sendWorkoutInvite(to friend: SocialFriendSummary, live: Bool) async {
        guard sharingFriendID == nil,
              let plan = sharingPlan else { return }
        if live && sendLiveWorkoutInvite == nil { return }
        if !live && sendSocialWorkoutInvite == nil { return }
        sharingFriendID = friend.profileID
        shareChooserMessage = nil
        shareChooserMessageIsError = false
        defer { sharingFriendID = nil }
        do {
            let confirmedLiveRoom: Bool?
            if live {
                confirmedLiveRoom = try await sendLiveWorkoutInvite?(friend.profileID, plan, nil)
            } else {
                try await sendSocialWorkoutInvite?(friend.profileID, plan)
                confirmedLiveRoom = nil
            }
            if confirmedLiveRoom == true {
                shareChooserMessage = t(
                    "Live invitation sent. The plan is frozen; your friend joins the lobby before you start.",
                    "Запрошення на спільне тренування надіслано. План зафіксовано; друг приєднається до лобі до старту.",
                    "Приглашение на совместную тренировку отправлено. План зафиксирован; друг присоединится к лобби до старта."
                )
            } else if live {
                shareChooserMessage = t(
                    "Invitation submitted or unavailable. The current draft was kept.",
                    "Запрошення надіслано або недоступне. Поточну чернетку збережено.",
                    "Приглашение отправлено или недоступно. Текущий черновик сохранён."
                )
            } else {
                shareChooserMessage = t(
                    "Copy invitation submitted. If this friend is available, it will appear in their workout inbox.",
                    "Запрошення з копією надіслано. Якщо друг доступний, воно з’явиться у вхідних тренуваннях.",
                    "Приглашение с копией отправлено. Если друг доступен, оно появится во входящих тренировках."
                )
            }
        } catch {
            shareChooserMessage = t(
                "The invitation could not be submitted safely. Refresh friends and try again.",
                "Не вдалося безпечно надіслати запрошення. Оновіть друзів і спробуйте ще раз.",
                "Не удалось безопасно отправить приглашение. Обновите друзей и попробуйте ещё раз."
            )
            shareChooserMessageIsError = true
        }
    }

    private func sendDirectLiveInvite() {
        guard let friend = liveInviteRecipient,
              let sendLiveWorkoutInvite,
              let loadSocialDashboard else {
            show(
                gymText(
                    "The live invitation cannot be prepared safely. Your draft is kept.",
                    "Не вдалося безпечно підготувати запрошення на спільне тренування. Чернетку збережено.",
                    "Не удалось безопасно подготовить приглашение на совместную тренировку. Черновик сохранён.",
                    languageCode: gymCurrentLanguageCode()
                ),
                error: true
            )
            return
        }
        guard activeWorkoutStore.draft == nil, !isSaving else {
            show(
                gymText(
                    "Finish the current workout before sending this live invitation.",
                    "Завершіть поточне тренування перед надсиланням цього запрошення на спільне тренування.",
                    "Завершите текущую тренировку перед отправкой этого приглашения на совместную тренировку.",
                    languageCode: gymCurrentLanguageCode()
                ),
                error: true
            )
            return
        }

        let plan: SharedWorkoutPlan
        do {
            plan = try makeSharedWorkoutDraftPlan(
                drafts: drafts,
                exercises: sharedWorkoutExercisesByID
            )
        } catch {
            showDraftShareError()
            return
        }

        let sentDraftState = currentEditorDraftState
        let sendRequest: LiveWorkoutDraftSendRequest
        do {
            sendRequest = LiveWorkoutDraftSendRequest(
                recipientProfileID: friend.profileID,
                friendshipID: friend.friendshipID,
                friendshipRevision: friend.friendshipRevision,
                draftFingerprint: try sentDraftState.liveSendFingerprint()
            )
        } catch {
            show(
                gymText(
                    "The live invitation cannot be prepared safely. Your draft is kept.",
                    "Не вдалося безпечно підготувати запрошення на спільне тренування. Чернетку збережено.",
                    "Не удалось безопасно подготовить приглашение на совместную тренировку. Черновик сохранён.",
                    languageCode: gymCurrentLanguageCode()
                ),
                error: true
            )
            return
        }
        isSaving = true
        statusMessage = nil
        Task { @MainActor in
            do {
                let dashboard = try await loadSocialDashboard()
                guard liveInviteRecipientIsCurrent(friend, in: dashboard) else {
                    isSaving = false
                    show(
                        gymText(
                            "This friendship changed before the invitation was sent. Your draft is kept; return to Friends and try again.",
                            "Дружба змінилася до надсилання запрошення. Чернетку збережено — поверніться до Друзів і спробуйте ще раз.",
                            "Дружба изменилась до отправки приглашения. Черновик сохранён — вернитесь в Друзья и попробуйте ещё раз.",
                            languageCode: gymCurrentLanguageCode()
                        ),
                        error: true
                    )
                    return
                }
                let confirmedLiveRoom = try await sendLiveWorkoutInvite(
                    friend.profileID,
                    plan,
                    sendRequest
                )
                guard confirmedLiveRoom else {
                    isSaving = false
                    show(
                        gymText(
                            "Invitation submitted or unavailable. Your draft is kept for retry.",
                            "Запрошення надіслано або недоступне. Чернетку збережено для повторної спроби.",
                            "Приглашение отправлено или недоступно. Черновик сохранён для повторной попытки.",
                            languageCode: gymCurrentLanguageCode()
                        ),
                        error: false
                    )
                    return
                }
                guard currentEditorDraftState == sentDraftState else {
                    isSaving = false
                    reportStatus(
                        gymText(
                            "The live room was created from the sent plan. Your newer edits were kept; open Friends to enter the room.",
                            "Кімнату спільного тренування створено з надісланого плану. Новіші зміни збережено; відкрийте Друзів, щоб увійти до кімнати.",
                            "Комната совместной тренировки создана из отправленного плана. Новые изменения сохранены; откройте Друзей, чтобы войти в комнату.",
                            languageCode: gymCurrentLanguageCode()
                        ),
                        false
                    )
                    onLiveInviteSent()
                    return
                }
                reportStatus(
                    gymText(
                        "Live invitation sent to \(friend.displayName).",
                        "Запрошення на спільне тренування надіслано користувачу \(friend.displayName).",
                        "Приглашение на совместную тренировку отправлено пользователю \(friend.displayName).",
                        languageCode: gymCurrentLanguageCode()
                    ),
                    false
                )
                isSaving = false
                onLiveInviteSent()
            } catch {
                isSaving = false
                show(
                    gymText(
                        "The live invitation could not be sent safely. Your draft is kept for retry.",
                        "Не вдалося безпечно надіслати запрошення на спільне тренування. Чернетку збережено для повторної спроби.",
                        "Не удалось безопасно отправить приглашение на совместную тренировку. Черновик сохранён для повторной попытки.",
                        languageCode: gymCurrentLanguageCode()
                    ),
                    error: true
                )
            }
        }
    }

    private func t(_ english: String, _ ukrainian: String, _ russian: String) -> String {
        gymText(english, ukrainian, russian, languageCode: gymCurrentLanguageCode())
    }

    private func binding(for id: UUID) -> Binding<WorkoutEditorExerciseDraft> {
        Binding(
            get: { drafts.first(where: { $0.id == id }) ?? WorkoutEditorExerciseDraft(exerciseID: UUID()) },
            set: { value in
                guard let index = drafts.firstIndex(where: { $0.id == id }) else { return }
                var editedValue = value
                editedValue.coachRecommendation = nil
                if smartGeneratedDraftIDs.remove(id) != nil {
                    smartPlanIsStale = true
                }
                latestSmartPlan = nil
                drafts[index] = editedValue
            }
        )
    }

    private func exerciseName(_ exerciseID: UUID) -> String {
        store.exercise(id: exerciseID).map { gymExerciseName($0) } ?? gymLocalized("Deleted exercise")
    }

    private var exerciseSessionCounts: [UUID: Int] {
        Dictionary(
            uniqueKeysWithValues: store.exercises.map { exercise in
                (exercise.id, store.progressStats(exerciseID: exercise.id).sessionCount)
            }
        )
    }

    private func addExercise(_ exercise: Exercise) {
        guard !drafts.contains(where: { $0.exerciseID == exercise.id }) else { return }
        guard drafts.count < WorkoutEditorLimits.maxExercises else {
            show(WorkoutEditorLimits.exerciseLimitMessage(), error: true)
            return
        }
        latestSmartPlan = nil
        smartPlanIsStale = !smartGeneratedDraftIDs.isEmpty
        // New exercises go to the end so the first added stays first.
        // Seeded from the exercise's last completed session (shared/plan-seed-last-session-v1.json);
        // the card is built whole, so it can never overwrite a user edit.
        let newDraft = GymPlanSeed.pickerDraft(
            exerciseID: exercise.id,
            workouts: store.workouts,
            lastWeight: store.lastWeight(exerciseID: exercise.id)
        )
        drafts.append(newDraft)
        lastInsertedDraftID = newDraft.id
    }

    private func applyPreviousWorkout(_ workout: WorkoutSession) {
        latestSmartPlan = nil
        smartGeneratedDraftIDs.removeAll()
        smartPlanIsStale = false
        replaceDrafts(RepeatLastWorkout.editorDrafts(from: workout))
        if note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            note = workout.note ?? ""
        }
        show(gymLocalized("Previous workout copied. Adjust any set before saving."), error: false)
    }

    private func applyTemplate(_ preset: WorkoutTemplatePreset) {
        latestSmartPlan = nil
        smartGeneratedDraftIDs.removeAll()
        smartPlanIsStale = false
        if preset == .deload {
            guard let latest = store.latestWorkoutTemplate else {
                show(gymLocalized("A deload template needs a previous workout."), error: true)
                return
            }
            replaceDrafts(latest.exercises.map { block in
                WorkoutEditorExerciseDraft(
                    exerciseID: block.exerciseID,
                    sets: block.sets.map {
                        WorkoutEditorSetDraft(
                            weight: (($0.weight * 0.9) * 2).rounded() / 2,
                            reps: min(10_000, $0.reps + 1)
                        )
                    }
                )
            })
            note = note.isEmpty ? gymLocalized("Deload") : note
            show(gymLocalized("Deload uses 90% of the latest weights with one extra repetition."), error: false)
            return
        }

        let latestSessionDates = store.latestSessionDateByExercise()
        let candidates = store.exercises
            .map { exercise in
                (
                    exercise,
                    Set(MuscleMappingEngine.defaultContributions(for: exercise.name).map(\.muscleID))
                        .intersection(preset.targetMuscles).count,
                    latestSessionDates[exercise.id] ?? .distantPast
                )
            }
            .filter { $0.1 > 0 }
            .sorted {
                if $0.1 != $1.1 { return $0.1 > $1.1 }
                if $0.2 != $1.2 { return $0.2 < $1.2 }
                return gymExerciseName($0.0).localizedCaseInsensitiveCompare(gymExerciseName($1.0)) == .orderedAscending
            }
            .prefix(preset == .upper ? 6 : 5)

        guard !candidates.isEmpty else {
            show(gymLocalized("No matching exercises are in your catalog. Add exercises first."), error: true)
            return
        }
        let history = store.allExerciseHistory()
        replaceDrafts(candidates.map { exercise, _, _ in
            let recommendation = RecommendationEngine.buildForExercise(
                exerciseID: exercise.id,
                history: history,
                exerciseCatalogKey: exercise.catalogKey,
                exerciseName: exercise.name,
                machineLoadProfile: exercise.machineLoadProfile,
                trainingProfile: profile
            )
            return WorkoutEditorExerciseDraft(
                exerciseID: exercise.id,
                sets: recommendation.sets.map {
                    WorkoutEditorSetDraft(
                        weight: $0.weight ?? store.lastWeight(exerciseID: exercise.id) ?? 0,
                        reps: $0.reps
                    )
                }
            )
        })
        show(
            gymText(
                "\(preset.title) template loaded from your exercise catalog.",
                "Шаблон «\(preset.title)» завантажено з каталогу вправ.",
                "Шаблон «\(preset.title)» загружен из каталога упражнений.",
                languageCode: gymCurrentLanguageCode()
            ),
            error: false
        )
    }

    private func applySmartCoach() {
        let plan = RecommendationEngine.buildWorkoutPlan(
            exercises: store.exercises,
            history: store.allExerciseHistory(),
            muscleMappings: store.muscleMappings,
            trainingProfile: profile,
            effort: selectedEffort,
            latestFeedback: store.latestWorkoutFeedbackContext()
        )
        guard !plan.exercises.isEmpty else {
            show(gymLocalized("Smart Coach needs exercises in your catalog."), error: true)
            return
        }
        let generatedDrafts = makeWorkoutEditorDrafts(from: plan)
        if smartPlanIsStale {
            let manualDrafts = drafts.filter { !smartGeneratedDraftIDs.contains($0.id) }
            let manualExerciseIDs = Set(manualDrafts.map(\.exerciseID))
            let nonDuplicateGenerated = generatedDrafts.filter {
                !manualExerciseIDs.contains($0.exerciseID)
            }
            replaceDrafts(manualDrafts + nonDuplicateGenerated)
            smartGeneratedDraftIDs = Set(nonDuplicateGenerated.map(\.id))
        } else {
            replaceDrafts(generatedDrafts)
            smartGeneratedDraftIDs = Set(generatedDrafts.map(\.id))
        }
        smartPlanIsStale = false
        latestSmartPlan = plan
        show(
            gymText(
                "Smart Coach built your \(plan.focus.displayName.lowercased()) workout.",
                "Розумний тренер створив тренування «\(plan.focus.displayName.lowercased())».",
                "Умный тренер создал тренировку «\(plan.focus.displayName.lowercased())».",
                languageCode: gymCurrentLanguageCode()
            ),
            error: false
        )
    }

#if DEBUG
    /// UI-audit: presents the sheet/dialog requested by `-uiAuditRoute` once, after
    /// the editor sheet settles. Nothing is edited or confirmed.
    private func presentUIAuditRouteIfRequested() {
        let routes: [UIAuditRoute] = [
            .exercisePicker, .workoutTemplates, .exerciseReplace, .workoutShare,
            .discardPlanDialog, .clearPlanDialog
        ]
        guard let route = UIAuditRouter.shared.consume(anyOf: routes) else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(700))
            switch route {
            case .exercisePicker:
                showingExercisePicker = true
            case .workoutTemplates:
                showingPreviousPicker = true
            case .exerciseReplace:
                // First seeded exercise (newest workout first) that has alternatives; the plan itself stays empty.
                let usedIDs = store.workouts.sorted { $0.date > $1.date }.flatMap { $0.exercises.map(\.exerciseID) }
                let usedSet = Set(usedIDs)
                let candidates = usedIDs.compactMap { store.exercise(id: $0) }
                    + store.exercises.filter { !usedSet.contains($0.id) }
                let history = store.allExerciseHistory()
                for current in candidates {
                    let alternatives = RecommendationEngine.findAlternatives(
                        currentExercise: current,
                        selectedExerciseIDs: [],
                        exercises: store.exercises,
                        history: history,
                        muscleMappings: store.muscleMappings,
                        trainingProfile: profile,
                        effort: .standard,
                        allowsHardSetBoost: false
                    )
                    guard !alternatives.isEmpty else { continue }
                    replacementRequest = SmartReplacementRequest(
                        draftID: UUID(),
                        expectedExerciseID: current.id,
                        alternatives: alternatives
                    )
                    return
                }
                UIAuditLaunch.log("exercise-replace: no seeded exercise has alternatives")
            case .workoutShare:
                showingShareChooser = true
            case .discardPlanDialog:
                showingDiscardConfirmation = true
            case .clearPlanDialog:
                showingClearPlanConfirmation = true
            default:
                break
            }
        }
    }
#endif

    /// Exercises currently rendered as cards, in order (drafts whose catalog
    /// exercise is missing are hidden and never take part in reordering).
    private var visibleDraftIDs: [UUID] {
        drafts.filter { store.exercise(id: $0.exerciseID) != nil }.map(\.id)
    }

    /// Swaps an exercise with its visible neighbour; the animation and the
    /// haptic follow the user's Reduce Motion setting and the other editor actions.
    private func moveDraft(_ draftID: UUID, toward neighbourID: UUID) {
        guard let from = drafts.firstIndex(where: { $0.id == draftID }),
              let to = drafts.firstIndex(where: { $0.id == neighbourID }) else { return }
        withAnimation(GymMotion.animation(reduceMotion: reduceMotion)) {
            drafts.swapAt(from, to)
        }
        moveExerciseFeedbackTrigger &+= 1
    }

    /// Drag-and-drop commit: splices the dragged exercise to the position of the
    /// visible exercise now at `to` in one step (the drag owns the animation).
    private func moveDraftByDrag(_ draftID: UUID, from: Int, to: Int, visibleIDs: [UUID]) -> Bool {
        guard visibleIDs.indices.contains(from), visibleIDs.indices.contains(to),
              visibleIDs[from] == draftID, from != to,
              let fromIndex = drafts.firstIndex(where: { $0.id == draftID }),
              let toIndex = drafts.firstIndex(where: { $0.id == visibleIDs[to] }) else { return false }
        let moved = drafts.remove(at: fromIndex)
        drafts.insert(moved, at: toIndex)
        return true
    }

    private func showAlternatives(for draftID: UUID) {
        guard let draft = drafts.first(where: { $0.id == draftID }),
              let currentExercise = store.exercise(id: draft.exerciseID) else {
            show(gymLocalized("This exercise is no longer available."), error: true)
            return
        }
        let appliedEffort = latestSmartPlan?.appliedEffort ??
            (selectedEffort == .auto ? .standard : selectedEffort)
        let alternatives = RecommendationEngine.findAlternatives(
            currentExercise: currentExercise,
            selectedExerciseIDs: Set(drafts.map(\.exerciseID)),
            exercises: store.exercises,
            history: store.allExerciseHistory(),
            muscleMappings: store.muscleMappings,
            trainingProfile: profile,
            effort: appliedEffort,
            allowsHardSetBoost: appliedEffort == .hard && draft.sets.count == 4
        )
        replacementRequest = SmartReplacementRequest(
            draftID: draft.id,
            expectedExerciseID: draft.exerciseID,
            alternatives: alternatives
        )
    }

    private func applyAlternative(
        _ alternative: SmartWorkoutAlternative,
        request: SmartReplacementRequest
    ) {
        guard let draftIndex = drafts.firstIndex(where: {
            $0.id == request.draftID && $0.exerciseID == request.expectedExerciseID
        }), let currentExercise = store.exercise(id: request.expectedExerciseID),
            store.exercise(id: alternative.exercise.id) != nil else {
            show(gymLocalized("The workout changed. Open similar exercises again."), error: true)
            return
        }
        let appliedEffort = latestSmartPlan?.appliedEffort ??
            (selectedEffort == .auto ? .standard : selectedEffort)
        let refreshedAlternatives = RecommendationEngine.findAlternatives(
            currentExercise: currentExercise,
            selectedExerciseIDs: Set(drafts.map(\.exerciseID)),
            exercises: store.exercises,
            history: store.allExerciseHistory(),
            muscleMappings: store.muscleMappings,
            trainingProfile: profile,
            effort: appliedEffort,
            allowsHardSetBoost: appliedEffort == .hard && drafts[draftIndex].sets.count == 4
        )
        guard let refreshedAlternative = refreshedAlternatives.first(where: {
            $0.exercise.id == alternative.exercise.id
        }) else {
            show(gymLocalized("The workout changed. Open similar exercises again."), error: true)
            return
        }
        let alternativeIdentity = exerciseDraftIdentity(refreshedAlternative.exercise)
        let duplicateExists = drafts.enumerated().contains { index, draft in
            guard index != draftIndex, let exercise = store.exercise(id: draft.exerciseID) else { return false }
            return exerciseDraftIdentity(exercise) == alternativeIdentity
        }
        guard !duplicateExists else {
            show(gymLocalized("That exercise is already in this workout."), error: true)
            return
        }

        drafts[draftIndex].exerciseID = refreshedAlternative.exercise.id
        drafts[draftIndex].sets = refreshedAlternative.recommendation.sets.map {
            WorkoutEditorSetDraft(recommendedSet: $0)
        }
        drafts[draftIndex].coachRecommendation = refreshedAlternative.recommendation
        if let plan = latestSmartPlan,
           let planIndex = plan.exercises.firstIndex(where: {
               $0.exercise.id == request.expectedExerciseID
           }) {
            var updatedExercises = plan.exercises
            updatedExercises[planIndex] = SmartWorkoutExercise(
                exercise: refreshedAlternative.exercise,
                recommendation: refreshedAlternative.recommendation
            )
            latestSmartPlan = SmartWorkoutPlan(
                focus: plan.focus,
                exercises: updatedExercises,
                variant: plan.variant,
                requestedEffort: plan.requestedEffort,
                appliedEffort: plan.appliedEffort,
                effortAdjustment: plan.effortAdjustment,
                adaptationReasons: plan.adaptationReasons,
                estimatedMinutes: plan.estimatedMinutes,
                setBudget: plan.setBudget
            )
        } else if latestSmartPlan != nil {
            latestSmartPlan = nil
        }
        show(
            gymText(
                "Replaced with \(gymExerciseName(refreshedAlternative.exercise)). Its own history and machine settings were applied.",
                "Замінено на «\(gymExerciseName(refreshedAlternative.exercise))». Застосовано історію та налаштування тренажера саме цієї вправи.",
                "Заменено на «\(gymExerciseName(refreshedAlternative.exercise))». Применены история и настройки тренажёра именно этого упражнения.",
                languageCode: gymCurrentLanguageCode()
            ),
            error: false
        )
    }

    private func exerciseDraftIdentity(_ exercise: Exercise) -> String {
        if let key = BuiltInExerciseCatalog.resolvedKey(
            catalogKey: exercise.catalogKey,
            name: exercise.name
        ) {
            return "catalog:\(key)"
        }
        return "custom:\(MuscleMappingEngine.normalizeExerciseName(exercise.name))"
    }

    private func validationMessage() -> String? {
        workoutEditorValidationMessage(
            drafts: drafts,
            date: date,
            exerciseExists: { store.exercise(id: $0) != nil }
        )
    }

    /// Reveals which exercise card holds the first invalid set: scrolls to it and
    /// turns on the error borders (see `highlightsInvalidSets`).
    private func revealFirstInvalidSet() {
        guard let target = drafts.first(where: { exercise in
            exercise.sets.contains { !$0.isReadyForSave || !$0.hasValidReps }
        }) else { return }
        highlightsInvalidSets = true
        invalidScrollTargetID = target.id
        invalidScrollToken &+= 1
    }

    private func startWorkout() {
        if let message = validationMessage() {
            show(message, error: true)
            revealFirstInvalidSet()
            return
        }
        do {
            let active = try activeWorkoutStore.start(
                workoutDate: effectiveStartWorkoutDate(
                    plannedDate: date,
                    isExplicit: dateIsExplicit
                ),
                note: note,
                exercises: RepeatLastWorkout.activeExercises(from: drafts),
                workoutStore: store
            )
            onStarted(active.id)
        } catch {
            show(gymErrorMessage(error), error: true)
        }
    }

    private func saveCompletedWorkout() {
        if let message = validationMessage() {
            show(message, error: true)
            revealFirstInvalidSet()
            return
        }
        isSaving = true
        statusMessage = nil

        do {
            let workout = try store.createWorkout(
                date: date,
                note: note,
                exercises: drafts.map(\.storeDraft)
            )
            Task { @MainActor in
                reportStatus(gymLocalized("Workout saved."), false)
                isSaving = false
                onSaved(workout.id)
            }
        } catch {
            isSaving = false
            show(gymErrorMessage(error), error: true)
        }
    }

    private var hasUnsavedPlanChanges: Bool {
        PlanEditorSnapshot(
            date: date,
            note: note,
            effort: selectedEffort,
            drafts: drafts
        ) != baselinePlanSnapshot
    }

    private var currentEditorDraftState: WorkoutPlanEditorDraftState {
        WorkoutPlanEditorDraftState(
            accountStorageKey: store.accountStorageKey,
            date: date,
            note: note,
            profile: profile,
            selectedEffort: selectedEffort,
            latestSmartPlan: latestSmartPlan,
            smartGeneratedDraftIDs: smartGeneratedDraftIDs,
            smartPlanIsStale: smartPlanIsStale,
            drafts: drafts,
            baselinePlanSnapshot: baselinePlanSnapshot,
            liveInviteRecipient: liveInviteRecipient,
            dateIsExplicit: dateIsExplicit
        )
    }

    private func clearPlan() {
        guard !drafts.isEmpty else { return }
        drafts.removeAll()
        pendingExerciseRemoval = nil
        latestSmartPlan = nil
        smartGeneratedDraftIDs.removeAll()
        smartPlanIsStale = false
        replacementRequest = nil
        garminDraftSubmission = nil
        sharingPlan = nil
        showingShareChooser = false
        shareChooserMessage = nil
        shareChooserMessageIsError = false
        statusMessage = nil
        statusIsError = false
    }

    private var exercisesByID: [UUID: Exercise] {
        Dictionary(uniqueKeysWithValues: store.exercises.map { ($0.id, $0) })
    }

    private func currentGarminSyncKey(deviceID: String) throws -> GarminDraftSyncKey {
        try makeGarminDraftSyncKey(
            accountStorageKey: store.accountStorageKey,
            deviceID: deviceID,
            title: gymText(
                "Workout plan",
                "План тренування",
                "План тренировки",
                languageCode: gymCurrentLanguageCode()
            ),
            workoutDate: date,
            note: note,
            drafts: drafts,
            exercises: exercisesByID
        )
    }

    private func syncPlanToGarmin() {
        if let message = validationMessage() {
            show(message, error: true)
            return
        }
        guard isCloudAccount, let binding = garminCloud.selectedDevice else {
            show(gymText(
                "Connect a Garmin watch in Profile → Watches before syncing a plan.",
                "Підключіть годинник Garmin у Профілі → Годинники перед синхронізацією плану.",
                "Подключите часы Garmin в Профиле → Часы перед синхронизацией плана.",
                languageCode: gymCurrentLanguageCode()
            ), error: true)
            return
        }
        do {
            let key = try currentGarminSyncKey(deviceID: binding.deviceID)
            let submission = try prepareGarminDraftSubmission(
                existing: garminDraftSubmission,
                key: key
            )
            garminDraftSubmission = submission
            publishPlanToAppleWatch(submission.plan)
            Task { @MainActor in
                do {
                    try await garminCloud.submit(
                        plan: submission.plan,
                        clientRequestID: submission.clientRequestID
                    )
                    guard garminDraftSubmission == submission,
                          store.accountStorageKey == submission.key.accountStorageKey,
                          garminCloud.selectedDevice?.deviceID == submission.key.deviceID,
                          try currentGarminSyncKey(deviceID: binding.deviceID) == submission.key else {
                        throw AuthServiceError.sessionChanged
                    }
                    // Keep the English source; GymStatusBanner localizes it at render time.
                    show(
                        garminCloud.lastMessage
                            ?? "Plan queued. Open GymApp on the Garmin watch and choose CLOUD / SYNC.",
                        error: false
                    )
                } catch {
                    guard garminDraftSubmission == submission else { return }
                    show(gymErrorMessage(error), error: true)
                }
            }
        } catch {
            show(gymErrorMessage(error), error: true)
        }
    }

    private func syncPlanToPhoneWatch(_ deviceID: String) {
        if let message = validationMessage() { show(message, error: true); return }
        guard let garminPhone else { return }
        do {
            let key = try currentGarminSyncKey(deviceID: deviceID)
            let submission = try prepareGarminDraftSubmission(existing: garminDraftSubmission, key: key)
            garminDraftSubmission = submission
            try garminPhone.queuePlan(submission.plan, deviceID: deviceID)
            publishPlanToAppleWatch(submission.plan)
            statusMessage = nil
        } catch { show(gymErrorMessage(error), error: true) }
    }

    /// The plan sent to a Garmin watch is also kept for the Apple Watch (best effort: a failure
    /// here must not fail the Garmin send).
    private func publishPlanToAppleWatch(_ plan: GarminWorkoutPlan) {
        try? appleWatch?.publishPlan(plan)
    }

    private func sendPlanToAppleWatch() {
        if let message = validationMessage() { show(message, error: true); return }
        guard let appleWatch else { return }
        do {
            let key = try currentGarminSyncKey(deviceID: "apple-watch")
            try appleWatch.publishPlan(GarminWorkoutPlan(
                source: "gymapp-ios",
                version: 1,
                title: key.title,
                createdAt: key.startedAt,
                startedAt: key.startedAt,
                note: key.note,
                exercises: key.exercises
            ))
            if let message = appleWatch.statusMessage { show(message, error: false) }
        } catch {
            show(
                gymText(
                    "The plan could not be sent to Apple Watch.",
                    "Не вдалося надіслати план на Apple Watch.",
                    "Не удалось отправить план на Apple Watch.",
                    languageCode: gymCurrentLanguageCode()
                ),
                error: true
            )
        }
    }

    private func show(_ message: String, error: Bool) {
        statusMessage = message
        statusIsError = error
    }

    private var exerciseUndoBar: some View {
        HStack(spacing: 12) {
            Image(systemName: "trash")
                .foregroundStyle(GymTheme.error)
                .accessibilityHidden(true)
            Text(gymText(
                "Exercise removed",
                "Вправу видалено",
                "Упражнение удалено",
                languageCode: gymCurrentLanguageCode()
            ))
            .font(.subheadline.weight(.semibold))
            Spacer(minLength: 8)
            Button(
                gymText("Undo", "Скасувати", "Отменить", languageCode: gymCurrentLanguageCode()),
                action: undoExerciseRemoval
            )
            .font(.headline)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .gymGlassBackground(.bar, material: .regularMaterial, edge: .top)
        .accessibilityElement(children: .contain)
    }

    /// Every path that swaps the whole plan goes through here so a stale
    /// "Undo remove" can never restore an exercise into a different plan.
    private func replaceDrafts(_ newDrafts: [WorkoutEditorExerciseDraft]) {
        pendingExerciseRemoval = nil
        drafts = newDrafts
    }

    private func undoExerciseRemoval() {
        guard let removal = pendingExerciseRemoval else { return }
        pendingExerciseRemoval = nil
        guard let restored = removal.restoring(into: drafts) else { return }
        drafts = restored
        latestSmartPlan = nil
    }

}

/// An exercise just removed from the plan editor, kept briefly so Undo can put
/// it back where it was.
struct PendingExerciseRemoval: Equatable {
    let id = UUID()
    let draft: WorkoutEditorExerciseDraft
    let index: Int

    /// The drafts with the exercise back at its old index (clamped), or nil
    /// when the same exercise was added meanwhile or the exercise cap is reached.
    func restoring(into drafts: [WorkoutEditorExerciseDraft]) -> [WorkoutEditorExerciseDraft]? {
        guard drafts.count < WorkoutEditorLimits.maxExercises,
              !drafts.contains(where: { $0.exerciseID == draft.exerciseID || $0.id == draft.id })
        else { return nil }
        var result = drafts
        result.insert(draft, at: min(max(index, 0), result.count))
        return result
    }
}

/// Pure plan-merge rules for adding several exercises at once (voice "add").
enum WorkoutEditorMerge {
    /// Appends `incoming` skipping exercises already in the plan (or repeated in `incoming`),
    /// stopping at the exercise cap; `hitExerciseCap` is true when something had to be dropped for it.
    static func adding(
        _ incoming: [WorkoutEditorExerciseDraft],
        to drafts: [WorkoutEditorExerciseDraft]
    ) -> (drafts: [WorkoutEditorExerciseDraft], hitExerciseCap: Bool) {
        var result = drafts
        var seen = Set(drafts.map(\.exerciseID))
        var hitCap = false
        for draft in incoming where !seen.contains(draft.exerciseID) {
            guard result.count < WorkoutEditorLimits.maxExercises else {
                hitCap = true
                break
            }
            result.append(draft)
            seen.insert(draft.exerciseID)
        }
        return (result, hitCap)
    }
}

struct PlanEditorSnapshot: Codable, Equatable {
    private struct ExerciseSnapshot: Codable, Equatable {
        let exerciseID: UUID
        let sets: [SetSnapshot]
        let coachRecommendation: WorkoutRecommendation?
    }

    private struct SetSnapshot: Codable, Equatable {
        let weight: Double
        let reps: Int
    }

    let date: Date
    let note: String
    let effort: SmartWorkoutEffort
    private let exercises: [ExerciseSnapshot]

    init(
        date: Date,
        note: String,
        effort: SmartWorkoutEffort,
        drafts: [WorkoutEditorExerciseDraft]
    ) {
        self.date = date
        self.note = note
        self.effort = effort
        exercises = drafts.map { draft in
            ExerciseSnapshot(
                exerciseID: draft.exerciseID,
                sets: draft.sets.map { set in
                    SetSnapshot(weight: set.weight, reps: set.reps)
                },
                coachRecommendation: draft.coachRecommendation
            )
        }
    }
}

struct WorkoutPlanEditorDraftState: Codable, Equatable {
    let accountStorageKey: String
    let date: Date
    let note: String
    let profile: TrainingProfile
    let selectedEffort: SmartWorkoutEffort
    let latestSmartPlan: SmartWorkoutPlan?
    let smartGeneratedDraftIDs: Set<UUID>
    let smartPlanIsStale: Bool
    let drafts: [WorkoutEditorExerciseDraft]
    let baselinePlanSnapshot: PlanEditorSnapshot
    let liveInviteRecipient: SocialFriendSummary?
    /// True only when the user back-logged `date` to an earlier day. Drafts saved before this
    /// field existed decode as false, so their stale default date refreshes to now.
    var dateIsExplicit: Bool = false

    func belongs(to accountStorageKey: String) -> Bool {
        !accountStorageKey.isEmpty && self.accountStorageKey == accountStorageKey
    }

    func liveSendFingerprint() throws -> String {
        struct SetPayload: Encodable {
            let id: UUID
            let weight: Double
            let reps: Int
        }
        struct ExercisePayload: Encodable {
            let id: UUID
            let exerciseID: UUID
            let sets: [SetPayload]
            let coachRecommendation: WorkoutRecommendation?
        }
        struct RecipientPayload: Encodable {
            let friendshipID: String
            let profileID: String
            let displayName: String
            let xp: Int?
            let level: Int?
            let workouts: Int?
            let progressShared: Bool
            let statsAvailable: Bool
            let progressUpdatedAt: String?
            let friendshipRevision: Int
        }
        struct Payload: Encodable {
            let accountStorageKey: String
            let date: Date
            let note: String
            let profile: TrainingProfile
            let selectedEffort: SmartWorkoutEffort
            let latestSmartPlan: SmartWorkoutPlan?
            let smartGeneratedDraftIDs: [UUID]
            let smartPlanIsStale: Bool
            let drafts: [ExercisePayload]
            let baselinePlanSnapshot: PlanEditorSnapshot
            let liveInviteRecipient: RecipientPayload?
        }

        let payload = Payload(
            accountStorageKey: accountStorageKey,
            date: date,
            note: note,
            profile: profile,
            selectedEffort: selectedEffort,
            latestSmartPlan: latestSmartPlan,
            smartGeneratedDraftIDs: smartGeneratedDraftIDs.sorted {
                $0.uuidString < $1.uuidString
            },
            smartPlanIsStale: smartPlanIsStale,
            drafts: drafts.map { draft in
                ExercisePayload(
                    id: draft.id,
                    exerciseID: draft.exerciseID,
                    sets: draft.sets.map {
                        SetPayload(id: $0.id, weight: $0.weight, reps: $0.reps)
                    },
                    coachRecommendation: draft.coachRecommendation
                )
            },
            baselinePlanSnapshot: baselinePlanSnapshot,
            liveInviteRecipient: liveInviteRecipient.map {
                RecipientPayload(
                    friendshipID: $0.friendshipID,
                    profileID: $0.profileID,
                    displayName: $0.displayName,
                    xp: $0.xp,
                    level: $0.level,
                    workouts: $0.workouts,
                    progressShared: $0.progressShared,
                    statsAvailable: $0.statsAvailable,
                    progressUpdatedAt: $0.progressUpdatedAt,
                    friendshipRevision: $0.friendshipRevision
                )
            }
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(date.timeIntervalSinceReferenceDate.bitPattern)
        }
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(payload)
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    func unbindingLiveInviteRecipient() -> WorkoutPlanEditorDraftState {
        WorkoutPlanEditorDraftState(
            accountStorageKey: accountStorageKey,
            date: date,
            note: note,
            profile: profile,
            selectedEffort: selectedEffort,
            latestSmartPlan: latestSmartPlan,
            smartGeneratedDraftIDs: smartGeneratedDraftIDs,
            smartPlanIsStale: smartPlanIsStale,
            drafts: drafts,
            baselinePlanSnapshot: baselinePlanSnapshot,
            liveInviteRecipient: nil,
            dateIsExplicit: dateIsExplicit
        )
    }
}

extension WorkoutPlanEditorDraftState {
    private enum CodingKeys: String, CodingKey {
        case accountStorageKey, date, note, profile, selectedEffort, latestSmartPlan
        case smartGeneratedDraftIDs, smartPlanIsStale, drafts, baselinePlanSnapshot
        case liveInviteRecipient, dateIsExplicit
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            accountStorageKey: try container.decode(String.self, forKey: .accountStorageKey),
            date: try container.decode(Date.self, forKey: .date),
            note: try container.decode(String.self, forKey: .note),
            profile: try container.decode(TrainingProfile.self, forKey: .profile),
            selectedEffort: try container.decode(SmartWorkoutEffort.self, forKey: .selectedEffort),
            latestSmartPlan: try container.decodeIfPresent(
                SmartWorkoutPlan.self,
                forKey: .latestSmartPlan
            ),
            smartGeneratedDraftIDs: try container.decode(
                Set<UUID>.self,
                forKey: .smartGeneratedDraftIDs
            ),
            smartPlanIsStale: try container.decode(Bool.self, forKey: .smartPlanIsStale),
            drafts: try container.decode([WorkoutEditorExerciseDraft].self, forKey: .drafts),
            baselinePlanSnapshot: try container.decode(
                PlanEditorSnapshot.self,
                forKey: .baselinePlanSnapshot
            ),
            liveInviteRecipient: try container.decodeIfPresent(
                SocialFriendSummary.self,
                forKey: .liveInviteRecipient
            ),
            dateIsExplicit: try container.decodeIfPresent(Bool.self, forKey: .dateIsExplicit)
                ?? false
        )
    }
}

/// A plan keeps its own date only when the user explicitly back-logged it to an earlier day;
/// otherwise the workout is dated by when it is actually started.
func effectiveStartWorkoutDate(
    plannedDate: Date,
    isExplicit: Bool,
    now: Date = Date()
) -> Date {
    isExplicit ? plannedDate : now
}

func isBackLoggedWorkoutDate(
    _ date: Date,
    now: Date = Date(),
    calendar: Calendar = .current
) -> Bool {
    date < calendar.startOfDay(for: now)
}

enum ConfirmedLiveWorkoutDraftResolution: Equatable {
    case consume
    case preserveUnbound(WorkoutPlanEditorDraftState)
    case unrelated

    var shouldAcknowledge: Bool {
        switch self {
        case .consume, .preserveUnbound:
            true
        case .unrelated:
            false
        }
    }
}

func resolveConfirmedLiveWorkoutDraft(
    _ consumption: LiveWorkoutDraftConsumption,
    draft: WorkoutPlanEditorDraftState?,
    accountStorageKey: String,
    userID: String,
    sessionID: String
) -> ConfirmedLiveWorkoutDraftResolution {
    guard consumption.phase == .confirmed,
          consumption.roomID != nil,
          consumption.userID == userID,
          consumption.sessionID == sessionID,
          let draft,
          draft.belongs(to: accountStorageKey),
          let recipient = draft.liveInviteRecipient,
          recipient.profileID == consumption.recipientProfileID,
          recipient.friendshipID == consumption.friendshipID,
          recipient.friendshipRevision == consumption.friendshipRevision else {
        return .unrelated
    }
    guard (try? draft.liveSendFingerprint()) == consumption.draftFingerprint else {
        return .preserveUnbound(draft.unbindingLiveInviteRecipient())
    }
    return .consume
}

func liveInviteRecipientIsCurrent(
    _ recipient: SocialFriendSummary,
    in dashboard: SocialDashboard
) -> Bool {
    dashboard.friends.contains { friend in
        friend.profileID == recipient.profileID
            && friend.friendshipID == recipient.friendshipID
            && friend.friendshipRevision == recipient.friendshipRevision
    }
}

private struct SmartReplacementRequest: Identifiable {
    let id = UUID()
    let draftID: UUID
    let expectedExerciseID: UUID
    let alternatives: [SmartWorkoutAlternative]
}

private struct PreviousWorkoutPicker: View {
    @Environment(\.dismiss) private var dismiss

    let workouts: [WorkoutSession]
    let exerciseName: (UUID) -> String
    let onSelect: (WorkoutSession) -> Void

    var body: some View {
        NavigationStack {
            List(workouts) { workout in
                Button {
                    onSelect(workout)
                    dismiss()
                } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(gymShortDateTime(workout.date))
                            .font(.headline)
                            .foregroundStyle(GymTheme.textPrimary)
                        Text(workout.exercises.map { exerciseName($0.exerciseID) }.joined(separator: " · "))
                            .font(.subheadline)
                            .foregroundStyle(GymTheme.textSecondary)
                            .lineLimit(2)
                        Text(workoutCounts(workout))
                            .font(.caption)
                            .foregroundStyle(GymTheme.textSecondary)
                    }
                    .padding(.vertical, 4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Copies this workout into the editor")
                .listRowBackground(GymTheme.heroSurface)
                .listRowSeparatorTint(GymTheme.heroOutline)
            }
            .scrollContentBackground(.hidden)
            .background(GymTheme.background.ignoresSafeArea())
            .navigationTitle("Copy workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }

    private func workoutCounts(_ workout: WorkoutSession) -> String {
        let exercises = gymCount(
            workout.exercises.count,
            englishOne: "exercise",
            englishMany: "exercises",
            ukrainianOne: "вправа",
            ukrainianFew: "вправи",
            ukrainianMany: "вправ"
        )
        let sets = gymCount(
            workout.setCount,
            englishOne: "set",
            englishMany: "sets",
            ukrainianOne: "підхід",
            ukrainianFew: "підходи",
            ukrainianMany: "підходів"
        )
        return "\(exercises) · \(sets)"
    }
}

private extension SmartWorkoutEffort {
    var displayName: String {
        gymDisplayName
    }

    var rirText: String {
        switch self {
        case .auto, .standard: "2–3"
        case .recovery: "3–4"
        case .hard: "1–2"
        }
    }
}

private extension SmartWorkoutPlan {
    var rirSummary: String {
        let ranges = Set(exercises.map {
            "\($0.recommendation.targetRIR.lowerBound)–\($0.recommendation.targetRIR.upperBound)"
        })
        if ranges.count == 1 { return ranges.first ?? appliedEffort.rirText }
        return ["1–2", "2–3", "3–4"].filter(ranges.contains).joined(separator: " · ")
    }
}

private extension SmartWorkoutEffortAdjustment {
    var displayText: String {
        switch self {
        case .autoRecovery:
            gymText(
                "Auto selected Recovery because at least half of the target muscles were trained in the last two days.",
                "Авто вибрав відновлення, бо щонайменше половина цільових м’язів тренувалася протягом останніх двох днів.",
                "Авто выбрал восстановление, потому что как минимум половина целевых мышц тренировалась в последние два дня.",
                languageCode: gymCurrentLanguageCode()
            )
        case .autoFeedbackRecovery:
            gymText(
                "Auto selected Recovery after your latest workout felt hard.",
                "Авто вибрав відновлення, бо останнє тренування було важким.",
                "Авто выбрал восстановление, потому что последняя тренировка была тяжёлой.",
                languageCode: gymCurrentLanguageCode()
            )
        case .feedbackEasyExtraSet:
            gymText(
                "One safe set was added after your latest feedback.",
                "Після останнього відгуку додано один безпечний підхід.",
                "После последнего отзыва добавлен один безопасный подход.",
                languageCode: gymCurrentLanguageCode()
            )
        case .readinessLowRecovery:
            gymText(
                "Recovery was selected from today’s low-readiness check-in.",
                "Після сьогоднішньої низької готовності обрано відновлення.",
                "После сегодняшней низкой готовности выбрано восстановление.",
                languageCode: gymCurrentLanguageCode()
            )
        case .hardInsufficientHistory:
            gymText(
                "Hard was changed to Standard because fewer than two workouts are available.",
                "Важкий режим змінено на стандартний, бо доступно менше двох тренувань.",
                "Тяжёлый режим изменён на стандартный, потому что доступно меньше двух тренировок.",
                languageCode: gymCurrentLanguageCode()
            )
        case .hardLongBreak:
            gymText(
                "Hard was changed to Standard after a long training break.",
                "Важкий режим змінено на стандартний після тривалої перерви.",
                "Тяжёлый режим изменён на стандартный после длительного перерыва.",
                languageCode: gymCurrentLanguageCode()
            )
        case .hardTargetNotRecovered:
            gymText(
                "Hard was changed to Standard because at least half of the target muscles are still recovering.",
                "Важкий режим змінено на стандартний, бо щонайменше половина цільових м’язів ще відновлюється.",
                "Тяжёлый режим изменён на стандартный, потому что как минимум половина целевых мышц ещё восстанавливается.",
                languageCode: gymCurrentLanguageCode()
            )
        }
    }
}

/// "Send to Apple Watch": shown only while a paired Apple Watch has GymApp installed.
private struct AppleWatchPlanPanel: View {
    @ObservedObject var watch: WatchConnectivityService
    let isEmpty: Bool
    /// False while the Garmin panel above already shows the same helper sentence.
    let showsHelper: Bool
    let send: () -> Void

    var body: some View {
        if watch.isPaired && watch.isWatchAppInstalled {
            GymPanel {
                VStack(alignment: .leading, spacing: 10) {
                    Button(action: send) {
                        Label(
                            gymText(
                                "Send to Apple Watch",
                                "Надіслати на Apple Watch",
                                "Отправить на Apple Watch",
                                languageCode: gymCurrentLanguageCode()
                            ),
                            systemImage: "applewatch"
                        )
                    }
                    .buttonStyle(GymSecondaryButtonStyle())
                    .disabled(isEmpty)
                    if showsHelper {
                        Text(GarminPlanDeliveryPanel.planHelper(languageCode: gymCurrentLanguageCode()))
                            .font(.caption)
                            .foregroundStyle(GymTheme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}

/// Re-renders its content when the Garmin phone destinations change (the editor holds that service unobserved).
private struct GarminPhoneDeviceGate<Content: View>: View {
    @ObservedObject var phone: GarminPhoneSyncService
    @ViewBuilder let content: (Bool) -> Content

    var body: some View { content(!phone.devices.isEmpty) }
}
