import SwiftUI
import UIKit

/// A finished lane is a projection of an authorized room, never a new draft.
@MainActor
private struct FinishedLiveWorkoutView: View {
    @ObservedObject var coordinator: LiveWorkoutCoordinator
    let roomID: String
    @Environment(\.dismiss) private var dismiss
    @State private var showsPeer = false
    @State private var refreshError: String?

    var body: some View {
        NavigationStack {
            GymBackground {
                ScrollView {
                    VStack(spacing: GymTheme.contentSpacing) {
                        if let error = refreshError ?? coordinator.lastError {
                            GymStatusBanner(message: error, isError: true)
                        } else if let snapshot = coordinator.snapshot,
                                  snapshot.room.roomID == roomID,
                                  snapshot.allowsFinishedViewing,
                                  let current = snapshot.currentParticipant,
                                  let peer = snapshot.peerParticipant {
                            GymSegmentedControl(
                                t("Live workout participants", "Учасники спільного тренування", "Участники совместной тренировки"),
                                selection: $showsPeer,
                                options: [
                                    (false, current.profile.displayName),
                                    (true, peer.profile.displayName)
                                ]
                            )
                            Text(t("Live progress · Read only", "Прогрес спільного тренування · Лише перегляд", "Прогресс совместной тренировки · Только просмотр"))
                                .font(.subheadline)
                                .foregroundStyle(GymTheme.textSecondary)
                            let participant = showsPeer ? peer : current
                            if participant.state == .finished {
                                Label(t("Finished", "Завершено", "Завершено"), systemImage: "checkmark.circle")
                            }
                            ForEach(snapshot.plan.exercises, id: \.exerciseID) { exercise in
                                GymPanel {
                                    VStack(alignment: .leading, spacing: GymTheme.Spacing.medium) {
                                        Text(BuiltInExerciseCatalog.displayName(
                                            catalogKey: exercise.catalogKey,
                                            rawName: exercise.name,
                                            languageCode: gymCurrentLanguageCode()
                                        )).font(.headline)
                                        ForEach(Array(exercise.sets.enumerated()), id: \.element.setID) { index, planned in
                                            let actual = participant.progress?.completedSets.first { $0.setID == planned.setID }
                                            HStack {
                                                Text(t("Set", "Підхід", "Подход") + " \(index + 1)")
                                                Spacer()
                                                Text(actual.map {
                                                    gymWeightRepsText(weight: $0.weight, reps: $0.reps)
                                                } ?? t("Not recorded", "Не записано", "Не записано"))
                                                .monospacedDigit()
                                            }
                                        }
                                    }
                                }
                            }
                        } else {
                            Text(t("Room unavailable", "Кімната недоступна", "Комната недоступна"))
                        }
                        Button(t("Refresh", "Оновити", "Обновить")) {
                            Task {
                                do {
                                    try await coordinator.openRoom(roomID)
                                    refreshError = nil
                                } catch { refreshError = gymSafeEnglishErrorMessage(error) }
                            }
                        }
                        .buttonStyle(GymSecondaryButtonStyle())
                    }
                    .padding(GymTheme.screenHorizontalInset)
                }
            }
            .navigationTitle("LIVE")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(t("Close", "Закрити", "Закрыть")) { dismiss() }
                }
            }
        }
    }

    private func t(_ en: String, _ uk: String, _ ru: String) -> String {
        gymText(en, uk, ru, languageCode: gymCurrentLanguageCode())
    }
}

/// "3 exercises" / "3 вправи" / "3 упражнения": number plus the agreeing noun form.
func socialExerciseCountText(_ count: Int, languageCode: String) -> String {
    let noun = gymPlural(
        count,
        en: ("exercise", "exercises"),
        uk: ("вправа", "вправи", "вправ"),
        ru: ("упражнение", "упражнения", "упражнений"),
        languageCode: languageCode
    )
    return "\(count) \(noun)"
}

func socialSetCountText(_ count: Int, languageCode: String) -> String {
    let noun = gymPlural(
        count,
        en: ("set", "sets"),
        uk: ("підхід", "підходи", "підходів"),
        ru: ("подход", "подхода", "подходов"),
        languageCode: languageCode
    )
    return "\(count) \(noun)"
}

func socialWorkoutCountText(_ count: Int, languageCode: String) -> String {
    let noun = gymPlural(
        count,
        en: ("workout", "workouts"),
        uk: ("тренування", "тренування", "тренувань"),
        ru: ("тренировка", "тренировки", "тренировок"),
        languageCode: languageCode
    )
    return "\(count) \(noun)"
}

enum SocialActivityPresentationState: Equatable {
    case privateData
    case temporarilyUnavailable
    case empty
    case available
}

func socialActivityPresentationState(
    isShared: Bool,
    activityUpdatedAt: String?,
    itemCount: Int
) -> SocialActivityPresentationState {
    guard isShared else { return .privateData }
    guard activityUpdatedAt != nil else { return .temporarilyUnavailable }
    return itemCount == 0 ? .empty : .available
}

struct SocialRecentWorkoutRow: Identifiable, Equatable {
    let id: Int
    let workout: SocialRecentWorkout
}

func socialRecentWorkoutRows(_ workouts: [SocialRecentWorkout]) -> [SocialRecentWorkoutRow] {
    workouts.enumerated().map { SocialRecentWorkoutRow(id: $0.offset, workout: $0.element) }
}

enum SocialWorkoutInvitePreparationDecision: Equatable {
    case blockedByActiveWorkout
    case confirmEditableCopy
    case confirmPendingReplacement(UUID)
}

func socialWorkoutInvitePreparationDecision(
    canAcceptWorkoutInvites: Bool,
    pendingSharedWorkoutID: UUID?
) -> SocialWorkoutInvitePreparationDecision {
    guard canAcceptWorkoutInvites else { return .blockedByActiveWorkout }
    if let pendingSharedWorkoutID {
        return .confirmPendingReplacement(pendingSharedWorkoutID)
    }
    return .confirmEditableCopy
}

struct SocialRecordMetricLabels: Equatable {
    let maximumWeight: String
    let maximumRepetitions: String
}

func socialRecordMetricLabels(
    _ record: SocialExerciseRecord,
    languageCode: String
) -> SocialRecordMetricLabels {
    let weight = gymWeightText(record.bestWeightKg, languageCode: languageCode)
    return SocialRecordMetricLabels(
        maximumWeight: "\(gymText("Max weight", "Макс. вага", "Макс. вес", languageCode: languageCode)): \(weight)",
        maximumRepetitions: "\(gymText("Max reps", "Макс. повтори", "Макс. повторы", languageCode: languageCode)): \(record.bestReps)"
    )
}

/// What the Friends screen should say about a failed social request.
enum SocialErrorKind: Equatable {
    case sessionEnded
    case connection
    case other
}

/// Decides which copy a failed social request gets. The cloud session ending
/// wins, then connectivity failures (like Android's `auth_error_connection`),
/// and anything else keeps its screen-specific fallback copy.
@MainActor
func socialErrorKind(for error: Error, sessionEnded: Bool) -> SocialErrorKind {
    if sessionEnded { return .sessionEnded }
    if AppState.isTransientCloudError(error) { return .connection }
    return .other
}

/// Coalesces Friends refreshes: a forced refresh requested while one is
/// running is remembered and runs once after it, however many arrive.
struct SocialRefreshCoalescer: Equatable {
    private(set) var isRunning = false
    private(set) var hasPendingForced = false

    /// Returns true when the caller should run a refresh now.
    mutating func begin(force: Bool) -> Bool {
        if isRunning {
            if force { hasPendingForced = true }
            return false
        }
        isRunning = true
        return true
    }

    /// Returns true when another refresh must run before finishing.
    mutating func finish() -> Bool {
        if hasPendingForced {
            hasPendingForced = false
            return true
        }
        isRunning = false
        return false
    }

    mutating func reset() {
        isRunning = false
        hasPendingForced = false
    }
}

@MainActor
struct FriendsView: View {
    @AppStorage("app-language") private var languageCode = AppLanguage.firstRunDefault.rawValue
    @ObservedObject private var appState: AppState
    @ObservedObject private var auth: AuthService
    @ObservedObject private var liveWorkoutCoordinator: LiveWorkoutCoordinator
    /// Observed separately from `liveWorkoutCoordinator` so the refresh
    /// spinner stays reactive without needing `isRefreshing` itself to be
    /// `@Published` on the coordinator — see `LiveWorkoutRefreshState`.
    @ObservedObject private var liveWorkoutRefreshState: LiveWorkoutRefreshState
    @AccessibilityFocusState private var focusedNativePushTarget: NativePushProfileFocus?

    private let canAcceptWorkoutInvites: Bool
    private let nativePushAccessibilityTarget: NativePushProfileFocus?
    private let onOpenAccountSettings: () -> Void
    private let onCreateLiveWorkout: (SocialFriendSummary) -> Void
    private let onOpenLiveWorkout: () -> Void

    @State private var friendCode = ""
    /// A failed action. A failed refresh is tracked separately: only it keeps the saved list and offers Retry.
    @State private var errorMessage: String?
    @State private var refreshFailure: (message: String, keptSavedList: Bool)?
    @State private var isLoading = false
    @State private var refreshCoalescer = SocialRefreshCoalescer()
    @State private var activeActionID: String?
    @State private var privacyDraft: SocialPrivacy?
    @State private var privacyIsDirty = false
    @State private var workoutDetailPrivacyDraft: Bool?
    @State private var workoutDetailPrivacyIsDirty = false
    @State private var confirmation: FriendsConfirmation?
    @State private var readOnlyLiveRoomID: String?
    @State private var showsAddFriend = false
    @State private var privacyExpanded = false
    @ScaledMetric(relativeTo: .headline) private var rankBadgeSize: CGFloat = 26

    init(
        appState: AppState,
        auth: AuthService,
        canAcceptWorkoutInvites: Bool,
        liveWorkoutCoordinator: LiveWorkoutCoordinator,
        nativePushAccessibilityTarget: NativePushProfileFocus? = nil,
        onOpenAccountSettings: @escaping () -> Void,
        onCreateLiveWorkout: @escaping (SocialFriendSummary) -> Void,
        onOpenLiveWorkout: @escaping () -> Void
    ) {
        self.appState = appState
        self.auth = auth
        self.canAcceptWorkoutInvites = canAcceptWorkoutInvites
        self.liveWorkoutCoordinator = liveWorkoutCoordinator
        self.liveWorkoutRefreshState = liveWorkoutCoordinator.refreshState
        self.nativePushAccessibilityTarget = nativePushAccessibilityTarget
        self.onOpenAccountSettings = onOpenAccountSettings
        self.onCreateLiveWorkout = onCreateLiveWorkout
        self.onOpenLiveWorkout = onOpenLiveWorkout
    }

    var body: some View {
        LazyVStack(spacing: GymTheme.contentSpacing) {
            if !isCloudAccount {
                localAccountState
            } else {
                if let errorMessage {
                    actionErrorPanel(errorMessage)
                } else if let refreshFailure {
                    refreshErrorPanel(refreshFailure)
                }

                if let dashboard = appState.socialDashboard {
                    if hasLiveActivity {
                        liveWorkoutCard
                    }
                    if hasWorkoutInvites {
                        workoutInvitesCard
                    }
                    if hasFriendRequests(dashboard) {
                        requestsCard(dashboard)
                    }
                    friendsRankingCard(dashboard)
                    connectionCard(dashboard)
                    privacyCard(dashboard)
                    blockedCard(dashboard)
                } else if isLoading {
                    GymPanel {
                        HStack(spacing: 12) {
                            ProgressView()
                            Text(t("Loading Friends…", "Завантажуємо друзів…", "Загружаем друзей…"))
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else {
                    unavailableCard
                }
            }
        }
        .task(id: auth.session?.storageKey) {
            privacyDraft = nil
            privacyIsDirty = false
            workoutDetailPrivacyDraft = nil
            workoutDetailPrivacyIsDirty = false
            await refreshAll()
        }
        .task(id: nativePushAccessibilityTarget) {
            await Task.yield()
            focusedNativePushTarget = nativePushAccessibilityTarget
        }
        .onChange(of: appState.socialDashboardAppliedRevision) { _, _ in
            // A later fetch (after an action) supersedes the old failure. An invitations-only
            // failure stays until the inbox has loaded.
            if refreshFailure?.keptSavedList == true || appState.socialWorkoutInbox != nil {
                refreshFailure = nil
            }
        }
        .onChange(of: appState.socialDashboard?.currentUser.settingsRevision) { _, _ in
            guard !privacyIsDirty else { return }
            privacyDraft = appState.socialDashboard?.currentUser.privacy
        }
        .onReceive(NotificationCenter.default.publisher(for: .gymAppSocialChanged)) { note in
            guard note.object as? String == auth.session?.cloud?.userID else { return }
            Task { await refreshAll(force: true) }
        }
        .alert(item: $confirmation, content: confirmationAlert)
        .sheet(isPresented: Binding(
            get: { readOnlyLiveRoomID != nil },
            set: { if !$0 { readOnlyLiveRoomID = nil } }
        )) {
            if let roomID = readOnlyLiveRoomID {
                FinishedLiveWorkoutView(coordinator: liveWorkoutCoordinator, roomID: roomID)
                    .gymSheetPresentation()
            }
        }
        .sheet(isPresented: $showsAddFriend) {
            addFriendSheet
        }
    }

    private var isCloudAccount: Bool {
        auth.session?.cloud != nil
    }

    /// Minimum glyph box for icon-only bordered buttons; with the bordered style's own padding
    /// the control reaches the 44pt touch target.
    private static let iconButtonGlyphSide: CGFloat = 30

    private var hasLiveActivity: Bool {
        let invitations = liveWorkoutCoordinator.inbox?.invitations ?? []
        let rooms = liveWorkoutCoordinator.inbox?.rooms ?? []
        return !invitations.isEmpty || !rooms.isEmpty ||
            liveWorkoutCoordinator.lastError != nil || liveWorkoutCoordinator.lastStatus != nil
    }

    private var hasWorkoutInvites: Bool {
        guard let inbox = appState.socialWorkoutInbox else { return false }
        return !inbox.incoming.isEmpty || !inbox.outgoing.isEmpty || inbox.nextCursor != nil
    }

    private func hasFriendRequests(_ dashboard: SocialDashboard) -> Bool {
        !dashboard.incoming.isEmpty || !dashboard.outgoing.isEmpty
    }

    private func actionErrorPanel(_ message: String) -> some View {
        GymPanel {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle")
                    .foregroundStyle(GymTheme.error)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(t("Couldn't do that", "Не вдалося", "Не получилось"))
                        .font(.subheadline.weight(.semibold))
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(GymTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func refreshErrorPanel(_ failure: (message: String, keptSavedList: Bool)) -> some View {
        GymPanel {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.arrow.triangle.2.circlepath")
                    .foregroundStyle(GymTheme.error)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(t("Friends were not refreshed", "Друзів не оновлено", "Друзья не обновлены"))
                        .font(.subheadline.weight(.semibold))
                    Text(
                        appState.socialDashboard == nil || !failure.keptSavedList
                            ? failure.message
                            : t(
                                "Showing the last saved list. Try again when convenient.",
                                "Показуємо останній збережений список. Спробуйте ще раз, коли буде зручно.",
                                "Показываем последний сохранённый список. Повторите, когда будет удобно."
                            )
                    )
                    .font(.caption)
                    .foregroundStyle(GymTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Button(t("Retry", "Повторити", "Повторить")) {
                    Task { await refreshAll(force: true) }
                }
                .buttonStyle(.bordered)
                .disabled(isLoading)
            }
        }
    }

    private var addFriendSheet: some View {
        NavigationStack {
            GymBackground {
                VStack(alignment: .leading, spacing: 16) {
                    GymScreenHeader(
                        eyebrow: t("Friends", "Друзі", "Друзья"),
                        title: t("Add a friend", "Додати друга", "Добавить друга"),
                        supporting: t(
                            "Enter the private code shared with you.",
                            "Введіть приватний код, яким із вами поділилися.",
                            "Введите приватный код, которым с вами поделились."
                        )
                    )
                    TextField(t("Friend code", "Код друга", "Код друга"), text: $friendCode)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.body.monospaced())
                        .textFieldStyle(.roundedBorder)
                    Button {
                        Task {
                            await sendFriendRequest()
                            if errorMessage == nil { showsAddFriend = false }
                        }
                    } label: {
                        Label(t("Send request", "Надіслати запит", "Отправить запрос"), systemImage: "person.badge.plus")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(GymPrimaryButtonStyle())
                    .disabled(activeActionID != nil || !validEnteredFriendCode)
                    Spacer()
                }
                .padding(GymTheme.screenHorizontalInset)
            }
            .navigationTitle(t("Friend code", "Код друга", "Код друга"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(t("Close", "Закрити", "Закрыть")) { showsAddFriend = false }
                }
            }
        }
        .gymSheetPresentation()
    }

    private var localAccountState: some View {
        GymPanel(highlighted: true) {
            // Empty-state layout shared with Android: glyph, title, one line, one action.
            VStack(alignment: .center, spacing: 10) {
                Image(systemName: "person.2.slash")
                    .font(.title.weight(.semibold))
                    .foregroundStyle(GymTheme.primary)
                    .accessibilityHidden(true)
                Text(
                    t("Friends need a cloud account", "Для друзів потрібен хмарний акаунт", "Для друзей нужен облачный аккаунт")
                )
                .font(.headline)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                Text(
                    t(
                        "Open account settings to switch to a cloud account. Offline workouts stay on this iPhone.",
                        "Відкрийте налаштування акаунта, щоб перейти до хмарного акаунта. Офлайн-тренування залишаться на цьому iPhone.",
                        "Откройте настройки аккаунта, чтобы перейти в облачный аккаунт. Офлайн-тренировки останутся на этом iPhone."
                    )
                )
                .font(.subheadline)
                .foregroundStyle(GymTheme.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                Button(action: onOpenAccountSettings) {
                    Label(
                        t(
                            "Open account settings",
                            "Відкрити налаштування акаунта",
                            "Открыть настройки аккаунта"
                        ),
                        systemImage: "person.crop.circle.badge.plus"
                    )
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(GymPrimaryButtonStyle())
            }
        }
    }

    private func connectionCard(_ dashboard: SocialDashboard) -> some View {
        let canonicalCode = appState.socialFriendCode ?? dashboard.currentUser.friendCode
        let displayCode = SocialFriendCode.display(canonicalCode)
        return GymPanel {
            VStack(alignment: .leading, spacing: 10) {
                GymSectionTitle(
                    eyebrow: t("Add friends", "Додати друзів", "Добавить друзей"),
                    title: t("Connect by friend code", "З’єднатися за кодом друга", "Связаться по коду друга")
                )
                HStack(spacing: 10) {
                    Text(displayCode)
                        .font(.caption.monospaced().weight(.semibold))
                        .textSelection(.enabled)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Button {
                        UIPasteboard.general.string = displayCode
                        showStatus(t("Friend code copied.", "Код друга скопійовано.", "Код друга скопирован."))
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .frame(minWidth: Self.iconButtonGlyphSide, minHeight: Self.iconButtonGlyphSide)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityLabel(t("Copy friend code", "Копіювати код друга", "Копировать код друга"))
                    ShareLink(
                        item: displayCode,
                        subject: Text(t("GymApp friend code", "Код друга GymApp", "Код друга GymApp")),
                        message: Text(t(
                            "Add me in GymApp with this friend code.",
                            "Додайте мене в GymApp за цим кодом друга.",
                            "Добавьте меня в GymApp по этому коду друга."
                        ))
                    ) {
                        Image(systemName: "square.and.arrow.up")
                            .frame(minWidth: Self.iconButtonGlyphSide, minHeight: Self.iconButtonGlyphSide)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityLabel(t("Share friend code", "Поділитися кодом друга", "Поделиться кодом друга"))
                }
                .padding(10)
                .background(GymTheme.surfaceVariant, in: RoundedRectangle(cornerRadius: 12))

                Button {
                    showsAddFriend = true
                } label: {
                    Label(t("Add a friend", "Додати друга", "Добавить друга"), systemImage: "person.badge.plus")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(GymSecondaryButtonStyle())
            }
        }
    }

    private func requestsCard(_ dashboard: SocialDashboard) -> some View {
        return GymPanel {
            VStack(alignment: .leading, spacing: 12) {
                GymSectionTitle(
                    title: t("Friend requests", "Запити в друзі", "Запросы в друзья"),
                    supporting: t(
                        "Accepting shares only the categories enabled in Privacy below.",
                        "Після прийняття друг побачить лише категорії, увімкнені в налаштуваннях приватності нижче.",
                        "После принятия друг увидит только категории, включённые в настройках приватности ниже."
                    )
                )
                if dashboard.incoming.isEmpty, dashboard.outgoing.isEmpty {
                    empty(t("No pending friend requests.", "Немає запитів у друзі.", "Нет запросов в друзья."))
                }
                ForEach(dashboard.incoming) { request in
                    requestRow(request, incoming: true)
                }
                ForEach(dashboard.outgoing) { request in
                    requestRow(request, incoming: false)
                }
            }
        }
    }

    private func requestRow(_ request: SocialFriendRequest, incoming: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(request.displayName).font(.headline)
                    Text(incoming
                         ? t("Wants to be your friend", "Хоче додатися в друзі", "Хочет добавиться в друзья")
                         : t("Waiting for a response", "Очікує відповіді", "Ожидает ответа"))
                        .font(.caption)
                        .foregroundStyle(GymTheme.textSecondary)
                }
                Spacer()
                if activeActionID == request.friendshipID { ProgressView() }
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    requestActionButtons(request, incoming: incoming)
                }
                VStack(spacing: 8) {
                    requestActionButtons(request, incoming: incoming)
                }
            }
            .disabled(activeActionID != nil)
        }
        .padding(.vertical, 4)
        .id(NativePushProfileFocus.friendRequest(request.friendshipID))
        .accessibilityFocused(
            $focusedNativePushTarget,
            equals: .friendRequest(request.friendshipID)
        )
    }

    @ViewBuilder
    private func requestActionButtons(
        _ request: SocialFriendRequest,
        incoming: Bool
    ) -> some View {
        if incoming {
            Button {
                Task { await respond(request, accept: true) }
            } label: {
                Text(t("Accept", "Прийняти", "Принять"))
                    .frame(maxWidth: .infinity)
            }
            .gymProminentButtonStyle()

            Button(role: .destructive) {
                Task { await respond(request, accept: false) }
            } label: {
                Text(t("Decline", "Відхилити", "Отклонить"))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)

            Button(role: .destructive) {
                confirmation = .blockRequest(request)
            } label: {
                Text(t("Block", "Заблокувати", "Заблокировать"))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        } else {
            Button(role: .destructive) {
                Task { await cancel(request) }
            } label: {
                Text(t("Cancel request", "Скасувати запит", "Отменить запрос"))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
    }

    private var workoutInvitesCard: some View {
        GymPanel {
            VStack(alignment: .leading, spacing: 12) {
                GymSectionTitle(
                    title: t("Workout invitations", "Запрошення на тренування", "Приглашения на тренировку"),
                    supporting: t(
                        "Accepting creates an independent local copy. Later edits are never synchronized between friends.",
                        "Після прийняття створюється незалежна локальна копія. Подальші зміни між друзями не синхронізуються.",
                        "После принятия создаётся независимая локальная копия. Дальнейшие изменения между друзьями не синхронизируются."
                    )
                )
                if let inbox = appState.socialWorkoutInbox {
                    let incoming = inbox.incoming
                    let outgoing = inbox.outgoing.filter { $0.status == .pending }
                    if incoming.isEmpty, outgoing.isEmpty {
                        empty(t("No workout invitations.", "Немає запрошень на тренування.", "Нет приглашений на тренировку."))
                    }
                    ForEach(incoming) { invite in
                        workoutInviteRow(invite, incoming: true)
                    }
                    ForEach(outgoing) { invite in
                        workoutInviteRow(invite, incoming: false)
                    }
                    if inbox.nextCursor != nil {
                        Button {
                            Task { await loadMoreWorkoutInvites() }
                        } label: {
                            Text(t(
                                "Load more invitations",
                                "Завантажити більше запрошень",
                                "Загрузить больше приглашений"
                            ))
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .disabled(activeActionID != nil)
                    }
                } else if isLoading {
                    ProgressView()
                } else {
                    empty(t("Workout inbox is unavailable.", "Вхідні тренування недоступні.", "Входящие тренировки недоступны."))
                }
            }
        }
    }

    private var liveWorkoutCard: some View {
        GymPanel(highlighted: liveWorkoutCoordinator.pendingInvitationCount > 0) {
            VStack(alignment: .leading, spacing: 12) {
                GymSectionTitle(
                    title: t("Live workouts", "Спільні тренування", "Совместные тренировки"),
                    supporting: t(
                        "The plan is frozen for two people. Accepting starts it for both immediately; each person edits only their own sets.",
                        "План зафіксований для двох. Прийняття одразу запускає його для обох; кожен редагує лише свої підходи.",
                        "План зафиксирован для двоих. Принятие сразу запускает его для обоих; каждый редактирует только свои подходы."
                    )
                )

                if let message = liveWorkoutCoordinator.lastError {
                    GymStatusBanner(message: message, isError: true)
                } else if let message = liveWorkoutCoordinator.lastStatus {
                    GymStatusBanner(message: message, isError: false)
                }

                let invitations = liveWorkoutCoordinator.inbox?.invitations ?? []
                let rooms = liveWorkoutCoordinator.inbox?.rooms ?? []
                if invitations.isEmpty, rooms.isEmpty {
                    empty(t("No live workout invitations.", "Немає запрошень на спільні тренування.", "Нет приглашений на совместные тренировки."))
                }

                ForEach(invitations) { invitation in
                    VStack(alignment: .leading, spacing: 8) {
                        liveWorkoutSummary(
                            name: invitation.owner.displayName,
                            summary: invitation.summary,
                            state: t("Invites you to train live", "Запрошує тренуватися наживо", "Приглашает тренироваться вживую")
                        )
                        HStack(spacing: 8) {
                            Button(t("Start together", "Почати разом", "Начать вместе")) {
                                Task { await respondToLiveInvitation(invitation, accept: true) }
                            }
                            .gymProminentButtonStyle()
                            .disabled(
                                !canAcceptWorkoutInvites
                                    || appState.pendingSharedWorkout != nil
                                    || liveWorkoutCoordinator.isRestoring(roomID: invitation.roomID)
                            )

                            Button(t("Decline", "Відхилити", "Отклонить"), role: .destructive) {
                                Task { await respondToLiveInvitation(invitation, accept: false) }
                            }
                            .buttonStyle(.bordered)
                        }
                        .disabled(activeActionID != nil)
                        if !canAcceptWorkoutInvites || appState.pendingSharedWorkout != nil {
                            Text(
                                t(
                                    "Finish or close the current workout draft before joining.",
                                    "Завершіть або закрийте поточну чернетку тренування перед приєднанням.",
                                    "Завершите или закройте текущий черновик тренировки перед присоединением."
                                )
                            )
                            .font(.caption)
                            .foregroundStyle(GymTheme.textSecondary)
                        }
                    }
                    .padding(.vertical, 4)
                    .id(NativePushProfileFocus.liveRoom(invitation.roomID))
                    .accessibilityFocused(
                        $focusedNativePushTarget,
                        equals: .liveRoom(invitation.roomID)
                    )
                }

                ForEach(rooms) { room in
                    VStack(alignment: .leading, spacing: 8) {
                        liveWorkoutSummary(
                            name: room.peer.displayName,
                            summary: room.summary,
                            state: liveRoomState(room)
                        )
                        HStack(spacing: 8) {
                            if room.status == .ready || room.status == .active {
                                Button(
                                    room.status == .active
                                        ? t("Open workout", "Відкрити тренування", "Открыть тренировку")
                                        : t("Restore workout", "Відновити тренування", "Восстановить тренировку")
                                ) {
                                    Task { await openLiveRoom(room) }
                                }
                                .gymProminentButtonStyle()
                            }

                            if room.role == .owner {
                                Button(t("Cancel room", "Скасувати кімнату", "Отменить комнату"), role: .destructive) {
                                    Task { await closeLiveRoom(room, leave: false) }
                                }
                                .buttonStyle(.bordered)
                            } else {
                                Button(t("Leave room", "Вийти з кімнати", "Выйти из комнаты"), role: .destructive) {
                                    Task { await closeLiveRoom(room, leave: true) }
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                        .disabled(activeActionID != nil)
                    }
                    .padding(.vertical, 4)
                    .id(NativePushProfileFocus.liveRoom(room.roomID))
                    .accessibilityFocused(
                        $focusedNativePushTarget,
                        equals: .liveRoom(room.roomID)
                    )
                }

                HStack(spacing: 8) {
                    Label(
                        liveWorkoutCoordinator.realtimeConnected
                            ? t("Live updates connected", "Живі оновлення підключено", "Живые обновления подключены")
                            : t("Live updates with polling fallback", "Живі оновлення з резервним опитуванням", "Живые обновления с резервным опросом"),
                        systemImage: liveWorkoutCoordinator.realtimeConnected ? "bolt.horizontal.circle.fill" : "arrow.clockwise.circle"
                    )
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(GymTheme.textSecondary)
                    Spacer()
                    Button {
                        Task { await liveWorkoutCoordinator.refreshAll(showErrors: true) }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .buttonStyle(.bordered)
                    .disabled(liveWorkoutRefreshState.isRefreshing)
                    .accessibilityLabel(t("Refresh live workouts", "Оновити спільні тренування", "Обновить совместные тренировки"))
                }
            }
        }
        .id(NativePushProfileFocus.liveWorkouts)
        .accessibilityFocused($focusedNativePushTarget, equals: .liveWorkouts)
    }

    private func liveWorkoutSummary(
        name: String,
        summary: LiveWorkoutSummary,
        state: String
    ) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "wave.3.right.circle.fill")
                .foregroundStyle(GymTheme.primary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.headline)
                Text(state).font(.caption.bold()).foregroundStyle(GymTheme.primary)
                Text(
                    "\(socialExerciseCountText(summary.exerciseCount, languageCode: languageCode)) · \(socialSetCountText(summary.setCount, languageCode: languageCode))"
                )
                .font(.caption)
                .foregroundStyle(GymTheme.textSecondary)
                Text(summary.exerciseNames.prefix(3).map(localizedExerciseName).joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(GymTheme.textSecondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 4)
            if activeActionID?.contains(name) == true { ProgressView() }
        }
    }

    private func liveRoomState(_ room: LiveWorkoutOpenRoom) -> String {
        switch room.status {
        case .waiting:
            return t("Waiting for acceptance", "Очікуємо прийняття", "Ожидаем принятия")
        case .ready:
            return t(
                "Confirmed · restoring start",
                "Підтверджено · відновлюємо старт",
                "Подтверждено · восстанавливаем старт"
            )
        case .active:
            return t("Workout is live", "Тренування наживо", "Тренировка вживую")
        default:
            return t("Room closed", "Кімнату закрито", "Комната закрыта")
        }
    }

    private func workoutInviteRow(_ invite: SocialWorkoutInvite, incoming: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(invite.displayName).font(.headline)
                    Text(
                        "\(socialExerciseCountText(invite.summary.exerciseCount, languageCode: languageCode)) · \(socialSetCountText(invite.summary.setCount, languageCode: languageCode))"
                    )
                    .font(.caption)
                    .foregroundStyle(GymTheme.textSecondary)
                }
                Spacer()
                if activeActionID == invite.inviteID { ProgressView() }
            }
            Text(invite.summary.exerciseNames.prefix(3).map(localizedExerciseName).joined(separator: " · "))
                .font(.caption)
                .foregroundStyle(GymTheme.textSecondary)
                .lineLimit(2)
            if incoming, invite.status == .accepted {
                Text(
                    t(
                        "Accepted · recovery copy available",
                        "Прийнято · доступна копія для відновлення",
                        "Принято · доступна копия для восстановления"
                    )
                )
                .font(.caption.bold())
                .foregroundStyle(GymTheme.primary)
            }
            HStack(spacing: 8) {
                if incoming, invite.status == .pending {
                    Button(t("Accept workout", "Прийняти тренування", "Принять тренировку")) {
                        prepareWorkoutInvite(invite, action: .accept)
                    }
                    .gymProminentButtonStyle()
                    Button(t("Decline", "Відхилити", "Отклонить"), role: .destructive) {
                        Task { await respondWorkoutInvite(invite, accept: false) }
                    }
                    .buttonStyle(.bordered)
                } else if incoming, invite.status == .accepted {
                    Button(t("Open local copy", "Відкрити локальну копію", "Открыть локальную копию")) {
                        prepareWorkoutInvite(invite, action: .recover)
                    }
                    .gymProminentButtonStyle()
                } else {
                    Button(t("Cancel invite", "Скасувати запрошення", "Отменить приглашение"), role: .destructive) {
                        Task { await cancelWorkoutInvite(invite) }
                    }
                    .buttonStyle(.bordered)
                }
            }
            .disabled(activeActionID != nil)
        }
        .padding(.vertical, 4)
        .id(NativePushProfileFocus.workoutInvite(invite.inviteID))
        .accessibilityFocused(
            $focusedNativePushTarget,
            equals: .workoutInvite(invite.inviteID)
        )
    }

    private func friendsRankingCard(_ dashboard: SocialDashboard) -> some View {
        let ranked = rankedProfiles(dashboard)
        let unranked = dashboard.friends.filter { !$0.statsAvailable }
        return GymPanel(highlighted: true) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(t("Your training circle", "Тренувальне коло", "Тренировочный круг"))
                            .font(GymTheme.TypeScale.sectionTitle)
                        Text(
                            dashboard.friends.isEmpty
                                ? t(
                                    "Add your first confirmed friend.",
                                    "Додайте першого підтвердженого друга.",
                                    "Добавьте первого подтверждённого друга."
                                )
                                : gymPlural(
                                    dashboard.friends.count,
                                    en: ("\(dashboard.friends.count) confirmed friend", "\(dashboard.friends.count) confirmed friends"),
                                    uk: (
                                        "\(dashboard.friends.count) підтверджений друг",
                                        "\(dashboard.friends.count) підтверджені друзі",
                                        "\(dashboard.friends.count) підтверджених друзів"
                                    ),
                                    ru: (
                                        "\(dashboard.friends.count) подтверждённый друг",
                                        "\(dashboard.friends.count) подтверждённых друга",
                                        "\(dashboard.friends.count) подтверждённых друзей"
                                    )
                                )
                        )
                        .font(.caption)
                        .foregroundStyle(GymTheme.textSecondary)
                    }
                    Spacer(minLength: 4)
                    Button {
                        Task { await refreshAll(force: true) }
                    } label: {
                        Group {
                            if isLoading {
                                ProgressView()
                                    .controlSize(.small)
                            } else {
                                Image(systemName: "arrow.clockwise")
                            }
                        }
                        .frame(minWidth: Self.iconButtonGlyphSide, minHeight: Self.iconButtonGlyphSide)
                    }
                    .buttonStyle(.bordered)
                    .disabled(isLoading)
                    .accessibilityLabel(t("Refresh friends", "Оновити друзів", "Обновить друзей"))
                }

                if dashboard.currentUser.statsAvailable {
                    HStack(spacing: 8) {
                        compactSocialMetric(
                            "XP",
                            dashboard.currentUser.xp.map { $0.formatted(.number.locale(gymAppLocale())) } ?? "—"
                        )
                        compactSocialMetric(
                            t("Level", "Рівень", "Уровень"),
                            dashboard.currentUser.level.map { String($0) } ?? "—"
                        )
                        compactSocialMetric(
                            t("Workouts", "Тренування", "Тренировки"),
                            dashboard.currentUser.workouts.map { String($0) } ?? "—"
                        )
                    }
                }
                if dashboard.friends.isEmpty {
                    // Empty circle: one glyph and one centred line; the add action is the next card.
                    VStack(spacing: 8) {
                        Image(systemName: "person.2.fill")
                            .font(.title2)
                            .foregroundStyle(GymTheme.textSecondary)
                            .accessibilityHidden(true)
                        Text(t("Add a friend to start comparing progress.", "Додайте друга, щоб порівнювати прогрес.", "Добавьте друга, чтобы сравнивать прогресс."))
                            .font(.subheadline)
                            .foregroundStyle(GymTheme.textSecondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }
                ForEach(Array(ranked.enumerated()), id: \.element.id) { index, item in
                    rankedRow(item, place: index + 1)
                }
                ForEach(unranked) { friend in
                    NavigationLink {
                        FriendDetailView(
                            friend: friend,
                            appState: appState,
                            liveWorkoutCoordinator: liveWorkoutCoordinator,
                            onCreateLiveWorkout: onCreateLiveWorkout
                        )
                        .gymTopBannerInset()
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "lock.shield")
                            .foregroundStyle(GymTheme.textSecondary)
                            .frame(minWidth: rankBadgeSize, minHeight: rankBadgeSize)
                            .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(friend.displayName).font(.headline)
                                Text(friend.progressShared
                                     ? t("Synced progress unavailable", "Синхронізований прогрес недоступний", "Синхронизированный прогресс недоступен")
                                     : t("Progress is private", "Прогрес приватний", "Прогресс скрыт"))
                                    .font(.caption)
                                    .foregroundStyle(GymTheme.textSecondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(GymTheme.textSecondary)
                            .accessibilityHidden(true)
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .id(NativePushProfileFocus.friendRequest(friend.friendshipID))
                    .accessibilityFocused(
                        $focusedNativePushTarget,
                        equals: .friendRequest(friend.friendshipID)
                    )
                }
            }
        }
    }

    private func compactSocialMetric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(GymTheme.textPrimary)
            Text(title)
                .font(.caption)
                .foregroundStyle(GymTheme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GymTheme.surfaceVariant, in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }

    private func rankedRow(_ item: RankedSocialProfile, place: Int) -> some View {
        Group {
            if let friend = item.friend {
                NavigationLink {
                    FriendDetailView(
                        friend: friend,
                        appState: appState,
                        liveWorkoutCoordinator: liveWorkoutCoordinator,
                        onCreateLiveWorkout: onCreateLiveWorkout
                    )
                    .gymTopBannerInset()
                } label: {
                    rankingRowContent(item, place: place)
                }
                .buttonStyle(.plain)
                .id(NativePushProfileFocus.friendRequest(friend.friendshipID))
                .accessibilityFocused(
                    $focusedNativePushTarget,
                    equals: .friendRequest(friend.friendshipID)
                )
            } else {
                rankingRowContent(item, place: place)
            }
        }
    }

    private func rankingRowContent(_ item: RankedSocialProfile, place: Int) -> some View {
        HStack(spacing: 10) {
            Text("\(place)")
                .font(.headline.monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, place >= 10 ? 6 : 0)
                .frame(minWidth: rankBadgeSize, minHeight: rankBadgeSize)
                .background(place <= 3 ? GymTheme.primary.opacity(0.16) : GymTheme.surfaceVariant)
                .clipShape(Capsule())
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(item.displayName).font(.headline)
                    if item.isCurrentUser {
                        Text(t("You", "Ви", "Вы"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(GymTheme.primary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(GymTheme.primary.opacity(0.14), in: Capsule())
                    }
                }
                Text("\(t("Level", "Рівень", "Уровень")) \(item.level) · \(socialWorkoutCountText(item.workouts, languageCode: languageCode))")
                    .font(.caption)
                    .foregroundStyle(GymTheme.textSecondary)
            }
            Spacer(minLength: 4)
            // Grouped digits and a no-break space before the unit: "4 314 XP" never splits.
            Text("\(item.xp.formatted(.number.locale(gymAppLocale())))\u{00A0}XP")
                .font(.subheadline.bold().monospacedDigit())
                .lineLimit(1)
                .layoutPriority(1)
            if item.friend != nil {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(GymTheme.textSecondary)
                    .accessibilityHidden(true)
            }
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    private func privacyCard(_ dashboard: SocialDashboard) -> some View {
        let draft = privacyDraft ?? dashboard.currentUser.privacy
        return GymPanel {
            DisclosureGroup(isExpanded: $privacyExpanded) {
                VStack(alignment: .leading, spacing: 10) {
                    privacyToggle(
                        t("Allow new friend requests", "Дозволити нові запити в друзі", "Разрешить новые запросы в друзья"),
                        value: draft.allowRequests,
                        keyPath: \.allowRequests
                    )
                    privacyToggle(
                        t("Share XP, level and workout count", "Показувати XP, рівень і кількість тренувань", "Показывать XP, уровень и число тренировок"),
                        value: draft.shareProgress,
                        keyPath: \.shareProgress
                    )
                    privacyToggle(
                        t("Share five recent workout summaries", "Показувати п’ять останніх тренувань", "Показывать пять последних тренировок"),
                        value: draft.shareRecentWorkouts,
                        keyPath: \.shareRecentWorkouts
                    )
                    privacyToggle(
                        t("Share exercise records", "Показувати рекорди у вправах", "Показывать рекорды в упражнениях"),
                        value: draft.shareRecords,
                        keyPath: \.shareRecords
                    )
                    Toggle(
                        t(
                            "Share exercises, weights, and reps",
                            "Показувати вправи, вагу й повтори",
                            "Показывать упражнения, вес и повторения"
                        ),
                        isOn: Binding(
                            get: {
                                workoutDetailPrivacyDraft ??
                                    appState.socialWorkoutDetailPrivacy?.shareWorkoutDetails ?? false
                            },
                            set: { value in
                                workoutDetailPrivacyDraft = value
                                workoutDetailPrivacyIsDirty = true
                            }
                        )
                    )
                    .disabled(appState.socialWorkoutDetailPrivacy == nil)
                    Text(t(
                        "Off by default. Friends can open exact sets only when this is enabled.",
                        "Вимкнено за замовчуванням. Друзі зможуть відкрити точні підходи лише після ввімкнення.",
                        "По умолчанию выключено. Друзья смогут открыть точные подходы только после включения."
                    ))
                    .font(.caption)
                    .foregroundStyle(GymTheme.textSecondary)
                    Button {
                        Task { await savePrivacy() }
                    } label: {
                        Label(t("Save privacy", "Зберегти приватність", "Сохранить приватность"), systemImage: "lock.shield")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(GymSecondaryButtonStyle())
                    .disabled((!privacyIsDirty && !workoutDetailPrivacyIsDirty) || activeActionID != nil)
                }
                .padding(.top, 12)
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(t("Privacy", "Приватність", "Конфиденциальность"))
                        .font(.headline)
                    Text(t(
                        "Choose what confirmed friends can see.",
                        "Оберіть, що бачать підтверджені друзі.",
                        "Выберите, что видят подтверждённые друзья."
                    ))
                    .font(.caption)
                    .foregroundStyle(GymTheme.textSecondary)
                }
            }
        }
    }

    private func privacyToggle(
        _ title: String,
        value: Bool,
        keyPath: WritableKeyPath<SocialPrivacy, Bool>
    ) -> some View {
        Toggle(title, isOn: Binding(
            get: { (privacyDraft ?? appState.socialDashboard?.currentUser.privacy)?[keyPath: keyPath] ?? value },
            set: { newValue in
                guard var next = privacyDraft ?? appState.socialDashboard?.currentUser.privacy else { return }
                next[keyPath: keyPath] = newValue
                privacyDraft = next
                privacyIsDirty = true
            }
        ))
    }

    private func blockedCard(_ dashboard: SocialDashboard) -> some View {
        Group {
            if !dashboard.blocked.isEmpty {
                GymPanel {
                    VStack(alignment: .leading, spacing: 10) {
                        GymSectionTitle(
                            title: t("Blocked people", "Заблоковані користувачі", "Заблокированные пользователи"),
                            supporting: t(
                                "Blocked people cannot send friend or workout requests.",
                                "Заблоковані користувачі не можуть надсилати запити в друзі чи тренування.",
                                "Заблокированные пользователи не могут отправлять запросы в друзья или тренировки."
                            )
                        )
                        ForEach(dashboard.blocked) { profile in
                            HStack {
                                Text(profile.displayName).font(.headline)
                                Spacer()
                                Button(t("Unblock", "Розблокувати", "Разблокировать")) {
                                    Task { await unblock(profile) }
                                }
                                .buttonStyle(.bordered)
                                .disabled(activeActionID != nil)
                            }
                        }
                    }
                }
            }
        }
    }

    private var unavailableCard: some View {
        GymPanel {
            VStack(alignment: .leading, spacing: 10) {
                Text(t("Friends are unavailable", "Друзі недоступні", "Друзья недоступны"))
                    .font(.headline)
                Text(t("Try refreshing. Your workout history was not changed.", "Спробуйте оновити. Історію тренувань не змінено.", "Попробуйте обновить. История тренировок не изменена."))
                    .font(.subheadline)
                    .foregroundStyle(GymTheme.textSecondary)
                Button(t("Try again", "Спробувати ще", "Повторить")) {
                    Task { await refreshAll(force: true) }
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private var validEnteredFriendCode: Bool {
        SocialFriendCode.normalize(friendCode) != nil
    }

    private func rankedProfiles(_ dashboard: SocialDashboard) -> [RankedSocialProfile] {
        var profiles: [RankedSocialProfile] = []
        let current = dashboard.currentUser
        if current.statsAvailable,
           let xp = current.xp,
           let level = current.level,
           let workouts = current.workouts {
            profiles.append(RankedSocialProfile(
                id: current.profileID,
                displayName: current.displayName,
                xp: xp,
                level: level,
                workouts: workouts,
                isCurrentUser: true,
                friend: nil
            ))
        }
        profiles.append(contentsOf: dashboard.friends.compactMap { friend in
            guard friend.statsAvailable,
                  let xp = friend.xp,
                  let level = friend.level,
                  let workouts = friend.workouts else { return nil }
            return RankedSocialProfile(
                id: friend.profileID,
                displayName: friend.displayName,
                xp: xp,
                level: level,
                workouts: workouts,
                isCurrentUser: false,
                friend: friend
            )
        })
        return profiles.sorted {
            if $0.xp != $1.xp { return $0.xp > $1.xp }
            if $0.workouts != $1.workouts { return $0.workouts > $1.workouts }
            let nameOrder = $0.displayName.localizedCaseInsensitiveCompare($1.displayName)
            if nameOrder != .orderedSame { return nameOrder == .orderedAscending }
            return $0.id < $1.id
        }
    }

    private func refreshAll(force: Bool = false) async {
        guard isCloudAccount, refreshCoalescer.begin(force: force) else { return }
        isLoading = true
        defer {
            refreshCoalescer.reset()
            isLoading = false
        }
        repeat {
            await refreshAllOnce()
        } while refreshCoalescer.finish() && isCloudAccount && !Task.isCancelled
    }

    private func refreshAllOnce() async {
        errorMessage = nil
        refreshFailure = nil
        do {
            let dashboard = try await appState.refreshSocialDashboard()
            if !privacyIsDirty { privacyDraft = dashboard.currentUser.privacy }
        } catch {
            refreshFailure = (socialError(
                error,
                t("Could not refresh Friends. Try again.", "Не вдалося оновити друзів. Спробуйте ще раз.", "Не удалось обновить друзей. Попробуйте ещё раз.")
            ), true)
        }
        do {
            _ = try await appState.refreshSocialWorkoutInbox()
        } catch {
            if appState.socialWorkoutInbox == nil {
                refreshFailure = (socialError(
                    error,
                    t("Could not load workout invitations.", "Не вдалося завантажити запрошення на тренування.", "Не удалось загрузить приглашения на тренировку.")
                ), refreshFailure?.keptSavedList ?? false)
            }
        }
        do {
            let detailPrivacy = try await appState.refreshSocialWorkoutDetailPrivacy()
            if !workoutDetailPrivacyIsDirty {
                workoutDetailPrivacyDraft = detailPrivacy.shareWorkoutDetails
            }
        } catch {
            workoutDetailPrivacyDraft = nil
        }
        await liveWorkoutCoordinator.refreshAll(showErrors: false)
    }

    private func respondToLiveInvitation(
        _ invitation: LiveWorkoutInvitation,
        accept: Bool
    ) async {
        guard activeActionID == nil else { return }
        if accept, (!canAcceptWorkoutInvites || appState.pendingSharedWorkout != nil) {
            errorMessage = t(
                "Finish or close the current workout draft before joining this live room.",
                "Завершіть або закрийте поточну чернетку тренування перед приєднанням до кімнати спільного тренування.",
                "Завершите или закройте текущий черновик тренировки перед присоединением к комнате совместной тренировки."
            )
            return
        }
        activeActionID = "live-\(invitation.roomID)"
        errorMessage = nil
        defer { activeActionID = nil }
        do {
            let outcome = try await liveWorkoutCoordinator.respond(
                to: invitation,
                accept: accept
            )
            switch outcome {
            case .active:
                showStatus(t(
                    "Live workout started.",
                    "Спільне тренування почалося.",
                    "Совместная тренировка началась."
                ))
                onOpenLiveWorkout()
            case .confirmedRestoring:
                showStatus(t(
                    "Acceptance confirmed. Restoring the started workout…",
                    "Прийняття підтверджено. Відновлюємо розпочате тренування…",
                    "Принятие подтверждено. Восстанавливаем начатую тренировку…"
                ))
            case .declined:
                showStatus(t(
                    "Live invitation declined.",
                    "Запрошення на спільне тренування відхилено.",
                    "Приглашение на совместную тренировку отклонено."
                ))
            }
        } catch {
            errorMessage = gymErrorMessage(error, languageCode: languageCode)
        }
    }

    private func openLiveRoom(_ room: LiveWorkoutOpenRoom) async {
        guard activeActionID == nil else { return }
        activeActionID = "live-\(room.roomID)"
        errorMessage = nil
        defer { activeActionID = nil }
        do {
            try await liveWorkoutCoordinator.openRoom(room.roomID)
            if liveWorkoutCoordinator.snapshot?.allowsFinishedViewing == true {
                readOnlyLiveRoomID = room.roomID
                return
            }
            guard liveWorkoutCoordinator.isAttachedToCurrentDraft else {
                throw LiveWorkoutSidecarError.invalidState
            }
            onOpenLiveWorkout()
        } catch {
            errorMessage = gymErrorMessage(error, languageCode: languageCode)
        }
    }

    private func closeLiveRoom(_ room: LiveWorkoutOpenRoom, leave: Bool) async {
        guard activeActionID == nil else { return }
        activeActionID = "live-\(room.roomID)"
        errorMessage = nil
        defer { activeActionID = nil }
        do {
            try await liveWorkoutCoordinator.openRoom(room.roomID)
            if leave {
                try await liveWorkoutCoordinator.leaveRoom()
            } else {
                try await liveWorkoutCoordinator.cancelRoom()
            }
        } catch {
            errorMessage = gymErrorMessage(error, languageCode: languageCode)
        }
    }

    private func sendFriendRequest() async {
        guard let code = SocialFriendCode.normalize(friendCode) else { return }
        await perform(id: "send-friend") {
            try await appState.sendFriendRequest(friendCode: code)
            friendCode = ""
            showStatus(confirmedSocialStatus(t(
                "Request submitted if this code can receive requests.",
                "Запит надіслано, якщо цей код може приймати запити.",
                "Запрос отправлен, если этот код может принимать запросы."
            )))
        }
    }

    private func respond(_ request: SocialFriendRequest, accept: Bool) async {
        await perform(id: request.friendshipID) {
            try await appState.respondFriendRequest(request, accept: accept)
            showStatus(confirmedSocialStatus(accept
                ? t("Friend added.", "Друга додано.", "Друг добавлен.")
                : t("Request declined.", "Запит відхилено.", "Запрос отклонён.")))
        }
    }

    private func cancel(_ request: SocialFriendRequest) async {
        await perform(id: request.friendshipID) {
            try await appState.cancelFriendRequest(request)
            showStatus(confirmedSocialStatus(
                t("Request cancelled.", "Запит скасовано.", "Запрос отменён.")
            ))
        }
    }

    private func prepareWorkoutInvite(
        _ invite: SocialWorkoutInvite,
        action: WorkoutInvitePreparation.Action
    ) {
        let decision = socialWorkoutInvitePreparationDecision(
            canAcceptWorkoutInvites: canAcceptWorkoutInvites,
            pendingSharedWorkoutID: appState.pendingSharedWorkout?.id
        )
        guard decision != .blockedByActiveWorkout else {
            errorMessage = t(
                "Finish the active workout before opening this invitation. It remains safely available in Friends.",
                "Завершіть активне тренування, перш ніж відкривати це запрошення. Воно безпечно залишиться в Друзях.",
                "Завершите активную тренировку, прежде чем открывать это приглашение. Оно безопасно останется в Друзьях."
            )
            return
        }
        guard (action == .accept && invite.status == .pending) ||
                (action == .recover && invite.status == .accepted) else {
            errorMessage = t(
                "This invitation changed. Refresh Friends before trying again.",
                "Це запрошення змінилося. Оновіть Друзів і спробуйте ще раз.",
                "Это приглашение изменилось. Обновите Друзей и попробуйте ещё раз."
            )
            return
        }
        let pendingID: UUID?
        if case .confirmPendingReplacement(let id) = decision {
            pendingID = id
        } else {
            pendingID = nil
        }
        confirmation = .workout(WorkoutInvitePreparation(
            invite: invite,
            action: action,
            pendingID: pendingID
        ))
    }

    private func commitWorkoutInvite(_ preparation: WorkoutInvitePreparation) async {
        switch preparation.action {
        case .accept:
            await respondWorkoutInvite(
                preparation.invite,
                accept: true,
                replacingPendingID: preparation.pendingID
            )
        case .recover:
            await perform(id: preparation.invite.inviteID) {
                _ = try await appState.recoverAcceptedWorkoutInvite(
                    preparation.invite,
                    replacingPendingSharedWorkoutID: preparation.pendingID
                )
                showStatus(t(
                    "Accepted workout reopened as a local preview.",
                    "Прийняте тренування знову відкрито в локальному перегляді.",
                    "Принятая тренировка снова открыта в локальном просмотре."
                ))
            }
        }
    }

    private func respondWorkoutInvite(
        _ invite: SocialWorkoutInvite,
        accept: Bool,
        replacingPendingID: UUID? = nil
    ) async {
        await perform(id: invite.inviteID) {
            _ = try await appState.respondWorkoutInvite(
                invite,
                accept: accept,
                replacingPendingSharedWorkoutID: replacingPendingID
            )
            showStatus(confirmedSocialStatus(accept
                ? t("Workout copied to a local preview.", "Тренування скопійовано в локальний перегляд.", "Тренировка скопирована в локальный просмотр.")
                : t("Workout invitation declined.", "Запрошення на тренування відхилено.", "Приглашение на тренировку отклонено.")))
        }
    }

    private func cancelWorkoutInvite(_ invite: SocialWorkoutInvite) async {
        await perform(id: invite.inviteID) {
            try await appState.cancelWorkoutInvite(invite)
            showStatus(confirmedSocialStatus(
                t("Workout invitation cancelled.", "Запрошення на тренування скасовано.", "Приглашение на тренировку отменено.")
            ))
        }
    }

    private func loadMoreWorkoutInvites() async {
        await perform(id: "workout-inbox-more") {
            _ = try await appState.loadMoreSocialWorkoutInbox()
        }
    }

    private func block(_ request: SocialFriendRequest) async {
        await perform(id: request.profileID) {
            try await appState.blockSocialProfile(profileID: request.profileID)
            showStatus(confirmedSocialStatus(t(
                "Request sender blocked.",
                "Відправника запиту заблоковано.",
                "Отправитель запроса заблокирован."
            )))
        }
    }

    private func confirmationAlert(_ confirmation: FriendsConfirmation) -> Alert {
        switch confirmation {
        case .blockRequest(let request):
            return Alert(
                title: Text(t("Block this person?", "Заблокувати користувача?", "Заблокировать пользователя?")),
                message: Text(
                    t(
                        "The friend request is removed, and this person cannot send new friend or workout requests until you unblock them.",
                        "Запит у друзі буде видалено, і користувач не зможе надсилати нові запити в друзі чи тренування, доки його не розблоковано.",
                        "Запрос в друзья будет удалён, и пользователь не сможет отправлять новые запросы в друзья или тренировки, пока не будет разблокирован."
                    )
                ),
                primaryButton: .destructive(Text(t("Block", "Заблокувати", "Заблокировать"))) {
                    Task { await block(request) }
                },
                secondaryButton: .cancel(Text(t("Cancel", "Скасувати", "Отмена")))
            )
        case .workout(let preparation):
            let replacesPending = preparation.pendingID != nil
            let title = replacesPending
                ? t("Replace shared workout?", "Замінити спільне тренування?", "Заменить общую тренировку?")
                : preparation.action == .accept
                    ? t("Accept workout invitation?", "Прийняти запрошення на тренування?", "Принять приглашение на тренировку?")
                    : t("Open accepted workout?", "Відкрити прийняте тренування?", "Открыть принятую тренировку?")
            let message = replacesPending
                ? t(
                    "The plan currently waiting in preview will be replaced. Your workout history is not changed.",
                    "План, який зараз очікує в перегляді, буде замінено. Історія тренувань не зміниться.",
                    "План, который сейчас ждёт в просмотре, будет заменён. История тренировок не изменится."
                )
                : t(
                    "GymApp will open an independent editable local copy. Later changes are not synchronized with your friend.",
                    "GymApp відкриє незалежну редаговану локальну копію. Подальші зміни не синхронізуються з другом.",
                    "GymApp откроет независимую редактируемую локальную копию. Дальнейшие изменения не синхронизируются с другом."
                )
            let actionTitle = replacesPending
                ? t("Replace", "Замінити", "Заменить")
                : t("Open copy", "Відкрити копію", "Открыть копию")
            let primary: Alert.Button = replacesPending
                ? .destructive(Text(actionTitle)) { Task { await commitWorkoutInvite(preparation) } }
                : .default(Text(actionTitle)) { Task { await commitWorkoutInvite(preparation) } }
            return Alert(
                title: Text(title),
                message: Text(message),
                primaryButton: primary,
                secondaryButton: .cancel(
                    Text(replacesPending
                         ? t("Keep current", "Залишити поточне", "Оставить текущее")
                         : t("Cancel", "Скасувати", "Отмена"))
                )
            )
        }
    }

    private func savePrivacy() async {
        guard let privacyDraft else { return }
        await perform(id: "privacy") {
            let desiredWorkoutDetails = workoutDetailPrivacyDraft
            var generalPrivacyWasConfirmed = false
            if privacyIsDirty {
                try await appState.updateSocialPrivacy(privacyDraft)
                generalPrivacyWasConfirmed = true
                privacyIsDirty = false
                self.privacyDraft = privacyDraft
            }
            do {
                if workoutDetailPrivacyIsDirty,
                   let desiredWorkoutDetails {
                    try await appState.updateSocialWorkoutDetailPrivacy(desiredWorkoutDetails)
                    workoutDetailPrivacyIsDirty = false
                    workoutDetailPrivacyDraft = desiredWorkoutDetails
                }
            } catch {
                if generalPrivacyWasConfirmed {
                    showStatus(confirmedSocialStatus(
                        t(
                            "Main privacy settings saved. The exact-workout-details setting was not changed; refresh and retry it.",
                            "Основні налаштування приватності збережено. Налаштування точних деталей тренувань не змінено — оновіть дані й повторіть його.",
                            "Основные настройки приватности сохранены. Настройка точных деталей тренировок не изменена — обновите данные и повторите её."
                        )
                    ))
                    errorMessage = t(
                        "One privacy setting still needs attention.",
                        "Одне налаштування приватності ще потребує уваги.",
                        "Одна настройка приватности ещё требует внимания."
                    )
                    return
                }
                throw error
            }
            showStatus(confirmedSocialStatus(
                t("Privacy updated.", "Приватність оновлено.", "Приватность обновлена.")
            ))
        }
    }

    private func unblock(_ profile: SocialBlockedProfile) async {
        await perform(id: profile.profileID) {
            try await appState.unblockSocialProfile(profileID: profile.profileID)
            showStatus(confirmedSocialStatus(
                t("Person unblocked.", "Користувача розблоковано.", "Пользователь разблокирован.")
            ))
        }
    }

    /// Confirmations go to the app's persistent toast host.
    private func showStatus(_ message: String) {
        appState.show(message: message, isError: false)
    }

    private func confirmedSocialStatus(_ confirmedMessage: String) -> String {
        guard appState.isRestoringConfirmedSocialMutation else { return confirmedMessage }
        return t(
            "Change confirmed. Refreshing Friends without repeating the action…",
            "Зміну підтверджено. Оновлюємо Друзів без повторення дії…",
            "Изменение подтверждено. Обновляем Друзей без повторения действия…"
        )
    }

    private func perform(id: String, action: () async throws -> Void) async {
        guard activeActionID == nil else { return }
        activeActionID = id
        errorMessage = nil
        defer { activeActionID = nil }
        do {
            try await action()
        } catch {
            errorMessage = socialError(
                error,
                t("This action could not be completed safely. Refresh and try again.", "Не вдалося безпечно виконати дію. Оновіть дані й спробуйте ще раз.", "Не удалось безопасно выполнить действие. Обновите данные и попробуйте ещё раз.")
            )
        }
    }

    private func socialError(_ error: Error, _ fallback: String) -> String {
        switch socialErrorKind(for: error, sessionEnded: auth.session?.cloud == nil) {
        case .sessionEnded:
            return t("Your cloud session ended. Sign in again.", "Хмарна сесія завершилася. Увійдіть знову.", "Облачная сессия завершилась. Войдите снова.")
        case .connection:
            return gymLocalized(
                "Cloud request failed. Check your connection and try again.",
                languageCode: languageCode
            )
        case .other:
            return fallback
        }
    }

    private func localizedExerciseName(_ rawName: String) -> String {
        gymExerciseName(rawName, languageCode: languageCode)
    }

    private func empty(_ text: String) -> some View {
        GymInlineState(text, systemImage: "circle.dashed")
    }

    private func t(_ english: String, _ ukrainian: String, _ russian: String) -> String {
        gymText(english, ukrainian, russian, languageCode: languageCode)
    }
}

private struct WorkoutInvitePreparation {
    enum Action: String {
        case accept
        case recover
    }

    let invite: SocialWorkoutInvite
    let action: Action
    let pendingID: UUID?
}

private enum FriendsConfirmation: Identifiable {
    case blockRequest(SocialFriendRequest)
    case workout(WorkoutInvitePreparation)

    var id: String {
        switch self {
        case .blockRequest(let request):
            return "block-\(request.profileID)"
        case .workout(let preparation):
            return "workout-\(preparation.action.rawValue)-\(preparation.invite.inviteID)"
        }
    }
}

private struct RankedSocialProfile: Identifiable {
    let id: String
    let displayName: String
    let xp: Int
    let level: Int
    let workouts: Int
    let isCurrentUser: Bool
    let friend: SocialFriendSummary?
}

@MainActor
private struct FriendDetailView: View {
    private enum ActivitySection: String, CaseIterable, Identifiable {
        case workouts
        case records

        var id: String { rawValue }
    }

    fileprivate enum WorkoutShareMode: String, Identifiable {
        case copy
        case live

        var id: String { rawValue }
    }

    private enum Confirmation: String, Identifiable {
        case remove
        case block

        var id: String { rawValue }
    }

    @Environment(\.dismiss) private var dismiss
    @AppStorage("app-language") private var languageCode = AppLanguage.firstRunDefault.rawValue
    @ObservedObject private var appState: AppState
    @ObservedObject private var liveWorkoutCoordinator: LiveWorkoutCoordinator

    let friend: SocialFriendSummary
    let onCreateLiveWorkout: (SocialFriendSummary) -> Void

    @State private var details: SocialFriendDetails?
    @State private var friendWorkouts: [SocialFriendWorkout] = []
    @State private var friendWorkoutActivityRevision: String?
    @State private var friendWorkoutDetailsAvailable = false
    @State private var selectedFriendWorkout: SocialFriendWorkout?
    @State private var isLoading = false
    @State private var isMutating = false
    @State private var errorMessage: String?
    @State private var confirmation: Confirmation?
    @State private var loadRequestRevision: UInt64 = 0
    @State private var workoutShareMode: WorkoutShareMode?
    @State private var sharingWorkoutID: UUID?
    @State private var actionMessage: String?
    @State private var activitySection: ActivitySection = .workouts
    @State private var safetyExpanded = false

    init(
        friend: SocialFriendSummary,
        appState: AppState,
        liveWorkoutCoordinator: LiveWorkoutCoordinator,
        onCreateLiveWorkout: @escaping (SocialFriendSummary) -> Void
    ) {
        self.friend = friend
        self.appState = appState
        self.liveWorkoutCoordinator = liveWorkoutCoordinator
        self.onCreateLiveWorkout = onCreateLiveWorkout
    }

    var body: some View {
        GymBackground {
            ScrollView {
                LazyVStack(spacing: GymTheme.contentSpacing) {
                    header
                    trainingTogetherCard
                    if let actionMessage {
                        GymStatusBanner(message: actionMessage, isError: false)
                    }
                    if let errorMessage {
                        GymStatusBanner(message: errorMessage, isError: true)
                    }
                    if let details {
                        sharingStrip(details)
                        GymSegmentedControl(
                            t("Friend activity", "Активність друга", "Активность друга"),
                            selection: $activitySection,
                            options: [
                                (.workouts, t("Workouts", "Тренування", "Тренировки")),
                                (.records, t("Records", "Рекорди", "Рекорды"))
                            ]
                        )
                        if activitySection == .workouts {
                            recentWorkoutsCard(details)
                        } else {
                            recordsCard(details)
                        }
                        safetyCard
                    } else if isLoading {
                        ProgressView(t("Loading friend…", "Завантажуємо друга…", "Загружаем друга…"))
                            .frame(maxWidth: .infinity)
                            .padding(30)
                    } else {
                        GymPanel {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(t("Friend profile unavailable", "Профіль друга недоступний", "Профиль друга недоступен"))
                                    .font(.headline)
                                Text(t("The friendship may have changed. Return to Friends and refresh.", "Дружба могла змінитися. Поверніться до друзів і оновіть дані.", "Дружба могла измениться. Вернитесь к друзьям и обновите данные."))
                                    .font(.subheadline)
                                    .foregroundStyle(GymTheme.textSecondary)
                            }
                        }
                    }
                }
                .padding(.horizontal, GymTheme.screenHorizontalInset)
                .padding(.top, GymTheme.screenVerticalInset)
                .padding(.bottom, GymTheme.screenBottomInset)
            }
            .refreshable { await load() }
        }
        .navigationTitle(friend.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: appState.socialDashboardRefreshRevision) { await load() }
        .onReceive(NotificationCenter.default.publisher(for: .gymAppSocialChanged)) { note in
            guard note.object as? String == appState.auth.session?.cloud?.userID else { return }
            loadRequestRevision &+= 1
            details = nil
            friendWorkouts = []
            friendWorkoutActivityRevision = nil
            friendWorkoutDetailsAvailable = false
            selectedFriendWorkout = nil
            Task { await load() }
        }
        .sheet(item: $workoutShareMode) { mode in
            FriendWorkoutPickerSheet(
                friendName: friend.displayName,
                workouts: appState.workoutStore.workouts,
                mode: mode,
                sharingWorkoutID: sharingWorkoutID,
                onSelect: { workout in
                    Task { await share(workout, mode: mode) }
                }
            )
            .gymSheetPresentation()
        }
        .sheet(
            isPresented: Binding(
                get: { authorizedSelectedFriendWorkout != nil },
                set: { presented in
                    if !presented { selectedFriendWorkout = nil }
                }
            )
        ) {
            if let workout = authorizedSelectedFriendWorkout {
                NavigationStack {
                    FriendWorkoutReadOnlyDetailView(
                        friendName: friend.displayName,
                        workout: workout,
                        languageCode: languageCode
                    )
                }
                .gymSheetPresentation(.full)
            }
        }
        .alert(item: $confirmation) { confirmation in
            switch confirmation {
            case .remove:
                return Alert(
                    title: Text(t("Remove friend?", "Видалити друга?", "Удалить друга?")),
                    message: Text(t("Both people immediately lose access to shared friend details.", "Обидва користувачі одразу втратять доступ до даних друга.", "Оба пользователя сразу потеряют доступ к данным друга.")),
                    primaryButton: .destructive(Text(t("Remove", "Видалити", "Удалить"))) {
                        Task { await removeFriend() }
                    },
                    secondaryButton: .cancel(Text(t("Cancel", "Скасувати", "Отмена")))
                )
            case .block:
                return Alert(
                    title: Text(t("Block this person?", "Заблокувати користувача?", "Заблокировать пользователя?")),
                    message: Text(t("Blocking also removes the friendship and prevents new friend or workout requests.", "Блокування також видалить дружбу й заборонить нові запити в друзі та тренування.", "Блокировка также удалит дружбу и запретит новые запросы в друзья и тренировки.")),
                    primaryButton: .destructive(Text(t("Block", "Заблокувати", "Заблокировать"))) {
                        Task { await blockFriend() }
                    },
                    secondaryButton: .cancel(Text(t("Cancel", "Скасувати", "Отмена")))
                )
            }
        }
    }

    private var header: some View {
        GymHeroPanel {
            VStack(alignment: .leading, spacing: 12) {
                Label(friend.displayName, systemImage: "person.crop.circle.fill")
                    .font(.title2.bold())
                if let details,
                   details.friend.statsAvailable,
                   let xp = details.friend.xp,
                   let level = details.friend.level,
                   let workouts = details.friend.workouts {
                    HStack(spacing: 10) {
                        heroMetric("XP", xp.formatted(.number.locale(gymAppLocale())))
                        heroMetric(t("Level", "Рівень", "Уровень"), "\(level)")
                        heroMetric(t("Workouts", "Тренування", "Тренировки"), "\(workouts)")
                    }
                } else {
                    Text(t("Accepted friend", "Прийнятий друг", "Принятый друг"))
                        .font(.subheadline)
                        .foregroundStyle(GymTheme.onHeroSecondary)
                }
            }
        }
    }

    private var trainingTogetherCard: some View {
        GymPanel(highlighted: true) {
            VStack(alignment: .leading, spacing: 10) {
                GymSectionTitle(
                    title: t("Train together", "Тренуватися разом", "Тренироваться вместе"),
                    supporting: "LIVE"
                )
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { friendTrainingButtons }
                    VStack(spacing: 8) { friendTrainingButtons }
                }
                if appState.workoutStore.workouts.isEmpty {
                    Text(
                        t(
                            "Saved workouts are needed only for sending a copy. A live plan can be created now.",
                            "Збережені тренування потрібні лише для надсилання копії. План спільного тренування можна створити зараз.",
                            "Сохранённые тренировки нужны только для отправки копии. План совместной тренировки можно создать сейчас."
                        )
                    )
                    .font(.caption)
                    .foregroundStyle(GymTheme.textSecondary)
                }
            }
        }
    }

    @ViewBuilder
    private var friendTrainingButtons: some View {
        Button {
            onCreateLiveWorkout(friend)
        } label: {
            Label(t("Create LIVE", "Створити LIVE", "Создать LIVE"), systemImage: "figure.strengthtraining.traditional")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(GymPrimaryButtonStyle())
        .disabled(isMutating)

        Button {
            workoutShareMode = .copy
        } label: {
            Label(t("Send saved", "Надіслати збережене", "Отправить сохранённую"), systemImage: "paperplane.fill")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(GymSecondaryButtonStyle())
        .disabled(isMutating || appState.workoutStore.workouts.isEmpty)
    }

    private func progressCard(_ details: SocialFriendDetails) -> some View {
        GymPanel(highlighted: true) {
            VStack(alignment: .leading, spacing: 10) {
                Text(t("Progress", "Прогрес", "Прогресс")).font(.headline)
                if details.friend.statsAvailable,
                   let xp = details.friend.xp,
                   let level = details.friend.level,
                   let workouts = details.friend.workouts {
                    HStack(spacing: 10) {
                        metric("XP", "\(xp)")
                        metric(t("Level", "Рівень", "Уровень"), "\(level)")
                        metric(t("Workouts", "Тренування", "Тренировки"), "\(workouts)")
                    }
                } else {
                    Text(details.sharing.progress
                         ? t("Synced progress is temporarily unavailable.", "Синхронізований прогрес тимчасово недоступний.", "Синхронизированный прогресс временно недоступен.")
                         : t("This friend keeps progress private.", "Цей друг приховує прогрес.", "Этот друг скрывает прогресс."))
                        .font(.subheadline)
                        .foregroundStyle(GymTheme.textSecondary)
                }
            }
        }
    }

    private func recentWorkoutsCard(_ details: SocialFriendDetails) -> some View {
        let state = socialActivityPresentationState(
            isShared: details.sharing.recentWorkouts,
            activityUpdatedAt: details.activityUpdatedAt,
            itemCount: details.recentWorkouts.count
        )
        return GymPanel {
            VStack(alignment: .leading, spacing: 10) {
                Text(t("Recent workouts", "Останні тренування", "Недавние тренировки")).font(.headline)
                if state == .privateData {
                    Text(t("This friend keeps recent workouts private.", "Цей друг приховує останні тренування.", "Этот друг скрывает недавние тренировки."))
                        .font(.subheadline).foregroundStyle(GymTheme.textSecondary)
                } else if state == .temporarilyUnavailable {
                    Text(t("Synced workouts are temporarily unavailable.", "Синхронізовані тренування тимчасово недоступні.", "Синхронизированные тренировки временно недоступны."))
                        .font(.subheadline).foregroundStyle(GymTheme.textSecondary)
                } else if state == .empty {
                    Text(t("No synced workouts yet.", "Ще немає синхронізованих тренувань.", "Синхронизированных тренировок пока нет."))
                        .font(.subheadline).foregroundStyle(GymTheme.textSecondary)
                } else if friendWorkoutDetailsAvailable && !friendWorkouts.isEmpty {
                    ForEach(friendWorkouts) { workout in
                        Button {
                            selectedFriendWorkout = workout
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(formatDay(workout.workoutDay)).font(.headline)
                                    Spacer()
                                    Text(["\(workout.exerciseCount) · \(workout.setCount)", durationLabel(workout.durationSeconds)].compactMap { $0 }.joined(separator: " · "))
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(GymTheme.textSecondary)
                                }
                                Text(workout.exercises.map {
                                    gymExerciseName($0.name, catalogKey: $0.catalogKey, languageCode: languageCode)
                                }.joined(separator: " · "))
                                .font(.caption)
                                .foregroundStyle(GymTheme.textSecondary)
                                .lineLimit(3)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .padding(.vertical, 4)
                    }
                } else {
                    ForEach(Array(details.recentWorkouts.enumerated()), id: \.offset) { _, workout in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(formatDay(workout.workoutDay)).font(.headline)
                                Spacer()
                                Text("\(workout.exerciseCount) · \(workout.setCount)")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(GymTheme.textSecondary)
                            }
                            Text(workout.exercises.map {
                                gymExerciseName($0.name, catalogKey: $0.catalogKey, languageCode: languageCode)
                            }.joined(separator: " · "))
                            .font(.caption)
                            .foregroundStyle(GymTheme.textSecondary)
                            .lineLimit(3)
                        }
                        .padding(.vertical, 4)
                    }
                    Text(t("Sets are private.", "Підходи приховано.", "Подходы скрыты."))
                        .font(.caption)
                        .foregroundStyle(GymTheme.textSecondary)
                }
            }
        }
    }

    private func recordsCard(_ details: SocialFriendDetails) -> some View {
        let state = socialActivityPresentationState(
            isShared: details.sharing.records,
            activityUpdatedAt: details.activityUpdatedAt,
            itemCount: details.exerciseRecords.count
        )
        return GymPanel {
            VStack(alignment: .leading, spacing: 10) {
                Text(t("Exercise records", "Рекорди у вправах", "Рекорды в упражнениях")).font(.headline)
                if state == .privateData {
                    Text(t("This friend keeps exercise records private.", "Цей друг приховує рекорди у вправах.", "Этот друг скрывает рекорды в упражнениях."))
                        .font(.subheadline).foregroundStyle(GymTheme.textSecondary)
                } else if state == .temporarilyUnavailable {
                    Text(t("Synced records are temporarily unavailable.", "Синхронізовані рекорди тимчасово недоступні.", "Синхронизированные рекорды временно недоступны."))
                        .font(.subheadline).foregroundStyle(GymTheme.textSecondary)
                } else if state == .empty {
                    Text(t("No synced records yet.", "Ще немає синхронізованих рекордів.", "Синхронизированных рекордов пока нет."))
                        .font(.subheadline).foregroundStyle(GymTheme.textSecondary)
                } else {
                    ForEach(details.exerciseRecords) { record in
                        let metrics = socialRecordMetricLabels(record, languageCode: languageCode)
                        HStack(alignment: .top, spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(gymExerciseName(record.name, catalogKey: record.catalogKey, languageCode: languageCode))
                                    .font(.headline)
                                Text("\(socialWorkoutCountText(record.workoutCount, languageCode: languageCode)) · \(formatDay(record.lastWorkoutDay))")
                                    .font(.caption)
                                    .foregroundStyle(GymTheme.textSecondary)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(metrics.maximumWeight)
                                Text(metrics.maximumRepetitions)
                            }
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(GymTheme.textPrimary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(GymTheme.surfaceVariant, in: Capsule())
                            .multilineTextAlignment(.trailing)
                        }
                        .padding(.vertical, 3)
                    }
                }
            }
        }
    }

    private var safetyCard: some View {
        GymPanel {
            DisclosureGroup(
                t("Friend controls", "Керування другом", "Управление другом"),
                isExpanded: $safetyExpanded
            ) {
                VStack(alignment: .leading, spacing: 10) {
                    Button(t("Remove friend", "Видалити друга", "Удалить друга"), role: .destructive) {
                        confirmation = .remove
                    }
                    .buttonStyle(.bordered)
                    .disabled(isMutating)
                    Button(t("Block person", "Заблокувати користувача", "Заблокировать пользователя"), role: .destructive) {
                        confirmation = .block
                    }
                    .buttonStyle(.bordered)
                    .disabled(isMutating)
                }
                .padding(.top, 10)
            }
        }
    }

    private func sharingStrip(_ details: SocialFriendDetails) -> some View {
        GymPanel {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(t("Sharing", "Поширення", "Доступ")).font(.headline)
                    Text(t(
                        "Only activity this friend allows",
                        "Лише дозволена другом активність",
                        "Только разрешённая другом активность"
                    ))
                    .font(.caption)
                    .foregroundStyle(GymTheme.textSecondary)
                }
            } icon: {
                Image(systemName: "checkmark.shield.fill")
                    .foregroundStyle(GymTheme.primary)
            }
        }
    }

    private func heroMetric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(GymTheme.onHeroSecondary)
            Text(value).font(.headline.monospacedDigit())
        }
        .foregroundStyle(GymTheme.onHero)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func durationLabel(_ seconds: Int?) -> String? {
        guard let seconds else { return nil }
        let hours = seconds / 3_600
        let minutes = seconds % 3_600 / 60
        let remainder = seconds % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, remainder)
            : String(format: "%d:%02d", minutes, remainder)
    }

    private func metric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(GymTheme.textSecondary)
            Text(value).font(.headline.monospacedDigit())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var authorizedSelectedFriendWorkout: SocialFriendWorkout? {
        guard details?.sharing.recentWorkouts == true,
              details?.activityUpdatedAt == friendWorkoutActivityRevision,
              friendWorkoutDetailsAvailable,
              appState.socialDashboard?.friends.contains(where: {
                  $0.profileID == friend.profileID
              }) == true,
              let selectedFriendWorkout else { return nil }
        return friendWorkouts.first(where: {
            $0.workoutID == selectedFriendWorkout.workoutID
        })
    }

    private func load() async {
        loadRequestRevision &+= 1
        let requestRevision = loadRequestRevision
        details = nil
        friendWorkouts = []
        friendWorkoutActivityRevision = nil
        friendWorkoutDetailsAvailable = false
        selectedFriendWorkout = nil
        isLoading = true
        errorMessage = nil
        guard appState.socialDashboard?.friends.contains(where: {
            $0.profileID == friend.profileID
        }) == true else {
            isLoading = false
            errorMessage = t("This friend profile is unavailable. Refresh Friends before trying again.", "Профіль друга недоступний. Оновіть список друзів і спробуйте ще раз.", "Профиль друга недоступен. Обновите список друзей и попробуйте ещё раз.")
            return
        }
        do {
            let loaded = try await appState.socialFriendDetails(profileID: friend.profileID)
            guard requestRevision == loadRequestRevision,
                  appState.socialDashboard?.friends.contains(where: {
                      $0.profileID == friend.profileID
                  }) == true else {
                if requestRevision == loadRequestRevision {
                    details = nil
                    isLoading = false
                }
                return
            }
            details = loaded
            isLoading = false
            guard loaded.sharing.recentWorkouts,
                  loaded.activityUpdatedAt != nil else { return }

            do {
                let capability = try await appState.socialFriendWorkoutDetailCapability(
                    profileID: friend.profileID
                )
                let workoutPage: SocialFriendWorkoutPage? = if capability.available {
                    try await appState.socialFriendWorkoutPage(
                        profileID: friend.profileID,
                        expectedActivityRevision: loaded.activityUpdatedAt
                    )
                } else {
                    nil
                }
                guard requestRevision == loadRequestRevision,
                      appState.socialDashboard?.friends.contains(where: {
                          $0.profileID == friend.profileID
                      }) == true else { return }
                friendWorkouts = workoutPage?.items ?? []
                friendWorkoutActivityRevision = workoutPage?.activityRevision
                friendWorkoutDetailsAvailable = workoutPage != nil
            } catch {
                guard requestRevision == loadRequestRevision,
                      appState.socialDashboard?.friends.contains(where: {
                          $0.profileID == friend.profileID
                      }) == true else { return }
                // Exact-set availability is optional. Keep the already-authorized
                // five summaries visible and fail closed to non-tappable rows.
                friendWorkouts = []
                friendWorkoutActivityRevision = nil
                friendWorkoutDetailsAvailable = false
                selectedFriendWorkout = nil
            }
        } catch {
            guard requestRevision == loadRequestRevision else { return }
            // Friend data is never retained after a failed authorization/relation check.
            details = nil
            friendWorkouts = []
            friendWorkoutActivityRevision = nil
            friendWorkoutDetailsAvailable = false
            errorMessage = t("This friend profile is unavailable. Refresh Friends before trying again.", "Профіль друга недоступний. Оновіть список друзів і спробуйте ще раз.", "Профиль друга недоступен. Обновите список друзей и попробуйте ещё раз.")
        }
        if requestRevision == loadRequestRevision { isLoading = false }
    }

    private func removeFriend() async {
        guard !isMutating else { return }
        isMutating = true
        defer { isMutating = false }
        do {
            try await appState.removeFriend(friend)
            details = nil
            friendWorkouts = []
            friendWorkoutActivityRevision = nil
            friendWorkoutDetailsAvailable = false
            selectedFriendWorkout = nil
            dismiss()
        } catch {
            details = nil
            friendWorkouts = []
            friendWorkoutActivityRevision = nil
            friendWorkoutDetailsAvailable = false
            selectedFriendWorkout = nil
            errorMessage = t("The friend could not be removed safely. Refresh and try again.", "Не вдалося безпечно видалити друга. Оновіть дані й спробуйте ще раз.", "Не удалось безопасно удалить друга. Обновите данные и попробуйте ещё раз.")
        }
    }

    private func blockFriend() async {
        guard !isMutating else { return }
        isMutating = true
        defer { isMutating = false }
        do {
            try await appState.blockSocialProfile(profileID: friend.profileID)
            details = nil
            friendWorkouts = []
            friendWorkoutActivityRevision = nil
            friendWorkoutDetailsAvailable = false
            selectedFriendWorkout = nil
            dismiss()
        } catch {
            details = nil
            friendWorkouts = []
            friendWorkoutActivityRevision = nil
            friendWorkoutDetailsAvailable = false
            selectedFriendWorkout = nil
            errorMessage = t("The person could not be blocked safely. Refresh and try again.", "Не вдалося безпечно заблокувати користувача. Оновіть дані й спробуйте ще раз.", "Не удалось безопасно заблокировать пользователя. Обновите данные и попробуйте ещё раз.")
        }
    }

    private func share(_ workout: WorkoutSession, mode: WorkoutShareMode) async {
        guard sharingWorkoutID == nil else { return }
        guard let expectedAccountKey = appState.activeAccountStorageKey,
              appState.auth.session?.cloud != nil,
              appState.socialDashboard?.friends.contains(where: {
                  $0.profileID == friend.profileID
              }) == true else {
            workoutShareMode = nil
            errorMessage = t(
                "This friend is no longer available. Refresh Friends and try again.",
                "Цей друг більше недоступний. Оновіть список друзів і спробуйте ще раз.",
                "Этот друг больше недоступен. Обновите список друзей и попробуйте ещё раз."
            )
            return
        }
        sharingWorkoutID = workout.id
        errorMessage = nil
        defer { sharingWorkoutID = nil }
        do {
            var exercisesByID: [UUID: Exercise] = [:]
            for exercise in appState.workoutStore.exercises {
                exercisesByID[exercise.id] = exercise
            }
            let plan = try SharedWorkoutLinkEncoder.makePlan(
                workout: workout,
                exercises: exercisesByID
            )
            guard appState.activeAccountStorageKey == expectedAccountKey,
                  appState.socialDashboard?.friends.contains(where: {
                      $0.profileID == friend.profileID
                  }) == true else {
                return
            }
            switch mode {
            case .copy:
                try await appState.sendWorkoutInvite(to: friend.profileID, plan: plan)
            case .live:
                try await liveWorkoutCoordinator.sendInvite(to: friend.profileID, plan: plan)
            }
            guard appState.activeAccountStorageKey == expectedAccountKey else { return }
            workoutShareMode = nil
            actionMessage = mode == .live
                ? t(
                    "Live invitation sent. The workout starts for both of you when your friend joins.",
                    "Запрошення на спільне тренування надіслано. Тренування почнеться для вас обох, коли друг приєднається.",
                    "Приглашение на совместную тренировку отправлено. Тренировка начнётся для вас обоих, когда друг присоединится."
                )
                : t(
                    "Workout copy sent to this friend.",
                    "Копію тренування надіслано цьому другу.",
                    "Копия тренировки отправлена этому другу."
                )
        } catch {
            guard appState.activeAccountStorageKey == expectedAccountKey else { return }
            errorMessage = t(
                "The workout could not be shared safely. Refresh and try again.",
                "Не вдалося безпечно поділитися тренуванням. Оновіть дані й спробуйте ще раз.",
                "Не удалось безопасно поделиться тренировкой. Обновите данные и попробуйте ещё раз."
            )
        }
    }

    private func formatDay(_ raw: String) -> String {
        guard let date = SocialDayFormatting.parser.date(from: raw) else { return raw }
        var style = Date.FormatStyle(date: .abbreviated, time: .omitted)
            .weekday(.abbreviated)
            .locale(AppLanguage(rawValue: languageCode)?.locale ?? Locale(identifier: "en"))
        style.timeZone = TimeZone(secondsFromGMT: 0)!
        return date.formatted(style)
    }

    private func t(_ english: String, _ ukrainian: String, _ russian: String) -> String {
        gymText(english, ukrainian, russian, languageCode: languageCode)
    }
}

private struct FriendWorkoutReadOnlyDetailView: View {
    @Environment(\.dismiss) private var dismiss

    let friendName: String
    let workout: SocialFriendWorkout
    let languageCode: String

    var body: some View {
        GymBackground {
            ScrollView {
                LazyVStack(spacing: GymTheme.contentSpacing) {
                    GymPanel {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(formatDay(workout.workoutDay))
                                .font(.title2.bold())
                                .foregroundStyle(GymTheme.textPrimary)
                            Text(friendName)
                                .font(.headline)
                                .foregroundStyle(GymTheme.textSecondary)
                            Text(t("Shared workout · Read only", "Спільне тренування · Лише перегляд", "Общая тренировка · Только просмотр"))
                                .font(.subheadline)
                                .foregroundStyle(GymTheme.textSecondary)
                            HStack(spacing: 16) {
                                compactMetric(
                                    t("Exercises", "Вправи", "Упражнения"),
                                    workout.exerciseCount
                                )
                                compactMetric(
                                    t("Sets", "Підходи", "Подходы"),
                                    workout.setCount
                                )
                                if let durationSeconds = workout.durationSeconds {
                                    compactMetric(
                                        t("Duration", "Тривалість", "Длительность"),
                                        durationLabel(durationSeconds)
                                    )
                                }
                            }
                        }
                    }
                    if workout.truncated {
                        GymStatusBanner(
                            message: t(
                                "Only the first 100 shared sets are shown.",
                                "Показано перші 100 спільних підходів.",
                                "Показаны первые 100 общих подходов."
                            ),
                            isError: false
                        )
                    }
                    ForEach(workout.exercises) { exercise in
                        GymPanel {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(alignment: .center, spacing: 10) {
                                    ExerciseMediaButton(
                                        rawExerciseName: exercise.name,
                                        catalogKey: exercise.catalogKey,
                                        exerciseID: UUID(
                                            uuidString: "00000000-0000-0000-0000-000000000000"
                                        )!,
                                        ownerKey: "social-friend-read-only",
                                        editable: false
                                    )
                                    Text(gymExerciseName(
                                        exercise.name,
                                        catalogKey: exercise.catalogKey,
                                        languageCode: languageCode
                                    ))
                                    .font(.headline)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                ForEach(Array(exercise.sets.enumerated()), id: \.offset) { index, set in
                                    HStack(spacing: 12) {
                                        Text(t("Set", "Підхід", "Подход") + " \(index + 1)")
                                            .foregroundStyle(GymTheme.textSecondary)
                                        Spacer()
                                        Text(gymWeightRepsText(weight: set.weightKg, reps: set.reps, languageCode: languageCode))
                                            .monospacedDigit()
                                    }
                                    .font(.subheadline)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, GymTheme.screenHorizontalInset)
                .padding(.top, GymTheme.screenVerticalInset)
                .padding(.bottom, GymTheme.screenBottomInset)
            }
        }
        .navigationTitle(t("Workout", "Тренування", "Тренировка"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(t("Done", "Готово", "Готово")) { dismiss() }
            }
        }
    }

    private func compactMetric(_ title: String, _ value: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(GymTheme.textSecondary)
            Text(value.formatted(.number.locale(gymAppLocale()))).font(.headline.monospacedDigit())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func compactMetric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(GymTheme.textSecondary)
            Text(value)
                .font(.headline.monospacedDigit())
                .foregroundStyle(GymTheme.textPrimary)
        }
    }

    private func durationLabel(_ seconds: Int) -> String {
        let hours = seconds / 3_600
        let minutes = seconds % 3_600 / 60
        let remainder = seconds % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, remainder)
            : String(format: "%d:%02d", minutes, remainder)
    }

    private func formatDay(_ raw: String) -> String {
        guard let date = SocialDayFormatting.parser.date(from: raw) else { return raw }
        var style = Date.FormatStyle(date: .abbreviated, time: .omitted)
            .weekday(.abbreviated)
            .locale(AppLanguage(rawValue: languageCode)?.locale ?? Locale(identifier: "en"))
        style.timeZone = TimeZone(secondsFromGMT: 0)!
        return date.formatted(style)
    }

    private func t(_ english: String, _ ukrainian: String, _ russian: String) -> String {
        gymText(english, ukrainian, russian, languageCode: languageCode)
    }
}

private struct FriendWorkoutPickerSheet: View {
    let friendName: String
    let workouts: [WorkoutSession]
    let mode: FriendDetailView.WorkoutShareMode
    let sharingWorkoutID: UUID?
    let onSelect: (WorkoutSession) -> Void

    var body: some View {
        NavigationStack {
            GymBackground {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        GymSectionTitle(
                            eyebrow: mode == .live ? "LIVE" : t("Private copy", "Приватна копія", "Приватная копия"),
                            title: friendName,
                            supporting: mode == .live
                                ? t(
                                    "Choose the frozen plan you will complete independently in two synchronized lanes.",
                                    "Виберіть зафіксований план, який ви виконуватимете незалежно у двох синхронізованих доріжках.",
                                    "Выберите зафиксированный план, который вы будете выполнять независимо в двух синхронизированных дорожках."
                                )
                                : t(
                                    "Choose a saved workout to send as an editable copy.",
                                    "Виберіть збережене тренування для надсилання як редагованої копії.",
                                    "Выберите сохранённую тренировку для отправки как редактируемой копии."
                                )
                        )
                        if workouts.isEmpty {
                            GymContentUnavailableView {
                                Label(
                                    t("No saved workouts", "Немає збережених тренувань", "Нет сохранённых тренировок"),
                                    systemImage: "tray"
                                )
                            } description: {
                                Text(
                                    t(
                                        "Save a workout first, then return to this friend.",
                                        "Спочатку збережіть тренування, потім поверніться до цього друга.",
                                        "Сначала сохраните тренировку, затем вернитесь к этому другу."
                                    )
                                )
                            }
                        } else {
                            ForEach(workouts.sorted { $0.date > $1.date }) { workout in
                                Button {
                                    onSelect(workout)
                                } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: mode == .live ? "wave.3.right.circle.fill" : "doc.on.doc.fill")
                                            .foregroundStyle(GymTheme.primary)
                                            .accessibilityHidden(true)
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(gymShortDateTime(workout.date))
                                                .font(.headline)
                                                .foregroundStyle(GymTheme.textPrimary)
                                            Text(socialExerciseCountText(workout.exercises.count, languageCode: gymCurrentLanguageCode()))
                                                .font(.caption)
                                                .foregroundStyle(GymTheme.textSecondary)
                                        }
                                        Spacer()
                                        if sharingWorkoutID == workout.id {
                                            ProgressView()
                                        } else {
                                            Image(systemName: "chevron.right")
                                                .foregroundStyle(GymTheme.textSecondary)
                                                .accessibilityHidden(true)
                                        }
                                    }
                                    .padding(12)
                                    .background(GymTheme.surface, in: RoundedRectangle(cornerRadius: 16))
                                }
                                .buttonStyle(.plain)
                                .disabled(sharingWorkoutID != nil)
                            }
                        }
                    }
                    .padding(GymTheme.screenHorizontalInset)
                    .padding(.bottom, 20)
                }
            }
            .navigationTitle(t("Choose workout", "Вибрати тренування", "Выбрать тренировку"))
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func t(_ english: String, _ ukrainian: String, _ russian: String) -> String {
        gymText(english, ukrainian, russian, languageCode: gymCurrentLanguageCode())
    }
}


// Both callers are SwiftUI views. Keep the immutable parser on the main actor;
// display locale remains part of each view's Date.FormatStyle.
@MainActor
private enum SocialDayFormatting {
    static let parser: DateFormatter = {
        let value = DateFormatter()
        value.calendar = Calendar(identifier: .gregorian)
        value.locale = Locale(identifier: "en_US_POSIX")
        value.timeZone = TimeZone(secondsFromGMT: 0)
        value.dateFormat = "yyyy-MM-dd"
        return value
    }()
}
