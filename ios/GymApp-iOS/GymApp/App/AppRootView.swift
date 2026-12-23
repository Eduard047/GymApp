import SwiftUI
import StoreKit
import UniformTypeIdentifiers

@MainActor
struct AppRootView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("app-language") private var languageCode = AppLanguage.firstRunDefault.rawValue
    @ObservedObject private var appState: AppState
    @ObservedObject private var auth: AuthService
    @ObservedObject private var nativePush: NativePushManager

    @Binding private var showsIntro: Bool
    @State private var showsPasswordUpdate = false
    @State private var toastContentBottomInset: CGFloat = 0

    init(appState: AppState, nativePush: NativePushManager, showsIntro: Binding<Bool>) {
        self._showsIntro = showsIntro
        self.appState = appState
        self.auth = appState.auth
        self.nativePush = nativePush
    }

    var body: some View {
        Group {
            if auth.session == nil {
                AuthView(authService: auth)
            } else if let conflict = appState.cloudSyncConflict {
                CloudSyncConflictView(
                    summary: conflict,
                    isWorking: appState.isResolvingCloudSyncConflict,
                    message: appState.accountPreparationError,
                    backupData: appState.cloudSyncConflictBackupData,
                    keepIPhone: {
                        appState.resolveCloudSyncConflict(useCloudVersion: false)
                    },
                    useCloud: {
                        appState.resolveCloudSyncConflict(useCloudVersion: true)
                    },
                    signOut: { Task { _ = await appState.signOut() } }
                )
            } else if appState.isAccountReady {
                MainTabShell(appState: appState, nativePush: nativePush)
                    .environmentObject(appState.workoutStore)
                    .id(appState.activeAccountStorageKey)
            } else {
                AccountPreparationView(
                    isWorking: appState.isPreparingAccount,
                    message: appState.accountPreparationError,
                    retry: appState.retryAccountActivation,
                    signOut: { Task { _ = await appState.signOut() } }
                )
            }
        }
        // Keep presentations alive while the in-app language changes. MainTabShell and
        // active workout surfaces observe the same AppStorage value and redraw in place.
        .environment(\.locale, AppLanguage(rawValue: languageCode)?.locale ?? Locale(identifier: "en"))
        .allowsHitTesting(!appState.isSigningOut)
        .onPreferenceChange(GymToastContentInsetKey.self) { toastContentBottomInset = $0 }
        // The one app-level toast host: above the tab bar and the content. Sheets and
        // the active-workout cover are separate presentations, so each carries its
        // own host (see `gymToastHost()`); the topmost one draws the toast.
        .overlay(alignment: .bottom) {
            GymToastHost(hostID: .root, contentBottomInset: toastContentBottomInset)
        }
        .overlay {
            if appState.isSigningOut {
                ZStack {
                    Color.clear
                        .gymGlassBackground(.scrim, material: .ultraThinMaterial)
                        .ignoresSafeArea()
                    ProgressView()
                        .controlSize(.large)
                        .accessibilityLabel("Please wait…")
                }
                .zIndex(30)
            }
        }
        .sheet(isPresented: $showsPasswordUpdate) {
            PasswordUpdateView(auth: auth) {
                showsPasswordUpdate = false
            }
        }
        .onChange(of: auth.needsPasswordUpdate) { _, needsUpdate in
            showsPasswordUpdate = needsUpdate
        }
        .onChange(of: appState.isAccountReady) { _, isReady in
            guard isReady, auth.session?.cloud != nil else { return }
            Task {
                await nativePush.activateIfNeeded()
                await refreshSocialSurfaces()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                appState.saveBeforeBackgrounding()
            } else if phase == .active {
                appState.handleAppDidBecomeActive()
                if appState.isAccountReady, auth.session?.cloud != nil {
                    Task {
                        await nativePush.activateIfNeeded()
                        await refreshSocialSurfaces()
                    }
                }
            }
        }
        .task {
#if DEBUG
            await appState.bootstrapDemoIfRequested()
            await appState.bootstrapUIAuditIfRequested()
#endif
            if appState.isAccountReady, auth.session?.cloud != nil {
                await nativePush.activateIfNeeded()
                await refreshSocialSurfaces()
            }
            showsPasswordUpdate = auth.needsPasswordUpdate
            try? await Task.sleep(for: .milliseconds(1_400))
            withAnimation(GymMotion.animation(GymMotion.intro, reduceMotion: reduceMotion)) {
                showsIntro = false
            }
        }
    }

    private func refreshSocialSurfaces() async {
        _ = try? await appState.refreshSocialDashboard()
        _ = try? await appState.refreshSocialWorkoutInbox()
    }
}

private struct CloudSyncConflictView: View {
    @AppStorage("app-language") private var languageCode = AppLanguage.firstRunDefault.rawValue

    let summary: AppState.CloudSyncConflictSummary
    let isWorking: Bool
    let message: String?
    let backupData: () throws -> Data
    let keepIPhone: () -> Void
    let useCloud: () -> Void
    let signOut: () -> Void

    @State private var exportDocument: CloudSyncConflictExportDocument?
    @State private var showsExporter = false
    @State private var exportError: String?

    var body: some View {
        GymBackground {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    GymSectionTitle(
                        eyebrow: gymText(
                            "Workout sync",
                            "Синхронізація тренувань",
                            "Синхронизация тренировок",
                            languageCode: languageCode
                        ),
                        title: gymText(
                            "Which workout history should GymApp keep?",
                            "Яку історію тренувань зберегти?",
                            "Какую историю тренировок сохранить?",
                            languageCode: languageCode
                        ),
                        supporting: gymText(
                            "This iPhone and the cloud contain different changes. Nothing has been deleted or overwritten.",
                            "На цьому iPhone та в хмарі різні зміни. Поки що нічого не видалено й не перезаписано.",
                            "На этом iPhone и в облаке разные изменения. Пока ничего не удалено и не перезаписано.",
                            languageCode: languageCode
                        )
                    )

                    GymPanel(highlighted: true) {
                        VStack(alignment: .leading, spacing: 14) {
                            conflictCount(
                                title: gymText(
                                    "On this iPhone",
                                    "На цьому iPhone",
                                    "На этом iPhone",
                                    languageCode: languageCode
                                ),
                                count: summary.localWorkoutCount,
                                systemImage: "iphone"
                            )
                            conflictCount(
                                title: gymText(
                                    "In the cloud",
                                    "У хмарі",
                                    "В облаке",
                                    languageCode: languageCode
                                ),
                                count: summary.cloudWorkoutCount,
                                systemImage: "icloud"
                            )
                        }
                    }

                    if let visibleMessage = exportError ?? message {
                        GymStatusBanner(message: visibleMessage, isError: true)
                    }

                    GymPanel {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(
                                gymText(
                                    "Choose this if your latest workouts were recorded on this iPhone. This history will replace the cloud copy.",
                                    "Виберіть це, якщо останні тренування записував на цьому iPhone. Ця історія замінить хмарну копію.",
                                    "Выберите это, если последние тренировки записывал на этом iPhone. Эта история заменит облачную копию.",
                                    languageCode: languageCode
                                )
                            )
                            .font(.subheadline)
                            .foregroundStyle(GymTheme.textSecondary)

                            Button(action: keepIPhone) {
                                Label(
                                    gymText(
                                        "Keep workouts from this iPhone",
                                        "Зберегти тренування з цього iPhone",
                                        "Сохранить тренировки с этого iPhone",
                                        languageCode: languageCode
                                    ),
                                    systemImage: "iphone.and.arrow.forward"
                                )
                                .frame(maxWidth: .infinity, minHeight: 52)
                            }
                            .gymProminentButtonStyle()
                            .disabled(isWorking)

                            Text(
                                gymText(
                                    "Choose this if your latest workouts were recorded on another device or in the PWA. The cloud history will replace workouts on this iPhone.",
                                    "Виберіть це, якщо останні тренування записував на іншому пристрої або в PWA. Хмарна історія замінить тренування на цьому iPhone.",
                                    "Выберите это, если последние тренировки записывал на другом устройстве или в PWA. Облачная история заменит тренировки на этом iPhone.",
                                    languageCode: languageCode
                                )
                            )
                            .font(.subheadline)
                            .foregroundStyle(GymTheme.textSecondary)

                            Button(action: useCloud) {
                                Label(
                                    gymText(
                                        "Use workouts from the cloud",
                                        "Завантажити тренування з хмари",
                                        "Загрузить тренировки из облака",
                                        languageCode: languageCode
                                    ),
                                    systemImage: "icloud.and.arrow.down"
                                )
                                .frame(maxWidth: .infinity, minHeight: 52)
                            }
                            .buttonStyle(.bordered)
                            .tint(GymTheme.error)
                            .disabled(isWorking)

                            Button(action: prepareBackup) {
                                Label(
                                    gymText(
                                        "Back up this iPhone first",
                                        "Спочатку зробити копію цього iPhone",
                                        "Сначала сделать копию этого iPhone",
                                        languageCode: languageCode
                                    ),
                                    systemImage: "square.and.arrow.up"
                                )
                                .frame(maxWidth: .infinity, minHeight: 48)
                            }
                            .buttonStyle(.bordered)
                            .disabled(isWorking)

                            Button(action: signOut) {
                                Text(
                                    gymText(
                                        "Sign out without changes",
                                        "Вийти без змін",
                                        "Выйти без изменений",
                                        languageCode: languageCode
                                    )
                                )
                                .frame(maxWidth: .infinity, minHeight: 48)
                            }
                            .buttonStyle(.plain)
                            .disabled(isWorking)
                        }
                    }

                    if isWorking {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text(
                                gymText(
                                    "Checking both histories again…",
                                    "Знову перевіряємо обидві історії…",
                                    "Снова проверяем обе истории…",
                                    languageCode: languageCode
                                )
                            )
                            .foregroundStyle(GymTheme.textSecondary)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(20)
            }
        }
        .fileExporter(
            isPresented: $showsExporter,
            document: exportDocument,
            contentType: .json,
            defaultFilename: "GymApp-iPhone-backup"
        ) { result in
            exportDocument = nil
            if case let .failure(error) = result {
                exportError = gymErrorMessage(error)
            }
        }
    }

    private func conflictCount(
        title: String,
        count: Int,
        systemImage: String
    ) -> some View {
        let savedWorkouts = gymText(
            "Saved workouts",
            "Збережено тренувань",
            "Сохранено тренировок",
            languageCode: languageCode
        )
        return HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.title2)
                .foregroundStyle(GymTheme.primary)
                .frame(width: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                Text("\(savedWorkouts): \(count)")
                .font(.subheadline)
                .foregroundStyle(GymTheme.textSecondary)
            }
        }
    }

    private func prepareBackup() {
        do {
            exportError = nil
            exportDocument = CloudSyncConflictExportDocument(data: try backupData())
            showsExporter = true
        } catch {
            exportError = gymErrorMessage(error)
        }
    }
}

private struct CloudSyncConflictExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }

    let data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.data = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

private struct AccountPreparationView: View {
    @AppStorage("app-language") private var languageCode = AppLanguage.firstRunDefault.rawValue

    let isWorking: Bool
    let message: String?
    let retry: () -> Void
    let signOut: () -> Void

    var body: some View {
        GymContentUnavailableView {
            Label(
                gymText("Preparing account", "Підготовка акаунта", "Подготовка аккаунта", languageCode: languageCode),
                systemImage: isWorking ? "arrow.triangle.2.circlepath" : "person.crop.circle.badge.exclamationmark"
            )
        } description: {
            Text(
                message ?? gymText(
                    "Opening this account's protected workout data.",
                    "Відкриваємо захищені дані тренувань цього акаунта.",
                    "Открываем защищенные данные тренировок этого аккаунта.",
                    languageCode: languageCode
                )
            )
        } actions: {
            if isWorking {
                ProgressView()
            } else {
                Button(
                    gymText("Try again", "Спробувати ще раз", "Попробовать ещё раз", languageCode: languageCode),
                    action: retry
                )
                .gymProminentButtonStyle()
                Button(
                    gymText("Sign out", "Вийти", "Выйти", languageCode: languageCode),
                    action: signOut
                )
                .buttonStyle(.bordered)
            }
        }
    }
}

enum NativePushProfileFocus: Hashable, Sendable {
    case friends
    case friendRequest(String)
    case workoutInvite(String)
    case liveWorkouts
    case liveRoom(String)
}

struct NativePushProfileRequest: Identifiable, Equatable, Sendable {
    let id: UUID
    let focus: NativePushProfileFocus
}

func makeNativePushProfileRequest(for route: NativePushRoute) -> NativePushProfileRequest {
    let focus: NativePushProfileFocus
    switch route.target {
    case .social:
        focus = .friends
    case let .socialObject(object):
        switch object.eventType {
        case .friendRequestReceived, .friendRequestAccepted:
            focus = .friendRequest(object.objectID)
        case .workoutInviteReceived, .workoutInviteAccepted:
            focus = .workoutInvite(object.objectID)
        case .liveInviteReceived, .liveInviteAccepted, .liveRoomStarted,
             .liveParticipantFinished, .liveRoomClosed:
            focus = .friends
        }
    case let .live(roomID):
        focus = roomID.map(NativePushProfileFocus.liveRoom) ?? .liveWorkouts
    }
    return NativePushProfileRequest(id: route.id, focus: focus)
}

@MainActor
private struct MainTabShell: View {
    private enum Tab: String, CaseIterable, Identifiable {
        case workouts, exercises, progress, profile
        var id: String { rawValue }

        var icon: String {
            switch self {
            case .workouts: "calendar"
            case .exercises: "dumbbell.fill"
            case .progress: "chart.xyaxis.line"
            case .profile: "person.crop.circle.fill"
            }
        }

        func title(_ language: String) -> String {
            switch self {
            case .workouts: gymText("Today", "Сьогодні", "Сегодня", languageCode: language)
            case .exercises: gymText("Exercises", "Вправи", "Упражнения", languageCode: language)
            case .progress: gymText("Progress", "Прогрес", "Прогресс", languageCode: language)
            case .profile: gymText("Profile", "Профіль", "Профиль", languageCode: language)
            }
        }
    }

    private enum WorkoutRoute: Hashable {
        case detail(UUID)
        case summary(UUID)
        case ranks
    }

    private enum MissionRoute: Hashable {
        case ranks
    }

    @ObservedObject var appState: AppState
    @ObservedObject private var auth: AuthService
    @ObservedObject private var store: WorkoutStore
    @ObservedObject private var nativePush: NativePushManager
    @ObservedObject private var activeWorkoutStore: ActiveWorkoutStore
    @StateObject private var liveWorkoutCoordinator: LiveWorkoutCoordinator
    /// Single observation point for mirroring `activeWorkoutStore.draft` into
    /// the Lock Screen / Dynamic Island Live Activity — see
    /// `WorkoutLiveActivityController`. Deliberately not sprinkled into
    /// `ActiveWorkoutView`/`ActiveWorkoutStore` themselves.
    @AppStorage("app-language") private var languageCode = AppLanguage.firstRunDefault.rawValue
    @Environment(\.openURL) private var openURL
    @Environment(\.requestReview) private var requestReview
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var selectedTab: Tab
    @State private var workoutPath: [WorkoutRoute] = []
    /// Friends' latest results by exercise, loaded once per active workout and
    /// handed to the workout screen as a plain value.
    @State private var friendGhosts: [String: FriendGhost] = [:]
    @State private var missionPath: [MissionRoute] = []
    @State private var showsAddWorkout = false
    @State private var showsActiveWorkout = false
    @State private var showsSharedWorkoutPreview = false
    @State private var sharedWorkoutDraftSeed: [WorkoutExerciseDraft] = []
    @State private var workoutLaunchSeed: WorkoutLaunchSeed?
    @State private var workoutLaunchConsumerID: UUID?
    @State private var workoutLaunchDrafts: [WorkoutEditorExerciseDraft]?
    /// Opens the plan editor with the latest workout repeated (Today "Repeat last workout" fallback).
    @State private var repeatsLatestWorkoutInEditor = false
    @State private var workoutEditorDraft: WorkoutPlanEditorDraftState?
    @State private var workoutEditorLiveRecipient: SocialFriendSummary?
    @State private var profileNavigationID = UUID()
    @State private var sharedWorkoutDraftTransitionID: UUID?
    @State private var showingActiveDraftDiscardConfirmation = false
    @State private var nativePushProfileRequest: NativePushProfileRequest?
    @State private var isResolvingNativePushRoute = false
    @State private var resolvingNativePushRouteID: UUID?
    @State private var tutorialStepIndex: Int?
    @State private var tutorialIsManualReplay = false
    @State private var tutorialAutomaticPresentationSuppressedForSession = false
    @State private var tutorialTask: Task<Void, Never>?
    @State private var activeWorkoutOpenTimeoutTask: Task<Void, Never>?
    @State private var startWorkoutShortcutTask: Task<Void, Never>?
    @State private var tutorialPrimaryActionGlobalFrame: CGRect?

    init(appState: AppState, nativePush: NativePushManager) {
        self.appState = appState
        self.auth = appState.auth
        self.nativePush = nativePush
        let currentStore = appState.workoutStore
        self.store = currentStore
        // Owned once, process-wide, by `AppState` (created as soon as the
        // process launches and rebound on account switch there) — see
        // `AppState.activeWorkoutStore`. `MainTabShell` only observes it, so
        // there is exactly one `ActiveWorkoutStore` instance in the app,
        // matching whatever `WorkoutLiveActivityController` and the widget
        // extension's App Intents act on through `LiveActivityActionBridge`.
        let activeStore = appState.activeWorkoutStore
        self.activeWorkoutStore = activeStore
        let planDraftStore = WorkoutPlanEditorDraftStore()
        let persistedPlanDraft: WorkoutPlanEditorDraftState?
        if activeStore.draft == nil {
            persistedPlanDraft = planDraftStore.load(
                accountStorageKey: currentStore.accountStorageKey
            )
        } else {
            planDraftStore.clear(accountStorageKey: currentStore.accountStorageKey)
            persistedPlanDraft = nil
        }
        _workoutEditorDraft = State(initialValue: persistedPlanDraft)
        _liveWorkoutCoordinator = StateObject(
            wrappedValue: LiveWorkoutCoordinator(
                auth: appState.auth,
                workoutStore: currentStore,
                activeWorkoutStore: activeStore
            )
        )
        let requested = ProcessInfo.processInfo.arguments
            .first(where: { $0.hasPrefix("--screenshot-tab=") })?
            .split(separator: "=", maxSplits: 1)
            .last
            .map(String.init)
        let tutorialScreenshotIndex = appTutorialScreenshotStepIndex(
            arguments: ProcessInfo.processInfo.arguments
        )
        let tutorialTab: Tab?
        switch tutorialScreenshotIndex {
        case 0, 1: tutorialTab = .workouts
        case 2: tutorialTab = .exercises
        case 3: tutorialTab = .progress
        case 4: tutorialTab = .profile
        default: tutorialTab = nil
        }
        let requestedTab = requested == "rating" || requested == "friends"
            ? Tab.profile
            : requested.flatMap(Tab.init(rawValue:))
        _selectedTab = State(initialValue: tutorialTab ?? requestedTab ?? .workouts)
        _tutorialStepIndex = State(initialValue: tutorialScreenshotIndex)
        _tutorialIsManualReplay = State(initialValue: tutorialScreenshotIndex != nil)
    }

    /// Asks for an App Store rating right after the user taps Done on the post-workout
    /// summary, under the `ReviewPromptPolicy` limits. The attempt is recorded up front:
    /// the system decides whether the sheet actually appears.
    private func requestReviewIfEligible(afterWorkout id: UUID) {
        let reviewStore = ReviewPromptStore()
        let now = Date()
        guard ReviewPromptPolicy.isEligible(
            savedWorkoutCount: store.workouts.count,
            loggedSetsInWorkout: store.workout(id: id)?.setCount ?? 0,
            lastRequestAt: reviewStore.lastRequestAt,
            requestCount: reviewStore.requestCount,
            now: now,
            isDemo: ReviewPromptPolicy.isDemoOrAutomation
        ) else { return }
        reviewStore.recordRequest(at: now)
        Task { @MainActor in
            // Let the navigation pop back to the workouts list finish first.
            try? await Task.sleep(for: .milliseconds(600))
            requestReview()
        }
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            workoutsTab
                .gymToastReportsBottomInset()
                .tabItem { Label(Tab.workouts.title(languageCode), systemImage: Tab.workouts.icon) }
                .tag(Tab.workouts)
                .accessibilityIdentifier("tab-workouts")

            exercisesTab
                .gymToastReportsBottomInset()
                .tabItem { Label(Tab.exercises.title(languageCode), systemImage: Tab.exercises.icon) }
                .tag(Tab.exercises)
                .accessibilityIdentifier("tab-exercises")

            progressTab
                .gymToastReportsBottomInset()
                .tabItem { Label(Tab.progress.title(languageCode), systemImage: Tab.progress.icon) }
                .tag(Tab.progress)
                .accessibilityIdentifier("tab-progress")

            profileTab
                .gymToastReportsBottomInset()
                .tabItem { Label(Tab.profile.title(languageCode), systemImage: Tab.profile.icon) }
                .badge(
                    (appState.socialWorkoutInbox?.pendingIncomingCount ?? 0) +
                        liveWorkoutCoordinator.pendingInvitationCount
                )
                .tag(Tab.profile)
                .accessibilityIdentifier("tab-profile")
        }
        .environment(\.gymTopBanner, AnyView(topBanners))
        .tint(GymTheme.primary)
        .toggleStyle(GymSwitchToggleStyle())
        .toolbarBackground(.ultraThinMaterial, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
        .gymTabTransition()
        .task(id: FriendGhostLoader.Key(
            draftID: activeWorkoutStore.draft?.id,
            accountStorageKey: store.accountStorageKey,
            friendProfileIDs: appState.socialDashboard?.friends.map(\.profileID) ?? []
        )) {
            friendGhosts = [:]
            guard activeWorkoutStore.draft != nil,
                  let friends = appState.socialDashboard?.friends,
                  !friends.isEmpty else { return }
            let loaded = await FriendGhostLoader.load(friends: friends, appState: appState)
            guard !Task.isCancelled else { return }
            friendGhosts = loaded
        }
        .sheet(isPresented: $showsAddWorkout) {
            NavigationStack {
                AddWorkoutView(
                    appState: appState,
                    activeWorkoutStore: activeWorkoutStore,
                    liveWorkoutCoordinator: liveWorkoutCoordinator,
                    initialDrafts: sharedWorkoutDraftSeed,
                    launchSeed: workoutLaunchSeed,
                    launchSeedConsumerID: workoutLaunchConsumerID,
                    launchSeedDrafts: workoutLaunchDrafts,
                    repeatsLatestWorkout: repeatsLatestWorkoutInEditor,
                    restoredDraft: workoutEditorDraft,
                    liveInviteRecipient: workoutEditorLiveRecipient,
                    onStarted: { _ in
                        workoutEditorDraft = nil
                        workoutEditorLiveRecipient = nil
                        sharedWorkoutDraftSeed = []
                        workoutLaunchSeed = nil
                        workoutLaunchConsumerID = nil
                        workoutLaunchDrafts = nil
                        showsAddWorkout = false
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(180))
                            showsActiveWorkout = true
                        }
                    },
                    onSaved: { workoutID in
                        workoutEditorDraft = nil
                        workoutEditorLiveRecipient = nil
                        sharedWorkoutDraftSeed = []
                        workoutLaunchSeed = nil
                        workoutLaunchConsumerID = nil
                        workoutLaunchDrafts = nil
                        showsAddWorkout = false
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(180))
                            workoutPath.append(.summary(workoutID))
                        }
                    },
                    onClose: {
                        showsAddWorkout = false
                    },
                    onDiscard: {
                        workoutEditorDraft = nil
                        workoutEditorLiveRecipient = nil
                        sharedWorkoutDraftSeed = []
                        workoutLaunchSeed = nil
                        workoutLaunchConsumerID = nil
                        workoutLaunchDrafts = nil
                        showsAddWorkout = false
                    },
                    onDraftChange: { draft in
                        guard activeWorkoutStore.draft == nil,
                              draft.belongs(to: store.accountStorageKey) else { return }
                        workoutEditorDraft = draft
                    },
                    onLiveInviteSent: {
                        reconcileConfirmedLiveDraftConsumption()
                    }
                )
            }
            .environmentObject(appState)
            .environmentObject(auth)
            .environmentObject(store)
            .gymSheetPresentation(.full)
        }
        .sheet(
            isPresented: $showsSharedWorkoutPreview,
            onDismiss: dismissSharedWorkoutPreviewIfNeeded
        ) {
            if let pending = appState.pendingSharedWorkout {
                SharedWorkoutPreviewView(
                    pending: pending,
                    languageCode: languageCode,
                    canOpenAsDraft: activeWorkoutStore.draft == nil
                        && workoutEditorDraft == nil
                        && !showsAddWorkout,
                    onOpenAsDraft: { openSharedWorkoutAsDraft(pending) },
                    onOpenWebsite: { openSharedWorkoutOnWebsite(pending) },
                    onCancel: {
                        appState.dismissPendingSharedWorkout(id: pending.id)
                        showsSharedWorkoutPreview = false
                    }
                )
            }
        }
        .fullScreenCover(isPresented: $showsActiveWorkout) {
            NavigationStack {
                if let activeDraft = activeWorkoutStore.draft {
                    ActiveWorkoutView(
                        workoutStore: store,
                        activeWorkoutStore: activeWorkoutStore,
                        liveWorkoutCoordinator: liveWorkoutCoordinator,
                        restTimers: appState.restTimers,
                        draftID: activeDraft.id,
                        friendGhosts: friendGhosts,
                        onFinished: { workoutID in
                            appState.liveActivityController.endImmediately()
                            showsActiveWorkout = false
                            selectedTab = .workouts
                            Task { @MainActor in
                                try? await Task.sleep(for: .milliseconds(180))
                                workoutPath.removeAll()
                                workoutPath.append(.summary(workoutID))
                            }
                        },
                        onClose: { showsActiveWorkout = false },
                        onDiscarded: {
                            appState.liveActivityController.endImmediately()
                            showsActiveWorkout = false
                        },
                        onStatus: { message, isError in
                            appState.show(message: message, isError: isError)
                        }
                    )
                } else {
                    GymBackground {
                        GymContentUnavailableView {
                            Label(
                                gymText(
                                    "No active workout",
                                    "Немає активного тренування",
                                    "Нет активной тренировки",
                                    languageCode: languageCode
                                ),
                                systemImage: "figure.strengthtraining.traditional"
                            )
                        } description: {
                            Button(
                                gymText(
                                    "Close",
                                    "Закрити",
                                    "Закрыть",
                                    languageCode: languageCode
                                )
                            ) {
                                showsActiveWorkout = false
                            }
                        }
                    }
                }
            }
            .environmentObject(appState)
            .environmentObject(auth)
            .environmentObject(store)
            .gymToastHost()
        }
        .alert(
            gymText(
                "Discard active workout?",
                "Відкинути активне тренування?",
                "Удалить активную тренировку?",
                languageCode: languageCode
            ),
            isPresented: $showingActiveDraftDiscardConfirmation
        ) {
            Button(
                gymText("Discard workout", "Відкинути тренування", "Удалить тренировку", languageCode: languageCode),
                role: .destructive,
                action: discardActiveDraft
            )
            Button(
                gymText("Keep workout", "Залишити тренування", "Оставить тренировку", languageCode: languageCode),
                role: .cancel
            ) {}
        } message: {
            Text(
                gymText(
                    "The recorded and planned sets will be removed; saved workout history is not affected.",
                    "Записані й заплановані підходи буде видалено; збережена історія не зміниться.",
                    "Записанные и запланированные подходы будут удалены; сохранённая история не изменится.",
                    languageCode: languageCode
                )
            )
        }
        .appTutorialOverlay(
            step: currentTutorialStep,
            stepNumber: (tutorialStepIndex ?? -1) + 1,
            stepCount: tutorialSteps.count,
            languageCode: languageCode,
            canGoBack: (tutorialStepIndex ?? 0) > 0,
            primaryActionGlobalFrame: tutorialPrimaryActionGlobalFrame,
            onBack: moveTutorialBack,
            onNext: moveTutorialForward,
            onSkip: { finishTutorial(.skipped) }
        )
        .task {
            // Live Activity start/update/end is driven process-wide by
            // `AppState.bindLiveActivityController()` (attached at launch
            // and rebound on account switch) — not from here, so it keeps
            // working even when this view never mounts (e.g. a background
            // launch to run a Live Activity App Intent).
            liveWorkoutCoordinator.startMonitoring()
            // Live-room attachment is read by the controller from the persisted
            // sidecar (process-wide), so no wiring is needed from this view.
            appState.liveActivityController.refresh()
            openPendingPushRouteIfNeeded()
            openActiveWorkoutFromNotificationTapIfNeeded()
            openRequestedActiveWorkoutIfNeeded()
            openTodayFromReminderTapIfNeeded()
            if activeWorkoutStore.recoveryMessage != nil {
                appState.show(
                    message: gymText(
                        "Active workout storage could not be opened safely. Existing progress was not exposed or overwritten.",
                        "Сховище активного тренування не вдалося безпечно відкрити. Наявний прогрес не розкрито й не перезаписано.",
                        "Хранилище активной тренировки не удалось безопасно открыть. Имеющийся прогресс не раскрыт и не перезаписан.",
                        languageCode: languageCode
                    ),
                    isError: true
                )
            }
            reconcilePersistedActiveRest()
            presentSharedWorkoutPreviewIfPossible()
            scheduleAutomaticTutorial()
        }
        .onDisappear {
            tutorialTask?.cancel()
            liveWorkoutCoordinator.stopMonitoring()
            workoutLaunchSeed = nil
            workoutLaunchConsumerID = nil
            workoutLaunchDrafts = nil
        }
        .onChange(of: appState.pendingSharedWorkout?.id) { _, _ in
            if appState.pendingSharedWorkout != nil {
                yieldTutorialToExternalNavigation()
            }
            presentSharedWorkoutPreviewIfPossible()
            scheduleAutomaticTutorial()
        }
        .onChange(of: showsAddWorkout) { _, isPresented in
            if isPresented {
                yieldTutorialToExternalNavigation()
            } else {
                sharedWorkoutDraftSeed = []
                workoutLaunchSeed = nil
                workoutLaunchConsumerID = nil
                workoutLaunchDrafts = nil
                repeatsLatestWorkoutInEditor = false
                workoutEditorLiveRecipient = nil
                presentSharedWorkoutPreviewIfPossible()
                scheduleAutomaticTutorial()
            }
        }
        .onChange(of: workoutEditorDraft) { _, draft in
            WorkoutPlanEditorDraftStore().save(
                draft,
                accountStorageKey: store.accountStorageKey
            )
        }
        .onChange(of: showsActiveWorkout) { _, isPresented in
            if isPresented {
                yieldTutorialToExternalNavigation()
            } else {
                presentSharedWorkoutPreviewIfPossible()
                scheduleAutomaticTutorial()
            }
        }
        .onChange(of: liveWorkoutCoordinator.sidecar.attachment?.localDraftID) { _, draftID in
            guard let draftID, activeWorkoutStore.draft?.id == draftID else { return }
            workoutEditorDraft = nil
            workoutEditorLiveRecipient = nil
            showsAddWorkout = false
            showsActiveWorkout = true
        }
        .onChange(of: liveWorkoutCoordinator.isAttachedToCurrentDraft) { _, _ in
            // Attachment alone does not touch the draft, so re-mirror the
            // Live Activity to show/hide its "Record set" button. Keyed on the
            // derived flag (not just the sidecar draft id) so the room ending,
            // being left, or the draft changing under an attachment also refresh.
            appState.liveActivityController.refresh()
        }
        .onChange(of: liveWorkoutCoordinator.confirmedDraftConsumption) { _, _ in
            reconcileConfirmedLiveDraftConsumption()
        }
        .onChange(of: appState.activeWorkoutOpenRequest) { _, _ in
            openRequestedActiveWorkoutIfNeeded()
        }
        .onChange(of: activeWorkoutStore.draft?.id) { _, _ in
            openRequestedActiveWorkoutIfNeeded()
            openRequestedStartWorkoutShortcutIfNeeded()
        }
        .onReceive(NotificationCenter.default.publisher(for: ActiveWorkoutDeepLink.notificationTapRequested)) { _ in
            openActiveWorkoutFromNotificationTapIfNeeded()
        }
        .onReceive(NotificationCenter.default.publisher(for: WorkoutReminderRouting.tapRequested)) { _ in
            openTodayFromReminderTapIfNeeded()
        }
        .onReceive(NotificationCenter.default.publisher(for: StartWorkoutShortcut.requestedNotification)) { _ in
            openRequestedStartWorkoutShortcutIfNeeded()
        }
        .task { openRequestedStartWorkoutShortcutIfNeeded() }
        .onChange(of: appState.activeAccountStorageKey) { _, _ in
            activeWorkoutOpenTimeoutTask?.cancel()
            activeWorkoutOpenTimeoutTask = nil
            appState.consumeActiveWorkoutOpenRequest()
        }
        .onChange(of: nativePush.pendingRoute?.id) { _, _ in
            if nativePush.pendingRoute != nil {
                yieldTutorialToExternalNavigation()
            }
            openPendingPushRouteIfNeeded()
            scheduleAutomaticTutorial()
        }
        .onReceive(activeWorkoutStore.objectWillChange) { _ in scheduleAutomaticTutorial() }
        .onReceive(liveWorkoutCoordinator.objectWillChange) { _ in scheduleAutomaticTutorial() }
#if DEBUG
        .onReceive(UIAuditRouter.shared.$route.compactMap { $0 }) { route in
            applyUIAuditRoute(route)
        }
#endif
    }

#if DEBUG
    /// Opens the screen named by `-uiAuditRoute`. Extend the switch (and
    /// `UIAuditRoute`) to expose more sheets, pushed screens, and dialogs.
    private func applyUIAuditRoute(_ route: UIAuditRoute) {
        UIAuditRouter.shared.route = nil
        workoutPath.removeAll()
        missionPath.removeAll()
        switch route {
        case .today:
            selectedTab = .workouts
        case .exercises:
            selectedTab = .exercises
        case .progressOverview:
            selectedTab = .progress
        case .profile, .settings:
            selectedTab = .profile
        case .workoutDetail:
            selectedTab = .workouts
            if let newest = store.workouts.max(by: { $0.date < $1.date }) {
                workoutPath = [.detail(newest.id)]
            } else {
                UIAuditLaunch.log("workout-detail: no workouts in the active profile")
            }
        case .workoutPlan:
            selectedTab = .workouts
            guard activeWorkoutStore.draft == nil else {
                UIAuditLaunch.log("workout-plan: an active workout exists; plan editor not opened")
                return
            }
            showsAddWorkout = true
        case .exercisePicker, .workoutTemplates, .exerciseReplace, .workoutShare,
             .discardPlanDialog, .clearPlanDialog:
            selectedTab = .workouts
            guard activeWorkoutStore.draft == nil else {
                UIAuditLaunch.log("\(route.rawValue): an active workout exists; plan editor not opened")
                return
            }
            guard isUIAuditLocalProfile else {
                UIAuditLaunch.log("\(route.rawValue): active session is not the local \"\(UIAuditLaunch.profileName)\" profile")
                return
            }
            UIAuditRouter.shared.pendingPresentation = route
            showsAddWorkout = true
        case .workoutActive, .workoutAdaptation, .plateCalculator, .finishExerciseDialog,
             .finishWorkoutDialog, .discardActiveWorkoutDialog, .removeExerciseDialog, .deleteSetDialog,
             .watchOverlapDialog, .finishWorkoutOverlap:
            selectedTab = .workouts
            guard startUIAuditDraftIfNeeded(route) else { return }
            if route != .workoutActive { UIAuditRouter.shared.pendingPresentation = route }
            showsAddWorkout = false
            showsActiveWorkout = true
        case .continueWorkoutBar:
            guard startUIAuditDraftIfNeeded(route) else { return }
            showsAddWorkout = false
            showsActiveWorkout = false
            selectedTab = .exercises
        case .deleteWorkoutDialog:
            selectedTab = .workouts
            guard isUIAuditLocalProfile else {
                UIAuditLaunch.log("delete-workout-dialog: active session is not the local \"\(UIAuditLaunch.profileName)\" profile")
                return
            }
            if let newest = store.workouts.max(by: { $0.date < $1.date }) {
                UIAuditRouter.shared.pendingPresentation = route
                workoutPath = [.detail(newest.id)]
            } else {
                UIAuditLaunch.log("delete-workout-dialog: no workouts in the active profile")
            }
        case .todayHistory, .trainingSettings:
            selectedTab = .workouts
            guard isUIAuditLocalProfile else {
                UIAuditLaunch.log("\(route.rawValue): active session is not the local \"\(UIAuditLaunch.profileName)\" profile")
                return
            }
            UIAuditRouter.shared.pendingPresentation = route
        case .weeklyReview:
            // The weekly review card is the first card of Progress > Overview on iOS.
            selectedTab = .progress
        case .weeklyTargetEditor, .weeklyEvidence, .activityHeatmap, .muscleMap, .progressExercises,
             .progressExerciseSelector, .progressGoals, .achievementDetail:
            selectedTab = .progress
            guard isUIAuditLocalProfile else {
                UIAuditLaunch.log("\(route.rawValue): active session is not the local \"\(UIAuditLaunch.profileName)\" profile")
                return
            }
            UIAuditRouter.shared.pendingPresentation = route
        case .ranks:
            selectedTab = .progress
            missionPath = [.ranks]
        case .exerciseEditor, .exerciseHistory, .exerciseMuscleMapping, .exerciseDeleteDialog:
            selectedTab = .exercises
            guard isUIAuditLocalProfile else {
                UIAuditLaunch.log("\(route.rawValue): active session is not the local \"\(UIAuditLaunch.profileName)\" profile")
                return
            }
            UIAuditRouter.shared.pendingPresentation = route
        case .accountSettings, .accountDeleteDialog, .backupTools:
            selectedTab = .profile
            guard isUIAuditLocalProfile else {
                UIAuditLaunch.log("\(route.rawValue): active session is not the local \"\(UIAuditLaunch.profileName)\" profile (cloud accounts are never used)")
                return
            }
            UIAuditRouter.shared.pendingPresentation = route
        case .signIn, .offlineProfileSheet:
            // Published by the bootstrap only after signing out; the Auth screen has no tab shell.
            break
        case .workoutActiveMenu:
            // SwiftUI `Menu` has no programmatic presentation API; not routable without a UI-driving tap.
            UIAuditLaunch.log("workout-active-menu: not routable (SwiftUI Menu cannot be presented from code)")
        case .workoutSummary:
            selectedTab = .workouts
            if let newest = store.workouts.max(by: { $0.date < $1.date }) {
                workoutPath = [.summary(newest.id)]
            } else {
                UIAuditLaunch.log("workout-summary: no workouts in the active profile")
            }
        }
    }

    /// Idempotent: an existing draft (audit data) is reused as-is; otherwise a draft
    /// (copy of the newest seeded workout, nothing completed) is started. Local
    /// "UI Audit" profile only.
    private func startUIAuditDraftIfNeeded(_ route: UIAuditRoute) -> Bool {
        guard isUIAuditLocalProfile else {
            UIAuditLaunch.log("\(route.rawValue): active session is not the local \"\(UIAuditLaunch.profileName)\" profile")
            return false
        }
        guard activeWorkoutStore.draft == nil else { return true }
        guard let newest = store.workouts.max(by: { $0.date < $1.date }) else {
            UIAuditLaunch.log("\(route.rawValue): no seeded workouts to base a draft on")
            return false
        }
        let exercises = newest.exercises.map { block in
            ActiveWorkoutExercise(
                exerciseID: block.exerciseID,
                sets: block.sets.map { ActiveWorkoutSet(weight: $0.weight, reps: $0.reps) }
            )
        }
        do {
            try activeWorkoutStore.start(
                workoutDate: Date(),
                note: nil,
                exercises: exercises,
                workoutStore: store
            )
            return true
        } catch {
            UIAuditLaunch.log("\(route.rawValue): could not start a draft: \(gymErrorMessage(error))")
            return false
        }
    }

    private var isUIAuditLocalProfile: Bool {
        if case .local(_, let name)? = auth.session { return name == UIAuditLaunch.profileName }
        return false
    }
#endif

    private func reconcileConfirmedLiveDraftConsumption() {
        guard let consumption = liveWorkoutCoordinator.confirmedDraftConsumption,
              let cloud = auth.session?.cloud,
              let sessionID = NativePushAuthSessionIdentity.sessionID(from: cloud),
              cloud.userID.lowercased() == consumption.userID,
              sessionID == consumption.sessionID,
              appState.activeAccountStorageKey == store.accountStorageKey,
              auth.session?.storageKey == store.accountStorageKey else { return }

        let resolution = resolveConfirmedLiveWorkoutDraft(
            consumption,
            draft: workoutEditorDraft,
            accountStorageKey: store.accountStorageKey,
            userID: cloud.userID.lowercased(),
            sessionID: sessionID
        )
        switch resolution {
        case .consume:
            workoutEditorDraft = nil
            workoutEditorLiveRecipient = nil
            sharedWorkoutDraftSeed = []
            workoutLaunchSeed = nil
            workoutLaunchConsumerID = nil
            workoutLaunchDrafts = nil
            showsAddWorkout = false
            profileNavigationID = UUID()
            selectedTab = .profile
        case .preserveUnbound(let newerDraft):
            workoutEditorDraft = newerDraft
            workoutEditorLiveRecipient = nil
            sharedWorkoutDraftSeed = []
            workoutLaunchSeed = nil
            workoutLaunchConsumerID = nil
            workoutLaunchDrafts = nil
            showsAddWorkout = false
            profileNavigationID = UUID()
            selectedTab = .profile
        case .unrelated:
            break
        }

        guard resolution.shouldAcknowledge else { return }
        // The draft compare-and-swap is complete before the durable marker is removed.
        // A failed local write leaves the marker available for a later startup retry.
        try? liveWorkoutCoordinator.acknowledgeConfirmedDraftConsumption(consumption)
    }

    private var tutorialSteps: [AppTutorialStep] {
        AppTutorialStep.all(languageCode: languageCode)
    }

    private var currentTutorialStep: AppTutorialStep? {
        guard let tutorialStepIndex,
              tutorialSteps.indices.contains(tutorialStepIndex) else {
            return nil
        }
        return tutorialSteps[tutorialStepIndex]
    }

    private var tutorialPresentationIsDeferred: Bool {
        !appState.isAccountReady
            || appState.activeAccountStorageKey != store.accountStorageKey
            || appState.workoutStore !== store
            || nativePush.pendingRoute != nil
            || isResolvingNativePushRoute
            || appState.pendingSharedWorkout != nil
            || showsSharedWorkoutPreview
            || showsAddWorkout
            || showsActiveWorkout
            || activeWorkoutStore.draft != nil
            || showingActiveDraftDiscardConfirmation
            || liveWorkoutCoordinator.hasBlockingLiveWorkout
    }

    private func scheduleAutomaticTutorial() {
        tutorialTask?.cancel()
#if DEBUG
        if UIAuditLaunch.isActive { return }
#endif
        guard tutorialStepIndex == nil,
              !tutorialAutomaticPresentationSuppressedForSession,
              AppTutorialStore().needsAutomaticPresentation(
                accountStorageKey: store.accountStorageKey
              ) else {
            return
        }
        let accountStorageKey = store.accountStorageKey
        tutorialTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(650))
            guard !Task.isCancelled,
                  tutorialStepIndex == nil,
                  !tutorialAutomaticPresentationSuppressedForSession,
                  appState.activeAccountStorageKey == accountStorageKey,
                  !tutorialPresentationIsDeferred,
                  AppTutorialStore().needsAutomaticPresentation(
                    accountStorageKey: accountStorageKey
                  ) else {
                return
            }
            beginTutorial(manualReplay: false)
        }
    }

    private func requestTutorialReplay() {
        guard !tutorialPresentationIsDeferred else {
            appState.show(
                message: gymText(
                    "Finish the current action, import, or live workout before showing the tutorial.",
                    "Завершіть поточну дію, імпорт або спільне тренування, перш ніж показувати навчання.",
                    "Завершите текущее действие, импорт или совместную тренировку перед показом обучения.",
                    languageCode: languageCode
                ),
                isError: false
            )
            return
        }
        tutorialAutomaticPresentationSuppressedForSession = false
        beginTutorial(manualReplay: true)
    }

    private func beginTutorial(manualReplay: Bool) {
        guard tutorialStepIndex == nil, !tutorialPresentationIsDeferred else { return }
        tutorialTask?.cancel()
        tutorialIsManualReplay = manualReplay
        tutorialStepIndex = 0
        selectTab(for: tutorialSteps[0].target)
    }

    private func moveTutorialBack() {
        guard let tutorialStepIndex, tutorialStepIndex > 0 else { return }
        let previous = tutorialStepIndex - 1
        self.tutorialStepIndex = previous
        selectTab(for: tutorialSteps[previous].target)
    }

    private func moveTutorialForward() {
        guard let tutorialStepIndex else { return }
        let next = tutorialStepIndex + 1
        guard tutorialSteps.indices.contains(next) else {
            finishTutorial(.completed)
            return
        }
        self.tutorialStepIndex = next
        selectTab(for: tutorialSteps[next].target)
    }

    private func finishTutorial(_ completion: AppTutorialCompletion) {
        guard let currentTutorialStep else { return }
        let tutorialStore = AppTutorialStore()
        let needsAutomaticPresentation = tutorialStore.needsAutomaticPresentation(
            accountStorageKey: store.accountStorageKey
        )
        if appTutorialShouldRecordCompletion(
            isManualReplay: tutorialIsManualReplay,
            needsAutomaticPresentation: needsAutomaticPresentation
        ), !tutorialStore.record(
            completion,
            accountStorageKey: store.accountStorageKey
        ) {
            appState.show(
                message: gymText(
                    "The tutorial result could not be saved. Try again.",
                    "Не вдалося зберегти результат навчання. Спробуйте ще раз.",
                    "Не удалось сохранить результат обучения. Попробуйте ещё раз.",
                    languageCode: languageCode
                ),
                isError: true
            )
            return
        }
        let finishRoute = appTutorialFinishRoute(
            currentTarget: currentTutorialStep.target,
            externalTargetOwnsNavigation: tutorialPresentationIsDeferred
        )
        tutorialStepIndex = nil
        tutorialIsManualReplay = false
        if case .keep(let target) = finishRoute {
            selectTab(for: target)
        }
    }

    private func selectTab(for target: AppTutorialTarget) {
        switch target {
        case .todayFocus, .todayPrimaryAction: selectedTab = .workouts
        case .exercises: selectedTab = .exercises
        case .progress: selectedTab = .progress
        case .profile: selectedTab = .profile
        }
    }

    private func yieldTutorialToExternalNavigation() {
        let interruption = appTutorialExternalInterruption(
            currentStepIndex: tutorialStepIndex,
            isManualReplay: tutorialIsManualReplay
        )
        tutorialTask?.cancel()
        tutorialStepIndex = interruption.stepIndex
        tutorialIsManualReplay = interruption.isManualReplay
        tutorialAutomaticPresentationSuppressedForSession =
            interruption.suppressAutomaticPresentationForSession
    }

    /// Rest-complete notification tap: same request path as the Live Activity URL.
    private func openActiveWorkoutFromNotificationTapIfNeeded() {
        guard ActiveWorkoutDeepLink.takeNotificationTap() else { return }
        appState.requestActiveWorkoutOpen()
        openRequestedActiveWorkoutIfNeeded()
    }

    /// Workout reminder tap: Today. An active workout keeps its usual resume entry there.
    private func openTodayFromReminderTapIfNeeded() {
        guard WorkoutReminderRouting.takeTap() else { return }
        yieldTutorialToExternalNavigation()
        workoutPath.removeAll()
        selectedTab = .workouts
    }

    /// Live Activity / Dynamic Island tap: show the active workout if one exists.
    private func openRequestedActiveWorkoutIfNeeded() {
        let action = ActiveWorkoutDeepLink.pendingOpenAction(
            requestPending: appState.activeWorkoutOpenRequest != nil,
            hasDraft: activeWorkoutStore.draft != nil,
            timedOut: false
        )
        switch action {
        case .none, .drop:
            return
        case .wait:
            // Cold launch: the draft is still loading. Keep the request pending and
            // re-check on the draft change; drop it if no draft shows up in time.
            guard activeWorkoutOpenTimeoutTask == nil else { return }
            activeWorkoutOpenTimeoutTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: UInt64(ActiveWorkoutDeepLink.pendingOpenTimeout * 1_000_000_000))
                guard !Task.isCancelled else { return }
                activeWorkoutOpenTimeoutTask = nil
                if ActiveWorkoutDeepLink.pendingOpenAction(
                    requestPending: appState.activeWorkoutOpenRequest != nil,
                    hasDraft: activeWorkoutStore.draft != nil,
                    timedOut: true
                ) == .drop {
                    appState.consumeActiveWorkoutOpenRequest()
                } else {
                    openRequestedActiveWorkoutIfNeeded()
                }
            }
        case .open:
            activeWorkoutOpenTimeoutTask?.cancel()
            activeWorkoutOpenTimeoutTask = nil
            appState.consumeActiveWorkoutOpenRequest()
            yieldTutorialToExternalNavigation()
            showsAddWorkout = false
            showsActiveWorkout = true
        }
    }

    /// Home-screen "Start workout" quick action: active draft -> active workout, otherwise the
    /// plan editor the Today button opens. A cold launch has no draft yet, so it settles briefly.
    private func openRequestedStartWorkoutShortcutIfNeeded() {
        let action = StartWorkoutShortcut.action(
            requestPending: StartWorkoutShortcut.pendingSince != nil,
            hasAccount: appState.isAccountReady,
            hasDraft: activeWorkoutStore.draft != nil,
            age: StartWorkoutShortcut.pendingAge
        )
        switch action {
        case .none:
            return
        case .drop:
            startWorkoutShortcutTask?.cancel()
            startWorkoutShortcutTask = nil
            StartWorkoutShortcut.consume()
        case .wait:
            guard startWorkoutShortcutTask == nil else { return }
            let remaining = max(StartWorkoutShortcut.settleDelay - StartWorkoutShortcut.pendingAge, 0.05)
            startWorkoutShortcutTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: UInt64(remaining * 1_000_000_000))
                guard !Task.isCancelled else { return }
                startWorkoutShortcutTask = nil
                openRequestedStartWorkoutShortcutIfNeeded()
            }
        case .openActiveWorkout:
            startWorkoutShortcutTask?.cancel()
            startWorkoutShortcutTask = nil
            StartWorkoutShortcut.consume()
            yieldTutorialToExternalNavigation()
            showsAddWorkout = false
            showsActiveWorkout = true
        case .openWorkoutEditor:
            startWorkoutShortcutTask?.cancel()
            startWorkoutShortcutTask = nil
            StartWorkoutShortcut.consume()
            yieldTutorialToExternalNavigation()
            selectedTab = .workouts
            sharedWorkoutDraftSeed = []
            workoutLaunchSeed = nil
            workoutLaunchConsumerID = nil
            workoutLaunchDrafts = nil
            workoutEditorLiveRecipient = nil
            showsActiveWorkout = false
            showsAddWorkout = true
        }
    }

    private func openPendingPushRouteIfNeeded() {
        if nativePush.pendingRoute != nil {
            yieldTutorialToExternalNavigation()
        }
        guard let route = nativePush.consumePendingRoute() else { return }
        nativePushProfileRequest = nil
        selectedTab = .profile
        resolvingNativePushRouteID = route.id
        isResolvingNativePushRoute = true
        Task { @MainActor in
            defer {
                if resolvingNativePushRouteID == route.id {
                    resolvingNativePushRouteID = nil
                    isResolvingNativePushRoute = false
                    scheduleAutomaticTutorial()
                }
            }
            guard resolvingNativePushRouteID == route.id,
                  nativePush.isRouteBoundToCurrentSession(route) else { return }
            switch route.target {
            case .social:
                _ = try? await appState.refreshSocialDashboard()
                guard resolvingNativePushRouteID == route.id,
                      nativePush.isRouteBoundToCurrentSession(route) else { return }
                _ = try? await appState.refreshSocialWorkoutInbox()
                guard resolvingNativePushRouteID == route.id,
                      nativePush.isRouteBoundToCurrentSession(route) else { return }
                nativePushProfileRequest = NativePushProfileRequest(
                    id: route.id,
                    focus: .friends
                )
            case let .socialObject(object):
                _ = try? await appState.refreshSocialDashboard()
                guard resolvingNativePushRouteID == route.id,
                      nativePush.isRouteBoundToCurrentSession(route) else { return }
                _ = try? await appState.refreshSocialWorkoutInbox()
                guard resolvingNativePushRouteID == route.id,
                      nativePush.isRouteBoundToCurrentSession(route) else { return }
                var exactWorkoutInviteUnavailable = false
                switch object.eventType {
                case .workoutInviteReceived, .workoutInviteAccepted:
                    exactWorkoutInviteUnavailable = (try? await appState.resolveSocialWorkoutInvite(
                        inviteID: object.objectID,
                        minimumRevision: object.objectRevision
                    )) != true
                    guard resolvingNativePushRouteID == route.id,
                          nativePush.isRouteBoundToCurrentSession(route) else { return }
                default:
                    break
                }
                if exactWorkoutInviteUnavailable {
                    appState.show(
                        message: gymText(
                            "This workout invitation is no longer available.",
                            "Це запрошення на тренування більше недоступне.",
                            "Это приглашение на тренировку больше недоступно.",
                            languageCode: languageCode
                        ),
                        isError: false
                    )
                }
                nativePushProfileRequest = NativePushProfileRequest(
                    id: route.id,
                    focus: resolvedSocialFocus(for: object)
                )
            case let .live(roomID):
                if let roomID {
                    // Open the room named by the authenticated, bounded payload.
                    // The coordinator rechecks the account/session around its network
                    // boundary and materializes an active room only for that owner.
                    let opened = (try? await liveWorkoutCoordinator.openRoom(roomID)) != nil
                    guard resolvingNativePushRouteID == route.id,
                          nativePush.isRouteBoundToCurrentSession(route) else { return }
                    nativePushProfileRequest = NativePushProfileRequest(
                        id: route.id,
                        focus: opened && liveWorkoutCoordinator.snapshot?.room.roomID == roomID
                            ? .liveRoom(roomID)
                            : .liveWorkouts
                    )
                } else {
                    // Compatibility for already-delivered route-v1 notifications.
                    await liveWorkoutCoordinator.refreshAll(showErrors: false)
                    guard resolvingNativePushRouteID == route.id,
                          nativePush.isRouteBoundToCurrentSession(route) else { return }
                    nativePushProfileRequest = NativePushProfileRequest(
                        id: route.id,
                        focus: .liveWorkouts
                    )
                }
            }
        }
    }

    private func resolvedSocialFocus(
        for object: NativePushSocialObjectTarget
    ) -> NativePushProfileFocus {
        switch object.eventType {
        case .friendRequestReceived, .friendRequestAccepted:
            let dashboard = appState.socialDashboard
            let revision = dashboard?.incoming.first(where: {
                $0.friendshipID == object.objectID
            })?.friendshipRevision
                ?? dashboard?.outgoing.first(where: {
                    $0.friendshipID == object.objectID
                })?.friendshipRevision
                ?? dashboard?.friends.first(where: {
                    $0.friendshipID == object.objectID
                })?.friendshipRevision
            guard let revision, revision >= object.objectRevision else { return .friends }
            return .friendRequest(object.objectID)
        case .workoutInviteReceived, .workoutInviteAccepted:
            let inbox = appState.socialWorkoutInbox
            let revision = inbox?.incoming.first(where: {
                $0.inviteID == object.objectID
            })?.inviteRevision
                ?? inbox?.outgoing.first(where: {
                    $0.inviteID == object.objectID
                })?.inviteRevision
            guard let revision, revision >= object.objectRevision else { return .friends }
            return .workoutInvite(object.objectID)
        case .liveInviteReceived, .liveInviteAccepted, .liveRoomStarted,
             .liveParticipantFinished, .liveRoomClosed:
            return .friends
        }
    }

    private func reconcilePersistedActiveRest() {
        guard let draft = activeWorkoutStore.draft else { return }
        let title: String
        if let latestID = draft.undoableSetID,
           let exercise = draft.exercises.first(where: {
               $0.sets.contains { $0.id == latestID }
           }) {
            title = store.exercise(id: exercise.exerciseID).map { gymExerciseName($0) } ??
                exercise.exerciseName ??
                gymText("Workout", "Тренування", "Тренировка", languageCode: languageCode)
        } else {
            title = gymText("Workout", "Тренування", "Тренировка", languageCode: languageCode)
        }

        do {
            let outcome = try ActiveWorkoutRestReconciler.reconcile(
                draft: draft,
                store: activeWorkoutStore,
                manager: appState.restTimers,
                title: title
            )
            guard outcome != .synchronized else { return }
            appState.show(
                message: gymText(
                    "Workout progress was restored, but rest-timer recovery was incomplete. Rest was stopped safely.",
                    "Прогрес тренування відновлено, але відновлення таймера відпочинку не завершено. Відпочинок безпечно зупинено.",
                    "Прогресс тренировки восстановлен, но восстановление таймера отдыха не завершено. Отдых безопасно остановлен.",
                    languageCode: languageCode
                ),
                isError: true
            )
        } catch {
            appState.show(message: gymErrorMessage(error), isError: true)
        }
    }

    private func presentSharedWorkoutPreviewIfPossible() {
        if appState.pendingSharedWorkout != nil {
            yieldTutorialToExternalNavigation()
        }
        guard appState.pendingSharedWorkout != nil,
              !showsAddWorkout,
              !showsActiveWorkout else { return }
        showsSharedWorkoutPreview = true
    }

    private func dismissSharedWorkoutPreviewIfNeeded() {
        if let transitionID = sharedWorkoutDraftTransitionID {
            sharedWorkoutDraftTransitionID = nil
            finishOpeningSharedWorkoutAsDraft(id: transitionID)
            return
        }
        guard let pending = appState.pendingSharedWorkout else { return }
        appState.dismissPendingSharedWorkout(id: pending.id)
    }

    private func openSharedWorkoutAsDraft(_ pending: PendingSharedWorkout) {
        guard appState.pendingSharedWorkout?.id == pending.id,
              activeWorkoutStore.draft == nil,
              workoutEditorDraft == nil,
              !showsAddWorkout else {
            appState.show(
                message: gymText(
                    "Finish the current workout or draft before opening this shared plan.",
                    "Завершіть поточне тренування або чернетку, перш ніж відкривати цей спільний план.",
                    "Завершите текущую тренировку или черновик, прежде чем открывать этот общий план.",
                    languageCode: languageCode
                ),
                isError: true
            )
            return
        }
        // Dismiss the preview first. Its onDismiss callback completes the handoff
        // synchronously, so exercise materialization is never separated from the
        // editor presentation by an arbitrary timer or a late state guard.
        sharedWorkoutDraftTransitionID = pending.id
        showsSharedWorkoutPreview = false
    }

    private func finishOpeningSharedWorkoutAsDraft(id: UUID) {
        guard let pending = appState.pendingSharedWorkout,
              pending.id == id,
              appState.workoutStore === store,
              appState.activeAccountStorageKey == store.accountStorageKey,
              activeWorkoutStore.draft == nil,
              workoutEditorDraft == nil,
              !showsAddWorkout else {
            presentSharedWorkoutPreviewIfPossible()
            return
        }
        do {
            let seed = try store.materializeSharedWorkoutDraft(pending.plan)
            sharedWorkoutDraftSeed = seed
            workoutLaunchSeed = nil
            workoutLaunchConsumerID = nil
            workoutLaunchDrafts = nil
            appState.dismissPendingSharedWorkout(id: pending.id)
            showsAddWorkout = true
        } catch {
            appState.show(message: gymErrorMessage(error), isError: true)
            presentSharedWorkoutPreviewIfPossible()
        }
    }

    private func openSharedWorkoutOnWebsite(_ pending: PendingSharedWorkout) {
        guard appState.pendingSharedWorkout?.id == pending.id else { return }
        do {
            let url = try SharedWorkoutLinkEncoder.makeWebsiteURL(plan: pending.plan)
            appState.dismissPendingSharedWorkout(id: pending.id)
            showsSharedWorkoutPreview = false
            openURL(url)
        } catch {
            appState.show(
                message: gymText(
                    "The website link could not be created.",
                    "Не вдалося створити посилання на сайт.",
                    "Не удалось создать ссылку на сайт.",
                    languageCode: languageCode
                ),
                isError: true
            )
        }
    }

    private func discardActiveDraft() {
        guard let draft = activeWorkoutStore.draft else { return }
        guard !liveWorkoutCoordinator.isAttachedToCurrentDraft else {
            appState.show(
                message: gymText(
                    "A live workout cannot be discarded silently. Cancel or leave its room from Friends.",
                    "Спільне тренування не можна непомітно відкинути. Скасуйте кімнату або вийдіть з неї у Друзях.",
                    "Совместную тренировку нельзя незаметно удалить. Отмените комнату или выйдите из неё в Друзьях.",
                    languageCode: languageCode
                ),
                isError: true
            )
            return
        }
        do {
            try activeWorkoutStore.discard(
                draftID: draft.id,
                expectedRevision: draft.revision
            )
            appState.restTimers.cancel(
                id: "active-workout-\(draft.id.uuidString)-rest"
            )
            appState.show(
                message: gymText(
                    "Active workout discarded.",
                    "Активне тренування відкинуто.",
                    "Активная тренировка удалена.",
                    languageCode: languageCode
                ),
                isError: false
            )
        } catch {
            appState.show(message: gymErrorMessage(error), isError: true)
        }
    }

    /// Notices and the resume banner pinned above every tab. Each tab root applies this as its own
    /// top safe-area inset inside its NavigationStack: an inset on the TabView does not reach the
    /// scroll views there, so the banner used to cover the first rows of Profile and Exercises.
    @ViewBuilder
    private var topBanners: some View {
        VStack(spacing: 0) {
            if (appState.socialWorkoutInbox?.pendingIncomingCount ?? 0) > 0,
               selectedTab != .profile {
                Button {
                    openProfileFocus(.friends)
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "envelope.badge.fill")
                            .foregroundStyle(GymTheme.primary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(
                                gymText(
                                    "Workout invitation waiting",
                                    "Очікує запрошення на тренування",
                                    "Ожидает приглашение на тренировку",
                                    languageCode: languageCode
                                )
                            )
                            .font(.subheadline.bold())
                            Text(
                                gymText(
                                    "Open Friends to review it. This is an in-app notice, not a push notification.",
                                    "Відкрийте Друзів, щоб переглянути його. Це сповіщення в застосунку, а не push-повідомлення.",
                                    "Откройте Друзей, чтобы посмотреть его. Это уведомление в приложении, а не push-уведомление.",
                                    languageCode: languageCode
                                )
                            )
                            .font(.caption)
                            .foregroundStyle(GymTheme.textSecondary)
                        }
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right")
                            .font(.caption.bold())
                    }
                    .padding(.horizontal, 16)
                    .frame(maxWidth: .infinity, minHeight: 58)
                    .gymGlassBackground(.bar, material: .regularMaterial, edge: .bottom)
                }
                .buttonStyle(.plain)
                .accessibilityHint(
                    gymText(
                        "Opens Friends in Profile",
                        "Відкриває Друзів у Профілі",
                        "Открывает Друзей в Профиле",
                        languageCode: languageCode
                    )
                )
            }

            if liveWorkoutCoordinator.pendingInvitationCount > 0,
               selectedTab != .profile {
                Button {
                    openProfileFocus(.friends)
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "wave.3.right.circle.fill")
                            .foregroundStyle(GymTheme.primary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(
                                gymText(
                                    "Live workout invitation",
                                    "Запрошення на спільне тренування",
                                    "Приглашение на совместную тренировку",
                                    languageCode: languageCode
                                )
                            )
                            .font(.subheadline.bold())
                            Text(
                                gymText(
                                    "Open Friends to review it. Accepting starts the workout for both immediately.",
                                    "Відкрийте Друзів, щоб переглянути. Прийняття одразу запускає тренування для обох.",
                                    "Откройте Друзей, чтобы посмотреть. Принятие сразу запускает тренировку для обоих.",
                                    languageCode: languageCode
                                )
                            )
                            .font(.caption)
                            .foregroundStyle(GymTheme.textSecondary)
                        }
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right")
                            .font(.caption.bold())
                    }
                    .padding(.horizontal, 16)
                    .frame(maxWidth: .infinity, minHeight: 58)
                    .gymGlassBackground(.bar, material: .regularMaterial, edge: .bottom)
                }
                .buttonStyle(.plain)
            }

            if let activeDraft = activeWorkoutStore.draft, !showsActiveWorkout, selectedTab != .workouts {
                // One compact row: play icon, title, "4 of 13 sets", chevron. The whole row
                // opens the workout; discarding stays in Today's ⋯ menu and the workout menu.
                Button {
                    showsAddWorkout = false
                    showsActiveWorkout = true
                } label: {
                    let resumeTitle = gymText("Continue workout", "Продовжити тренування", "Продолжить тренировку", languageCode: languageCode)
                    let resumeProgress = resumeBannerProgressText(
                        completed: activeDraft.completedSetCount,
                        planned: activeDraft.plannedSetCount
                    )
                    Group {
                        if dynamicTypeSize.isAccessibilitySize {
                            // Accessibility sizes: one short line so the pinned bar does not
                            // cover the screen; the set count stays in the spoken label.
                            HStack(alignment: .center, spacing: 8) {
                                Image(systemName: "play.circle.fill")
                                    .font(.title3)
                                    .accessibilityHidden(true)
                                Text(gymText("Continue", "Продовжити", "Продолжить", languageCode: languageCode))
                                    .font(.subheadline.bold())
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 4)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        } else {
                            HStack(alignment: .center, spacing: 12) {
                                Image(systemName: "play.circle.fill")
                                    .font(.title2)
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(resumeTitle)
                                        .font(.subheadline.bold())
                                        .fixedSize(horizontal: false, vertical: true)
                                    Text(resumeProgress)
                                        .font(.footnote.monospacedDigit())
                                        .foregroundStyle(GymTheme.onHeroSecondary)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(GymTheme.onHeroSecondary)
                                    .accessibilityHidden(true)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 6)
                            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(resumeBannerAccessibilityLabel(for: activeDraft))
                .foregroundStyle(GymTheme.heroAccentText)
                .background(
                    GymTheme.heroSurface,
                    in: RoundedRectangle(cornerRadius: GymTheme.compactCornerRadius, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: GymTheme.compactCornerRadius, style: .continuous)
                        .stroke(GymTheme.heroOutline, lineWidth: GymTheme.hairlineWidth)
                )
                .padding(.horizontal, GymTheme.screenHorizontalInset)
                .padding(.top, 6)
                .padding(.bottom, 6)
                // Page-colored strip behind the banner and its 6pt gaps: the
                // scrolling list clips cleanly at the banner's lower edge
                // instead of showing sliced rows between banner and content.
                .background(GymTheme.background)
            }
        }
    }

    /// Spoken label for the resume banner: title plus set count, also when the
    /// accessibility-size layout hides the count.
    private func resumeBannerAccessibilityLabel(for draft: ActiveWorkoutDraft) -> String {
        let title = gymText("Continue workout", "Продовжити тренування", "Продолжить тренировку", languageCode: languageCode)
        let progress = resumeBannerProgressText(completed: draft.completedSetCount, planned: draft.plannedSetCount)
        return "\(title), \(progress)"
    }

    /// "4 of 13 sets" / "4 из 13 подходов" for the resume banner.
    private func resumeBannerProgressText(completed: Int, planned: Int) -> String {
        let noun = gymPlural(
            planned,
            en: ("set", "sets"),
            uk: ("підходу", "підходів", "підходів"),
            ru: ("подхода", "подходов", "подходов"),
            languageCode: languageCode
        )
        return gymText(
            "\(completed) of \(planned) \(noun)",
            "\(completed) з \(planned) \(noun)",
            "\(completed) из \(planned) \(noun)",
            languageCode: languageCode
        )
    }

    private var workoutsTab: some View {
        NavigationStack(path: $workoutPath) {
            WorkoutsView(
                store: store,
                activeWorkoutDraft: activeWorkoutStore.draft,
                hasRetainedWorkoutDraft:
                    workoutEditorDraft?.belongs(to: store.accountStorageKey) == true
                    || workoutEditorLiveRecipient != nil,
                retainedPlanCounts: workoutEditorDraft.flatMap { draft in
                    draft.belongs(to: store.accountStorageKey)
                        ? (draft.drafts.count, draft.drafts.reduce(0) { $0 + $1.sets.count })
                        : nil
                },
                isCloudAccount: auth.session?.cloud != nil,
                friends: appState.socialDashboard?.friends ?? [],
                pendingInvitationCount: liveWorkoutCoordinator.pendingInvitationCount,
                hasBlockingLiveWorkout: liveWorkoutCoordinator.hasBlockingLiveWorkout,
                onStartPlan: { launchSeed in
                    guard activeWorkoutStore.draft == nil,
                          !showsAddWorkout,
                          !showsActiveWorkout else {
                        return false
                    }
                    if workoutEditorDraft?.belongs(to: store.accountStorageKey) == true {
                        sharedWorkoutDraftSeed = []
                        workoutLaunchSeed = nil
                        workoutLaunchConsumerID = nil
                        workoutLaunchDrafts = nil
                        showsAddWorkout = true
                        return true
                    }
                    let currentProfile = TrainingProfileStore().load(
                        accountStorageKey: store.accountStorageKey
                    )
                    guard DirectWorkoutPlanStarter.start(
                        seed: launchSeed,
                        currentProfile: currentProfile,
                        workoutStore: store,
                        activeWorkoutStore: activeWorkoutStore
                    ) != nil else {
                        return false
                    }
                    workoutEditorDraft = nil
                    workoutEditorLiveRecipient = nil
                    sharedWorkoutDraftSeed = []
                    workoutLaunchSeed = nil
                    workoutLaunchConsumerID = nil
                    workoutLaunchDrafts = nil
                    showsAddWorkout = false
                    showsActiveWorkout = true
                    return true
                },
                onAddWorkout: { launchSeed in
                    if activeWorkoutStore.draft != nil {
                        showsActiveWorkout = true
                        return false
                    } else {
                        if workoutEditorDraft?.belongs(to: store.accountStorageKey) == true {
                            sharedWorkoutDraftSeed = []
                            workoutLaunchSeed = nil
                            workoutLaunchConsumerID = nil
                            workoutLaunchDrafts = nil
                            showsAddWorkout = true
                            return true
                        }
                        let currentProfile = TrainingProfileStore().load(
                            accountStorageKey: store.accountStorageKey
                        )
                        if let launchSeed {
                            let consumerID = UUID()
                            let launchDrafts = makeWorkoutEditorDrafts(from: launchSeed.plan)
                            guard launchSeed.isValid(
                                accountStorageKey: store.accountStorageKey,
                                currentProfile: currentProfile,
                                catalog: store.exercises,
                                history: store.allExerciseHistory(),
                                muscleMappings: store.muscleMappings
                            ), !launchDrafts.isEmpty,
                               WorkoutLaunchSeedUseGate.claim(
                                launchSeed,
                                consumerID: consumerID
                            ) else {
                                workoutLaunchSeed = nil
                                workoutLaunchConsumerID = nil
                                workoutLaunchDrafts = nil
                                return false
                            }
                            workoutLaunchConsumerID = consumerID
                            workoutLaunchDrafts = launchDrafts
                        } else {
                            workoutLaunchConsumerID = nil
                            workoutLaunchDrafts = nil
                        }
                        sharedWorkoutDraftSeed = []
                        workoutEditorLiveRecipient = nil
                        workoutLaunchSeed = launchSeed
                        showsAddWorkout = true
                        return true
                    }
                },
                onRepeatLastWorkout: startRepeatLastWorkout,
                onContinueWorkout: {
                    showsAddWorkout = false
                    showsActiveWorkout = true
                },
                onDiscardWorkout: {
                    showingActiveDraftDiscardConfirmation = true
                },
                onCancelPlan: {
                    guard appState.activeAccountStorageKey == store.accountStorageKey,
                          workoutEditorDraft == nil
                            || workoutEditorDraft?.belongs(to: store.accountStorageKey) == true else {
                        return
                    }
                    workoutEditorDraft = nil
                    workoutEditorLiveRecipient = nil
                    sharedWorkoutDraftSeed = []
                    workoutLaunchSeed = nil
                    workoutLaunchConsumerID = nil
                    workoutLaunchDrafts = nil
                    showsAddWorkout = false
                },
                onTrainWithFriend: openDirectLiveWorkoutEditor,
                onTrainWithFriendBlocked: showLiveWorkoutBlockedMessage,
                onOpenFriends: { openProfileFocus(.friends) },
                onOpenInvites: { openProfileFocus(.liveWorkouts) },
                onOpenAccount: { selectedTab = .profile },
                onTodayTitleChange: { appState.noteTodayWidgetTitle($0) },
                tracksTutorialPrimaryActionFrame: appTutorialShouldMeasurePrimaryAction(
                    target: currentTutorialStep?.target
                ),
                onTutorialPrimaryActionFrameChange: { frame in
                    guard tutorialPrimaryActionGlobalFrame != frame else { return }
                    tutorialPrimaryActionGlobalFrame = frame
                },
                onOpenWorkout: { workoutPath.append(.detail($0)) },
                onOpenRanks: { workoutPath.append(.ranks) }
            )
            .safeAreaInset(edge: .top, spacing: 0) { topBanners }
            .navigationDestination(for: WorkoutRoute.self) { route in
                Group {
                switch route {
                case .detail(let id):
                    WorkoutDetailView(
                        appState: appState,
                        workoutID: id,
                        liveWorkoutCoordinator: liveWorkoutCoordinator,
                        onDeleted: {
                            if !workoutPath.isEmpty { workoutPath.removeLast() }
                        }
                    )
                case .summary(let id):
                    PostWorkoutSummaryView(
                        appState: appState,
                        workoutID: id,
                        onOpenDetail: { workoutID in
                            if !workoutPath.isEmpty { workoutPath.removeLast() }
                            workoutPath.append(.detail(workoutID))
                        },
                        onDone: {
                            workoutPath.removeAll()
                            requestReviewIfEligible(afterWorkout: id)
                        }
                    )
                case .ranks:
                    RanksView(store: store)
                }
                }
                .gymTopBannerInset()
            }
        }
    }

    private var exercisesTab: some View {
        NavigationStack {
            ExercisesView(onStartWorkout: startWorkoutFromEmptyState)
                .safeAreaInset(edge: .top, spacing: 0) { topBanners }
        }
    }

    /// "Start workout" on an empty Progress or exercise history screen.
    private func startWorkoutFromEmptyState() {
        if activeWorkoutStore.draft != nil {
            showsActiveWorkout = true
            return
        }
        sharedWorkoutDraftSeed = []
        workoutLaunchSeed = nil
        workoutLaunchConsumerID = nil
        workoutLaunchDrafts = nil
        workoutEditorLiveRecipient = nil
        showsAddWorkout = true
    }

    private var progressTab: some View {
        NavigationStack(path: $missionPath) {
            ProgressHubView(
                store: store,
                onOpenRanks: { missionPath.append(.ranks) },
                onStartWorkout: startWorkoutFromEmptyState
            )
                .safeAreaInset(edge: .top, spacing: 0) { topBanners }
                .navigationDestination(for: MissionRoute.self) { route in
                    Group {
                        switch route {
                        case .ranks: RanksView(store: store)
                        }
                    }
                    .gymTopBannerInset()
                }
        }
    }

    private var profileTab: some View {
        NavigationStack {
            ProfileView(
                appState: appState,
                auth: auth,
                store: store,
                canAcceptWorkoutInvites: activeWorkoutStore.draft == nil
                    && workoutEditorDraft == nil,
                liveWorkoutCoordinator: liveWorkoutCoordinator,
                nativePushRequest: nativePushProfileRequest,
                onShowTutorial: requestTutorialReplay,
                onCreateLiveWorkout: openDirectLiveWorkoutEditor,
                onOpenLiveWorkout: {
                    showsAddWorkout = false
                    showsActiveWorkout = true
                }
            )
            .safeAreaInset(edge: .top, spacing: 0) { topBanners }
        }
        .id(profileNavigationID)
    }

    private func openDirectLiveWorkoutEditor(with friend: SocialFriendSummary) {
        guard appState.activeAccountStorageKey == store.accountStorageKey,
              appState.auth.session?.cloud != nil,
              appState.socialDashboard?.friends.contains(where: {
                  $0.profileID == friend.profileID
                      && $0.friendshipID == friend.friendshipID
                      && $0.friendshipRevision == friend.friendshipRevision
              }) == true,
              activeWorkoutStore.draft == nil,
              workoutEditorDraft == nil
                || workoutEditorDraft?.belongs(to: store.accountStorageKey) == true,
              !liveWorkoutCoordinator.hasBlockingLiveWorkout,
              !showsAddWorkout,
              !showsActiveWorkout else {
            showLiveWorkoutBlockedMessage()
            return
        }
        sharedWorkoutDraftSeed = []
        workoutLaunchSeed = nil
        workoutLaunchConsumerID = nil
        workoutLaunchDrafts = nil
        workoutEditorLiveRecipient = friend
        selectedTab = .workouts
        showsAddWorkout = true
    }

    /// Reused by both the "С другом" hero pill (while a solo workout is
    /// active) and `openDirectLiveWorkoutEditor`'s own guard, so the message
    /// stays identical across both entry points.
    /// Today "Repeat last workout": a kept editor draft reopens that editor, an active workout opens
    /// as is, and anything that cannot start directly falls back to the editor with the repeat
    /// applied, where the usual validation shows what needs fixing.
    private func startRepeatLastWorkout() {
        guard !showsAddWorkout, !showsActiveWorkout else { return }
        if activeWorkoutStore.draft != nil {
            showsActiveWorkout = true
            return
        }
        if workoutEditorDraft?.belongs(to: store.accountStorageKey) == true
            || workoutEditorLiveRecipient != nil {
            sharedWorkoutDraftSeed = []
            workoutLaunchSeed = nil
            workoutLaunchConsumerID = nil
            workoutLaunchDrafts = nil
            repeatsLatestWorkoutInEditor = false
            showsAddWorkout = true
            return
        }
        switch RepeatLastWorkout.start(workoutStore: store, activeWorkoutStore: activeWorkoutStore) {
        case .started:
            workoutEditorDraft = nil
            workoutEditorLiveRecipient = nil
            sharedWorkoutDraftSeed = []
            workoutLaunchSeed = nil
            workoutLaunchConsumerID = nil
            workoutLaunchDrafts = nil
            repeatsLatestWorkoutInEditor = false
            showsAddWorkout = false
            showsActiveWorkout = true
        case .alreadyActive:
            // A live-room reservation can own the slot without a local draft; there is no
            // active workout to open then, so show the existing live-workout block message.
            if activeWorkoutStore.draft != nil {
                showsActiveWorkout = true
            } else {
                showLiveWorkoutBlockedMessage()
            }
        case .unavailable:
            sharedWorkoutDraftSeed = []
            workoutLaunchSeed = nil
            workoutLaunchConsumerID = nil
            workoutLaunchDrafts = nil
            workoutEditorLiveRecipient = nil
            repeatsLatestWorkoutInEditor = true
            showsAddWorkout = true
        }
    }

    private func showLiveWorkoutBlockedMessage() {
        appState.show(
            message: gymText(
                "Finish or discard the current workout, draft, or live room before creating another live workout.",
                "Завершіть або відкиньте поточне тренування, чернетку чи кімнату спільного тренування перед створенням нового спільного тренування.",
                "Завершите или удалите текущую тренировку, черновик или комнату совместной тренировки перед созданием новой совместной тренировки.",
                languageCode: languageCode
            ),
            isError: true
        )
    }

    private func openProfileFocus(_ focus: NativePushProfileFocus) {
        selectedTab = .profile
        nativePushProfileRequest = NativePushProfileRequest(id: UUID(), focus: focus)
    }
}

private struct SharedWorkoutPreviewView: View {
    let pending: PendingSharedWorkout
    let languageCode: String
    let canOpenAsDraft: Bool
    let onOpenAsDraft: () -> Void
    let onOpenWebsite: () -> Void
    let onCancel: () -> Void

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 12) {
                        Label(
                            "\(pending.plan.exercises.count)",
                            systemImage: "dumbbell.fill"
                        )
                        Spacer()
                        Label(
                            "\(pending.plan.totalSetCount)",
                            systemImage: "list.number"
                        )
                    }
                    .font(.headline.monospacedDigit())
                } header: {
                    Text(
                        gymText(
                            "Shared workout preview",
                            "Перегляд спільного тренування",
                            "Просмотр общей тренировки",
                            languageCode: languageCode
                        )
                    )
                } footer: {
                    Text(
                        gymText(
                            "Nothing is saved until you choose an action. Opening as a draft lets you review and edit every set first.",
                            "Нічого не зберігається, доки не вибрано дію. Після відкриття як чернетки можна перевірити й змінити кожен підхід.",
                            "Ничего не сохраняется, пока не выбрано действие. После открытия как черновика можно проверить и изменить каждый подход.",
                            languageCode: languageCode
                        )
                    )
                }

                Section(
                    gymText(
                        "Exercises",
                        "Вправи",
                        "Упражнения",
                        languageCode: languageCode
                    )
                ) {
                    ForEach(Array(pending.plan.exercises.enumerated()), id: \.offset) { _, exercise in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(
                                gymExerciseName(
                                    exercise.name,
                                    catalogKey: exercise.catalogKey,
                                    languageCode: languageCode
                                )
                            )
                            .foregroundStyle(GymTheme.textPrimary)
                            Spacer(minLength: 8)
                            Text(
                                gymText(
                                    "\(exercise.sets.count) \(exercise.sets.count == 1 ? "set" : "sets")",
                                    "\(exercise.sets.count) підх.",
                                    "\(exercise.sets.count) подх.",
                                    languageCode: languageCode
                                )
                            )
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(GymTheme.textSecondary)
                        }
                    }
                }

                Section {
                    Button(action: onOpenAsDraft) {
                        Label(
                            gymText(
                                "Open as draft",
                                "Відкрити як чернетку",
                                "Открыть как черновик",
                                languageCode: languageCode
                            ),
                            systemImage: "square.and.pencil"
                        )
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .gymProminentButtonStyle()
                    .disabled(!canOpenAsDraft)

                    if !canOpenAsDraft {
                        Text(
                            gymText(
                                "Finish the active workout first. Its progress will not be replaced.",
                                "Спочатку завершіть активне тренування. Його прогрес не буде замінено.",
                                "Сначала завершите активную тренировку. Её прогресс не будет заменён.",
                                languageCode: languageCode
                            )
                        )
                        .font(.caption)
                        .foregroundStyle(GymTheme.textSecondary)
                    }

                    Button(action: onOpenWebsite) {
                        Label(
                            gymText(
                                "Open on website",
                                "Відкрити на сайті",
                                "Открыть на сайте",
                                languageCode: languageCode
                            ),
                            systemImage: "safari"
                        )
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.bordered)

                    Button(role: .cancel, action: onCancel) {
                        Text(
                            gymText(
                                "Cancel",
                                "Скасувати",
                                "Отмена",
                                languageCode: languageCode
                            )
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                }
            }
            .navigationTitle(
                gymText(
                    "Shared workout",
                    "Спільне тренування",
                    "Общая тренировка",
                    languageCode: languageCode
                )
            )
            .navigationBarTitleDisplayMode(.inline)
        }
        .gymSheetPresentation()
    }
}
