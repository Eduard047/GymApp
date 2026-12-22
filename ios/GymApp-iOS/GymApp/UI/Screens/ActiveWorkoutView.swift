import Foundation
import SwiftUI

enum ActiveWorkoutRestReconciliationOutcome: Equatable {
    case synchronized
    case restStoppedBecauseTimerUnavailable
    case timerCleanupPending
}

struct ActiveWorkoutActionStatus: Equatable {
    let message: String
    let isError: Bool
}

func activeWorkoutActionStatus(
    liveQueueFailure: String?,
    restProjectionWarning: String?,
    success: String
) -> ActiveWorkoutActionStatus {
    if let liveQueueFailure {
        return ActiveWorkoutActionStatus(message: liveQueueFailure, isError: true)
    }
    if let restProjectionWarning {
        return ActiveWorkoutActionStatus(message: restProjectionWarning, isError: true)
    }
    return ActiveWorkoutActionStatus(message: success, isError: false)
}

/// Outcome of the "log every remaining set" batch. Finishing right after it is allowed only for
/// `recorded`: when the sets were saved but the live-room queue write failed, the room finish would
/// be queued without those completions, so the workout stays open with the warning shown (Android
/// stops the same way). A rest-cleanup failure is non-fatal and still counts as `recorded`.
enum ActiveWorkoutBatchRecordResult: Equatable {
    case recorded
    case recordedButLiveQueueFailed
    case failed

    init(liveQueueFailed: Bool) {
        self = liveQueueFailed ? .recordedButLiveQueueFailed : .recorded
    }

    var allowsFinish: Bool { self == .recorded }
}

func activeWorkoutValueEditorsAreDisabled(
    isCompleted: Bool,
    hasCommitIntent: Bool,
    isLivePlanFrozen _: Bool
) -> Bool {
    // A live room freezes the shared plan structure, but each participant must
    // still be able to enter the weight and reps they actually performed.
    isCompleted || hasCommitIntent
}

func activeWorkoutStructuralActionsAreDisabled(
    hasStoredExercise: Bool,
    hasCommitIntent: Bool,
    isLivePlanFrozen: Bool
) -> Bool {
    !hasStoredExercise || hasCommitIntent || isLivePlanFrozen
}

/// "Delete set" is offered only for a not-yet-recorded set of an exercise that
/// keeps at least one set, while the plan is editable (no finishing lock, no live
/// room). `ActiveWorkoutStore.deleteSet` enforces the same rules.
func activeWorkoutCanDeleteSet(
    isCompleted: Bool,
    exerciseSetCount: Int,
    hasCommitIntent: Bool,
    isLivePlanFrozen: Bool
) -> Bool {
    !isCompleted && exerciseSetCount > 1 && !hasCommitIntent && !isLivePlanFrozen
}

/// "Delete set" on a recorded set (long-press menu, confirmed by an alert): same
/// rules as a pending set. `ActiveWorkoutStore.deleteSet` enforces them.
func activeWorkoutCanDeleteRecordedSet(
    exerciseSetCount: Int,
    hasCommitIntent: Bool,
    isLivePlanFrozen: Bool
) -> Bool {
    activeWorkoutCanDeleteSet(
        isCompleted: false,
        exerciseSetCount: exerciseSetCount,
        hasCommitIntent: hasCommitIntent,
        isLivePlanFrozen: isLivePlanFrozen
    )
}

/// "+ Add exercise" is hidden while the workout is finishing and in a live room.
/// `ActiveWorkoutStore.addExercise` enforces the same rules.
func activeWorkoutCanAddExercise(
    hasCommitIntent: Bool,
    isLivePlanFrozen: Bool
) -> Bool {
    !hasCommitIntent && !isLivePlanFrozen
}

/// "Remove exercise" is hidden for the workout's only exercise, while finishing,
/// and in a live room. `ActiveWorkoutStore.removeExercise` enforces the same rules.
func activeWorkoutCanRemoveExercise(
    exerciseCount: Int,
    hasCommitIntent: Bool,
    isLivePlanFrozen: Bool
) -> Bool {
    exerciseCount > 1 && !hasCommitIntent && !isLivePlanFrozen
}

/// The workout note is editable only on the own tab, not while finishing and not when a
/// live room freezes the plan. `ActiveWorkoutStore.updateNote` enforces the same rules.
func activeWorkoutCanEditNote(
    hasCommitIntent: Bool,
    isLivePlanFrozen: Bool,
    isOwnTab: Bool
) -> Bool {
    !hasCommitIntent && !isLivePlanFrozen && isOwnTab
}

/// The active-workout file owns the rest deadline. RestTimerManager is a
/// recoverable countdown projection, so a crash between their writes is healed
/// in this direction only and can never extend the committed rest interval.
@MainActor
enum ActiveWorkoutRestReconciler {
    static func timerID(for draftID: UUID) -> String {
        "active-workout-\(draftID.uuidString)-rest"
    }

    static func reconcile(
        draft: ActiveWorkoutDraft,
        store: ActiveWorkoutStore,
        manager: RestTimerManager,
        title: String,
        now: Date = Date()
    ) throws -> ActiveWorkoutRestReconciliationOutcome {
        let timerID = timerID(for: draft.id)
        guard let deadline = draft.timing?.restingUntil, deadline > now else {
            return manager.synchronize(id: timerID, deadline: nil, title: title)
                ? .synchronized
                : .timerCleanupPending
        }

        if manager.synchronize(id: timerID, deadline: deadline, title: title) {
            return .synchronized
        }

        // The countdown projection could not be made durable. Resume the
        // authoritative workout clock without rolling back any recorded set.
        _ = try store.endRest(
            draftID: draft.id,
            expectedRevision: draft.revision,
            now: now
        )
        return manager.synchronize(id: timerID, deadline: nil, title: title)
            ? .restStoppedBecauseTimerUnavailable
            : .timerCleanupPending
    }
}

/// Trailing "Undo" text button of the latest completed set row.
private struct CompletedSetRowUndo {
    let title: String
    let accessibilityLabel: String
    let action: () -> Void
}

/// Asks the list to bring the next set into view after the user records a set. The token makes
/// two requests for the same set distinct.
private struct NextSetScrollRequest: Equatable {
    let setID: UUID
    let token: Int
}

/// Which set rows are fully inside the scroll view right now. A plain reference type on purpose:
/// scrolling updates it constantly and must not re-render the screen.
private final class SetRowVisibilityTracker {
    private var fullyVisible = Set<UUID>()

    func update(_ id: UUID, isFullyVisible: Bool) {
        if isFullyVisible { fullyVisible.insert(id) } else { fullyVisible.remove(id) }
    }

    func isFullyVisible(_ id: UUID) -> Bool { fullyVisible.contains(id) }
}

private enum LiveParticipantSelection: String {
    case current
    case peer
}

@MainActor
struct ActiveWorkoutView: View {
    @AppStorage("app-language") private var languageCode = AppLanguage.firstRunDefault.rawValue
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .caption) private var compactCapsuleHeight: CGFloat = 32
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(GymKeepAwake.preferenceKey) private var keepScreenOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(GymToastCenter.self) private var toasts: GymToastCenter?
    @ObservedObject private var workoutStore: WorkoutStore
    @ObservedObject private var activeWorkoutStore: ActiveWorkoutStore
    @ObservedObject private var liveWorkoutCoordinator: LiveWorkoutCoordinator
    /// The exercise whose device-local cue is being edited (see `ExerciseCueStore`).
    @State private var cueEditTarget: ExerciseCueEditTarget?
    @State private var showingNoteEditor = false
    /// The account's cues, read once on appear and on account change, and again after a save.
    @State private var loadedCues = AccountScopedMap<String>.empty
    /// The exercise whose custom rest is being edited, and the account's custom rests (read like the cues).
    @State private var restEditTarget: ExerciseRestEditTarget?
    @State private var loadedRestTimes = AccountScopedMap<Int>.empty
    private let restTimers: RestTimerManager

    /// The loaded maps hold only the current account's entries; after an account switch they read as empty
    /// until `.task(id: accountStorageKey)` reloads them.
    private var exerciseCues: [String: String] { loadedCues.entries(forOwner: workoutStore.accountStorageKey) }
    private var exerciseRestTimes: [String: Int] { loadedRestTimes.entries(forOwner: workoutStore.accountStorageKey) }

    private let draftID: UUID
    /// Friends' latest results keyed by `FriendGhosts.exerciseKey`; a plain value
    /// so the screen never observes the social layer.
    private let friendGhosts: [String: FriendGhost]
    private let onFinished: (UUID) -> Void
    private let onClose: () -> Void
    private let onDiscarded: () -> Void
    private let reportStatus: (String, Bool) -> Void

    @State private var adaptationRequest: WorkoutAdaptationRequest?
    @State private var statusMessage: String?
    @State private var statusIsError = false
    @State private var showingDiscardConfirmation = false
    /// "Finish workout?" confirmation, shown only when planned sets remain
    /// unrecorded (they are not saved to history). Re-derives the live draft.
    @State private var showingFinishConfirmation = false
    /// "Finish" was tapped before any set was logged.
    @State private var showingNothingLoggedAlert = false
    /// "Another workout already covers this time": a watch or health-import workout overlaps
    /// the draft being finished, so saving it too could duplicate the session.
    @State private var showingWatchOverlapConfirmation = false
    /// Set whose rest row currently carries the one-time "notifications are off" note.
    @State private var restNotificationsNoteSetID: UUID?
    /// The exercise block a "Finish" tap is asking to confirm, when it has
    /// unrecorded sets. Stores only the id; `pendingFinishExercisePair`
    /// re-derives the live exercise/draft so the dialog's buttons never act
    /// on stale data.
    @State private var pendingFinishExerciseID: UUID?
    /// The exercise block a "Remove exercise" tap is asking to confirm. Only the
    /// id is kept; the alert re-derives the live exercise so it never acts on
    /// stale data.
    @State private var pendingRemoveExerciseID: UUID?
    /// The recorded set a "Delete set" tap is asking to confirm (id only; the alert
    /// re-derives the live set so it never acts on stale data).
    @State private var pendingDeleteRecordedSetID: UUID?
    @State private var showingAddExercisePicker = false
    /// Set while the shared exercise picker is open for "Replace exercise": the block id being
    /// replaced. Nil means the picker adds an exercise. Cleared when the sheet closes.
    @State private var replacingExerciseBlockID: UUID?
    /// This view instance's identity in the `GymKeepAwake` holder set.
    @State private var keepAwakeToken = UUID()
    @State private var collapsedExerciseIDs = Set<UUID>()
    /// Set by a single-set record; the list scrolls the next incomplete set into view when needed.
    @State private var nextSetScrollRequest: NextSetScrollRequest?
    @State private var setRowVisibility = SetRowVisibilityTracker()
    @State private var expandedSetIDs = Set<UUID>()
    /// The set number field being edited.
    private enum SetField: Hashable {
        case weight(UUID), reps(UUID)

        var setID: UUID {
            switch self {
            case .weight(let id), .reps(let id): return id
            }
        }
    }

    @FocusState private var focusedSetField: SetField?
    /// The set whose Log tap is waiting for the weight field's commit (see
    /// `recordSet`). A second tap on the same set while this is set is ignored:
    /// it would otherwise take the synchronous path with the stale render-time
    /// set (old weight) before the deferred task records the committed one.
    @State private var pendingRecordSetID: UUID?
    @State private var liveParticipantSelection: LiveParticipantSelection = .current

    // Voice set-logging (in-workout commands): mirrors AddWorkoutView's own
    // voice dictation state. No transcript/audio is ever persisted or
    // logged; recognition is stopped in cancelVoiceCommand() below.
    @State private var voiceTranscriptionService: any VoiceTranscriptionService
    @State private var voiceCommandSetID: UUID?
    @State private var voiceCommandPhase: VoiceCommandPhase?
    @State private var voiceCommandFallbackText = ""
    @State private var voiceCommandPartialTranscript = ""
    @State private var voiceCommandListeningTask: Task<Void, Never>?
    @State private var voiceCommandGeneration = UUID()
    /// Shown after ANY set is logged — by the "Log set" button or by voice —
    /// so only one banner ever appears (see `recordSet(_:exercise:exerciseName:draft:)`).
    @State private var recordedSetConfirmation: (message: String, setID: UUID)?
    /// One transient undo for the latest "Log all remaining" batch. In memory only
    /// (never persisted); valid only while the draft is exactly the revision the
    /// batch produced, so any other workout change hides it.
    @State private var recordedBatchUndo: RecordedBatchUndo?
    /// History-only bests per exercise, taken when the workout opens (and again
    /// when its exercise list changes). Records are derived from the draft.
    @State private var personalRecordBaselines: [UUID: PersonalRecordBaseline] = [:]
    @State private var personalRecordFeedbackTrigger = 0
    /// Haptic triggers (DESIGN.md `haptics`). Each is bumped in the same state
    /// change that updates the screen, so feedback lands with the visual.
    @State private var recordFeedbackTrigger = 0
    @State private var undoFeedbackTrigger = 0
    @State private var deleteFeedbackTrigger = 0
    @State private var moveExerciseFeedbackTrigger = 0
    @State private var exerciseReorder = GymReorderCoordinator(spacing: GymTheme.contentSpacing)
    @State private var errorFeedbackTrigger = 0
    @State private var restEndFeedbackTrigger = 0
    /// Mirrors `RestTimerManager.notificationsDenied` (the manager is not observed here, since it
    /// publishes every second).
    @State private var restNotificationsDenied = false

    /// - `requesting`: `start()` is awaiting speech/mic authorization; the UI
    ///   stays in its normal (idle) look until this resolves.
    /// - `listening`: authorization was granted and recognition is running.
    /// - `typed`: on-device recognition is unavailable/denied, or the user
    ///   chose "ввести текстом" — inline typed-command entry, never server
    ///   recognition.
    private struct RecordedBatchUndo: Equatable {
        static let visibleSeconds: UInt64 = 8

        let id = UUID()
        let draftID: UUID
        /// Draft revision right after the batch (including any rest cleanup).
        let revision: UInt64
        /// Batch sets in the order the batch completed them.
        let setIDs: [UUID]
        /// The undo marker from just before the batch.
        let restoringUndoableSetID: UUID?
        let message: String

        func isCurrent(for draft: ActiveWorkoutDraft) -> Bool {
            draft.id == draftID && draft.revision == revision && draft.commitIntent == nil &&
                setIDs.allSatisfy { setID in
                    draft.exercises.contains { exercise in
                        exercise.sets.contains { $0.id == setID && $0.isCompleted }
                    }
                }
        }
    }

    private enum VoiceCommandPhase: Equatable {
        case requesting
        case listening
        case typed
    }

    /// Mirrors `RecommendationEngine`'s bodyweight-load exercise set (that
    /// table is private to this module), used only to decide whether a
    /// zero-weight "previous" caption still means something ("previous × 8").
    static func voiceCommandPlaceholder(languageCode: String) -> String {
        gymText("80 by 8", "80 на 8", "80 на 8", languageCode: languageCode)
    }

    private static let bodyweightCatalogKeys: Set<String> = [
        "push_up", "dips", "pull_up", "plank", "hanging_leg_raise", "band_assisted_pull_up"
    ]

    init(
        workoutStore: WorkoutStore,
        activeWorkoutStore: ActiveWorkoutStore,
        liveWorkoutCoordinator: LiveWorkoutCoordinator,
        restTimers: RestTimerManager,
        draftID: UUID,
        friendGhosts: [String: FriendGhost] = [:],
        onFinished: @escaping (UUID) -> Void,
        onClose: @escaping () -> Void,
        onDiscarded: @escaping () -> Void,
        onStatus: @escaping (String, Bool) -> Void = { _, _ in },
        voiceTranscriptionService: (any VoiceTranscriptionService)? = nil
    ) {
        _workoutStore = ObservedObject(wrappedValue: workoutStore)
        _activeWorkoutStore = ObservedObject(wrappedValue: activeWorkoutStore)
        _liveWorkoutCoordinator = ObservedObject(wrappedValue: liveWorkoutCoordinator)
        self.restTimers = restTimers
        self.draftID = draftID
        self.friendGhosts = friendGhosts
        self.onFinished = onFinished
        self.onClose = onClose
        self.onDiscarded = onDiscarded
        self.reportStatus = onStatus
        _voiceTranscriptionService = State(
            initialValue: voiceTranscriptionService ?? makeVoiceTranscriptionService()
        )
    }

    /// Decimal and number pads have no return key, so a bar docked above the keyboard
    /// lets the user dismiss it. It rides the keyboard safe area, which also
    /// keeps the focused set and its Log button in view.
    private var weightKeyboardDoneBar: some View {
        HStack {
            Spacer()
            Button(gymLocalized("Done")) {
                focusedSetField = nil
            }
            .font(.body.weight(.semibold))
            .foregroundStyle(GymTheme.primary)
            .frame(minHeight: 44)
        }
        .padding(.horizontal, GymTheme.screenHorizontalInset)
        .gymGlassBackground(.bar, material: .bar, edge: .top)
    }

    var body: some View {
        GymBackground {
            if let draft = currentDraft {
                ScrollViewReader { scrollProxy in
                ScrollView {
                    LazyVStack(spacing: GymTheme.contentSpacing) {
                        if liveWorkoutCoordinator.isAttachedToCurrentDraft {
                            liveParticipantTabs
                        }

                        if !liveWorkoutCoordinator.isAttachedToCurrentDraft ||
                            liveParticipantSelection == .current {
                            progressPanel(draft)

                            workoutNoteRow(draft)

                            if let statusMessage {
                                GymStatusBanner(message: statusMessage, isError: statusIsError)
                            }

                            if let recordedSetConfirmation {
                                recordedSetConfirmationBanner(recordedSetConfirmation)
                                    .transition(GymMotion.transition(
                                        .opacity.combined(with: .move(edge: .top)),
                                        reduceMotion: reduceMotion
                                    ))
                            }

                            if let batch = recordedBatchUndo, batch.isCurrent(for: draft) {
                                recordedBatchUndoBanner(batch, draft: draft)
                            }

                            ForEach(draft.exercises) { exercise in
                                exercisePanel(exercise, draft: draft)
                                    .gymReorderable(exerciseReorder, id: exercise.id)
                            }

                            if activeWorkoutCanAddExercise(
                                hasCommitIntent: draft.commitIntent != nil,
                                isLivePlanFrozen: liveWorkoutCoordinator.planIsFrozenForCurrentDraft
                            ) {
                                addExerciseButton
                            }
                        } else {
                            livePeerProgressPanel(draft)
                            if let snapshot = liveWorkoutCoordinator.snapshot,
                               snapshot.room.status == .active {
                                ForEach(snapshot.plan.exercises, id: \.exerciseID) { exercise in
                                    livePeerExercisePanel(exercise, snapshot: snapshot)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, GymTheme.screenHorizontalInset)
                    .padding(.top, GymTheme.screenVerticalInset)
                    .padding(.bottom, GymTheme.screenBottomInset)
                }
                .scrollDismissesKeyboard(.interactively)
                .gymExerciseReorderContainer(
                    exerciseReorder,
                    ids: draft.exercises.map(\.id),
                    isEnabled: canReorderExercises(draft),
                    revision: draft.revision,
                    onMove: { id, _, to in moveExercise(id: id, to: to) }
                )
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if focusedSetField != nil {
                        weightKeyboardDoneBar
                    }
                }
                .onChange(of: nextSetScrollRequest) { _, request in
                    guard let request else { return }
                    // After the recorded row has settled into its new layout. Keyboard focus is
                    // never moved here; if the user started typing meanwhile, the keyboard
                    // scroll below owns the position.
                    Task { @MainActor in
                        try? await Task.sleep(nanoseconds: reduceMotion ? 80_000_000 : 400_000_000)
                        guard nextSetScrollRequest == request,
                              focusedSetField == nil,
                              !setRowVisibility.isFullyVisible(request.setID) else { return }
                        withAnimation(GymMotion.animation(reduceMotion: reduceMotion)) {
                            scrollProxy.scrollTo(request.setID, anchor: .center)
                        }
                    }
                }
                .onChange(of: focusedSetField) { _, field in
                    guard let field else { return }
                    // Once the keyboard and the Done bar have taken their
                    // space, bring the focused set (and its Log button) into
                    // view. One non-animated jump per focus change; scrolling
                    // never alters focus, so this cannot re-trigger itself.
                    Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 350_000_000)
                        guard focusedSetField == field else { return }
                        scrollProxy.scrollTo(field.setID, anchor: .center)
                    }
                }
                }
            } else {
                GymContentUnavailableView {
                    Label(
                        gymText(
                            "Workout unavailable",
                            "Тренування недоступне",
                            "Тренировка недоступна",
                            languageCode: gymCurrentLanguageCode()
                        ),
                        systemImage: "exclamationmark.triangle"
                    )
                } description: {
                    Text(
                        gymText(
                            "The active workout changed or was already completed.",
                            "Активне тренування змінилося або вже завершене.",
                            "Активная тренировка изменилась или уже завершена.",
                            languageCode: gymCurrentLanguageCode()
                        )
                    )
                }
            }
        }
        .sheet(item: $adaptationRequest) { request in
            WorkoutAdaptationSheet(request: request, workoutStore: workoutStore, activeStore: activeWorkoutStore,
                coordinator: liveWorkoutCoordinator)
                .gymSheetPresentation()
        }
        .navigationTitle(
            gymText(
                "Workout",
                "Тренування",
                "Тренировка",
                languageCode: gymCurrentLanguageCode()
            )
        )
        .navigationBarTitleDisplayMode(.inline)
        .task(id: currentDraft.map { Set($0.exercises.map(\.exerciseID)) }) {
            loadPersonalRecordBaselines()
        }
        .task(id: recordedBatchUndo?.id) {
            guard let id = recordedBatchUndo?.id else { return }
            try? await Task.sleep(nanoseconds: RecordedBatchUndo.visibleSeconds * 1_000_000_000)
            guard !Task.isCancelled, recordedBatchUndo?.id == id else { return }
            recordedBatchUndo = nil
        }
        .gymSensoryFeedback(.success, trigger: personalRecordFeedbackTrigger)
        .gymSensoryFeedback(.impact(weight: .medium), trigger: recordFeedbackTrigger)
        .gymSensoryFeedback(.impact(flexibility: .soft), trigger: undoFeedbackTrigger)
        .gymSensoryFeedback(.warning, trigger: deleteFeedbackTrigger)
        .gymSensoryFeedback(.selection, trigger: moveExerciseFeedbackTrigger)
        .gymSensoryFeedback(.error, trigger: errorFeedbackTrigger)
        .gymSensoryFeedback(.warning, trigger: restEndFeedbackTrigger)
        .task(id: currentDraft?.timing?.restingUntil) {
            await fireRestEndFeedback()
        }
        .onReceive(restTimers.$notificationsDenied) { restNotificationsDenied = $0 }
        .task(id: currentDraft?.timing?.restingUntil != nil) {
            await restTimers.refreshNotificationAuthorization()
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(
                    gymText(
                        "Minimize",
                        "Згорнути",
                        "Свернуть",
                        languageCode: gymCurrentLanguageCode()
                    ),
                    action: onClose
                )
                .accessibilityHint(
                    gymText(
                        "Minimizes the screen; the workout keeps running and all changes are already saved",
                        "Згортає екран; тренування продовжує йти, усі зміни вже збережено",
                        "Сворачивает экран; тренировка продолжает идти, все изменения уже сохранены",
                        languageCode: gymCurrentLanguageCode()
                    )
                )
            }
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    if let draft = currentDraft,
                       !liveWorkoutCoordinator.planIsFrozenForCurrentDraft,
                       draft.commitIntent == nil,
                       draft.exercises.contains(where: { $0.sets.contains(where: { !$0.isCompleted }) }) {
                        Menu {
                            ForEach(["equipmentUnavailable", "timeCut", "tooHard"], id: \.self) { reason in
                                Button(WorkoutAdaptationRequest.title(reason)) {
                                    adaptationRequest = WorkoutAdaptationRequest(source: draft, reason: reason, store: workoutStore)
                                }
                            }
                        } label: {
                            Label(
                                gymText(
                                    "Adapt workout",
                                    "Адаптувати тренування",
                                    "Адаптировать тренировку",
                                    languageCode: gymCurrentLanguageCode()
                                ),
                                systemImage: "slider.horizontal.3"
                            )
                        }
                    }
                    Button(role: .destructive) {
                        showingDiscardConfirmation = true
                    } label: {
                        Label(
                            gymText(
                                "Discard workout",
                                "Відкинути тренування",
                                "Удалить тренировку",
                                languageCode: gymCurrentLanguageCode()
                            ),
                            systemImage: "trash"
                        )
                    }
                    .disabled(currentDraft?.commitIntent != nil)
                } label: {
                    Label(
                        gymText(
                            "More workout options",
                            "Інші дії",
                            "Другие действия",
                            languageCode: gymCurrentLanguageCode()
                        ),
                        systemImage: "ellipsis.circle"
                    )
                }
                .accessibilityLabel(
                    gymText(
                        "More workout options",
                        "Інші дії",
                        "Другие действия",
                        languageCode: gymCurrentLanguageCode()
                    )
                )
            }
            ToolbarItem(placement: .confirmationAction) {
                Button {
                    if let draft = currentDraft { requestFinish(draft) }
                } label: {
                    Text(ActiveWorkoutFinishCopy.finishButton(languageCode: gymCurrentLanguageCode()))
                        .fontWeight(.semibold)
                }
                // Subdued while nothing is logged, but tappable: the tap explains why.
                .tint((currentDraft?.completedSetCount ?? 0) == 0 ? GymTheme.textSecondary : GymTheme.primary)
                .disabled(currentDraft == nil || pendingRecordSetID != nil)
            }
        }
        .interactiveDismissDisabled(false)
        .alert(
            gymText(
                "Discard active workout?",
                "Відкинути активне тренування?",
                "Удалить активную тренировку?",
                languageCode: gymCurrentLanguageCode()
            ),
            isPresented: $showingDiscardConfirmation
        ) {
            Button(
                gymText(
                    "Discard workout",
                    "Відкинути тренування",
                    "Удалить тренировку",
                    languageCode: gymCurrentLanguageCode()
                ),
                role: .destructive,
                action: discard
            )
            Button(
                gymText(
                    "Keep workout",
                    "Залишити тренування",
                    "Оставить тренировку",
                    languageCode: gymCurrentLanguageCode()
                ),
                role: .cancel
            ) {}
        } message: {
            Text(
                gymText(
                    "The recorded and planned sets will be removed; saved workout history is not affected.",
                    "Записані й заплановані підходи буде видалено; збережена історія не зміниться.",
                    "Записанные и запланированные подходы будут удалены; сохранённая история не изменится.",
                    languageCode: gymCurrentLanguageCode()
                )
            )
        }
        .alert(
            gymText(
                "Remove exercise?",
                "Видалити вправу?",
                "Удалить упражнение?",
                languageCode: gymCurrentLanguageCode()
            ),
            isPresented: Binding(
                get: { pendingRemoveExerciseID != nil },
                set: { isPresented in if !isPresented { pendingRemoveExerciseID = nil } }
            )
        ) {
            Button(
                gymText("Remove", "Видалити", "Удалить", languageCode: gymCurrentLanguageCode()),
                role: .destructive
            ) {
                if let id = pendingRemoveExerciseID { removeExercise(id: id) }
                pendingRemoveExerciseID = nil
            }
            Button(
                gymText("Cancel", "Скасувати", "Отмена", languageCode: gymCurrentLanguageCode()),
                role: .cancel
            ) {
                pendingRemoveExerciseID = nil
            }
        } message: {
            Text(removeExerciseAlertMessage)
        }
        .alert(
            gymText(
                "Delete set?", "Видалити підхід?", "Удалить подход?",
                languageCode: gymCurrentLanguageCode()
            ),
            isPresented: Binding(
                get: { pendingDeleteRecordedSetID != nil },
                set: { isPresented in if !isPresented { pendingDeleteRecordedSetID = nil } }
            )
        ) {
            Button(
                gymText("Delete", "Видалити", "Удалить", languageCode: gymCurrentLanguageCode()),
                role: .destructive
            ) {
                if let id = pendingDeleteRecordedSetID,
                   let draft = currentDraft,
                   let set = activeSet(id: id) {
                    deleteSet(set, draft: draft)
                }
                pendingDeleteRecordedSetID = nil
            }
            Button(
                gymText("Cancel", "Скасувати", "Отмена", languageCode: gymCurrentLanguageCode()),
                role: .cancel
            ) {
                pendingDeleteRecordedSetID = nil
            }
        } message: {
            Text(deleteRecordedSetAlertMessage)
        }
        .sheet(item: $cueEditTarget) { target in
            ExerciseCueEditorSheet(
                target: target,
                onSave: { raw in
                    let result = ExerciseCueStore().setCue(
                        raw,
                        accountStorageKey: workoutStore.accountStorageKey,
                        identityKey: target.identityKey
                    )
                    if result != .tooMany {
                        applyCueSave(result, identityKey: target.identityKey)
                        cueEditTarget = nil
                    }
                    return result
                },
                onCancel: { cueEditTarget = nil }
            )
        }
        .sheet(isPresented: $showingNoteEditor) {
            WorkoutNoteEditorSheet(
                initialNote: currentDraft?.note,
                onSave: { raw in
                    let message = saveNote(raw)
                    if message == nil { showingNoteEditor = false }
                    return message
                },
                onCancel: { showingNoteEditor = false }
            )
        }
        .sheet(item: $restEditTarget) { target in
            ExerciseRestTimeEditorSheet(
                target: target,
                onSave: { seconds in
                    let result = ExerciseRestTimeStore().setRestSeconds(
                        seconds,
                        accountStorageKey: workoutStore.accountStorageKey,
                        identityKey: target.identityKey
                    )
                    if result != .tooMany {
                        applyRestSave(result, identityKey: target.identityKey)
                        restEditTarget = nil
                    }
                    return result
                },
                onCancel: { restEditTarget = nil }
            )
        }
        .sheet(isPresented: $showingAddExercisePicker, onDismiss: { replacingExerciseBlockID = nil }) {
            ExercisePickerSheet(
                exercises: addableExercises,
                selectedExerciseIDs: [],
                exerciseMediaOwnerKey: workoutStore.accountStorageKey,
                muscleMappings: workoutStore.muscleMappings,
                sessionCounts: addExerciseSessionCounts,
                historySnapshot: {
                    ExercisePickerHistorySnapshot(
                        latestSessionDates: ExercisePickerFrequent.latestSessionDates(
                            from: workoutStore.allExerciseHistory()
                        ),
                        recentExerciseIDs: GymRecentExercises.ids(
                            workouts: workoutStore.workouts,
                            pickerIDs: Set(addableExercises.map(\.id))
                        )
                    )
                },
                title: replacingExerciseBlockID == nil ? nil : gymText(
                    "Replace exercise", "Замінити вправу", "Заменить упражнение",
                    languageCode: gymCurrentLanguageCode()
                ),
                onSelect: { exercise in
                    if let blockID = replacingExerciseBlockID {
                        replaceExercise(blockID: blockID, with: exercise)
                    } else {
                        addExercise(exercise)
                    }
                },
                onCreate: { name in try workoutStore.addExercise(name: name) }
            )
            .gymSheetPresentation(.full)
        }
        .alert(
            ActiveWorkoutFinishCopy.workoutTitle(languageCode: gymCurrentLanguageCode()),
            isPresented: $showingFinishConfirmation
        ) {
            Button(ActiveWorkoutFinishCopy.finishButton(languageCode: gymCurrentLanguageCode())) {
                if let draft = currentDraft { finish(draft) }
            }
            Button(ActiveWorkoutFinishCopy.markAllDoneButton(languageCode: gymCurrentLanguageCode())) {
                recordRemainingAndFinish()
            }
            Button(
                ActiveWorkoutFinishCopy.cancelButton(languageCode: gymCurrentLanguageCode()),
                role: .cancel
            ) {}
        } message: {
            Text(finishConfirmationMessage)
        }
        .alert(
            ActiveWorkoutFinishCopy.watchOverlapTitle(languageCode: gymCurrentLanguageCode()),
            isPresented: $showingWatchOverlapConfirmation
        ) {
            Button(ActiveWorkoutFinishCopy.watchOverlapKeepBothButton(languageCode: gymCurrentLanguageCode())) {
                if let draft = currentDraft { finish(draft, keepingWatchOverlap: true) }
            }
            .keyboardShortcut(.defaultAction)
            Button(
                ActiveWorkoutFinishCopy.watchOverlapDiscardButton(languageCode: gymCurrentLanguageCode()),
                role: .destructive
            ) {
                discard()
            }
            // Like Android's back / outside tap: close the question and stay in the workout.
            Button(
                ActiveWorkoutFinishCopy.cancelButton(languageCode: gymCurrentLanguageCode()),
                role: .cancel
            ) {}
        } message: {
            Text(ActiveWorkoutFinishCopy.watchOverlapMessage(languageCode: gymCurrentLanguageCode()))
        }
        .alert(
            ActiveWorkoutFinishCopy.nothingLoggedTitle(languageCode: gymCurrentLanguageCode()),
            isPresented: $showingNothingLoggedAlert
        ) {
            Button(
                ActiveWorkoutFinishCopy.keepTrainingButton(languageCode: gymCurrentLanguageCode()),
                role: .cancel
            ) {}
            Button(
                gymText(
                    "Discard workout",
                    "Відкинути тренування",
                    "Удалить тренировку",
                    languageCode: gymCurrentLanguageCode()
                ),
                role: .destructive
            ) {
                // Raise the discard confirmation after this alert has started closing.
                DispatchQueue.main.async { showingDiscardConfirmation = true }
            }
        } message: {
            Text(ActiveWorkoutFinishCopy.nothingLoggedMessage(languageCode: gymCurrentLanguageCode()))
        }
        .task(id: workoutStore.accountStorageKey) {
            reloadCues()
            reloadRestTimes()
        }
        .onAppear {
            liveParticipantSelection = .current
            collapseCompletedExercises()
            reconcileRestProjection()
            updateKeepAwake()
#if DEBUG
            presentUIAuditRouteIfRequested()
#endif
        }
        .onChange(of: liveWorkoutCoordinator.attachedRoomID) { _, roomID in
            if roomID == nil { liveParticipantSelection = .current }
        }
        .onChange(of: canEditNoteNow) { _, allowed in
            // A live room or a finish can start while the editor is open; close it like Android does.
            if !allowed { showingNoteEditor = false }
        }
        .onDisappear {
            cancelVoiceCommand()
            GymKeepAwake.update(hold: false, token: keepAwakeToken)
        }
        .onChange(of: keepScreenOn) { _, _ in
            updateKeepAwake()
        }
        .onChange(of: scenePhase) { _, phase in
            updateKeepAwake(scenePhase: phase)
            if phase != .active {
                cancelVoiceCommand()
                // Set fields commit only on focus loss; commit before iOS can kill the app.
                focusedSetField = nil
            }
            if phase == .active {
                Task { await restTimers.refreshNotificationAuthorization() }
            }
        }
    }

    /// Holds the screen awake only while this screen is visible, the switch is on and the app is active.
    private func updateKeepAwake(scenePhase phase: ScenePhase? = nil) {
        GymKeepAwake.update(
            hold: GymKeepAwake.shouldHoldScreen(enabled: keepScreenOn, scenePhase: phase ?? scenePhase),
            token: keepAwakeToken
        )
    }

#if DEBUG
    /// UI-audit: presents the sheet/dialog requested by `-uiAuditRoute` once, after
    /// the screen settles. Dialogs target the first exercise/set; nothing is confirmed.
    private func presentUIAuditRouteIfRequested() {
        let routes: [UIAuditRoute] = [
            .workoutAdaptation, .finishExerciseDialog, .finishWorkoutDialog,
            .discardActiveWorkoutDialog, .removeExerciseDialog, .deleteSetDialog,
            .watchOverlapDialog, .finishWorkoutOverlap
        ]
        guard let route = UIAuditRouter.shared.consume(anyOf: routes) else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(700))
            guard let draft = currentDraft else { return }
            switch route {
            case .workoutAdaptation:
                adaptationRequest = WorkoutAdaptationRequest(
                    source: draft, reason: "timeCut", store: workoutStore
                )
            case .finishExerciseDialog:
                pendingFinishExerciseID = draft.exercises.first { $0.sets.contains { !$0.isCompleted } }?.id
            case .finishWorkoutDialog:
                showingFinishConfirmation = true
            case .discardActiveWorkoutDialog:
                showingDiscardConfirmation = true
            case .removeExerciseDialog:
                pendingRemoveExerciseID = draft.exercises.first?.id
            case .deleteSetDialog:
                pendingDeleteRecordedSetID = draft.exercises.first?.sets.first?.id
            case .watchOverlapDialog:
                seedUIAuditOverlappingImport(draft)
                finish(draft)
            case .finishWorkoutOverlap:
                seedUIAuditOverlappingImport(draft)
                showingFinishConfirmation = true
                try? await Task.sleep(for: .seconds(3))
                // Same order as the alert's Finish button: the alert closes and its action runs.
                guard showingFinishConfirmation, let settled = currentDraft else { return }
                showingFinishConfirmation = false
                finish(settled)
            default:
                break
            }
        }
    }

    /// UI-audit: adds one Apple Health workout covering the draft's start, so finishing asks
    /// about the overlap. Reused when it already exists; never confirms anything.
    private func seedUIAuditOverlappingImport(_ draft: ActiveWorkoutDraft) {
        let note = HealthImportRules.buildNote(
            type: "traditionalStrengthTraining",
            durationSeconds: 3_600,
            gymCalories: 300,
            averageHeartRate: 120,
            maximumHeartRate: 150,
            languageCode: gymCurrentLanguageCode()
        )
        guard ActiveWorkoutWatchOverlap.coveringWorkout(
            draftStartedAt: draft.startedAt,
            finishedAt: max(Date(), draft.lastModifiedAt),
            workouts: workoutStore.workouts
        ) == nil else { return }
        do {
            _ = try workoutStore.createImportedActivityWorkout(
                date: draft.startedAt,
                note: note,
                durationSeconds: 3_600,
                gymCalories: 300,
                averageHeartRate: 120,
                maximumHeartRate: 150
            )
        } catch {
            UIAuditLaunch.log("overlap seed failed: \(gymErrorMessage(error))")
        }
    }
#endif

    private var currentDraft: ActiveWorkoutDraft? {
        guard let draft = activeWorkoutStore.draft, draft.id == draftID else { return nil }
        return draft
    }

    private func progressPanel(_ draft: ActiveWorkoutDraft) -> some View {
        let exerciseName = currentExerciseDisplayName(draft)
        return GymHeroPanel(
            contentPadding: EdgeInsets(top: 18, leading: 18, bottom: 18, trailing: 18)
        ) {
            VStack(alignment: .leading, spacing: 10) {
                if draft.commitIntent != nil {
                    Text(
                        gymText(
                            "Completion is safely locked. Retry Finish to confirm history and clear this screen.",
                            "Завершення безпечно зафіксовано. Повторіть завершення, щоб підтвердити історію й закрити цей екран.",
                            "Завершение безопасно зафиксировано. Повторите завершение, чтобы подтвердить историю и закрыть этот экран.",
                            languageCode: gymCurrentLanguageCode()
                        )
                    )
                    .font(.subheadline)
                    .foregroundStyle(GymTheme.onHeroSecondary)
                }

                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let elapsed = draft.totalElapsedSeconds(at: context.date)
                    let heroLayout: AnyLayout = dynamicTypeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                        : AnyLayout(HStackLayout(alignment: .center, spacing: 16))
                    heroLayout {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(GymTheme.secondary)
                                    .frame(width: 7, height: 7)
                                Text(
                                    gymText(
                                        "In progress",
                                        "Триває",
                                        "Идёт",
                                        languageCode: gymCurrentLanguageCode()
                                    )
                                )
                                .font(.caption.weight(.semibold))
                            }
                            .foregroundStyle(GymTheme.onHeroSecondary)

                            Text(Self.clock(elapsed))
                                .gymScaledFont(size: 36, weight: .semibold, relativeTo: .largeTitle, monospacedDigit: true, maxScale: 1.6)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                                .foregroundStyle(GymTheme.onHero)

                            if let volumeLine = heroVolumeLine(draft) {
                                Text(volumeLine)
                                    .font(.caption.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(GymTheme.onHeroSecondary)
                                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                                    .minimumScaleFactor(0.8)
                                    .fixedSize(horizontal: false, vertical: dynamicTypeSize.isAccessibilitySize)
                            }

                            if let remaining = RemainingWorkoutEstimate.estimate(draft: draft) {
                                Text(RemainingWorkoutEstimate.text(remaining, languageCode: gymCurrentLanguageCode()))
                                    .font(.caption.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(GymTheme.onHeroSecondary)
                                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }

                            if let exerciseName {
                                Text(
                                    gymText(
                                        "Now: \(exerciseName)",
                                        "Зараз: \(exerciseName)",
                                        "Сейчас: \(exerciseName)",
                                        languageCode: gymCurrentLanguageCode()
                                    )
                                )
                                .font(.caption)
                                .foregroundStyle(GymTheme.onHeroSecondary)
                                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                                .fixedSize(horizontal: false, vertical: dynamicTypeSize.isAccessibilitySize)
                            }
                        }

                        if !dynamicTypeSize.isAccessibilitySize {
                            Spacer(minLength: 8)
                        }

                        ZStack {
                            Circle()
                                .stroke(GymTheme.heroOutline, lineWidth: 7)
                            Circle()
                                .trim(
                                    from: 0,
                                    to: min(1, Double(draft.completedSetCount) / Double(max(1, draft.plannedSetCount)))
                                )
                                .stroke(GymTheme.heroAccent, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                                .animation(reduceMotion ? nil : GymMotion.gentle, value: draft.completedSetCount)
                            VStack(spacing: 1) {
                                Text("\(draft.completedSetCount)/\(draft.plannedSetCount)")
                                    .gymScaledFont(size: 17, weight: .semibold, relativeTo: .headline, monospacedDigit: true, maxScale: 1.3)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.6)
                                    .foregroundStyle(GymTheme.onHero)
                                    .contentTransition(reduceMotion ? .identity : .numericText())
                                    .animation(
                                        reduceMotion ? nil : GymMotion.standard,
                                        value: draft.completedSetCount
                                    )
                                Text(
                                    gymText(
                                        "sets",
                                        "підх.",
                                        "подх.",
                                        languageCode: gymCurrentLanguageCode()
                                    )
                                )
                                .gymScaledFont(size: 11, relativeTo: .caption2, maxScale: 1.3)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                                .foregroundStyle(GymTheme.onHeroSecondary)
                            }
                            .padding(.horizontal, 6)
                        }
                        .gymScaledFrame(width: 68, height: 68, relativeTo: .headline, maxScale: 1.3)
                        .accessibilityHidden(true)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(
                        heroAccessibilitySummary(
                            elapsed: elapsed,
                            draft: draft,
                            exerciseName: exerciseName
                        )
                    )
                }
            }
        }
    }

    /// First exercise with at least one uncompleted set, i.e. the exercise
    /// shown in the hero card's "Now: …" caption.
    private func currentExerciseDisplayName(_ draft: ActiveWorkoutDraft) -> String? {
        guard let exercise = draft.exercises.first(where: { $0.sets.contains(where: { !$0.isCompleted }) }) else {
            return nil
        }
        guard let stored = workoutStore.exercise(id: exercise.exerciseID) else { return nil }
        return gymExerciseName(stored)
    }

    /// "Volume: 1,250 kg" for the sets logged so far, or nil while nothing weighted is logged
    /// (bodyweight sets add 0), so the hero shows no empty "0 kg" line.
    private func heroVolumeLine(_ draft: ActiveWorkoutDraft) -> String? {
        let volume = draft.completedVolume
        guard volume >= 1.0 else { return nil }
        let text = gymHeroVolumeText(volume, languageCode: gymCurrentLanguageCode())
        return gymText(
            "Volume: \(text)",
            "Обсяг: \(text)",
            "Объём: \(text)",
            languageCode: gymCurrentLanguageCode()
        )
    }

    /// "Прошло 14:40, выполнено 3 из 15 подходов, сейчас жим…" — the hero
    /// card's single combined accessibility element.
    private func heroAccessibilitySummary(
        elapsed: TimeInterval,
        draft: ActiveWorkoutDraft,
        exerciseName: String?
    ) -> String {
        let clock = Self.clock(elapsed)
        var base = gymText(
            "Elapsed \(clock), \(setsProgressSummary(draft)) done",
            "Минуло \(clock), \(setsProgressSummary(draft)) виконано",
            "Прошло \(clock), выполнено \(setsProgressSummary(draft))",
            languageCode: gymCurrentLanguageCode()
        )
        if let volumeLine = heroVolumeLine(draft) {
            base += ", \(volumeLine)"
        }
        if let remaining = RemainingWorkoutEstimate.estimate(draft: draft) {
            base += ", " + RemainingWorkoutEstimate.accessibilityText(
                remaining,
                languageCode: gymCurrentLanguageCode()
            )
        }
        guard let exerciseName else { return base }
        return base + gymText(
            ", now: \(exerciseName)",
            ", зараз: \(exerciseName)",
            ", сейчас: \(exerciseName)",
            languageCode: gymCurrentLanguageCode()
        )
    }

    /// "0 of 15 sets" / "0 з 15 підходів" / "0 из 15 подходов", pluralized
    /// against the planned total via `gymCount`.
    private func setsProgressSummary(_ draft: ActiveWorkoutDraft) -> String {
        let totalWord = gymCount(
            draft.plannedSetCount,
            englishOne: "set",
            englishMany: "sets",
            ukrainianOne: "підхід",
            ukrainianFew: "підходи",
            ukrainianMany: "підходів",
            languageCode: gymCurrentLanguageCode()
        )
        return gymText(
            "\(draft.completedSetCount) of \(totalWord)",
            "\(draft.completedSetCount) з \(totalWord)",
            "\(draft.completedSetCount) из \(totalWord)",
            languageCode: gymCurrentLanguageCode()
        )
    }

    private func livePeerPanel(_ draft: ActiveWorkoutDraft) -> some View {
        let peer = liveWorkoutCoordinator.peerProgress
        let completed = peer?.completedSets.count ?? 0
        let peerName = liveWorkoutCoordinator.peerDisplayName ?? gymText(
            "Friend",
            "Друг",
            "Друг",
            languageCode: gymCurrentLanguageCode()
        )
        let lanes = liveWorkoutCoordinator.exerciseLaneSummaries
        let lensShape = UnevenRoundedRectangle(
            topLeadingRadius: 26,
            bottomLeadingRadius: 26,
            bottomTrailingRadius: 42,
            topTrailingRadius: 54,
            style: .continuous
        )
        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: GymTheme.Spacing.medium) {
                HStack(alignment: .top, spacing: GymTheme.Spacing.medium) {
                    VStack(alignment: .leading, spacing: GymTheme.Spacing.xSmall) {
                        Text(
                            gymText(
                                "Spotter lens",
                                "Споттер-лінза",
                                "Споттер-линза",
                                languageCode: gymCurrentLanguageCode()
                            )
                        )
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(GymTheme.primary)

                        Text(
                            gymText(
                                "Live with \(peerName)",
                                "Наживо з \(peerName)",
                                "Вживую с \(peerName)",
                                languageCode: gymCurrentLanguageCode()
                            )
                        )
                        .font(GymTheme.TypeScale.heroTitle)
                        .foregroundStyle(GymTheme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    }

                    Spacer(minLength: GymTheme.Spacing.xSmall)

                    Image(systemName: peer?.finishedAt == nil
                        ? "wave.3.right.circle.fill"
                        : "checkmark.circle.fill")
                        .font(.title2)
                        .foregroundStyle(peer?.finishedAt == nil ? GymTheme.primary : GymTheme.secondary)
                        .accessibilityHidden(true)
                }

                spotterProgressLine(
                    label: gymText(
                        "You",
                        "Ви",
                        "Вы",
                        languageCode: gymCurrentLanguageCode()
                    ),
                    completed: draft.completedSetCount,
                    total: draft.plannedSetCount,
                    accent: GymTheme.primary
                )
                spotterProgressLine(
                    label: peerName,
                    completed: completed,
                    total: draft.plannedSetCount,
                    accent: GymTheme.secondary
                )

                Text(
                    peer?.finishedAt == nil
                        ? gymText(
                            "Each recorded set appears in its own lane. The shared plan stays frozen for both athletes.",
                            "Кожен записаний підхід з’являється у своїй доріжці. Спільний план зафіксований для обох спортсменів.",
                            "Каждый записанный подход появляется в своей дорожке. Общий план зафиксирован для обоих спортсменов.",
                            languageCode: gymCurrentLanguageCode()
                        )
                        : gymText(
                            "Your friend finished. Your local progress remains safe until you finish too.",
                            "Друг завершив. Локальний прогрес залишається в безпеці, доки ви теж не завершите.",
                            "Друг завершил. Локальный прогресс остаётся в безопасности, пока вы тоже не завершите.",
                            languageCode: gymCurrentLanguageCode()
                        )
                )
                .font(.caption)
                .foregroundStyle(GymTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(GymTheme.Spacing.large)

            if !lanes.isEmpty {
                Divider()
                    .overlay(GymTheme.outlineSoft)

                ForEach(Array(lanes.enumerated()), id: \.element.id) { index, lane in
                    liveExerciseLane(lane, peerName: peerName)
                    if index < lanes.count - 1 {
                        Divider()
                            .padding(.leading, GymTheme.Spacing.large)
                            .overlay(GymTheme.outlineSoft)
                    }
                }
            }
        }
        .background {
            lensShape.fill(GymTheme.surface)
        }
        .overlay {
            lensShape.strokeBorder(
                GymTheme.primary.opacity(0.24),
                lineWidth: GymTheme.hairlineWidth
            )
        }
        .overlay(alignment: .leading) {
            Capsule()
                .fill(GymTheme.primary)
                .frame(width: 4)
                .padding(.leading, 5)
                .padding(.vertical, GymTheme.Spacing.large)
                .accessibilityHidden(true)
        }
        .clipShape(lensShape)
        .accessibilityElement(children: .contain)
    }

    private var liveParticipantTabs: some View {
        let selfName = liveWorkoutCoordinator.selfDisplayName ?? gymText(
            "You",
            "Ви",
            "Вы",
            languageCode: gymCurrentLanguageCode()
        )
        let peerName = liveWorkoutCoordinator.peerDisplayName ?? gymText(
            "Friend",
            "Друг",
            "Друг",
            languageCode: gymCurrentLanguageCode()
        )
        return GymSegmentedControl(
            gymText(
                "Participant",
                "Учасник",
                "Участник",
                languageCode: gymCurrentLanguageCode()
            ),
            selection: $liveParticipantSelection,
            options: [
                (.current, selfName),
                (.peer, peerName)
            ]
        )
    }

    private func livePeerProgressPanel(_ draft: ActiveWorkoutDraft) -> some View {
        let peer = liveWorkoutCoordinator.peerProgress
        let peerName = liveWorkoutCoordinator.peerDisplayName ?? gymText(
            "Friend",
            "Друг",
            "Друг",
            languageCode: gymCurrentLanguageCode()
        )
        let completed = peer?.completedSets.count ?? 0
        return GymHeroPanel {
            VStack(alignment: .leading, spacing: GymTheme.Spacing.medium) {
                Text(peerName)
                    .font(GymTheme.TypeScale.heroTitle)
                    .foregroundStyle(GymTheme.onHero)
                HStack(spacing: GymTheme.Spacing.small) {
                    Image(systemName: peer?.finishedAt == nil
                        ? "wave.3.right.circle.fill"
                        : "checkmark.circle.fill")
                    Text(peer?.finishedAt == nil
                        ? "\(completed) / \(draft.plannedSetCount)"
                        : gymText(
                            "Finished",
                            "Завершено",
                            "Завершено",
                            languageCode: gymCurrentLanguageCode()
                        ))
                }
                .font(.headline.monospacedDigit())
                .foregroundStyle(GymTheme.onHero)
                Text(gymText(
                    "Live progress · Read only",
                    "Прогрес спільного тренування · Лише перегляд",
                    "Прогресс совместной тренировки · Только просмотр",
                    languageCode: gymCurrentLanguageCode()
                ))
                .font(.subheadline)
                .foregroundStyle(GymTheme.onHeroSecondary)
                Text(liveWorkoutCoordinator.liveConnectionMode.caption(
                    pendingCount: liveWorkoutCoordinator.livePendingOperationCount,
                    languageCode: gymCurrentLanguageCode()
                ))
                .font(.footnote)
                .foregroundStyle(GymTheme.onHeroSecondary)
            }
        }
    }

    private func livePeerExercisePanel(
        _ exercise: LiveWorkoutPlanExercise,
        snapshot: LiveWorkoutSnapshot
    ) -> some View {
        let completedByID = Dictionary(
            uniqueKeysWithValues: snapshot.peerParticipant?.progress?.completedSets.map {
                ($0.setID, $0)
            } ?? []
        )
        return GymPanel {
            VStack(alignment: .leading, spacing: GymTheme.Spacing.medium) {
                Text(BuiltInExerciseCatalog.displayName(
                    catalogKey: exercise.catalogKey,
                    rawName: exercise.name,
                    languageCode: gymCurrentLanguageCode()
                ))
                .font(.headline)
                ForEach(Array(exercise.sets.enumerated()), id: \.element.setID) { index, planned in
                    let completed = completedByID[planned.setID]
                    HStack(spacing: GymTheme.Spacing.medium) {
                        Text(gymText(
                            "Set \(index + 1)",
                            "Підхід \(index + 1)",
                            "Подход \(index + 1)",
                            languageCode: gymCurrentLanguageCode()
                        ))
                        .foregroundStyle(GymTheme.textSecondary)
                        Spacer()
                        Text(completed.map {
                            gymWeightRepsText(weight: $0.weight, reps: $0.reps)
                        } ?? gymText(
                            "Not logged · \(gymWeightRepsText(weight: planned.weight, reps: planned.reps))",
                            "Не записано · \(gymWeightRepsText(weight: planned.weight, reps: planned.reps))",
                            "Не записано · \(gymWeightRepsText(weight: planned.weight, reps: planned.reps))",
                            languageCode: gymCurrentLanguageCode()
                        ))
                        .monospacedDigit()
                        .foregroundStyle(completed == nil ? GymTheme.textSecondary : GymTheme.textPrimary)
                    }
                    .font(.subheadline)
                }
            }
        }
    }

    private func spotterProgressLine(
        label: String,
        completed: Int,
        total: Int,
        accent: Color
    ) -> some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: GymTheme.Spacing.xSmall) {
                    HStack(alignment: .firstTextBaseline, spacing: GymTheme.Spacing.small) {
                        Text(label)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(GymTheme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: GymTheme.Spacing.small)
                        Text("\(completed)/\(total)")
                            .font(GymTheme.TypeScale.utility)
                            .foregroundStyle(GymTheme.textPrimary)
                    }
                    ProgressView(value: Double(completed), total: Double(max(1, total)))
                        .tint(accent)
                }
            } else {
                HStack(spacing: GymTheme.Spacing.small) {
                    Text(label)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(GymTheme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(width: 72, alignment: .leading)

                    ProgressView(value: Double(completed), total: Double(max(1, total)))
                        .tint(accent)

                    Text("\(completed)/\(total)")
                        .font(GymTheme.TypeScale.utility)
                        .foregroundStyle(GymTheme.textPrimary)
                        .frame(minWidth: 42, alignment: .trailing)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue("\(completed) / \(total)")
    }

    private func liveExerciseLane(
        _ lane: LiveWorkoutExerciseLaneSummary,
        peerName: String
    ) -> some View {
        let displayName = BuiltInExerciseCatalog.displayName(
            catalogKey: lane.catalogKey,
            rawName: lane.name,
            languageCode: gymCurrentLanguageCode()
        )
        let selfCompleted = lane.selfCompleted.lazy.filter { $0 }.count
        return VStack(alignment: .leading, spacing: GymTheme.Spacing.small) {
            HStack(alignment: .firstTextBaseline, spacing: GymTheme.Spacing.small) {
                Text(displayName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(GymTheme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: GymTheme.Spacing.xSmall)
                Text("\(selfCompleted)/\(lane.selfCompleted.count)")
                    .font(GymTheme.TypeScale.utility)
                    .foregroundStyle(GymTheme.textSecondary)
            }
            liveSetLane(
                label: gymText(
                    "You",
                    "Ви",
                    "Вы",
                    languageCode: gymCurrentLanguageCode()
                ),
                completed: lane.selfCompleted,
                accent: GymTheme.primary
            )
            liveSetLane(
                label: peerName,
                completed: lane.peerCompleted,
                accent: GymTheme.secondary
            )
        }
        .padding(.horizontal, GymTheme.Spacing.large)
        .padding(.vertical, GymTheme.Spacing.medium)
        .accessibilityElement(children: .contain)
    }

    private func liveSetLane(label: String, completed: [Bool], accent: Color) -> some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: GymTheme.Spacing.xSmall) {
                    Text(label)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(GymTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    liveSetIndicators(completed: completed, accent: accent)
                }
            } else {
                HStack(spacing: 8) {
                    Text(label)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(GymTheme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(width: 72, alignment: .leading)
                    liveSetIndicators(completed: completed, accent: accent)
                }
            }
        }
    }

    private func liveSetIndicators(completed: [Bool], accent: Color) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(completed.indices, id: \.self) { index in
                    ZStack {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(completed[index] ? accent.opacity(0.14) : GymTheme.surfaceVariant.opacity(0.62))
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(
                                completed[index] ? accent.opacity(0.72) : GymTheme.outlineSoft,
                                lineWidth: completed[index] ? 1.25 : GymTheme.hairlineWidth
                            )
                        if completed[index] {
                            Image(systemName: "checkmark")
                                .font(.caption2.bold())
                                .foregroundStyle(accent)
                        } else {
                            Text("\(index + 1)")
                                .font(.caption2.monospacedDigit().weight(.semibold))
                                .foregroundStyle(GymTheme.textSecondary)
                        }
                    }
                    .gymScaledFrame(width: 28, height: 25, relativeTo: .caption2)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(
                        gymText(
                            "Set \(index + 1)",
                            "Підхід \(index + 1)",
                            "Подход \(index + 1)",
                            languageCode: gymCurrentLanguageCode()
                        )
                    )
                    .accessibilityValue(
                        completed[index]
                            ? gymText(
                                "Recorded",
                                "Записано",
                                "Записано",
                                languageCode: gymCurrentLanguageCode()
                            )
                            : gymText(
                                "Planned",
                                "Заплановано",
                                "Запланировано",
                                languageCode: gymCurrentLanguageCode()
                            )
                    )
                }
            }
        }
    }

    private func exercisePanel(
        _ exercise: ActiveWorkoutExercise,
        draft: ActiveWorkoutDraft
    ) -> some View {
        let storedExercise = workoutStore.exercise(id: exercise.exerciseID)
        let exerciseName = storedExercise.map { gymExerciseName($0) } ?? gymText(
            "Unavailable exercise",
            "Недоступна вправа",
            "Недоступное упражнение",
            languageCode: gymCurrentLanguageCode()
        )
        let completedCount = exercise.sets.lazy.filter(\.isCompleted).count
        let fullyCompleted = completedCount == exercise.sets.count
        let currentExerciseID = draft.exercises.first(where: { candidate in
            candidate.sets.contains(where: { !$0.isCompleted })
        })?.id
        let isCurrent = currentExerciseID == exercise.id
        let isCollapsed = collapsedExerciseIDs.contains(exercise.id)
        let setCountPhrase = gymCount(
            exercise.sets.count,
            englishOne: "set",
            englishMany: "sets",
            ukrainianOne: "підхід",
            ukrainianFew: "підходи",
            ukrainianMany: "підходів",
            languageCode: gymCurrentLanguageCode()
        )
        let canMoveExercise = activeWorkoutCanRemoveExercise(
            exerciseCount: draft.exercises.count,
            hasCommitIntent: draft.commitIntent != nil,
            isLivePlanFrozen: liveWorkoutCoordinator.planIsFrozenForCurrentDraft
        )
        let exerciseIndex = draft.exercises.firstIndex(where: { $0.id == exercise.id })
        let onMoveUp: (() -> Void)? = canMoveExercise && (exerciseIndex ?? 0) > 0
            ? { moveExercise(exercise, by: -1) } : nil
        let onMoveDown: (() -> Void)? = canMoveExercise && (exerciseIndex ?? draft.exercises.count - 1) < draft.exercises.count - 1
            ? { moveExercise(exercise, by: 1) } : nil
        let cueKey = cueIdentityKey(exercise, storedExercise: storedExercise)
        let cue = cueKey.flatMap { exerciseCues[$0] }
        let cueTarget = cueKey.map {
            ExerciseCueEditTarget(identityKey: $0, exerciseName: exerciseName, currentCue: cue)
        }
        let restTarget = cueKey.map {
            ExerciseRestEditTarget(
                identityKey: $0,
                exerciseName: exerciseName,
                customSeconds: exerciseRestTimes[$0],
                defaultSeconds: defaultRestDurationSeconds(for: exercise)
            )
        }
        return GymExerciseCard(
            name: exerciseName,
            highlighted: isCurrent,
            compact: true,
            isCollapsed: isCollapsed,
            accessibilityValueText: "\(completedCount) / \(exercise.sets.count)"
                + (cue.map { ", \(gymExerciseCueLabel()): \($0)" } ?? ""),
            onToggle: {
                withAnimation(GymMotion.animation(GymMotion.quick, reduceMotion: reduceMotion)) {
                    if isCollapsed { collapsedExerciseIDs.remove(exercise.id) }
                    else { collapsedExerciseIDs.insert(exercise.id) }
                }
            },
            onMoveUp: onMoveUp,
            onMoveDown: onMoveDown,
            // No drag grip on the compact header: reordering is the menu's Move up / Move down.
            reorderHandle: nil,
            media: {
                if let storedExercise {
                    ExerciseMediaButton(
                        rawExerciseName: storedExercise.name,
                        catalogKey: storedExercise.catalogKey,
                        exerciseID: storedExercise.id,
                        ownerKey: workoutStore.accountStorageKey,
                        editable: ExerciseMediaPresentation.isEditable(on: .activeWorkout),
                        width: 48,
                        height: 48,
                        playOverlayDiameter: 18,
                        cornerRadius: 10
                    )
                }
            },
            info: {
                if let cue {
                    Text(cue)
                        .font(.caption)
                        .foregroundStyle(GymTheme.textSecondary)
                        .lineLimit(1)
                }
                if isCollapsed {
                    Label(
                        "\(completedCount) / \(exercise.sets.count)",
                        systemImage: fullyCompleted
                            ? "checkmark.seal.fill"
                            : "circle.dotted"
                    )
                    .font(.subheadline.monospacedDigit().weight(.bold))
                    .foregroundStyle(
                        fullyCompleted ? GymTheme.secondary : GymTheme.textSecondary
                    )
                    if !isCurrent {
                        Text(
                            fullyCompleted
                                ? gymText(
                                    "Completed", "Завершено", "Завершено",
                                    languageCode: gymCurrentLanguageCode()
                                )
                                : gymText(
                                    "Up next · \(setCountPhrase)",
                                    "Далі · \(setCountPhrase)",
                                    "Далее · \(setCountPhrase)",
                                    languageCode: gymCurrentLanguageCode()
                                )
                        )
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(GymTheme.textSecondary)
                    }
                } else {
                    Text(exerciseSetSubtitle(exercise: exercise, draft: draft))
                        .font(.caption)
                        .foregroundStyle(GymTheme.textSecondary)
                        .lineLimit(1)
                }
            },
            overflow: {
                if activeWorkoutCanRemoveExercise(
                    exerciseCount: draft.exercises.count,
                    hasCommitIntent: draft.commitIntent != nil,
                    isLivePlanFrozen: liveWorkoutCoordinator.planIsFrozenForCurrentDraft
                ) {
                    exerciseOverflowMenu(exercise, onMoveUp: onMoveUp, onMoveDown: onMoveDown, cueTarget: cueTarget, restTarget: restTarget)
                } else if let cueTarget {
                    // Nothing to move or remove (a lone exercise, a live room): the menu only carries the cue.
                    Menu {
                        if draft.commitIntent == nil,
                           !liveWorkoutCoordinator.planIsFrozenForCurrentDraft,
                           ActiveWorkoutStore.exerciseCanBeReplaced(exercise) {
                            replaceMenuButton(exercise)
                        }
                        cueMenuButton(cueTarget)
                        if let restTarget { restMenuButton(restTarget) }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(GymTheme.textSecondary)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel(
                        gymText(
                            "More exercise options", "Інші дії з вправою", "Другие действия с упражнением",
                            languageCode: gymCurrentLanguageCode()
                        )
                    )
                }
            },
            content: {
                if !isCollapsed, let ghost = friendGhost(for: exercise, storedExercise: storedExercise) {
                    Label(
                        FriendGhosts.line(for: ghost, languageCode: gymCurrentLanguageCode()),
                        systemImage: "person.2.fill"
                    )
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(GymTheme.textSecondary)
                    .lineLimit(2)
                }

                if !isCollapsed {
                    let currentID = currentSetID(in: draft)
                    // Tight inner stack: the outer card's spacing: 14 is meant
                    // for header/rows-block/footer, not between every single
                    // row and divider — nesting the rows here keeps each row's
                    // own vertical padding as the only gap between them.
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(exercise.sets.enumerated()), id: \.element.id) { index, set in
                            setRow(
                                set,
                                position: index,
                                exercise: exercise,
                                exerciseName: exerciseName,
                                draft: draft
                            )
                            .onScrollVisibilityChange(threshold: 0.99) { isFullyVisible in
                                setRowVisibility.update(set.id, isFullyVisible: isFullyVisible)
                            }
                            // A thin divider between two plain (upcoming/completed)
                            // rows only — the current set's own tinted card already
                            // separates itself visually, so no divider hugs it.
                            if index < exercise.sets.count - 1,
                               set.id != currentID,
                               exercise.sets[index + 1].id != currentID {
                                Divider().overlay(GymTheme.outlineSoft)
                            }
                        }
                    }

                    // At accessibility sizes the two actions stack, so neither label has to
                    // squeeze beside the other and stretch the whole card past the gutter.
                    let footerLayout: AnyLayout = dynamicTypeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(spacing: 8))
                        : AnyLayout(HStackLayout(spacing: 8))
                    footerLayout {
                        GymDashedAddButton(
                            title: gymText(
                                "+ Set",
                                "+ Підхід",
                                "+ Подход",
                                languageCode: gymCurrentLanguageCode()
                            ),
                            accessibilityLabelText: gymText(
                                "Add set",
                                "Додати підхід",
                                "Добавить подход",
                                languageCode: gymCurrentLanguageCode()
                            ),
                            disabled: activeWorkoutStructuralActionsAreDisabled(
                                hasStoredExercise: storedExercise != nil,
                                hasCommitIntent: draft.commitIntent != nil,
                                isLivePlanFrozen: liveWorkoutCoordinator.planIsFrozenForCurrentDraft
                            )
                        ) {
                            appendSet(to: exercise)
                        }

                        Button {
                            beginFinishExercise(exercise, draft: draft)
                        } label: {
                            Text(
                                gymText(
                                    "Done",
                                    "Готово",
                                    "Готово",
                                    languageCode: gymCurrentLanguageCode()
                                )
                            )
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(GymTheme.primary)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(GymTheme.primary.opacity(0.15), in: Capsule())
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(
                            gymText(
                                "Done with exercise",
                                "Готово з вправою",
                                "Готово с упражнением",
                                languageCode: gymCurrentLanguageCode()
                            )
                        )
                        .disabled(
                            activeWorkoutStructuralActionsAreDisabled(
                                hasStoredExercise: storedExercise != nil,
                                hasCommitIntent: draft.commitIntent != nil,
                                isLivePlanFrozen: liveWorkoutCoordinator.planIsFrozenForCurrentDraft
                            )
                        )
                        // Attached here (not at the screen root) so iOS anchors
                        // the confirmation to this Finish button.
                        .confirmationDialog(
                            ActiveWorkoutFinishCopy.exerciseTitle(languageCode: gymCurrentLanguageCode()),
                            isPresented: finishExerciseConfirmationBinding(for: exercise),
                            titleVisibility: .visible
                        ) {
                            finishExerciseDialogActions
                        } message: {
                            Text(ActiveWorkoutFinishCopy.exerciseMessage(
                                unlogged: pendingFinishExerciseUnrecordedCount,
                                languageCode: gymCurrentLanguageCode()
                            ))
                        }
                    }
                }
            }
        )
    }

    @ViewBuilder
    private func setRow(
        _ set: ActiveWorkoutSet,
        position: Int,
        exercise: ActiveWorkoutExercise,
        exerciseName: String,
        draft: ActiveWorkoutDraft
    ) -> some View {
        let isCurrent = currentSetID(in: draft) == set.id
        if set.isCompleted {
            completedSetRow(
                set,
                position: position,
                exercise: exercise,
                exerciseName: exerciseName,
                draft: draft
            )
            .transition(.opacity)
        } else if isCurrent {
            currentSetRow(set, position: position, exercise: exercise, exerciseName: exerciseName, draft: draft)
                .transition(.opacity)
        } else {
            upcomingSetRow(set, position: position, exercise: exercise, exerciseName: exerciseName, draft: draft)
                .transition(.opacity)
        }
    }

    /// Overflow (ellipsis) menu in the exercise header. Rendered only while the
    /// plan is editable; the destructive action asks for confirmation first.
    private func exerciseOverflowMenu(
        _ exercise: ActiveWorkoutExercise,
        onMoveUp: (() -> Void)?,
        onMoveDown: (() -> Void)?,
        cueTarget: ExerciseCueEditTarget? = nil,
        restTarget: ExerciseRestEditTarget? = nil
    ) -> some View {
        GymExerciseOverflowMenu(
            onRemove: { pendingRemoveExerciseID = exercise.id },
            extraItems: {
                GymExerciseMoveMenuItems(onMoveUp: onMoveUp, onMoveDown: onMoveDown)
                if ActiveWorkoutStore.exerciseCanBeReplaced(exercise) { replaceMenuButton(exercise) }
                if let cueTarget { cueMenuButton(cueTarget) }
                if let restTarget { restMenuButton(restTarget) }
            }
        )
    }

    /// "Replace exercise" item of the exercise menu; opens the add-exercise picker for this
    /// block. Offered only while none of the block's sets is recorded (callers check that).
    private func replaceMenuButton(_ exercise: ActiveWorkoutExercise) -> some View {
        Button {
            replacingExerciseBlockID = exercise.id
            showingAddExercisePicker = true
        } label: {
            Label(
                gymText(
                    "Replace exercise", "Замінити вправу", "Заменить упражнение",
                    languageCode: gymCurrentLanguageCode()
                ),
                systemImage: "arrow.left.arrow.right"
            )
        }
    }

    /// "Add cue" / "Edit cue" item of the exercise menu; opens the cue editor sheet.
    private func cueMenuButton(_ target: ExerciseCueEditTarget) -> some View {
        Button {
            cueEditTarget = target
        } label: {
            Label(
                target.currentCue == nil
                    ? gymText("Add cue", "Додати підказку", "Добавить подсказку", languageCode: gymCurrentLanguageCode())
                    : gymText("Edit cue", "Змінити підказку", "Изменить подсказку", languageCode: gymCurrentLanguageCode()),
                systemImage: "pin"
            )
        }
    }

    /// "Rest time…" item of the exercise menu; opens the rest picker sheet.
    private func restMenuButton(_ target: ExerciseRestEditTarget) -> some View {
        Button {
            restEditTarget = target
        } label: {
            Label(
                gymText("Rest time…", "Час відпочинку…", "Время отдыха…", languageCode: gymCurrentLanguageCode()),
                systemImage: "timer"
            )
        }
    }

    /// The exercise's stable identity for its cue (the friend-ghost key), or nil when it has no name.
    private func cueIdentityKey(_ exercise: ActiveWorkoutExercise, storedExercise: Exercise?) -> String? {
        let name = storedExercise?.name ?? exercise.exerciseName ?? ""
        let catalogKey = storedExercise?.catalogKey ?? exercise.exerciseCatalogKey
        guard catalogKey != nil || !name.isEmpty else { return nil }
        let key = FriendGhosts.exerciseKey(catalogKey: catalogKey, name: name)
        return ExerciseCueStore.isUsableIdentityKey(key) ? key : nil
    }

    private func friendGhost(for exercise: ActiveWorkoutExercise, storedExercise: Exercise?) -> FriendGhost? {
        guard !friendGhosts.isEmpty else { return nil }
        let name = storedExercise?.name ?? exercise.exerciseName ?? ""
        let catalogKey = storedExercise?.catalogKey ?? exercise.exerciseCatalogKey
        guard catalogKey != nil || !name.isEmpty else { return nil }
        return friendGhosts[FriendGhosts.exerciseKey(catalogKey: catalogKey, name: name)]
    }

    private func usesPlateCalculator(_ exercise: ActiveWorkoutExercise) -> Bool {
        PlateCalculator.applies(
            toCatalogKey: workoutStore.exercise(id: exercise.exerciseID)?.catalogKey ?? exercise.exerciseCatalogKey
        )
    }

    /// The one editable set at a time: compact badge + weight + × + reps,
    /// weight-step chips, then the primary "Log" button. Marked as current
    /// via a themed border and an accessibility trait/value instead of a
    /// separate "Current" pill.
    private func currentSetRow(
        _ set: ActiveWorkoutSet,
        position: Int,
        exercise: ActiveWorkoutExercise,
        exerciseName: String,
        draft: ActiveWorkoutDraft
    ) -> some View {
        let restSeconds = restDurationSeconds(for: exercise)
        let fieldsDisabled = activeWorkoutValueEditorsAreDisabled(
            isCompleted: false,
            hasCommitIntent: draft.commitIntent != nil,
            isLivePlanFrozen: liveWorkoutCoordinator.planIsFrozenForCurrentDraft
        )
        let last = previousPerformance(exercise: exercise, position: position, draft: draft)
        let preceding = exercise.sets.prefix(position).last(where: { $0.isCompleted })
        let repeatWeight = preceding?.weight ?? last?.weight
        let repeatReps = preceding?.reps ?? last?.reps
        let isBodyweightExercise = Self.bodyweightCatalogKeys.contains(
            workoutStore.exercise(id: exercise.exerciseID)?.catalogKey ?? exercise.exerciseCatalogKey ?? ""
        )
        // A 0 kg "previous" only means something for a bodyweight exercise
        // ("previous × 8"); for everything else it is noise from an
        // unrecorded/zeroed set and stays hidden.
        let showsPrevious = last != nil && (last!.weight > 0 || isBodyweightExercise)
        let isListeningHere = voiceCommandSetID == set.id && voiceCommandPhase == .listening
        let isTypedHere = voiceCommandSetID == set.id && voiceCommandPhase == .typed

        let content = VStack(alignment: .leading, spacing: 10) {
            let setTitle = Text(
                gymText(
                    "Set \(position + 1)",
                    "Підхід \(position + 1)",
                    "Подход \(position + 1)",
                    languageCode: gymCurrentLanguageCode()
                )
            )
            .font(.caption.weight(.semibold))
            .foregroundStyle(GymTheme.primary)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            let deleteButton = Group {
                if canDeletePendingSet(set, exercise: exercise, draft: draft) {
                    GymSetDeleteButton(
                        accessibilityLabelText: deleteSetAccessibilityLabel(
                            position: position, exerciseName: exerciseName
                        )
                    ) {
                        deleteSet(set, draft: draft)
                    }
                }
            }

            let platesButton = Group {
                if usesPlateCalculator(exercise) {
                    PlateCalculatorButton(weight: set.weight)
                }
            }
            let previousButton = Group {
                if showsPrevious, let last, let repeatWeight, let repeatReps {
                    previousPerformanceButton(
                        last: last, repeatWeight: repeatWeight, repeatReps: repeatReps,
                        isBodyweight: isBodyweightExercise, set: set, draft: draft
                    )
                }
            }

            if dynamicTypeSize.isAccessibilitySize {
                // The title, Plates chip and trash do not fit one row at accessibility
                // sizes: the chip drops below instead of stretching the whole card.
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        setTitle
                        Spacer(minLength: 8)
                        deleteButton
                    }
                    platesButton
                }
                previousButton
            } else {
                // The "previous" caption shares the header only when it fits in full;
                // otherwise it takes its own line under it.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        setTitle
                        platesButton
                        Spacer(minLength: 8)
                        previousButton
                        deleteButton
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            setTitle
                            platesButton
                            Spacer(minLength: 8)
                            deleteButton
                        }
                        previousButton
                    }
                }
            }

            if isListeningHere {
                voiceListeningValueLine()
            } else {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Spacer(minLength: 0)
                GymNumberTextField(
                    value: weightBinding(setID: set.id),
                    isFocused: focusedSetField == .weight(set.id),
                    format: GymWeightFieldFormat(languageCode: gymCurrentLanguageCode()).format,
                    parse: GymWeightFieldFormat.parse
                )
                .id(set.id)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .gymScaledFont(size: 30, weight: .semibold, relativeTo: .title, monospacedDigit: true, maxScale: 1.5)
                .foregroundStyle(GymTheme.textPrimary)
                .fixedSize()
                .disabled(fieldsDisabled)
                .focused($focusedSetField, equals: .weight(set.id))
                .gymWeightFieldEditing(isFocused: focusedSetField == .weight(set.id))
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(focusedSetField == .weight(set.id) ? GymTheme.primary : Color.clear)
                        .frame(height: 1.5)
                }
                .accessibilityLabel(weightAccessibilityLabel(position: position))

                Text(gymLocalized("kg"))
                    .gymScaledFont(size: 15, relativeTo: .subheadline)
                    .foregroundStyle(GymTheme.textSecondary)
                    // The field's label already ends in the unit.
                    .accessibilityHidden(true)

                Text(verbatim: "×")
                    .gymScaledFont(size: 30, weight: .semibold, relativeTo: .title, maxScale: 1.5)
                    .foregroundStyle(GymTheme.textSecondary)
                    .accessibilityHidden(true)

                GymNumberTextField(
                    value: repsBinding(setID: set.id),
                    isFocused: focusedSetField == .reps(set.id),
                    format: GymRepsFieldFormat(languageCode: gymCurrentLanguageCode()).format,
                    parse: GymRepsFieldFormat.parse
                )
                .id(set.id)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.leading)
                .gymScaledFont(size: 30, weight: .semibold, relativeTo: .title, monospacedDigit: true, maxScale: 1.5)
                .foregroundStyle(GymTheme.textPrimary)
                .fixedSize()
                .disabled(fieldsDisabled)
                .focused($focusedSetField, equals: .reps(set.id))
                .gymRepsFieldEditing(isFocused: focusedSetField == .reps(set.id))
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(focusedSetField == .reps(set.id) ? GymTheme.primary : Color.clear)
                        .frame(height: 1.5)
                }
                .accessibilityLabel(
                    gymText(
                        "Repetitions for set \(position + 1)",
                        "Повторення для підходу \(position + 1)",
                        "Повторения для подхода \(position + 1)",
                        languageCode: gymCurrentLanguageCode()
                    )
                )
                Spacer(minLength: 0)
            }
            }

            if !isListeningHere {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(spacing: 8) {
                        weightStepCapsule(set: set, position: position, exercise: exercise, draft: draft, disabled: fieldsDisabled)
                        repsStepCapsule(set: set, position: position, disabled: fieldsDisabled)
                    }
                } else {
                    HStack(spacing: 8) {
                        weightStepCapsule(set: set, position: position, exercise: exercise, draft: draft, disabled: fieldsDisabled)
                        repsStepCapsule(set: set, position: position, disabled: fieldsDisabled)
                    }
                }
            }

            if isTypedHere {
                voiceTypedActionRow(set: set, exercise: exercise, exerciseName: exerciseName, position: position, draft: draft)
            } else if isListeningHere {
                voiceListeningActionRow(set: set, exercise: exercise, exerciseName: exerciseName, position: position, draft: draft)
            } else {
                HStack(spacing: 8) {
                    voiceMicButton(set: set, exercise: exercise, exerciseName: exerciseName, position: position, draft: draft)
                    logButton(set: set, position: position, exercise: exercise, exerciseName: exerciseName, draft: draft, restSeconds: restSeconds)
                }
            }
        }
        .padding(10)
        .background(GymTheme.primary.opacity(0.10), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isSelected)
        .accessibilityValue(
            gymText("Current set", "Поточний підхід", "Текущий подход", languageCode: gymCurrentLanguageCode())
        )
        return deleteSetActions(content, set: set, exercise: exercise, draft: draft)
    }

    /// "Записать подход · отдых 3:00" button, extracted so the action row can
    /// place it beside the mic button.
    private func logButton(
        set: ActiveWorkoutSet,
        position: Int,
        exercise: ActiveWorkoutExercise,
        exerciseName: String,
        draft: ActiveWorkoutDraft,
        restSeconds: Int
    ) -> some View {
        Button {
            recordSet(set, exercise: exercise, exerciseName: exerciseName, draft: draft)
        } label: {
            // No extra vertical padding/minHeight here: GymPrimaryButtonStyle
            // already adds its own vertical padding + minHeight 52, and
            // stacking another minHeight on top of that padding was what
            // pushed this button to ~68pt tall.
            logButtonText(restSeconds: restSeconds)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(GymPrimaryButtonStyle())
        .disabled(draft.commitIntent != nil)
        .accessibilityLabel(logButtonLabel(position: position, restSeconds: restSeconds))
        .accessibilityHint(
            gymText(
                "Saves this set before starting its movement-based rest timer",
                "Зберігає цей підхід перед запуском таймера відпочинку для цієї вправи",
                "Сохраняет этот подход перед запуском таймера отдыха для этого упражнения",
                languageCode: gymCurrentLanguageCode()
            )
        )
    }

    /// "прошлый раз 60 × 8" caption/button (tap = repeat previous, i.e. fill
    /// the current set's fields only — recording still needs "Log set"/mic).
    /// For a bodyweight exercise whose last set was 0 kg, drops the weight
    /// number entirely: "прошлый раз × 8".
    private func previousPerformanceButton(
        last: (weight: Double, reps: Int),
        repeatWeight: Double,
        repeatReps: Int,
        isBodyweight: Bool,
        set: ActiveWorkoutSet,
        draft: ActiveWorkoutDraft
    ) -> some View {
        let showsWeight = !(isBodyweight && last.weight == 0)
        return Button {
            updateSet(draft: draft, setID: set.id, weight: repeatWeight, reps: repeatReps)
        } label: {
            Text(
                showsWeight
                    ? gymText(
                        "previous \(last.weight.formatted(.number.locale(gymAppLocale())))\u{00A0}×\u{00A0}\(last.reps)",
                        "минулого разу \(last.weight.formatted(.number.locale(gymAppLocale())))\u{00A0}×\u{00A0}\(last.reps)",
                        "прошлый раз \(last.weight.formatted(.number.locale(gymAppLocale())))\u{00A0}×\u{00A0}\(last.reps)",
                        languageCode: gymCurrentLanguageCode()
                    )
                    : gymText(
                        "previous × \(last.reps)",
                        "минулого разу × \(last.reps)",
                        "прошлый раз × \(last.reps)",
                        languageCode: gymCurrentLanguageCode()
                    )
            )
            .font(.caption.weight(.semibold).monospacedDigit())
            .foregroundStyle(GymTheme.primary)
            // Metric stays on one line: shrink instead of wrapping "92,5 / × 6".
            // At accessibility sizes the caption may wrap by words instead, since its
            // single-line width would stretch the whole exercise card past the gutter.
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
            .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 1 : 0.75)
            .multilineTextAlignment(.leading)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(draft.commitIntent != nil)
        .accessibilityLabel(
            showsWeight
                ? gymText(
                    "Repeat previous, \(last.weight.formatted(.number.locale(gymAppLocale()))) kilograms by \(last.reps)",
                    "Повторити попередні, \(last.weight.formatted(.number.locale(gymAppLocale()))) кілограмів на \(last.reps)",
                    "Повторить предыдущие, \(last.weight.formatted(.number.locale(gymAppLocale()))) килограммов на \(last.reps)",
                    languageCode: gymCurrentLanguageCode()
                )
                : gymText(
                    "Repeat previous, \(last.reps) bodyweight \(last.reps == 1 ? "rep" : "reps")",
                    "Повторити попередні, \(last.reps) \(gymPlural(last.reps, one: "повторення", few: "повторення", many: "повторень", languageCode: "uk")) з власною вагою",
                    "Повторить предыдущие, \(last.reps) \(gymPlural(last.reps, one: "повторение", few: "повторения", many: "повторений", languageCode: "ru")) с собственным весом",
                    languageCode: gymCurrentLanguageCode()
                )
        )
        .accessibilityHint(
            gymText(
                "Double tap to reuse this weight and reps",
                "Двічі торкніться, щоб повторити цю вагу й повторення",
                "Дважды нажмите, чтобы повторить этот вес и повторения",
                languageCode: gymCurrentLanguageCode()
            )
        )
    }

    /// 48×48 rounded-rect mic toggle for in-workout voice commands ("80 на
    /// 8", "повтори", "дальше"). Tapping again while a permission prompt is
    /// pending for this same set cancels the attempt.
    private func voiceMicButton(
        set: ActiveWorkoutSet,
        exercise: ActiveWorkoutExercise,
        exerciseName: String,
        position: Int,
        draft: ActiveWorkoutDraft
    ) -> some View {
        Button {
            toggleVoiceCommand(set: set, exercise: exercise, exerciseName: exerciseName, position: position, draft: draft)
        } label: {
            Image(systemName: "mic")
                .font(.body.weight(.semibold))
                .foregroundStyle(GymTheme.primary)
                .frame(width: 48, height: 48)
                .background(GymTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(draft.commitIntent != nil)
        .accessibilityLabel(
            gymText("Voice command", "Голосова команда", "Голосовая команда", languageCode: gymCurrentLanguageCode())
        )
        .accessibilityHint(
            gymText(
                "Say a weight and reps, repeat, or next",
                "Скажіть вагу й повторення, «повтори» або «далі»",
                "Скажите вес и повторения, «повтори» или «дальше»",
                languageCode: gymCurrentLanguageCode()
            )
        )
    }

    /// The listening state's value line: live partial transcript (large,
    /// quoted) plus the phrase hint, replacing the weight/×/reps line only.
    private func voiceListeningValueLine() -> some View {
        VStack(spacing: 4) {
            Text(
                voiceCommandPartialTranscript.isEmpty
                    ? gymText("Listening…", "Слухаю…", "Слушаю…", languageCode: gymCurrentLanguageCode())
                    : "«\(voiceCommandPartialTranscript)»"
            )
            .font(.title3.weight(.semibold))
            .foregroundStyle(GymTheme.textPrimary)
            .lineLimit(2)
            .frame(maxWidth: .infinity, alignment: .center)
            .accessibilityLabel(
                voiceCommandPartialTranscript.isEmpty
                    ? gymText("Listening", "Слухаю", "Слушаю", languageCode: gymCurrentLanguageCode())
                    : voiceCommandPartialTranscript
            )

            Text(
                gymText(
                    "Say: \"80 by 8\", \"repeat\", \"next\"",
                    "Скажіть: «80 на 8», «повтори», «далі»",
                    "Скажите: «80 на 8», «повтори», «дальше»",
                    languageCode: gymCurrentLanguageCode()
                )
            )
            .font(.caption)
            .foregroundStyle(GymTheme.textSecondary)
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    /// Listening state's action row: a filled stop button plus a capsule
    /// ("Слушаю…" + waveform) with a trailing "ввести текстом" escape hatch
    /// into the typed state.
    private func voiceListeningActionRow(
        set: ActiveWorkoutSet,
        exercise: ActiveWorkoutExercise,
        exerciseName: String,
        position: Int,
        draft: ActiveWorkoutDraft
    ) -> some View {
        HStack(spacing: 8) {
            Button {
                stopVoiceCommandAndProcess(set: set, exercise: exercise, exerciseName: exerciseName, position: position, draft: draft)
            } label: {
                Image(systemName: "stop.fill")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.white)
                    .frame(width: 48, height: 48)
                    .background(GymTheme.brandFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(
                gymText("Stop voice command", "Зупинити голосову команду", "Остановить голосовую команду", languageCode: gymCurrentLanguageCode())
            )

            HStack(spacing: 8) {
                Image(systemName: "waveform")
                    .foregroundStyle(GymTheme.primary)
                    .accessibilityHidden(true)
                Text(gymText("Listening…", "Слухаю…", "Слушаю…", languageCode: gymCurrentLanguageCode()))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(GymTheme.textPrimary)
                Spacer(minLength: 8)
                Button {
                    switchVoiceCommandToTyped(set: set)
                } label: {
                    Text(gymText("Type instead", "Ввести текстом", "Ввести текстом", languageCode: gymCurrentLanguageCode()))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(GymTheme.primary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(GymTheme.surface, in: Capsule())
        }
    }

    /// Typed state's action row: a cancel button plus a rounded text field
    /// with its send control inside the field's trailing edge. `.onSubmit`
    /// and the send button both call `submitVoiceFallback`, which trims the
    /// captured `@State` text directly rather than depending on focus loss
    /// to commit it first.
    private func voiceTypedActionRow(
        set: ActiveWorkoutSet,
        exercise: ActiveWorkoutExercise,
        exerciseName: String,
        position: Int,
        draft: ActiveWorkoutDraft
    ) -> some View {
        let isEmpty = voiceCommandFallbackText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return HStack(spacing: 8) {
            Button {
                cancelVoiceCommand()
            } label: {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(GymTheme.textSecondary)
                    .frame(width: 48, height: 48)
                    .background(GymTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(gymText("Cancel", "Скасувати", "Отмена", languageCode: gymCurrentLanguageCode()))

            ZStack(alignment: .trailing) {
                TextField(Self.voiceCommandPlaceholder(languageCode: gymCurrentLanguageCode()), text: $voiceCommandFallbackText)
                    .font(.body)
                    .padding(.leading, 14)
                    .padding(.trailing, 44)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(GymTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .submitLabel(.send)
                    .onSubmit {
                        submitVoiceFallback(set: set, exercise: exercise, exerciseName: exerciseName, position: position, draft: draft)
                    }
                    .accessibilityLabel(gymText("Type a command", "Ввести команду", "Ввести команду", languageCode: gymCurrentLanguageCode()))

                Button {
                    submitVoiceFallback(set: set, exercise: exercise, exerciseName: exerciseName, position: position, draft: draft)
                } label: {
                    Image(systemName: "arrow.up")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.white)
                        .frame(width: 36, height: 36)
                        .background(
                            isEmpty ? GymTheme.brandFill.opacity(0.4) : GymTheme.brandFill,
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                        )
                }
                .buttonStyle(.plain)
                .disabled(isEmpty)
                .padding(.trailing, 6)
                .accessibilityLabel(gymText("Send", "Надіслати", "Отправить", languageCode: gymCurrentLanguageCode()))
            }
        }
    }

    /// "Записать подход · отдых 3:00" as one line, with the rest suffix in a
    /// lighter weight/secondary-on-blue tint. Drops the suffix entirely when
    /// no rest timer applies.
    /// Single-line visible label: "Записать · 3:00". The fuller phrasing
    /// ("Записать подход · отдых 3:00") stays as the accessibility label via
    /// `logButtonLabel(restSeconds:)` below — only the on-screen text was
    /// shortened, so it never wraps to two lines.
    private func logButtonText(restSeconds: Int) -> Text {
        let main = Text(
            gymText("Log", "Записати", "Записать", languageCode: gymCurrentLanguageCode())
        )
        .font(.headline)
        guard restSeconds > 0 else { return main }
        let mmss = String(format: "%d:%02d", restSeconds / 60, restSeconds % 60)
        let suffix = Text(verbatim: dynamicTypeSize.isAccessibilitySize ? "\n\(mmss)" : " · \(mmss)")
        .font(.subheadline)
        .foregroundStyle(Color.white)
        return main + suffix
    }

    /// "−2,5   вес   +2,5" capsule: same nominal-step/disabled logic the
    /// old weight-step chips used (honors a machine's `allowedWeightsKg`).
    private func weightStepCapsule(
        set: ActiveWorkoutSet,
        position: Int,
        exercise: ActiveWorkoutExercise,
        draft: ActiveWorkoutDraft,
        disabled: Bool
    ) -> some View {
        GymWeightStepCapsule(
            weight: weightBinding(setID: set.id),
            allowedWeights: workoutStore.exercise(id: exercise.exerciseID)?.machineLoadProfile?.allowedWeightsKg ?? [],
            disabled: disabled
        )
    }

    /// "−   повт.   +" capsule for reps.
    private func repsStepCapsule(set: ActiveWorkoutSet, position: Int, disabled: Bool) -> some View {
        GymRepsStepCapsule(reps: repsBinding(setID: set.id), disabled: disabled)
    }

    /// A not-yet-reached set: one compact read-only line, tappable to
    /// expand into the same compact editor the current set uses (preserves
    /// the prior ability to edit a non-current set inline).
    private func upcomingSetRow(
        _ set: ActiveWorkoutSet,
        position: Int,
        exercise: ActiveWorkoutExercise,
        exerciseName: String,
        draft: ActiveWorkoutDraft
    ) -> some View {
        let isExpanded = expandedSetIDs.contains(set.id)
        let fieldsDisabled = activeWorkoutValueEditorsAreDisabled(
            isCompleted: false,
            hasCommitIntent: draft.commitIntent != nil,
            isLivePlanFrozen: liveWorkoutCoordinator.planIsFrozenForCurrentDraft
        )
        let summary = weightRepsSummary(weight: set.weight, reps: set.reps)
        let content = GymExpandableSetRow(
            position: position,
            summary: summary,
            isExpanded: isExpanded,
            accessibilityLabelText: gymText(
                "Set \(position + 1), \(summary)",
                "Підхід \(position + 1), \(summary)",
                "Подход \(position + 1), \(summary)",
                languageCode: gymCurrentLanguageCode()
            ),
            accessibilityHintText: gymText(
                "Double tap to edit this set",
                "Двічі торкніться, щоб редагувати цей підхід",
                "Дважды нажмите, чтобы редактировать этот подход",
                languageCode: gymCurrentLanguageCode()
            ),
            onToggle: {
                withAnimation(GymMotion.animation(GymMotion.quick, reduceMotion: reduceMotion)) {
                    if isExpanded { expandedSetIDs.remove(set.id) } else { expandedSetIDs.insert(set.id) }
                }
            },
            trailing: {
                compactLogButton(set: set, position: position, exercise: exercise, exerciseName: exerciseName, draft: draft)
            },
            editor: {
                GymSetEditorCapsules(
                    position: position,
                    weight: weightBinding(setID: set.id),
                    reps: repsBinding(setID: set.id),
                    allowedWeights: workoutStore.exercise(id: exercise.exerciseID)?
                        .machineLoadProfile?.allowedWeightsKg ?? [],
                    disabled: fieldsDisabled,
                    externalWeightFocus: focusedSetField == .weight(set.id),
                    onWeightFocusChange: { focused in setFieldFocusChanged(.weight(set.id), focused: focused) },
                    externalRepsFocus: focusedSetField == .reps(set.id),
                    onRepsFocusChange: { focused in setFieldFocusChanged(.reps(set.id), focused: focused) },
                    deleteAccessibilityLabel: canDeletePendingSet(set, exercise: exercise, draft: draft)
                        ? deleteSetAccessibilityLabel(position: position, exerciseName: exerciseName)
                        : nil,
                    onDelete: { deleteSet(set, draft: draft) }
                )
            }
        )
        return deleteSetActions(content, set: set, exercise: exercise, draft: draft)
    }

    /// Compact "Log" action for a pending set that is not the first incomplete
    /// one. Same rules as the current set's button: it records this exact set
    /// (out of order is allowed), and is disabled only while the workout is
    /// finishing.
    private func compactLogButton(
        set: ActiveWorkoutSet,
        position: Int,
        exercise: ActiveWorkoutExercise,
        exerciseName: String,
        draft: ActiveWorkoutDraft
    ) -> some View {
        // Tonal pill (matches Android): primary text on a faint primary wash so
        // it stays secondary to the current set's filled "Log · 3:00" button.
        let isEnabled = draft.commitIntent == nil
        return Button {
            recordSet(set, exercise: exercise, exerciseName: exerciseName, draft: draft)
        } label: {
            Text(gymText("Log", "Записати", "Записать", languageCode: gymCurrentLanguageCode()))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(GymTheme.primary.opacity(isEnabled ? 1 : 0.38))
                .lineLimit(1)
                .padding(.horizontal, 14)
                .frame(minWidth: 44, minHeight: 36)
                .background(Capsule().fill(GymTheme.primary.opacity(isEnabled ? 0.12 : 0.06)))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(GymPressableStyle())
        .disabled(draft.commitIntent != nil)
        .accessibilityLabel(logSetAccessibilityLabel(position: position))
    }

    private func logSetAccessibilityLabel(position: Int) -> String {
        gymText(
            "Log set \(position + 1)",
            "Записати підхід \(position + 1)",
            "Записать подход \(position + 1)",
            languageCode: gymCurrentLanguageCode()
        )
    }

    /// Long-press "Delete set" (and the matching VoiceOver action) for a
    /// not-yet-recorded row, mirroring how Undo is exposed on a completed row.
    /// Attached only when the store would accept the delete.
    private func deleteSetActions<Content: View>(
        _ content: Content,
        set: ActiveWorkoutSet,
        exercise: ActiveWorkoutExercise,
        draft: ActiveWorkoutDraft
    ) -> some View {
        content.gymSetDeleteActions(
            isEnabled: activeWorkoutCanDeleteSet(
                isCompleted: set.isCompleted,
                exerciseSetCount: exercise.sets.count,
                hasCommitIntent: draft.commitIntent != nil,
                isLivePlanFrozen: liveWorkoutCoordinator.planIsFrozenForCurrentDraft
            )
        ) {
            deleteSet(set, draft: draft)
        }
    }

    private func canDeletePendingSet(
        _ set: ActiveWorkoutSet,
        exercise: ActiveWorkoutExercise,
        draft: ActiveWorkoutDraft
    ) -> Bool {
        activeWorkoutCanDeleteSet(
            isCompleted: set.isCompleted,
            exerciseSetCount: exercise.sets.count,
            hasCommitIntent: draft.commitIntent != nil,
            isLivePlanFrozen: liveWorkoutCoordinator.planIsFrozenForCurrentDraft
        )
    }

    private func deleteSetAccessibilityLabel(position: Int, exerciseName: String) -> String {
        gymText(
            "Delete set \(position + 1) for \(exerciseName)",
            "Видалити підхід \(position + 1) для \(exerciseName)",
            "Удалить подход \(position + 1) для \(exerciseName)",
            languageCode: gymCurrentLanguageCode()
        )
    }

    /// A completed row is one compact line — checkmark, weight×reps, and
    /// (only for the latest completed set, only while resting) a trailing
    /// countdown + three small rest-control capsules. While the set is still
    /// undoable the row also carries a small trailing text "Undo" button, except
    /// while the "Записано: …" confirmation banner is showing, which then carries
    /// the single visible Undo. Undo is also available via
    /// long-press ("Отменить подход") and the equivalent VoiceOver action.
    /// Older recorded rows have no visible button; they carry the same
    /// long-press and VoiceOver undo (see `canUndoOlder`).
    private func completedSetRow(
        _ set: ActiveWorkoutSet,
        position: Int,
        exercise: ActiveWorkoutExercise,
        exerciseName: String,
        draft: ActiveWorkoutDraft
    ) -> some View {
        let isLatestCompleted = draft.undoableSetID == set.id
        let canUndo = isLatestCompleted && draft.commitIntent == nil
        // Older recorded rows get undo only through the long-press menu and the
        // VoiceOver action (no extra visible button). In a live room this stays
        // hidden until the server accepts it (`LiveWorkoutCoordinator.liveUndoAnySetEnabled`).
        let canUndoOlder = !isLatestCompleted && draft.commitIntent == nil &&
            liveWorkoutCoordinator.undoIsAllowed(isLatest: false)
        let canUndoAny = canUndo || canUndoOlder
        let canDelete = activeWorkoutCanDeleteRecordedSet(
            exerciseSetCount: exercise.sets.count,
            hasCommitIntent: draft.commitIntent != nil,
            isLivePlanFrozen: liveWorkoutCoordinator.planIsFrozenForCurrentDraft
        )
        let deleteActionName = gymDeleteSetActionTitle()
        let isPersonalRecord = LivePersonalRecords
            .recordSetIDs(in: draft, baselines: personalRecordBaselines)
            .contains(set.id)
        let recordedLabel = gymText(
            "Set \(position + 1) recorded, \(weightRepsSummary(weight: set.weight, reps: set.reps))",
            "Підхід \(position + 1) записано, \(weightRepsSummary(weight: set.weight, reps: set.reps))",
            "Подход \(position + 1) записан, \(weightRepsSummary(weight: set.weight, reps: set.reps))",
            languageCode: gymCurrentLanguageCode()
        )
        let label = isPersonalRecord
            ? recordedLabel + ", " + gymText(
                "personal record", "особистий рекорд", "личный рекорд", languageCode: gymCurrentLanguageCode()
            )
            : recordedLabel
        let undoActionName = gymText(
            "Undo set", "Скасувати підхід", "Отменить подход", languageCode: gymCurrentLanguageCode()
        )
        // Same undo path as the banner and the context menu; shown only while
        // `canUndo` holds, so it disappears as soon as the set is not undoable.
        // While the "Recorded" banner carries its own Undo for this set, the row
        // shows none, so exactly one Undo is visible after logging a set.
        let rowUndo: CompletedSetRowUndo? = canUndo && recordedSetConfirmation?.setID != set.id
            ? CompletedSetRowUndo(
                title: gymText("Undo", "Скасувати", "Отменить", languageCode: gymCurrentLanguageCode()),
                accessibilityLabel: "\(undoActionName) \(position + 1)",
                action: {
                    undoLatestSet(set, draft: draft)
                    if recordedSetConfirmation?.setID == set.id {
                        dismissRecordedSetConfirmation()
                    }
                }
            )
            : nil

        let content = Group {
            if isLatestCompleted, let deadline = draft.timing?.restingUntil {
                // Ticks on the deadline's own second boundaries, so the digits
                // change exactly when the second does.
                TimelineView(GymRestCountdownSchedule(deadline: deadline)) { context in
                    let remaining = GymRestCountdownSchedule.remainingSeconds(deadline: deadline, at: context.date)
                    VStack(alignment: .leading, spacing: 4) {
                        compactCompletedRow(
                            set: set,
                            draft: draft,
                            isPersonalRecord: isPersonalRecord,
                            remainingRestSeconds: remaining > 0 ? remaining : nil,
                            restEndHighlighted: GymRestCountdownSchedule.isEndHighlighted(
                                deadline: deadline,
                                at: context.date
                            ),
                            undo: rowUndo
                        )
                        if remaining > 0, restNotificationsDenied,
                           restNotificationsNoteSetID == set.id
                            || (restNotificationsNoteSetID == nil && RestNotificationsNoteStore.shouldOffer()) {
                            restNotificationsNote(setID: set.id)
                        }
                    }
                }
            } else {
                compactCompletedRow(
                    set: set,
                    draft: draft,
                    isPersonalRecord: isPersonalRecord,
                    remainingRestSeconds: nil,
                    undo: rowUndo
                )
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)

        return Group {
            if canUndoAny || canDelete {
                content
                    .accessibilityActions {
                        if canUndoAny {
                            Button(undoActionName) { undoLatestSet(set, draft: draft) }
                        }
                        if canDelete {
                            Button(
                                gymText(
                                    "Delete set \(position + 1) for \(exerciseName)",
                                    "Видалити підхід \(position + 1) для \(exerciseName)",
                                    "Удалить подход \(position + 1) для \(exerciseName)",
                                    languageCode: gymCurrentLanguageCode()
                                )
                            ) { pendingDeleteRecordedSetID = set.id }
                        }
                    }
                    .contextMenu {
                        if canUndoAny {
                            Button {
                                undoLatestSet(set, draft: draft)
                            } label: {
                                Label(undoActionName, systemImage: "arrow.uturn.backward")
                            }
                        }
                        if canDelete {
                            Button(role: .destructive) {
                                pendingDeleteRecordedSetID = set.id
                            } label: {
                                Label(deleteActionName, systemImage: "trash")
                            }
                        }
                    }
            } else {
                content
            }
        }
        .frame(minHeight: 44)
        .padding(.vertical, 10)
    }

    /// The row's visible content: checkmark + weight×reps, and, only while
    /// `remainingRestSeconds` is non-nil, the trailing compact rest control.
    /// Wraps the rest control under the summary at accessibility Dynamic
    /// Type sizes via `ViewThatFits`.
    private func compactCompletedRow(
        set: ActiveWorkoutSet,
        draft: ActiveWorkoutDraft,
        isPersonalRecord: Bool,
        remainingRestSeconds: Int?,
        restEndHighlighted: Bool = false,
        undo: CompletedSetRowUndo?
    ) -> some View {
        let summary = GymCompletedSetSummary(
            summary: weightRepsSummary(weight: set.weight, reps: set.reps),
            isPersonalRecord: isPersonalRecord
        )
        .layoutPriority(1)
        let undoButton = undo.map { undo in
            Button(action: undo.action) {
                Text(undo.title)
                    .font(.subheadline.weight(.semibold))
                    .fixedSize()
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(GymPressableStyle())
            .foregroundStyle(GymTheme.primary)
            .accessibilityLabel(undo.accessibilityLabel)
        }

        // The countdown pill outlives the 0 mark by the end highlight (0.6 s)
        // while the -15/+15/stop capsules fade out.
        let showsRest = remainingRestSeconds != nil || restEndHighlighted
        let restPhase = remainingRestSeconds != nil ? 1 : (restEndHighlighted ? 2 : 0)

        return Group {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    summary
                    Spacer(minLength: 8)
                    if let undoButton { undoButton }
                    if showsRest {
                        compactRestControls(
                            draft: draft,
                            remainingSeconds: remainingRestSeconds ?? 0,
                            isEnded: remainingRestSeconds == nil
                        )
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        summary
                        Spacer(minLength: 8)
                        if let undoButton { undoButton }
                    }
                    if showsRest {
                        compactRestControls(
                            draft: draft,
                            remainingSeconds: remainingRestSeconds ?? 0,
                            isEnded: remainingRestSeconds == nil
                        )
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    summary
                    if let undoButton { undoButton }
                    if showsRest {
                        compactRestControls(
                            draft: draft,
                            remainingSeconds: remainingRestSeconds ?? 0,
                            isEnded: remainingRestSeconds == nil
                        )
                    }
                }
            }
        }
        .animation(reduceMotion ? nil : GymMotion.fade, value: restPhase)
    }

    /// One-time inline note under the rest row: shown at most once per install, dismissible,
    /// with an action that opens the app's notification settings.
    private func restNotificationsNote(setID: UUID) -> some View {
        let code = gymCurrentLanguageCode()
        return HStack(alignment: .top, spacing: 4) {
            VStack(alignment: .leading, spacing: 0) {
                Text(
                    gymText(
                        "Notifications are off. The rest alert works only while GymApp is open.",
                        "Сповіщення вимкнені. Сигнал відпочинку спрацює лише у відкритому GymApp.",
                        "Уведомления выключены. Сигнал отдыха сработает только в открытом GymApp.",
                        languageCode: code
                    )
                )
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
                Button {
                    RestNotificationsNoteStore.markShown()
                    restNotificationsNoteSetID = nil
                    openNotificationSettings()
                } label: {
                    Text(gymText("Settings", "Налаштування", "Настройки", languageCode: code))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(GymTheme.primary)
                        .frame(minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
            Button {
                RestNotificationsNoteStore.markShown()
                restNotificationsNoteSetID = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(GymTheme.textSecondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(gymText("Dismiss", "Закрити", "Закрыть", languageCode: code))
        }
        .onAppear {
            // Showing it once is enough: persist now, keep it up for this rest only.
            RestNotificationsNoteStore.markShown()
            restNotificationsNoteSetID = setID
        }
    }

    private func openNotificationSettings() {
        let raw = UIApplication.openNotificationSettingsURLString
        if let url = URL(string: raw) {
            UIApplication.shared.open(url)
        } else if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }

    private func loadPersonalRecordBaselines() {
        guard let draft = currentDraft else {
            personalRecordBaselines = [:]
            return
        }
        let exerciseIDs = Set(draft.exercises.map(\.exerciseID))
        personalRecordBaselines = LivePersonalRecords.baselines(
            history: exerciseIDs.flatMap { workoutStore.exerciseHistory(exerciseID: $0) }
        )
    }

    /// Trailing rest control on the latest completed row: a monospaced,
    /// never-compressed countdown plus "−15"/"+15"/"Skip" capsules — the
    /// exact same `adjustManualRest`/`stopManualRest` actions the old full
    /// rest panel used, just laid out compactly. `.fixedSize()` on the
    /// countdown (and the capsules never compressing their own content) is
    /// what lets `ViewThatFits` in `compactCompletedRow` correctly detect an
    /// overflow and fall back to the two-line layout, instead of everything
    /// silently shrinking to fit and defeating that measurement.
    private func compactRestControls(
        draft: ActiveWorkoutDraft,
        remainingSeconds: Int,
        isEnded: Bool = false
    ) -> some View {
        let locked = draft.commitIntent != nil
        let restLayout: AnyLayout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 6))
        return restLayout {
            Text(WorkoutRestTimerControls.clock(max(0, remainingSeconds)))
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(GymTheme.primary)
                .lineLimit(1)
                .fixedSize()
                .accessibilityHidden(true)
                // Rest-end highlight: a brief accent tint behind the readout
                // (nothing behind it while resting). Reduce Motion: no fade.
                .background {
                    Capsule()
                        .fill(isEnded ? GymTheme.primary.opacity(0.16) : Color.clear)
                        .padding(.horizontal, -8)
                        .padding(.vertical, -4)
                        .animation(reduceMotion ? nil : GymMotion.fade, value: isEnded)
                }
            if !isEnded {
                restAdjustmentCapsules(draft: draft, locked: locked)
                    .transition(.opacity)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(
            gymText("Rest timer", "Таймер відпочинку", "Таймер отдыха", languageCode: gymCurrentLanguageCode())
        )
        .accessibilityValue(Self.clock(TimeInterval(remainingSeconds)))
    }

    /// The −15 / +15 / Skip capsules of `compactRestControls`.
    private func restAdjustmentCapsules(draft: ActiveWorkoutDraft, locked: Bool) -> some View {
        HStack(spacing: 6) {
            compactRestCapsuleButton(
                title: "−15",
                accessibilityLabel: gymText(
                    "Decrease rest by 15 seconds",
                    "Зменшити відпочинок на 15 секунд",
                    "Уменьшить отдых на 15 секунд",
                    languageCode: gymCurrentLanguageCode()
                ),
                disabled: locked
            ) {
                adjustManualRest(-15)
            }
            compactRestCapsuleButton(
                title: "+15",
                accessibilityLabel: gymText(
                    "Increase rest by 15 seconds",
                    "Збільшити відпочинок на 15 секунд",
                    "Увеличить отдых на 15 секунд",
                    languageCode: gymCurrentLanguageCode()
                ),
                disabled: locked
            ) {
                adjustManualRest(15)
            }
            compactRestCapsuleButton(
                title: gymText("Skip", "Пропустити", "Пропустить", languageCode: gymCurrentLanguageCode()),
                accessibilityLabel: gymText(
                    "Skip rest", "Пропустити відпочинок", "Пропустить отдых", languageCode: gymCurrentLanguageCode()
                ),
                disabled: locked
            ) {
                stopManualRest()
            }
        }
    }

    /// One capsule button: ~32pt visual height, at least a 44×44 tap target
    /// (the button's own frame is 44pt; the capsule background is centered
    /// inside it at its visual size), mirroring the weight/reps step
    /// capsules' own technique. Either a short fixed-size caption (`title`,
    /// never compressed/truncated) or a single SF Symbol (`systemImage`) —
    /// exactly one of the two is passed.
    private func compactRestCapsuleButton(
        title: String? = nil,
        systemImage: String? = nil,
        accessibilityLabel: String,
        disabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Group {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.caption.weight(.bold))
                } else {
                    Text(title ?? "")
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            .padding(.horizontal, 10)
            // The visual capsule scales with the text size; the frame reserves its height so it never spills into the next row.
            .frame(minWidth: 44, minHeight: max(44, compactCapsuleHeight))
        }
        .buttonStyle(GymPressableStyle(highlight: GymPressHighlight(color: GymTheme.surfaceVariant, height: compactCapsuleHeight)))
        .foregroundStyle(GymTheme.primary)
        .background(alignment: .center) {
            Capsule().fill(GymTheme.surface).frame(height: compactCapsuleHeight)
        }
        .overlay(alignment: .center) {
            Capsule()
                .strokeBorder(GymTheme.outlineSoft, lineWidth: GymTheme.hairlineWidth)
                .frame(height: compactCapsuleHeight)
        }
        .disabled(disabled)
        .accessibilityLabel(accessibilityLabel)
    }

    /// Previous session's weight/reps at this set position (or its closest
    /// preceding one), used both by the exercise header's " · прошлый раз …"
    /// caption and by the "Repeat previous" chip below.
    private func previousPerformance(
        exercise: ActiveWorkoutExercise,
        position: Int,
        draft: ActiveWorkoutDraft
    ) -> (weight: Double, reps: Int)? {
        let history = workoutStore.exerciseHistory(exerciseID: exercise.exerciseID).filter { $0.sessionDate < draft.startedAt }
        let latestID = history.sorted { $0.sessionDate == $1.sessionDate ? $0.workoutID.uuidString > $1.workoutID.uuidString : $0.sessionDate > $1.sessionDate }.first?.workoutID
        let previous = history.filter { $0.workoutID == latestID }.sorted { $0.setOrderIndex < $1.setOrderIndex }
        guard let last = previous.first(where: { $0.setOrderIndex == position }) ?? previous.last else { return nil }
        return (last.weight, last.reps)
    }

    /// "Подход 2 из 3" for the exercise card header. The previous-session
    /// performance moved into the current set block's own header row (see
    /// `currentSetRow`), so this stays a plain position/total line.
    private func exerciseSetSubtitle(exercise: ActiveWorkoutExercise, draft: ActiveWorkoutDraft) -> String {
        let total = exercise.sets.count
        let index = exercise.sets.firstIndex(where: { !$0.isCompleted }) ?? max(0, total - 1)
        return gymText(
            "Set \(index + 1) of \(total)",
            "Підхід \(index + 1) з \(total)",
            "Подход \(index + 1) из \(total)",
            languageCode: gymCurrentLanguageCode()
        )
    }

    private func weightAccessibilityLabel(position: Int) -> String {
        gymText(
            "Weight for set \(position + 1), kg",
            "Вага для підходу \(position + 1), кг",
            "Вес для подхода \(position + 1), кг",
            languageCode: gymCurrentLanguageCode()
        )
    }

    private func repsAccessibilityLabel(position: Int) -> String {
        gymText(
            "Repetitions for set \(position + 1)",
            "Повторення для підходу \(position + 1)",
            "Повторения для подхода \(position + 1)",
            languageCode: gymCurrentLanguageCode()
        )
    }

    private func weightRepsSummary(weight: Double, reps: Int) -> String {
        gymSetWeightRepsSummary(weight: weight, reps: reps)
    }


    private func logButtonLabel(position: Int, restSeconds: Int) -> String {
        let base = logSetAccessibilityLabel(position: position)
        guard restSeconds > 0 else { return base }
        let mmss = String(format: "%d:%02d", restSeconds / 60, restSeconds % 60)
        return base + " · " + gymText(
            "rest \(mmss)",
            "відпочинок \(mmss)",
            "отдых \(mmss)",
            languageCode: gymCurrentLanguageCode()
        )
    }

    private func weightBinding(setID: UUID) -> Binding<Double> {
        Binding(
            get: { activeSet(id: setID)?.weight ?? 0 },
            set: { newWeight in
                guard let draft = currentDraft,
                      let set = activeSet(id: setID),
                      !set.isCompleted else { return }
                updateSet(
                    draft: draft,
                    setID: setID,
                    weight: newWeight,
                    reps: set.reps
                )
            }
        )
    }

    /// Mirrors a set editor's own field focus into the screen's focus state (Done bar, commit).
    private func setFieldFocusChanged(_ field: SetField, focused: Bool) {
        if focused {
            if focusedSetField != field { focusedSetField = field }
        } else if focusedSetField == field {
            focusedSetField = nil
        }
    }

    private func repsBinding(setID: UUID) -> Binding<Int> {
        Binding(
            get: { activeSet(id: setID)?.reps ?? 1 },
            set: { newReps in
                guard let draft = currentDraft,
                      let set = activeSet(id: setID),
                      !set.isCompleted else { return }
                updateSet(
                    draft: draft,
                    setID: setID,
                    weight: set.weight,
                    reps: newReps
                )
            }
        )
    }

    private func activeSet(id: UUID) -> ActiveWorkoutSet? {
        currentDraft?.exercises.lazy.flatMap(\.sets).first { $0.id == id }
    }

    private func currentSetID(in draft: ActiveWorkoutDraft) -> UUID? {
        draft.exercises.lazy
            .flatMap(\.sets)
            .first(where: { !$0.isCompleted })?
            .id
    }

    private func updateSet(
        draft: ActiveWorkoutDraft,
        setID: UUID,
        weight: Double,
        reps: Int
    ) {
        do {
            try activeWorkoutStore.updateSet(
                draftID: draft.id,
                setID: setID,
                weight: weight,
                reps: reps,
                expectedRevision: draft.revision
            )
            statusMessage = nil
        } catch {
            show(error)
        }
    }

    private func recordSet(
        _ set: ActiveWorkoutSet,
        exercise: ActiveWorkoutExercise,
        exerciseName: String,
        draft: ActiveWorkoutDraft
    ) {
        // A Log tap is already waiting for this set's weight commit; the
        // deferred task records the committed set, so this tap is a duplicate.
        guard pendingRecordSetID != set.id else { return }
        // A weight or reps field commits its typed text only when it loses focus, and
        // tapping Log does not blur it. End editing first, then record the
        // set as it is after the commit, never the copy captured at render time.
        if focusedSetField != nil {
            focusedSetField = nil
            gymResignFirstResponder()
            let setID = set.id
            let exerciseID = exercise.id
            pendingRecordSetID = setID
            Task { @MainActor in
                defer { pendingRecordSetID = nil }
                // Let the focus change and the field's commit land first.
                await Task.yield()
                guard let liveDraft = currentDraft,
                      liveDraft.commitIntent == nil,
                      let liveExercise = liveDraft.exercises.first(where: { $0.id == exerciseID }),
                      let liveSet = liveExercise.sets.first(where: { $0.id == setID }),
                      !liveSet.isCompleted else { return }
                withAnimation(GymMotion.animation(reduceMotion: reduceMotion)) {
                    performRecordSet(liveSet, exercise: liveExercise, exerciseName: exerciseName, draft: liveDraft)
                }
            }
            return
        }
        // One animation transaction for the whole state change: the row swap,
        // the next set expanding, the progress ring and the "Recorded" banner.
        withAnimation(GymMotion.animation(reduceMotion: reduceMotion)) {
            performRecordSet(set, exercise: exercise, exerciseName: exerciseName, draft: draft)
        }
    }

    private func performRecordSet(
        _ set: ActiveWorkoutSet,
        exercise: ActiveWorkoutExercise,
        exerciseName: String,
        draft: ActiveWorkoutDraft
    ) {
        let restSeconds = restDurationSeconds(for: exercise)
        var liveQueueFailureMessage: String?
        do {
            let updated = try activeWorkoutStore.recordSet(
                draftID: draft.id,
                setID: set.id,
                expectedRevision: draft.revision,
                restSeconds: restSeconds
            )
            do {
                try liveWorkoutCoordinator.localSetWasCompleted(
                    localSetID: set.id,
                    weight: set.weight,
                    reps: set.reps
                )
            } catch {
                let message = gymLocalized(
                    gymSafeEnglishErrorMessage(error),
                    languageCode: gymCurrentLanguageCode()
                )
                liveQueueFailureMessage = message
                reportStatus(message, true)
            }
            // The active draft owns the exact deadline. The countdown projection
            // can be reconstructed from it after a crash between the two writes.
            let restOutcome = try ActiveWorkoutRestReconciler.reconcile(
                draft: updated,
                store: activeWorkoutStore,
                manager: restTimers,
                title: exerciseName
            )
            if let updatedExercise = updated.exercises.first(where: { $0.id == exercise.id }),
               updatedExercise.sets.allSatisfy(\.isCompleted) {
                withAnimation(GymMotion.animation(GymMotion.quick, reduceMotion: reduceMotion)) {
                    // Keep the latest completed row expanded so its rest and undo
                    // controls remain immediately reachable.
                    collapsedExerciseIDs.remove(exercise.id)
                    if let nextExercise = updated.exercises.first(where: { candidate in
                        candidate.sets.contains(where: { !$0.isCompleted })
                    }) {
                        collapsedExerciseIDs.remove(nextExercise.id)
                    }
                }
            }
            // Single-set record by the user: bring the next incomplete set into view
            // (keyboard focus is untouched; the screen highlights the first incomplete set).
            if let nextSetID = NextSetFocus.nextSetID(in: updated, afterRecorded: set.id) {
                nextSetScrollRequest = NextSetScrollRequest(
                    setID: nextSetID,
                    token: (nextSetScrollRequest?.token ?? 0) + 1
                )
            }
            // One confirmation only (see `recordedSetConfirmation`): the plain
            // "Set recorded. Rest timer started." success text is suppressed
            // here — the banner below says the same thing with the actual
            // weight/reps/rest — but a live-queue failure or rest-projection
            // warning still surfaces exactly as before.
            let resolved = activeWorkoutActionStatus(
                liveQueueFailure: liveQueueFailureMessage,
                restProjectionWarning: restOutcome == .synchronized
                    ? nil
                    : gymText(
                        "Set recorded, but the rest timer could not be saved durably. Rest was stopped.",
                        "Підхід записано, але таймер відпочинку не вдалося надійно зберегти. Відпочинок зупинено.",
                        "Подход записан, но таймер отдыха не удалось надёжно сохранить. Отдых остановлен.",
                        languageCode: gymCurrentLanguageCode()
                    ),
                success: gymText(
                    "Set recorded. Rest timer started.",
                    "Підхід записано. Таймер відпочинку запущено.",
                    "Подход записан. Таймер отдыха запущен.",
                    languageCode: gymCurrentLanguageCode()
                )
            )
            if resolved.isError {
                statusMessage = resolved.message
                statusIsError = true
            } else {
                statusMessage = nil
            }
            recordedSetConfirmation = (
                message: recordedSetConfirmationMessage(weight: set.weight, reps: set.reps),
                setID: set.id
            )
            // A personal record plays `.success` instead of the plain record impact.
            if LivePersonalRecords.recordSetIDs(in: updated, baselines: personalRecordBaselines).contains(set.id) {
                personalRecordFeedbackTrigger &+= 1
            } else {
                recordFeedbackTrigger &+= 1
            }
            // The banner itself drops the rest duration (the compact rest
            // row already shows a live countdown), but the announcement
            // keeps it — a VoiceOver user can't see that row at the same time.
            announce(recordedSetAnnouncement(
                weight: set.weight,
                reps: set.reps,
                restSeconds: restOutcome == .synchronized ? restSeconds : 0
            ))
        } catch {
            showActionFailure(error, liveQueueFailure: liveQueueFailureMessage)
        }
    }

    /// Hides the "Recorded" banner with the same animation as its entrance.
    private func dismissRecordedSetConfirmation() {
        withAnimation(GymMotion.animation(reduceMotion: reduceMotion)) {
            recordedSetConfirmation = nil
        }
    }

    /// Rest-end feedback (DESIGN.md `haptics.rest-end`): one `.warning` haptic
    /// when the rest countdown reaches 0 while this screen is on screen. Restarts
    /// whenever the deadline changes (±15, new set) and does nothing for a rest
    /// that already ended, was stopped, or ended while the app was in the
    /// background (the local notification covers that case; while the app is
    /// foregrounded `NativePushAppDelegate.willPresent` suppresses its banner
    /// and sound, so there is no duplicate).
    private func fireRestEndFeedback() async {
        guard let deadline = currentDraft?.timing?.restingUntil else { return }
        let wait = deadline.timeIntervalSinceNow
        guard wait > 0 else { return }
        try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
        guard !Task.isCancelled,
              scenePhase == .active,
              currentDraft?.timing?.restingUntil == deadline,
              Date().timeIntervalSince(deadline) < 1.5 else { return }
        // "Rest end alert" off: no rest-end haptic (the VoiceOver announcement below stays,
        // it is the spoken form of the visible countdown reaching zero, not an alert).
        if GymRestEndAlert.isEnabled() {
            restEndFeedbackTrigger &+= 1
        }
        // Same one-time transition as the haptic: not for a skipped/stopped rest or one that already ended.
        announce(gymLocalized("Rest complete", languageCode: gymCurrentLanguageCode()))
    }

    /// "Записано: 40 кг × 10" — shared by the "Log set" button and every
    /// voice `logSet`/`repeatPrevious` result, so only one confirmation
    /// banner ever appears for a recorded set. Deliberately omits the rest
    /// duration (unlike `recordedSetAnnouncement` below): the compact rest
    /// row right underneath already shows a live countdown, and keeping
    /// this one line matters more than repeating it here.
    private func recordedSetConfirmationMessage(weight: Double, reps: Int) -> String {
        gymText(
            "Recorded: \(weightRepsSummary(weight: weight, reps: reps))",
            "Записано: \(weightRepsSummary(weight: weight, reps: reps))",
            "Записано: \(weightRepsSummary(weight: weight, reps: reps))",
            languageCode: gymCurrentLanguageCode()
        )
    }

    /// VoiceOver announcement for a just-recorded set: keeps the rest
    /// duration that the banner itself now omits, since a VoiceOver user
    /// can't see the compact rest row's own countdown at the same moment.
    private func recordedSetAnnouncement(weight: Double, reps: Int, restSeconds: Int) -> String {
        let base = recordedSetConfirmationMessage(weight: weight, reps: reps)
        guard restSeconds > 0 else { return base }
        let mmss = String(format: "%d:%02d", restSeconds / 60, restSeconds % 60)
        return base + " · " + gymText(
            "rest \(mmss)",
            "відпочинок \(mmss)",
            "отдых \(mmss)",
            languageCode: gymCurrentLanguageCode()
        )
    }

    /// `.recorded` / `.recordedButLiveQueueFailed` when the batch was written (the live-queue warning
    /// is shown; a rest-cleanup failure is non-fatal and only adds a warning); `.failed` when the
    /// store rejected it and the failure was shown.
    @discardableResult
    private func recordAllSets(_ draft: ActiveWorkoutDraft) -> ActiveWorkoutBatchRecordResult {
        let orderedInputs = draft.exercises.flatMap { exercise in
            exercise.sets.compactMap { set in
                set.isCompleted
                    ? nil
                    : (
                        set.id,
                        ActiveWorkoutSetInput(weight: set.weight, reps: set.reps)
                    )
            }
        }
        let inputs = Dictionary(uniqueKeysWithValues: orderedInputs)
        let liveInputs = orderedInputs.map {
            (id: $0.0, weight: $0.1.weight, reps: $0.1.reps)
        }
        let preBatchUndoableSetID = draft.undoableSetID
        var liveQueueFailureMessage: String?
        do {
            try liveWorkoutCoordinator.preflightLocalSetsCompletion(liveInputs)
            let updated = try activeWorkoutStore.recordAllSets(
                draftID: draft.id,
                expectedRevision: draft.revision,
                inputs: inputs
            )
            do {
                try liveWorkoutCoordinator.localSetsWereCompleted(liveInputs)
            } catch {
                let message = gymLocalized(
                    gymSafeEnglishErrorMessage(error),
                    languageCode: gymCurrentLanguageCode()
                )
                liveQueueFailureMessage = message
                reportStatus(message, true)
            }
            // Batch persistence never starts rest. Any older rest is retired only
            // after the one atomic draft revision has succeeded.
            // Rest cleanup is non-fatal (as on Android): the sets are already stored, so a
            // reconcile failure only adds the cleanup warning below.
            let restOutcome = try? ActiveWorkoutRestReconciler.reconcile(
                draft: updated,
                store: activeWorkoutStore,
                manager: restTimers,
                title: currentRestExerciseName(updated)
            )
            let restCleanupSucceeded = restOutcome == .synchronized
            withAnimation(GymMotion.animation(GymMotion.quick, reduceMotion: reduceMotion)) {
                collapsedExerciseIDs.formUnion(
                    updated.exercises.compactMap { exercise in
                        exercise.sets.allSatisfy(\.isCompleted) ? exercise.id : nil
                    }
                )
            }
            // One confirmation only: "All sets saved." with its Undo lives in the
            // batch banner below, so the plain success text is suppressed here, but
            // a live-queue failure or rest-projection warning still surfaces.
            let batchMessage = gymText(
                "All sets saved.",
                "Усі підходи збережено.",
                "Все подходы сохранены.",
                languageCode: gymCurrentLanguageCode()
            )
            let resolved = activeWorkoutActionStatus(
                liveQueueFailure: liveQueueFailureMessage,
                restProjectionWarning: restCleanupSucceeded
                    ? nil
                    : gymText(
                        "Sets were saved, but old local controls could not be fully cleared.",
                        "Підходи збережено, але старі локальні елементи не вдалося повністю очистити.",
                        "Подходы сохранены, но старые локальные элементы не удалось полностью очистить.",
                        languageCode: gymCurrentLanguageCode()
                    ),
                success: batchMessage
            )
            if resolved.isError {
                statusMessage = resolved.message
                statusIsError = true
            } else {
                statusMessage = nil
            }
            dismissRecordedSetConfirmation()
            recordFeedbackTrigger &+= 1
            if let settled = activeWorkoutStore.draft, settled.id == draft.id {
                recordedBatchUndo = RecordedBatchUndo(
                    draftID: settled.id,
                    revision: settled.revision,
                    setIDs: orderedInputs.map(\.0),
                    restoringUndoableSetID: preBatchUndoableSetID,
                    message: batchMessage
                )
                announce(batchMessage)
            }
            return ActiveWorkoutBatchRecordResult(liveQueueFailed: liveQueueFailureMessage != nil)
        } catch {
            showActionFailure(error, liveQueueFailure: liveQueueFailureMessage)
            return .failed
        }
    }

    /// "Log remaining and finish": records every remaining planned set as planned, then
    /// finishes against the draft revision that recording produced. A failed recording, or sets
    /// saved while the live-room queue write failed, keeps the workout open with the warning shown.
    private func recordRemainingAndFinish() {
        guard let draft = currentDraft, recordAllSets(draft).allowsFinish,
              let settled = currentDraft, settled.id == draft.id else { return }
        finish(settled)
    }

    /// Undoes one recorded set. The latest (marker) set keeps the original behaviour,
    /// including stopping its rest; an older set is un-logged alone, leaving the
    /// marker and any running rest untouched. In a live room an older set is
    /// refused until `LiveWorkoutCoordinator.liveUndoAnySetEnabled` is on.
    private func undoLatestSet(
        _ set: ActiveWorkoutSet,
        draft: ActiveWorkoutDraft
    ) {
        let isLatest = draft.undoableSetID == set.id
        var liveQueueFailureMessage: String?
        do {
            guard liveWorkoutCoordinator.undoIsAllowed(isLatest: isLatest) else {
                throw ActiveWorkoutStoreError.setIsNotLatest
            }
            let updated = try activeWorkoutStore.undoRecordedSet(
                draftID: draft.id,
                setID: set.id,
                expectedRevision: draft.revision
            )
            undoFeedbackTrigger &+= 1
            do {
                try liveWorkoutCoordinator.localSetWasUndone(localSetID: set.id)
            } catch {
                let message = gymLocalized(
                    gymSafeEnglishErrorMessage(error),
                    languageCode: gymCurrentLanguageCode()
                )
                liveQueueFailureMessage = message
                reportStatus(message, true)
            }
            if recordedSetConfirmation?.setID == set.id {
                dismissRecordedSetConfirmation()
            }
            guard isLatest else {
                applyActiveWorkoutActionStatus(
                    liveQueueFailure: liveQueueFailureMessage,
                    restProjectionWarning: nil,
                    success: gymText(
                        "Set restored for editing.",
                        "Підхід повернуто до редагування.",
                        "Подход возвращён к редактированию.",
                        languageCode: gymCurrentLanguageCode()
                    )
                )
                return
            }
            let restOutcome = try ActiveWorkoutRestReconciler.reconcile(
                draft: updated,
                store: activeWorkoutStore,
                manager: restTimers,
                title: currentRestExerciseName(updated)
            )
            applyActiveWorkoutActionStatus(
                liveQueueFailure: liveQueueFailureMessage,
                restProjectionWarning: restOutcome == .synchronized
                    ? nil
                    : gymText(
                        "Latest set restored, but old rest cleanup must be retried.",
                        "Останній підхід відновлено, але очищення старого відпочинку треба повторити.",
                        "Последний подход восстановлен, но очистку старого отдыха нужно повторить.",
                        languageCode: gymCurrentLanguageCode()
                    ),
                success: gymText(
                    "Latest set restored for editing. Rest stopped.",
                    "Останній підхід повернуто до редагування. Відпочинок зупинено.",
                    "Последний подход возвращён к редактированию. Отдых остановлен.",
                    languageCode: gymCurrentLanguageCode()
                )
            )
        } catch {
            showActionFailure(error, liveQueueFailure: liveQueueFailureMessage)
        }
    }

    /// Reverts the latest "Log all remaining" batch: every batch set returns to
    /// editable state (values kept) in one draft revision, and in a live room one
    /// `undo_set` per set is queued in reverse completion order.
    private func undoRecordedBatch(_ batch: RecordedBatchUndo, draft: ActiveWorkoutDraft) {
        recordedBatchUndo = nil
        guard batch.isCurrent(for: draft) else { return }
        let reversedSetIDs = Array(batch.setIDs.reversed())
        var liveQueueFailureMessage: String?
        do {
            try liveWorkoutCoordinator.preflightLocalSetsUndo(localSetIDs: reversedSetIDs)
            let updated = try activeWorkoutStore.undoRecordedBatch(
                draftID: draft.id,
                setIDs: batch.setIDs,
                restoringUndoableSetID: batch.restoringUndoableSetID,
                expectedRevision: draft.revision
            )
            undoFeedbackTrigger &+= 1
            do {
                try liveWorkoutCoordinator.localSetsWereUndone(localSetIDs: reversedSetIDs)
            } catch {
                let message = gymLocalized(
                    gymSafeEnglishErrorMessage(error),
                    languageCode: gymCurrentLanguageCode()
                )
                liveQueueFailureMessage = message
                reportStatus(message, true)
            }
            let restOutcome = try ActiveWorkoutRestReconciler.reconcile(
                draft: updated,
                store: activeWorkoutStore,
                manager: restTimers,
                title: currentRestExerciseName(updated)
            )
            let batchSetIDs = Set(batch.setIDs)
            withAnimation(GymMotion.animation(GymMotion.quick, reduceMotion: reduceMotion)) {
                collapsedExerciseIDs.subtract(
                    updated.exercises.compactMap { exercise in
                        exercise.sets.contains(where: { batchSetIDs.contains($0.id) })
                            ? exercise.id
                            : nil
                    }
                )
            }
            applyActiveWorkoutActionStatus(
                liveQueueFailure: liveQueueFailureMessage,
                restProjectionWarning: restOutcome == .synchronized
                    ? nil
                    : gymText(
                        "Sets restored, but old rest cleanup must be retried.",
                        "Підходи відновлено, але очищення старого відпочинку треба повторити.",
                        "Подходы восстановлены, но очистку старого отдыха нужно повторить.",
                        languageCode: gymCurrentLanguageCode()
                    ),
                success: gymText(
                    "Sets restored for editing.",
                    "Підходи повернуто до редагування.",
                    "Подходы возвращены к редактированию.",
                    languageCode: gymCurrentLanguageCode()
                )
            )
        } catch {
            showActionFailure(error, liveQueueFailure: liveQueueFailureMessage)
        }
    }

    private func startManualRest(_ seconds: Int) {
        guard let draft = currentDraft else { return }
        let title = currentRestExerciseName(draft)
        do {
            let updated = try activeWorkoutStore.beginRest(
                draftID: draft.id,
                expectedRevision: draft.revision,
                seconds: seconds
            )
            let restOutcome = try ActiveWorkoutRestReconciler.reconcile(
                draft: updated,
                store: activeWorkoutStore,
                manager: restTimers,
                title: title
            )
            if restOutcome == .synchronized {
                statusMessage = nil
                statusIsError = false
            } else {
                showRestProjectionWarning(
                    gymText(
                        "The rest timer could not be saved durably, so rest was stopped.",
                        "Таймер відпочинку не вдалося надійно зберегти, тому відпочинок зупинено.",
                        "Таймер отдыха не удалось надёжно сохранить, поэтому отдых остановлен.",
                        languageCode: gymCurrentLanguageCode()
                    )
                )
            }
        } catch {
            show(error)
        }
    }

    private func adjustManualRest(_ deltaSeconds: Int) {
        guard let draft = currentDraft else { return }
        let now = Date()
        let currentRemaining = draft.timing?.restingUntil.map {
            gymClampedSeconds($0.timeIntervalSince(now), max: 30 * 60)
        } ?? 0
        let adjusted = RestTimerLimits.adjusted(
            remainingSeconds: currentRemaining,
            deltaSeconds: deltaSeconds
        )
        if adjusted <= 0 {
            stopManualRest()
            return
        }
        do {
            let updated = try activeWorkoutStore.adjustRest(
                draftID: draft.id,
                expectedRevision: draft.revision,
                remainingSeconds: adjusted,
                now: now
            )
            let restOutcome = try ActiveWorkoutRestReconciler.reconcile(
                draft: updated,
                store: activeWorkoutStore,
                manager: restTimers,
                title: currentRestExerciseName(updated),
                now: now
            )
            if restOutcome == .synchronized {
                statusMessage = nil
                statusIsError = false
            } else {
                showRestProjectionWarning(
                    gymText(
                        "The adjusted rest timer could not be saved durably, so rest was stopped.",
                        "Скоригований таймер відпочинку не вдалося надійно зберегти, тому відпочинок зупинено.",
                        "Изменённый таймер отдыха не удалось надёжно сохранить, поэтому отдых остановлен.",
                        languageCode: gymCurrentLanguageCode()
                    )
                )
            }
        } catch {
            show(error)
        }
    }

    private func stopManualRest() {
        guard let draft = currentDraft else { return }
        do {
            let updated = try activeWorkoutStore.endRest(
                draftID: draft.id,
                expectedRevision: draft.revision
            )
            let restOutcome = try ActiveWorkoutRestReconciler.reconcile(
                draft: updated,
                store: activeWorkoutStore,
                manager: restTimers,
                title: currentRestExerciseName(updated)
            )
            if restOutcome == .synchronized {
                statusMessage = nil
                statusIsError = false
            } else {
                showRestProjectionWarning(
                    gymText(
                        "Rest was stopped, but old timer cleanup must be retried.",
                        "Відпочинок зупинено, але очищення старого таймера треба повторити.",
                        "Отдых остановлен, но очистку старого таймера нужно повторить.",
                        languageCode: gymCurrentLanguageCode()
                    )
                )
            }
        } catch {
            show(error)
        }
    }

    private func reloadCues() {
        let owner = workoutStore.accountStorageKey
        loadedCues = AccountScopedMap(ownerKey: owner, entries: ExerciseCueStore().cues(accountStorageKey: owner))
    }

    private func reloadRestTimes() {
        let owner = workoutStore.accountStorageKey
        loadedRestTimes = AccountScopedMap(ownerKey: owner, entries: ExerciseRestTimeStore().restTimes(accountStorageKey: owner))
    }

    /// Mirrors a cue save into the in-memory map instead of re-reading every cue from UserDefaults.
    private func applyCueSave(_ result: ExerciseCueSaveResult, identityKey: String) {
        let owner = workoutStore.accountStorageKey
        switch result {
        case .stored(let cue):
            if let next = loadedCues.applying(key: identityKey, value: cue, forOwner: owner) {
                loadedCues = next
            } else {
                reloadCues()
            }
        case .removed:
            if let next = loadedCues.applying(key: identityKey, value: nil, forOwner: owner) {
                loadedCues = next
            } else {
                reloadCues()
            }
        case .failed, .tooMany:
            reloadCues()
        }
    }

    /// Mirrors a custom-rest save into the in-memory map and drops the Live Activity cache.
    private func applyRestSave(_ result: ExerciseRestSaveResult, identityKey: String) {
        ExerciseRestTimesCache.shared.invalidate()
        let owner = workoutStore.accountStorageKey
        switch result {
        case .stored(let seconds):
            if let next = loadedRestTimes.applying(key: identityKey, value: seconds, forOwner: owner) {
                loadedRestTimes = next
            } else {
                reloadRestTimes()
            }
        case .removed:
            if let next = loadedRestTimes.applying(key: identityKey, value: nil, forOwner: owner) {
                loadedRestTimes = next
            } else {
                reloadRestTimes()
            }
        case .failed, .tooMany:
            reloadRestTimes()
        }
    }

    /// The exercise's own rest when the user set one, else the role-based default.
    private func restDurationSeconds(for exercise: ActiveWorkoutExercise) -> Int {
        let stored = workoutStore.exercise(id: exercise.exerciseID)
        let custom = cueIdentityKey(exercise, storedExercise: stored).flatMap { exerciseRestTimes[$0] }
        return ExerciseRestTime.effectiveSeconds(stored: custom, defaultSeconds: defaultRestDurationSeconds(for: exercise))
    }

    private func defaultRestDurationSeconds(for exercise: ActiveWorkoutExercise) -> Int {
        let stored = workoutStore.exercise(id: exercise.exerciseID)
        return RecommendationEngine.restDurationSeconds(
            exerciseCatalogKey: stored?.catalogKey ?? exercise.exerciseCatalogKey,
            exerciseName: stored?.name ?? exercise.exerciseName ?? ""
        )
    }

    private func currentRestExerciseName(_ draft: ActiveWorkoutDraft) -> String {
        guard let latestID = draft.undoableSetID,
              let exercise = draft.exercises.first(where: {
                  $0.sets.contains { $0.id == latestID }
              }) else {
            return gymText(
                "Workout",
                "Тренування",
                "Тренировка",
                languageCode: gymCurrentLanguageCode()
            )
        }
        return workoutStore.exercise(id: exercise.exerciseID).map { gymExerciseName($0) } ??
            exercise.exerciseName ?? "Workout"
    }

    private func nextSetDescription(_ draft: ActiveWorkoutDraft) -> String? {
        for exercise in draft.exercises {
            guard let index = exercise.sets.firstIndex(where: { !$0.isCompleted }) else { continue }
            let name = workoutStore.exercise(id: exercise.exerciseID).map { gymExerciseName($0) } ??
                exercise.exerciseName ?? gymText(
                    "Exercise",
                    "Вправа",
                    "Упражнение",
                    languageCode: gymCurrentLanguageCode()
                )
            return gymText(
                "Current target: \(name), set \(index + 1)",
                "Поточна ціль: \(name), підхід \(index + 1)",
                "Текущая цель: \(name), подход \(index + 1)",
                languageCode: gymCurrentLanguageCode()
            )
        }
        return nil
    }

    /// Actions of the "N sets left" confirmation. The dialog itself is attached
    /// to the exercise card's Finish button (see `finishExerciseConfirmation`)
    /// so iOS anchors it to that button instead of the screen root.
    @ViewBuilder
    private var finishExerciseDialogActions: some View {
        if let pair = pendingFinishExercisePair {
            // Hidden (not just disabled) whenever it would not be
            // possible: skipping replaces the shared plan's set list,
            // which `ActiveWorkoutStore.applyAdaptation` itself refuses
            // once a live room is attached, and `buildSkipCandidate`
            // returns nil when this is the workout's only exercise and
            // nothing in it has been recorded yet (skipping would leave
            // the draft with zero exercises, which is invalid).
            if !liveWorkoutCoordinator.planIsFrozenForCurrentDraft,
               WorkoutAdaptation.buildSkipCandidate(pair.draft, exerciseBlockID: pair.exercise.id) != nil {
                Button(
                    ActiveWorkoutFinishCopy.exerciseFinishWithoutButton(
                        unlogged: pendingFinishExerciseUnrecordedCount,
                        languageCode: gymCurrentLanguageCode()
                    )
                ) {
                    skipRemainingSets(pair.exercise, draft: pair.draft)
                    pendingFinishExerciseID = nil
                }
            }
            Button(ActiveWorkoutFinishCopy.exerciseMarkDoneButton(languageCode: gymCurrentLanguageCode())) {
                saveExercise(pair.exercise, draft: pair.draft)
                pendingFinishExerciseID = nil
            }
        }
        Button(
            ActiveWorkoutFinishCopy.cancelButton(languageCode: gymCurrentLanguageCode()),
            role: .cancel
        ) {
            pendingFinishExerciseID = nil
        }
    }

    private func finishExerciseConfirmationBinding(for exercise: ActiveWorkoutExercise) -> Binding<Bool> {
        Binding(
            get: { pendingFinishExerciseID == exercise.id },
            set: { isPresented in
                if !isPresented, pendingFinishExerciseID == exercise.id { pendingFinishExerciseID = nil }
            }
        )
    }

    /// Re-derives the live exercise/draft for `pendingFinishExerciseID` on
    /// every access, so the confirmation dialog's buttons never act on a
    /// stale snapshot taken when the dialog was opened.
    private var pendingFinishExercisePair: (exercise: ActiveWorkoutExercise, draft: ActiveWorkoutDraft)? {
        guard let id = pendingFinishExerciseID, let draft = currentDraft,
              let exercise = draft.exercises.first(where: { $0.id == id }) else { return nil }
        return (exercise, draft)
    }

    private var pendingFinishExerciseUnrecordedCount: Int {
        pendingFinishExercisePair?.exercise.sets.lazy.filter { !$0.isCompleted }.count ?? 0
    }

    /// Routes the exercise card's "Finish" button through a confirmation
    /// when sets remain unrecorded, instead of `saveExercise` silently
    /// marking all of them done (even at a still-default 0 kg). With
    /// nothing left unrecorded, behavior is unchanged: finish immediately.
    private func beginFinishExercise(_ exercise: ActiveWorkoutExercise, draft: ActiveWorkoutDraft) {
        guard exercise.sets.contains(where: { !$0.isCompleted }) else {
            saveExercise(exercise, draft: draft)
            return
        }
        pendingFinishExerciseID = exercise.id
    }

    /// "Пропустить их": finishes the exercise WITHOUT recording its
    /// remaining unrecorded sets. There is no dedicated "delete set"/"skip
    /// set" store API, so this reuses the exact mechanism the existing
    /// "Adapt workout" → time-cut flow already uses to drop sets from a live
    /// draft (`WorkoutAdaptation.build(reason: "timeCut")` filters out
    /// uncompleted sets and drops a block that becomes empty, then commits
    /// via `ActiveWorkoutStore.applyAdaptation`) — not new domain/
    /// persistence logic, the same existing structural-change path. The
    /// candidate itself comes from `WorkoutAdaptation.buildSkipCandidate`,
    /// the same pure builder the confirmation dialog uses to decide whether
    /// to offer "Skip them" at all, so the nil branch below is normally
    /// unreachable — it is a defensive no-op, never a silent fallback to a
    /// different action the user did not choose.
    private func skipRemainingSets(_ exercise: ActiveWorkoutExercise, draft: ActiveWorkoutDraft) {
        guard !liveWorkoutCoordinator.planIsFrozenForCurrentDraft else {
            show(LiveWorkoutSidecarError.invalidState)
            return
        }
        guard let candidate = WorkoutAdaptation.buildSkipCandidate(draft, exerciseBlockID: exercise.id) else {
            let message = gymText(
                "Can't skip: nothing here can be safely left unrecorded.",
                "Неможливо пропустити: тут нічого не можна безпечно залишити незаписаним.",
                "Нельзя пропустить: здесь нечего безопасно оставить незаписанным.",
                languageCode: gymCurrentLanguageCode()
            )
            statusMessage = message
            statusIsError = true
            return
        }
        do {
            let updated = try activeWorkoutStore.applyAdaptation(
                source: draft,
                candidate: candidate,
                isSolo: { !liveWorkoutCoordinator.planIsFrozenForCurrentDraft }
            )
            let restOutcome = try ActiveWorkoutRestReconciler.reconcile(
                draft: updated,
                store: activeWorkoutStore,
                manager: restTimers,
                title: currentRestExerciseName(updated)
            )
            _ = withAnimation(GymMotion.animation(GymMotion.quick, reduceMotion: reduceMotion)) {
                collapsedExerciseIDs.insert(exercise.id)
            }
            applyActiveWorkoutActionStatus(
                liveQueueFailure: nil,
                restProjectionWarning: restOutcome == .synchronized
                    ? nil
                    : gymText(
                        "Exercise saved, but old local rest controls could not be fully cleared.",
                        "Вправу збережено, але старі локальні елементи відпочинку не вдалося повністю очистити.",
                        "Упражнение сохранено, но старые локальные элементы отдыха не удалось полностью очистить.",
                        languageCode: gymCurrentLanguageCode()
                    ),
                success: gymText(
                    "Exercise saved. Remaining sets skipped.",
                    "Вправу збережено. Інші підходи пропущено.",
                    "Упражнение сохранено. Остальные подходы пропущены.",
                    languageCode: gymCurrentLanguageCode()
                )
            )
        } catch {
            show(error)
        }
    }

    private func saveExercise(_ exercise: ActiveWorkoutExercise, draft: ActiveWorkoutDraft) {
        guard !liveWorkoutCoordinator.planIsFrozenForCurrentDraft else {
            show(LiveWorkoutSidecarError.invalidState)
            return
        }
        do {
            let updated = try activeWorkoutStore.saveExercise(
                draftID: draft.id,
                exerciseBlockID: exercise.id,
                expectedRevision: draft.revision
            )
            let restOutcome = try ActiveWorkoutRestReconciler.reconcile(
                draft: updated,
                store: activeWorkoutStore,
                manager: restTimers,
                title: currentRestExerciseName(updated)
            )
            _ = withAnimation(GymMotion.animation(GymMotion.quick, reduceMotion: reduceMotion)) {
                collapsedExerciseIDs.insert(exercise.id)
            }
            applyActiveWorkoutActionStatus(
                liveQueueFailure: nil,
                restProjectionWarning: restOutcome == .synchronized
                    ? nil
                    : gymText(
                        "Exercise was saved, but old local rest controls could not be fully cleared.",
                        "Вправу збережено, але старі локальні елементи відпочинку не вдалося повністю очистити.",
                        "Упражнение сохранено, но старые локальные элементы отдыха не удалось полностью очистить.",
                        languageCode: gymCurrentLanguageCode()
                    ),
                success: gymText(
                    "Exercise saved.", "Вправу збережено.", "Упражнение сохранено.",
                    languageCode: gymCurrentLanguageCode()
                )
            )
        } catch {
            show(error)
        }
    }

    private func appendSet(to exercise: ActiveWorkoutExercise) {
        guard let draft = currentDraft else { return }
        guard !liveWorkoutCoordinator.planIsFrozenForCurrentDraft else {
            show(LiveWorkoutSidecarError.invalidState)
            return
        }
        let source = exercise.sets.last
        do {
            let updated = try activeWorkoutStore.appendSet(
                draftID: draft.id,
                exerciseBlockID: exercise.id,
                weight: source?.weight ?? workoutStore.lastWeight(exerciseID: exercise.exerciseID) ?? 0,
                reps: source?.reps ?? 10,
                expectedRevision: draft.revision,
                isSolo: { !liveWorkoutCoordinator.planIsFrozenForCurrentDraft }
            )
            let restOutcome = try ActiveWorkoutRestReconciler.reconcile(
                draft: updated,
                store: activeWorkoutStore,
                manager: restTimers,
                title: currentRestExerciseName(updated)
            )
            if restOutcome == .synchronized {
                statusMessage = nil
                statusIsError = false
            } else {
                showRestProjectionWarning(
                    gymText(
                        "Set added, but old local rest controls could not be fully cleared.",
                        "Підхід додано, але старі локальні елементи відпочинку не вдалося повністю очистити.",
                        "Подход добавлен, но старые локальные элементы отдыха не удалось полностью очистить.",
                        languageCode: gymCurrentLanguageCode()
                    )
                )
            }
        } catch {
            show(error)
        }
    }

    /// Exercise name plus consequence line for the "Remove exercise?" alert.
    /// Re-derived from the live draft on every render, never from a snapshot.
    private var removeExerciseAlertMessage: String {
        guard let id = pendingRemoveExerciseID,
              let exercise = currentDraft?.exercises.first(where: { $0.id == id }) else { return "" }
        let name = workoutStore.exercise(id: exercise.exerciseID).map { gymExerciseName($0) }
            ?? exercise.exerciseName
            ?? gymText(
                "Unavailable exercise",
                "Недоступна вправа",
                "Недоступное упражнение",
                languageCode: gymCurrentLanguageCode()
            )
        return gymRemoveExerciseAlertMessage(
            name: name,
            recordedSetCount: exercise.sets.lazy.filter(\.isCompleted).count
        )
    }

    /// Name, "Set N: 40 kg × 10" and the consequence line for the "Delete set?" alert.
    /// Re-derived from the live draft on every render, never from a snapshot.
    private var deleteRecordedSetAlertMessage: String {
        guard let id = pendingDeleteRecordedSetID,
              let draft = currentDraft,
              let exercise = draft.exercises.first(where: { $0.sets.contains(where: { $0.id == id }) }),
              let index = exercise.sets.firstIndex(where: { $0.id == id }) else { return "" }
        let set = exercise.sets[index]
        let name = workoutStore.exercise(id: exercise.exerciseID).map { gymExerciseName($0) }
            ?? exercise.exerciseName
            ?? gymText(
                "Unavailable exercise",
                "Недоступна вправа",
                "Недоступное упражнение",
                languageCode: gymCurrentLanguageCode()
            )
        let target = gymText(
            "Set \(index + 1): \(weightRepsSummary(weight: set.weight, reps: set.reps))",
            "Підхід \(index + 1): \(weightRepsSummary(weight: set.weight, reps: set.reps))",
            "Подход \(index + 1): \(weightRepsSummary(weight: set.weight, reps: set.reps))",
            languageCode: gymCurrentLanguageCode()
        )
        let impact = gymText(
            "This set will be removed from the workout.",
            "Підхід буде видалено з тренування.",
            "Подход будет удалён из тренировки.",
            languageCode: gymCurrentLanguageCode()
        )
        return [name, target, impact].joined(separator: "\n")
    }

    /// Dashed "+ Add exercise" between the last exercise panel and the finish panel.
    private var addExerciseButton: some View {
        GymDashedAddButton(
            title: gymText(
                "+ Add exercise", "+ Додати вправу", "+ Добавить упражнение",
                languageCode: gymCurrentLanguageCode()
            ),
            accessibilityLabelText: gymText(
                "Add exercise to workout",
                "Додати вправу до тренування",
                "Добавить упражнение в тренировку",
                languageCode: gymCurrentLanguageCode()
            ),
            minHeight: 48
        ) {
            showingAddExercisePicker = true
        }
    }

    /// Catalog exercises that are not already part of the running workout.
    private var addableExercises: [Exercise] {
        let present = currentDraft?.exercises ?? []
        let presentIDs = Set(present.map(\.exerciseID))
        let presentKeys = Set(present.compactMap(\.exerciseCatalogKey))
        return workoutStore.exercises.filter { exercise in
            !presentIDs.contains(exercise.id)
                && !(exercise.catalogKey.map(presentKeys.contains) ?? false)
        }
    }

    private var addExerciseSessionCounts: [UUID: Int] {
        Dictionary(
            uniqueKeysWithValues: workoutStore.exercises.map { exercise in
                (exercise.id, workoutStore.progressStats(exerciseID: exercise.id).sessionCount)
            }
        )
    }

    /// Appends the picked exercise (3 prefilled pending sets) through the store, which
    /// checks the revision, duplicates, limits and the live-room freeze itself.
    private func addExercise(_ exercise: Exercise) {
        guard let draft = currentDraft else { return }
        guard !liveWorkoutCoordinator.planIsFrozenForCurrentDraft else {
            show(LiveWorkoutSidecarError.invalidState)
            return
        }
        do {
            let updated = try activeWorkoutStore.addExercise(
                draftID: draft.id,
                exerciseID: exercise.id,
                expectedRevision: draft.revision,
                workoutStore: workoutStore,
                isSolo: { !liveWorkoutCoordinator.planIsFrozenForCurrentDraft }
            )
            let restOutcome = try ActiveWorkoutRestReconciler.reconcile(
                draft: updated,
                store: activeWorkoutStore,
                manager: restTimers,
                title: currentRestExerciseName(updated)
            )
            if restOutcome == .synchronized {
                statusMessage = nil
                statusIsError = false
            } else {
                showRestProjectionWarning(restCleanupWarning)
            }
        } catch {
            show(error)
        }
    }

    /// Replaces a pending exercise in place (same block and position) with the picked one
    /// through the store, which checks the revision, recorded sets, duplicates, limits and
    /// the live-room freeze itself. A refusal shows the usual status message; no undo.
    private func replaceExercise(blockID: UUID, with exercise: Exercise) {
        guard let draft = currentDraft else { return }
        guard !liveWorkoutCoordinator.planIsFrozenForCurrentDraft else {
            show(LiveWorkoutSidecarError.invalidState)
            return
        }
        let oldSetIDs = Set(draft.exercises.first(where: { $0.id == blockID })?.sets.map(\.id) ?? [])
        do {
            let updated = try activeWorkoutStore.replaceExercise(
                draftID: draft.id,
                exerciseBlockID: blockID,
                newExerciseID: exercise.id,
                expectedRevision: draft.revision,
                workoutStore: workoutStore,
                isSolo: { !liveWorkoutCoordinator.planIsFrozenForCurrentDraft }
            )
            if pendingFinishExerciseID == blockID { pendingFinishExerciseID = nil }
            forgetTransientState(forSetIDs: oldSetIDs)
            let restOutcome = try ActiveWorkoutRestReconciler.reconcile(
                draft: updated,
                store: activeWorkoutStore,
                manager: restTimers,
                title: currentRestExerciseName(updated)
            )
            if restOutcome == .synchronized {
                statusMessage = nil
                statusIsError = false
            } else {
                showRestProjectionWarning(restCleanupWarning)
            }
            let languageCode = gymCurrentLanguageCode()
            toasts?.show(
                gymText("Exercise replaced.", "Вправу замінено.", "Упражнение заменено.", languageCode: languageCode)
            )
        } catch {
            show(error)
        }
    }

    /// Moves one exercise one position up (-1) or down (+1) through the store,
    /// which checks the revision, the commit lock and the live-room freeze itself.
    private func moveExercise(_ exercise: ActiveWorkoutExercise, by offset: Int) {
        guard let draft = currentDraft else { return }
        guard !liveWorkoutCoordinator.planIsFrozenForCurrentDraft else {
            show(LiveWorkoutSidecarError.invalidState)
            return
        }
        do {
            _ = try withAnimation(GymMotion.animation(reduceMotion: reduceMotion)) {
                try activeWorkoutStore.moveExercise(
                    draftID: draft.id,
                    exerciseBlockID: exercise.id,
                    by: offset,
                    expectedRevision: draft.revision,
                    isSolo: { !liveWorkoutCoordinator.planIsFrozenForCurrentDraft }
                )
            }
            moveExerciseFeedbackTrigger &+= 1
        } catch {
            show(error)
        }
    }

    /// Drag-to-reorder is offered only for an editable multi-exercise plan: never
    /// while finishing, bound to a live room, or viewing a participant's tab.
    private func canReorderExercises(_ draft: ActiveWorkoutDraft) -> Bool {
        activeWorkoutCanRemoveExercise(
            exerciseCount: draft.exercises.count,
            hasCommitIntent: draft.commitIntent != nil,
            isLivePlanFrozen: liveWorkoutCoordinator.planIsFrozenForCurrentDraft
        ) && (!liveWorkoutCoordinator.isAttachedToCurrentDraft || liveParticipantSelection == .current)
    }

    // MARK: Workout note

    /// Row under the hero: "Add note" when empty, a 2-line preview when set. Editing is offered
    /// only where `activeWorkoutCanEditNote` allows it; otherwise an existing note is read-only.
    @ViewBuilder
    private func workoutNoteRow(_ draft: ActiveWorkoutDraft) -> some View {
        let canEdit = activeWorkoutCanEditNote(
            hasCommitIntent: draft.commitIntent != nil,
            isLivePlanFrozen: liveWorkoutCoordinator.planIsFrozenForCurrentDraft,
            isOwnTab: !liveWorkoutCoordinator.isAttachedToCurrentDraft || liveParticipantSelection == .current
        )
        if let note = draft.note {
            if canEdit {
                Button { showingNoteEditor = true } label: {
                    workoutNoteRowContent(note: note, showsChevron: true)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(gymWorkoutNoteLabel()), \(note)")
                .accessibilityAddTraits(.isButton)
            } else {
                workoutNoteRowContent(note: note, showsChevron: false)
                    .accessibilityElement(children: .combine)
            }
        } else if canEdit {
            Button { showingNoteEditor = true } label: {
                HStack(spacing: 10) {
                    Image(systemName: "pencil")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(GymTheme.textSecondary)
                    Text(gymWorkoutNoteAddLabel())
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(GymTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: GymTheme.compactCornerRadius, style: .continuous)
                        .fill(GymTheme.surfaceVariant.opacity(0.62))
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(gymWorkoutNoteAddLabel())
            .accessibilityAddTraits(.isButton)
        }
    }

    private func workoutNoteRowContent(note: String, showsChevron: Bool) -> some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(gymWorkoutNoteLabel())
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(GymTheme.textSecondary)
                Text(note)
                    .font(.subheadline)
                    .foregroundStyle(GymTheme.textPrimary)
                    .gymLineLimit(2, accessibility: 6)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(GymTheme.textSecondary)
                    .padding(.top, 4)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: GymTheme.compactCornerRadius, style: .continuous)
                .fill(GymTheme.surfaceVariant.opacity(0.62))
        )
        .contentShape(Rectangle())
    }

    /// Saves the note through the store, which trims, validates, skips an unchanged value and
    /// refuses while the plan is frozen, while finishing and on a stale revision. Returns nil when
    /// saved, otherwise the message the open editor shows (it stays open with the typed text).
    private func saveNote(_ raw: String) -> String? {
        gymWorkoutNoteSaveOutcome {
            guard let draft = currentDraft else { throw ActiveWorkoutStoreError.noActiveWorkout }
            _ = try activeWorkoutStore.updateNote(
                draftID: draft.id,
                raw: raw,
                expectedRevision: draft.revision,
                isSolo: { !liveWorkoutCoordinator.planIsFrozenForCurrentDraft }
            )
        }
    }

    /// True while the note may be edited here (own tab, not finishing, plan not frozen).
    private var canEditNoteNow: Bool {
        guard let draft = currentDraft else { return false }
        return activeWorkoutCanEditNote(
            hasCommitIntent: draft.commitIntent != nil,
            isLivePlanFrozen: liveWorkoutCoordinator.planIsFrozenForCurrentDraft,
            isOwnTab: !liveWorkoutCoordinator.isAttachedToCurrentDraft || liveParticipantSelection == .current
        )
    }

    /// Drag-and-drop commit: one store write that moves the block to `index`
    /// (same revision/lock/live-freeze checks as the one-step move). The haptic
    /// and animation belong to the drag. False when the store refused the move.
    private func moveExercise(id: UUID, to index: Int) -> Bool {
        guard let draft = currentDraft else { return false }
        guard !liveWorkoutCoordinator.planIsFrozenForCurrentDraft else {
            show(LiveWorkoutSidecarError.invalidState)
            return false
        }
        do {
            _ = try activeWorkoutStore.moveExercise(
                draftID: draft.id,
                exerciseBlockID: id,
                to: index,
                expectedRevision: draft.revision,
                isSolo: { !liveWorkoutCoordinator.planIsFrozenForCurrentDraft }
            )
            return true
        } catch {
            show(error)
            return false
        }
    }

    /// Deletes one set (pending or recorded). A recorded set is confirmed first and
    /// the list simply updates; a pending set deletes at once and offers a toast
    /// with Undo that puts it back in the same position (the Live Activity follows
    /// the draft publisher).
    private func deleteSet(_ set: ActiveWorkoutSet, draft: ActiveWorkoutDraft) {
        guard !liveWorkoutCoordinator.planIsFrozenForCurrentDraft else {
            errorFeedbackTrigger &+= 1
            show(LiveWorkoutSidecarError.invalidState)
            return
        }
        let location = draft.exercises.lazy.compactMap { exercise -> (blockID: UUID, index: Int)? in
            guard let index = exercise.sets.firstIndex(where: { $0.id == set.id }) else { return nil }
            return (exercise.id, index)
        }.first
        do {
            let updated = try activeWorkoutStore.deleteSet(
                draftID: draft.id,
                setID: set.id,
                expectedRevision: draft.revision,
                isSolo: { !liveWorkoutCoordinator.planIsFrozenForCurrentDraft }
            )
            forgetTransientState(forSetIDs: [set.id])
            deleteFeedbackTrigger &+= 1
            let restOutcome = try ActiveWorkoutRestReconciler.reconcile(
                draft: updated,
                store: activeWorkoutStore,
                manager: restTimers,
                title: currentRestExerciseName(updated)
            )
            if restOutcome == .synchronized {
                statusMessage = nil
                statusIsError = false
            } else {
                showRestProjectionWarning(restCleanupWarning)
            }
            if !set.isCompleted, let location {
                offerPendingSetUndo(set, blockID: location.blockID, index: location.index, draftID: draft.id)
            }
        } catch {
            show(error)
        }
    }

    /// "Set deleted" + Undo toast for a deleted pending set. Undo restores the
    /// same set (id and values) at its old position; it is refused quietly when
    /// the workout moved on (another draft, a frozen plan, a duplicate).
    private func offerPendingSetUndo(
        _ set: ActiveWorkoutSet,
        blockID: UUID,
        index: Int,
        draftID: UUID
    ) {
        let languageCode = gymCurrentLanguageCode()
        toasts?.show(
            gymText("Set deleted", "Підхід видалено", "Подход удалён", languageCode: languageCode),
            action: GymToast.Action(
                title: gymText("Undo", "Скасувати", "Отменить", languageCode: languageCode)
            ) {
                restoreDeletedPendingSet(set, blockID: blockID, index: index, draftID: draftID)
            }
        )
    }

    private func restoreDeletedPendingSet(
        _ set: ActiveWorkoutSet,
        blockID: UUID,
        index: Int,
        draftID: UUID
    ) {
        guard let draft = currentDraft, draft.id == draftID else { return }
        do {
            _ = try activeWorkoutStore.restoreDeletedPendingSet(
                draftID: draft.id,
                exerciseBlockID: blockID,
                set: set,
                at: index,
                expectedRevision: draft.revision,
                isSolo: { !liveWorkoutCoordinator.planIsFrozenForCurrentDraft }
            )
            undoFeedbackTrigger &+= 1
        } catch {
            show(error)
        }
    }

    /// Removes a whole exercise (and any sets recorded in it). A rest started
    /// by one of its sets stops with it; otherwise the timer is untouched.
    private func removeExercise(id: UUID) {
        guard let draft = currentDraft,
              let exercise = draft.exercises.first(where: { $0.id == id }) else { return }
        guard !liveWorkoutCoordinator.planIsFrozenForCurrentDraft else {
            show(LiveWorkoutSidecarError.invalidState)
            return
        }
        do {
            let updated = try activeWorkoutStore.removeExercise(
                draftID: draft.id,
                exerciseBlockID: exercise.id,
                expectedRevision: draft.revision,
                isSolo: { !liveWorkoutCoordinator.planIsFrozenForCurrentDraft }
            )
            collapsedExerciseIDs.remove(exercise.id)
            deleteFeedbackTrigger &+= 1
            if pendingFinishExerciseID == exercise.id { pendingFinishExerciseID = nil }
            forgetTransientState(forSetIDs: Set(exercise.sets.map(\.id)))
            let restOutcome = try ActiveWorkoutRestReconciler.reconcile(
                draft: updated,
                store: activeWorkoutStore,
                manager: restTimers,
                title: currentRestExerciseName(updated)
            )
            if restOutcome == .synchronized {
                statusMessage = nil
                statusIsError = false
            } else {
                showRestProjectionWarning(restCleanupWarning)
            }
        } catch {
            show(error)
        }
    }

    private var restCleanupWarning: String {
        gymText(
            "Workout updated, but old local rest controls could not be fully cleared.",
            "Тренування оновлено, але старі локальні елементи відпочинку не вдалося повністю очистити.",
            "Тренировка обновлена, но старые локальные элементы отдыха не удалось полностью очистить.",
            languageCode: gymCurrentLanguageCode()
        )
    }

    /// Drops view-only state that pointed at sets that no longer exist.
    private func forgetTransientState(forSetIDs ids: Set<UUID>) {
        expandedSetIDs.subtract(ids)
        if let focused = focusedSetField, ids.contains(focused.setID) { focusedSetField = nil }
        if let voiceID = voiceCommandSetID, ids.contains(voiceID) { cancelVoiceCommand() }
        if let confirmation = recordedSetConfirmation, ids.contains(confirmation.setID) {
            dismissRecordedSetConfirmation()
        }
    }

    /// Routes the primary "Finish" tap through a confirmation when any planned
    /// set is not completed (unfinished sets are dropped from the saved
    /// workout). A locked commit intent (retry) and fully completed workouts
    /// finish immediately.
    private func requestFinish(_ draft: ActiveWorkoutDraft) {
        // Like Log: commit a field still being edited, then act on the committed draft.
        if focusedSetField != nil {
            focusedSetField = nil
            gymResignFirstResponder()
            Task { @MainActor in
                await Task.yield()
                if let liveDraft = currentDraft { routeFinish(liveDraft) }
            }
            return
        }
        routeFinish(draft)
    }

    private func routeFinish(_ draft: ActiveWorkoutDraft) {
        guard draft.completedSetCount > 0 || draft.commitIntent != nil else {
            showingNothingLoggedAlert = true
            return
        }
        switch ActiveWorkoutFinishDecision.decide(
            planned: draft.plannedSetCount,
            completed: draft.completedSetCount,
            hasCommitIntent: draft.commitIntent != nil
        ) {
        case .finishNow: finish(draft)
        case .confirmUnlogged: showingFinishConfirmation = true
        }
    }

    private var finishConfirmationMessage: String {
        let remaining = max(
            (currentDraft?.plannedSetCount ?? 0) - (currentDraft?.completedSetCount ?? 0),
            0
        )
        return ActiveWorkoutFinishCopy.workoutMessage(
            unlogged: remaining, languageCode: gymCurrentLanguageCode()
        )
    }

    /// Saves the draft to history. When a watch or health-import workout already covers its
    /// time, asks first (keep both or discard the phone workout). A locked commit intent is a
    /// retry of an already-made decision and is never asked again.
    private func finish(_ draft: ActiveWorkoutDraft, keepingWatchOverlap: Bool = false) {
        if !keepingWatchOverlap, draft.commitIntent == nil,
           ActiveWorkoutWatchOverlap.coveringWorkout(
               draftStartedAt: draft.startedAt,
               finishedAt: max(Date(), draft.lastModifiedAt),
               workouts: workoutStore.workouts
           ) != nil {
            // finish() can run from the "Finish workout?" alert's button. Raise the overlap
            // alert on the next runloop, after that alert has started closing, so it is never
            // presented while another alert is still on screen.
            DispatchQueue.main.async { showingWatchOverlapConfirmation = true }
            return
        }
        do {
            let workout = try activeWorkoutStore.finish(
                draftID: draft.id,
                expectedRevision: draft.revision,
                into: workoutStore
            )
            do {
                try liveWorkoutCoordinator.localWorkoutWasFinished(localDraftID: draft.id)
            } catch {
                reportStatus(gymSafeEnglishErrorMessage(error), true)
            }
            restTimers.cancel(id: timerKey(draftID: draft.id))
            onFinished(workout.id)
        } catch {
            show(error)
        }
    }

    private func discard() {
        guard let draft = currentDraft else {
            onDiscarded()
            return
        }
        do {
            let wasAttached = liveWorkoutCoordinator.isAttachedToCurrentDraft
            try activeWorkoutStore.discard(
                draftID: draft.id,
                expectedRevision: draft.revision
            )
            if wasAttached {
                // Local discard is durable; detach the sidecar and close the room
                // (owner cancels, member leaves) in the background, like Android.
                liveWorkoutCoordinator.afterLocalWorkoutDiscarded()
            }
            restTimers.cancel(id: timerKey(draftID: draft.id))
            reportStatus(
                gymText(
                    "Active workout discarded.",
                    "Активне тренування відкинуто.",
                    "Активная тренировка удалена.",
                    languageCode: gymCurrentLanguageCode()
                ),
                false
            )
            onDiscarded()
        } catch {
            show(error)
        }
    }

    private func timerKey(draftID: UUID) -> String {
        ActiveWorkoutRestReconciler.timerID(for: draftID)
    }

    private func reconcileRestProjection() {
        guard let draft = currentDraft else { return }
        do {
            let outcome = try ActiveWorkoutRestReconciler.reconcile(
                draft: draft,
                store: activeWorkoutStore,
                manager: restTimers,
                title: currentRestExerciseName(draft)
            )
            guard outcome != .synchronized else { return }
            showRestProjectionWarning(
                gymText(
                    "Workout progress was restored, but rest-timer recovery was incomplete. Rest was stopped safely.",
                    "Прогрес тренування відновлено, але відновлення таймера відпочинку не завершено. Відпочинок безпечно зупинено.",
                    "Прогресс тренировки восстановлен, но восстановление таймера отдыха не завершено. Отдых безопасно остановлен.",
                    languageCode: gymCurrentLanguageCode()
                )
            )
        } catch {
            show(error)
        }
    }

    private func showRestProjectionWarning(_ message: String) {
        statusMessage = message
        statusIsError = true
    }

    private func applyActiveWorkoutActionStatus(
        liveQueueFailure: String?,
        restProjectionWarning: String?,
        success: String
    ) {
        let resolved = activeWorkoutActionStatus(
            liveQueueFailure: liveQueueFailure,
            restProjectionWarning: restProjectionWarning,
            success: success
        )
        statusMessage = resolved.message
        statusIsError = resolved.isError
    }

    private func showActionFailure(
        _ error: Error,
        liveQueueFailure: String?
    ) {
        errorFeedbackTrigger &+= 1
        guard let liveQueueFailure else {
            show(error)
            return
        }
        applyActiveWorkoutActionStatus(
            liveQueueFailure: liveQueueFailure,
            restProjectionWarning: gymErrorMessage(error),
            success: ""
        )
    }

    private func collapseCompletedExercises() {
        guard let draft = currentDraft else { return }
        let currentExerciseID = draft.exercises.first(where: { exercise in
            exercise.sets.contains(where: { !$0.isCompleted })
        })?.id
        let undoableExerciseID = draft.undoableSetID.flatMap { undoableSetID in
            draft.exercises.first(where: { exercise in
                exercise.sets.contains(where: { $0.id == undoableSetID })
            })?.id
        }
        collapsedExerciseIDs = Set(
            draft.exercises.compactMap { exercise in
                exercise.id == currentExerciseID || exercise.id == undoableExerciseID
                    ? nil
                    : exercise.id
            }
        )
    }

    static func clock(_ interval: TimeInterval) -> String {
        let seconds = max(0, Int(interval.rounded(.down)))
        let hours = seconds / 3_600
        let minutes = seconds % 3_600 / 60
        let remainder = seconds % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, remainder)
            : String(format: "%02d:%02d", minutes, remainder)
    }

    private func show(_ error: Error) {
        statusMessage = gymErrorMessage(error)
        statusIsError = true
    }

    // MARK: Voice set logging (in-workout commands)

    /// "Записано: 80 кг × 8" with an "Отменить" action wired to the same
    /// undo path as a completed row's long-press "Отменить подход".
    private func recordedSetConfirmationBanner(_ confirmation: (message: String, setID: UUID)) -> some View {
        undoBanner(message: confirmation.message) {
            if let draft = currentDraft, let set = activeSet(id: confirmation.setID) {
                undoLatestSet(set, draft: draft)
            }
            dismissRecordedSetConfirmation()
        }
    }

    /// Confirmation text plus an Undo action. At accessibility sizes the message wraps in
    /// full and Undo sits on its own line, so neither is truncated or broken mid-word.
    private func undoBanner(message: String, onUndo: @escaping () -> Void) -> some View {
        let icon = Image(systemName: "checkmark.circle.fill")
            .foregroundStyle(GymTheme.primary)
            .accessibilityHidden(true)
        let text = Text(message)
            .font(.subheadline)
            .foregroundStyle(GymTheme.textPrimary)
        let undoButton = Button(action: onUndo) {
            Text(gymText("Undo", "Скасувати", "Отменить", languageCode: gymCurrentLanguageCode()))
                .font(.subheadline.weight(.semibold))
                .fixedSize()
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(GymPressableStyle())
        .foregroundStyle(GymTheme.primary)
        return Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        icon
                        text.fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.top, 10)
                    undoButton
                }
            } else {
                HStack(alignment: .center, spacing: 10) {
                    icon
                    text
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Spacer(minLength: 8)
                    undoButton
                }
            }
        }
        // The Undo target is 44pt tall, so the banner needs little vertical padding.
        .padding(.horizontal, 12)
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: GymTheme.controlCornerRadius, style: .continuous)
                .fill(GymTheme.surface)
        )
        .overlay {
            RoundedRectangle(cornerRadius: GymTheme.controlCornerRadius, style: .continuous)
                .strokeBorder(GymTheme.outlineSoft, lineWidth: GymTheme.hairlineWidth)
        }
        .accessibilityElement(children: .combine)
    }

    /// "All sets saved." + "Undo", shown for a few seconds after "Log all remaining"
    /// while nothing else has changed the workout.
    private func recordedBatchUndoBanner(
        _ batch: RecordedBatchUndo,
        draft: ActiveWorkoutDraft
    ) -> some View {
        undoBanner(message: batch.message) {
            undoRecordedBatch(batch, draft: draft)
        }
    }

    /// The mic button (idle look) is only rendered outside the listening/
    /// typed rows, so a matching `voiceCommandSetID` here always means a
    /// permission request is pending for this set — cancel it.
    private func toggleVoiceCommand(
        set: ActiveWorkoutSet,
        exercise: ActiveWorkoutExercise,
        exerciseName: String,
        position: Int,
        draft: ActiveWorkoutDraft
    ) {
        if voiceCommandSetID == set.id {
            cancelVoiceCommand()
        } else {
            startVoiceCommand(set: set, exercise: exercise, exerciseName: exerciseName, position: position, draft: draft)
        }
    }

    /// Checks availability first so a previously denied/unavailable device
    /// never re-prompts: it goes straight to the typed state. Otherwise the
    /// phase is set to `.requesting` — the UI stays in its normal, idle look
    /// (per design) — and `service.start` is awaited; that call only returns
    /// once speech + microphone authorization is granted and recognition is
    /// actually running, at which point the phase flips to `.listening`.
    private func startVoiceCommand(
        set: ActiveWorkoutSet,
        exercise: ActiveWorkoutExercise,
        exerciseName: String,
        position: Int,
        draft: ActiveWorkoutDraft
    ) {
        cancelVoiceCommand()
        dismissRecordedSetConfirmation()
        let language = gymCurrentLanguageCode()
        guard case .available = voiceTranscriptionService.availability(languageCode: language) else {
            voiceCommandSetID = set.id
            voiceCommandPhase = .typed
            voiceCommandFallbackText = ""
            return
        }
        voiceCommandPartialTranscript = ""
        voiceCommandSetID = set.id
        voiceCommandPhase = .requesting
        let generation = UUID()
        voiceCommandGeneration = generation
        let service = voiceTranscriptionService
        voiceCommandListeningTask = Task { @MainActor in
            do {
                try await service.start(
                    languageCode: language,
                    onPartialResult: { value in
                        guard voiceCommandGeneration == generation else { return }
                        voiceCommandPartialTranscript = VoiceWorkoutDraftParser.truncatedUTF8(value)
                    },
                    onEvent: { event in
                        guard voiceCommandGeneration == generation else { return }
                        switch event {
                        case .finished:
                            // Auto-stop on end of speech (or the service's own
                            // 60 s cap) lands here; the service has already
                            // stopped itself.
                            let transcript = voiceCommandPartialTranscript
                            voiceCommandSetID = nil
                            voiceCommandPhase = nil
                            applyVoiceTranscript(
                                transcript, set: set, exercise: exercise, exerciseName: exerciseName,
                                position: position, draft: draft, isSpoken: true
                            )
                        case .failed:
                            voiceCommandSetID = set.id
                            voiceCommandPhase = .typed
                            voiceCommandFallbackText = ""
                        }
                    }
                )
                // start() only returns once authorization was granted and the
                // audio engine is actually running — that is "listening".
                guard voiceCommandGeneration == generation else { return }
                if voiceCommandPhase == .requesting { voiceCommandPhase = .listening }
            } catch is CancellationError {
                // Expected for manual stop, view disappearance, and restart.
            } catch {
                // Denied/unavailable/unsupported/audio-failure: go straight
                // to the typed state, matching the availability() shortcut
                // above. Never falls back to server recognition.
                guard voiceCommandGeneration == generation else { return }
                voiceCommandSetID = set.id
                voiceCommandPhase = .typed
                voiceCommandFallbackText = ""
            }
        }
    }

    private func stopVoiceCommandAndProcess(
        set: ActiveWorkoutSet,
        exercise: ActiveWorkoutExercise,
        exerciseName: String,
        position: Int,
        draft: ActiveWorkoutDraft
    ) {
        let transcript = voiceCommandPartialTranscript
        voiceCommandGeneration = UUID()
        voiceCommandListeningTask?.cancel()
        voiceCommandListeningTask = nil
        voiceTranscriptionService.stop()
        voiceCommandSetID = nil
        voiceCommandPhase = nil
        applyVoiceTranscript(transcript, set: set, exercise: exercise, exerciseName: exerciseName, position: position, draft: draft, isSpoken: true)
    }

    /// "ввести текстом": stops recognition without processing the partial
    /// transcript and moves straight to the typed state for the same set.
    private func switchVoiceCommandToTyped(set: ActiveWorkoutSet) {
        voiceCommandGeneration = UUID()
        voiceCommandListeningTask?.cancel()
        voiceCommandListeningTask = nil
        voiceTranscriptionService.stop()
        voiceCommandPartialTranscript = ""
        voiceCommandFallbackText = ""
        voiceCommandSetID = set.id
        voiceCommandPhase = .typed
    }

    /// Stops recognition without processing anything: view disappearance,
    /// backgrounding, closing the typed state, and the start of a new voice
    /// command all funnel through here. No transcript or audio is ever
    /// persisted or logged.
    private func cancelVoiceCommand() {
        voiceCommandGeneration = UUID()
        voiceCommandListeningTask?.cancel()
        voiceCommandListeningTask = nil
        voiceTranscriptionService.stop()
        voiceCommandSetID = nil
        voiceCommandPhase = nil
        voiceCommandFallbackText = ""
        voiceCommandPartialTranscript = ""
    }

    /// Trims and captures `voiceCommandFallbackText` synchronously (no
    /// dependency on focus loss to commit the field first) before clearing
    /// UI state, then routes through the exact same `applyVoiceTranscript`
    /// pipeline a spoken command uses.
    private func submitVoiceFallback(
        set: ActiveWorkoutSet,
        exercise: ActiveWorkoutExercise,
        exerciseName: String,
        position: Int,
        draft: ActiveWorkoutDraft
    ) {
        let text = voiceCommandFallbackText.trimmingCharacters(in: .whitespacesAndNewlines)
        voiceCommandFallbackText = ""
        voiceCommandSetID = nil
        voiceCommandPhase = nil
        guard !text.isEmpty else { return }
        applyVoiceTranscript(text, set: set, exercise: exercise, exerciseName: exerciseName, position: position, draft: draft)
    }

    private func applyVoiceTranscript(
        _ transcript: String,
        set: ActiveWorkoutSet,
        exercise: ActiveWorkoutExercise,
        exerciseName: String,
        position: Int,
        draft: ActiveWorkoutDraft,
        isSpoken: Bool = false
    ) {
        guard !transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            // Spoken path only: tell the user nothing was recognized (typed-empty stays silent).
            if isSpoken {
                reportStatus(
                    gymText(
                        "Didn't catch that",
                        "Нічого не почув",
                        "Ничего не услышал",
                        languageCode: gymCurrentLanguageCode()
                    ),
                    true
                )
            }
            return
        }
        let command = VoiceWorkoutCommandParser.parse(transcript, locale: gymCurrentLanguageCode())
        switch command {
        case let .logSet(weightKg, reps):
            performVoiceLogSet(weightKg: weightKg, reps: reps, set: set, exercise: exercise, exerciseName: exerciseName, draft: draft)
        case .repeatPrevious:
            performVoiceRepeatPrevious(set: set, exercise: exercise, exerciseName: exerciseName, position: position, draft: draft)
        case .skipRest:
            performVoiceSkipRest()
        case let .unknown(rawTranscript, _):
            let message = gymText(
                "Didn't understand: \"\(rawTranscript)\"",
                "Не зрозумів: «\(rawTranscript)»",
                "Не понял: «\(rawTranscript)»",
                languageCode: gymCurrentLanguageCode()
            )
            // A transient hint: the toast host shows it and announces it politely.
            reportStatus(message, true)
        }
    }

    /// Fills missing weight/reps from the current set's already-entered
    /// values, then records the CURRENT set through the exact same
    /// `updateSet`/`recordSet` path the visible "Log set" button uses,
    /// respecting the same freeze/commit-lock rules.
    private func performVoiceLogSet(
        weightKg: Double?,
        reps: Int?,
        set: ActiveWorkoutSet,
        exercise: ActiveWorkoutExercise,
        exerciseName: String,
        draft: ActiveWorkoutDraft
    ) {
        guard let liveDraft = currentDraft, liveDraft.id == draft.id,
              let liveExercise = liveDraft.exercises.first(where: { $0.id == exercise.id }),
              let liveSet = liveExercise.sets.first(where: { $0.id == set.id }), !liveSet.isCompleted else { return }
        let fieldsDisabled = activeWorkoutValueEditorsAreDisabled(
            isCompleted: liveSet.isCompleted,
            hasCommitIntent: liveDraft.commitIntent != nil,
            isLivePlanFrozen: liveWorkoutCoordinator.planIsFrozenForCurrentDraft
        )
        guard !fieldsDisabled else {
            let message = gymText(
                "Recording is locked while completion is confirmed.",
                "Запис заблоковано, доки підтверджується завершення.",
                "Запись заблокирована, пока подтверждается завершение.",
                languageCode: gymCurrentLanguageCode()
            )
            // A transient hint: the toast host shows it and announces it politely.
            reportStatus(message, true)
            return
        }
        let resolvedWeight = weightKg ?? liveSet.weight
        let resolvedReps = reps ?? liveSet.reps
        if resolvedWeight != liveSet.weight || resolvedReps != liveSet.reps {
            updateSet(draft: liveDraft, setID: liveSet.id, weight: resolvedWeight, reps: resolvedReps)
        }
        guard let refreshedDraft = currentDraft,
              let refreshedExercise = refreshedDraft.exercises.first(where: { $0.id == exercise.id }),
              let refreshedSet = refreshedExercise.sets.first(where: { $0.id == liveSet.id }) else { return }
        // recordSet(...) itself sets the one confirmation banner and posts
        // the VoiceOver announcement — the same call the "Log set" button
        // makes, so a voice-triggered log never shows a second banner.
        recordSet(refreshedSet, exercise: refreshedExercise, exerciseName: exerciseName, draft: refreshedDraft)
    }

    /// "повтори" → the same previous-session/preceding-set values the
    /// header's own "прошлый раз" caption shows, then recorded (unlike that
    /// caption's tap, which only fills the fields).
    private func performVoiceRepeatPrevious(
        set: ActiveWorkoutSet,
        exercise: ActiveWorkoutExercise,
        exerciseName: String,
        position: Int,
        draft: ActiveWorkoutDraft
    ) {
        guard let liveDraft = currentDraft else { return }
        let last = previousPerformance(exercise: exercise, position: position, draft: liveDraft)
        let preceding = exercise.sets.prefix(position).last(where: \.isCompleted)
        let repeatWeight = preceding?.weight ?? last?.weight
        let repeatReps = preceding?.reps ?? last?.reps
        guard let repeatWeight, let repeatReps else {
            let message = gymText(
                "No previous set",
                "Немає попереднього підходу",
                "Нет предыдущего подхода",
                languageCode: gymCurrentLanguageCode()
            )
            // A transient hint: the toast host shows it and announces it politely.
            reportStatus(message, true)
            return
        }
        performVoiceLogSet(weightKg: repeatWeight, reps: repeatReps, set: set, exercise: exercise, exerciseName: exerciseName, draft: draft)
    }

    /// "дальше" → the same skip/ready action the active rest panel's "Stop
    /// rest" control performs; a no-op message when no rest is running.
    private func performVoiceSkipRest() {
        guard let liveDraft = currentDraft, liveDraft.timing?.restingUntil != nil else {
            let message = gymText(
                "No active rest",
                "Немає активного відпочинку",
                "Нет активного отдыха",
                languageCode: gymCurrentLanguageCode()
            )
            // A transient hint: the toast host shows it and announces it politely.
            reportStatus(message, true)
            return
        }
        stopManualRest()
        announce(gymText("Rest skipped", "Відпочинок пропущено", "Отдых пропущен", languageCode: gymCurrentLanguageCode()))
    }

    private func announce(_ message: String) {
        UIAccessibility.post(notification: .announcement, argument: message)
    }
}
