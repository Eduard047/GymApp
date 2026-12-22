import Charts
import SwiftUI

/// One remembered value: recomputed only when its key changes. A reference type so
/// SwiftUI `body` can fill it without publishing a state change.
final class ProgressMemo<Key: Equatable, Value> {
    private var entry: (key: Key, value: Value)?

    func value(for key: Key, compute: () -> Value) -> Value {
        if let entry, entry.key == key { return entry.value }
        let value = compute()
        entry = (key, value)
        return value
    }

    func invalidate() { entry = nil }
}

/// Everything the Progress overview's derived values depend on besides their own
/// extra inputs. `referenceDate` is compared exactly so memoized output is the same
/// as recomputing on every render.
struct ProgressOverviewKey: Equatable {
    let revision: UInt64
    let accountStorageKey: String
    let referenceDate: Date
    let calendar: Calendar
    let languageCode: String
    let workoutsPerWeek: Int
}

struct ProgressMonthKey: Equatable {
    let base: ProgressOverviewKey
    let monthOffset: Int
}

struct ProgressMuscleKey: Equatable {
    let base: ProgressOverviewKey
    let period: WorkoutMusclePeriod
    let selectedMuscleID: String?
}

final class ProgressOverviewMemo {
    let gamification = ProgressMemo<ProgressOverviewKey, GamificationSnapshot>()
    let monthXP = ProgressMemo<ProgressMonthKey, Int>()
    let weeklyStreak = ProgressMemo<ProgressOverviewKey, Int>()
    let muscleHistory = ProgressMemo<ProgressMuscleKey, [ExerciseHistoryEntry]>()
    let muscleData = ProgressMemo<ProgressMuscleKey, WorkoutMuscleDashboardData>()
    let untrainedMuscles = ProgressMemo<ProgressOverviewKey, [String]>()
    let strength = ProgressMemo<ProgressOverviewKey, [ProgressStrengthRow]>()
}

/// Month offset (0 or negative) of the newest month, up to the current one, that has a session,
/// or nil when there is none. Future-dated sessions cannot be shown.
nonisolated func latestProgressDataMonthOffset(sessionDates: [Date], now: Date, calendar: Calendar) -> Int? {
    guard let current = calendar.dateInterval(of: .month, for: now),
          let latest = sessionDates.filter({ $0 < current.end }).max(),
          let month = calendar.dateInterval(of: .month, for: latest) else { return nil }
    return calendar.dateComponents([.month], from: current.start, to: month.start).month
}

@MainActor
struct ProgressHubView: View {
    private enum Section: String, CaseIterable, Identifiable {
        case overview
        case exercises
        case goals

        var id: String { rawValue }

        func title(_ languageCode: String) -> String {
            switch self {
            case .overview:
                gymText("Overview", "Огляд", "Обзор", languageCode: languageCode)
            case .exercises:
                gymText("Exercises", "Вправи", "Упражнения", languageCode: languageCode)
            case .goals:
                gymText("Goals", "Цілі", "Цели", languageCode: languageCode)
            }
        }
    }

    @ObservedObject private var store: WorkoutStore
    @Environment(\.calendar) private var calendar
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("app-language") private var languageCode = AppLanguage.firstRunDefault.rawValue
    @State private var section: Section = .overview
    @State private var referenceDate = Date()
    @State private var monthOffset = 0
    @State private var musclePeriod: WorkoutMusclePeriod = .month
    @State private var selectedMuscleID: String?
    /// Exercise opened from a strength row; consumed when the Exercises section appears.
    @State private var exerciseToOpen: UUID?
    /// Reference-typed memo: filled while `body` runs without invalidating the view.
    @State private var memo = ProgressOverviewMemo()

    private let onOpenRanks: () -> Void
    private let onStartWorkout: () -> Void

    init(
        store: WorkoutStore,
        onOpenRanks: @escaping () -> Void,
        onStartWorkout: @escaping () -> Void = {}
    ) {
        self.store = store
        self.onOpenRanks = onOpenRanks
        self.onStartWorkout = onStartWorkout
    }

    var body: some View {
        GymBackground {
            VStack(spacing: 0) {
                VStack(spacing: GymTheme.contentSpacing) {
                    GymScreenHeader(
                        title: gymText("Progress", "Прогрес", "Прогресс", languageCode: languageCode)
                    )
                    progressSectionControl
                }
                .padding(.horizontal, GymTheme.screenHorizontalInset)
                .padding(.top, GymTheme.screenVerticalInset)

                switch section {
                case .overview:
                    overview
                case .exercises:
                    ExerciseProgressView(
                        store: store,
                        showsHeader: false,
                        initialExerciseID: exerciseToOpen,
                        onStartWorkout: onStartWorkout
                    )
                case .goals:
                    MissionsView(store: store, onOpenRanks: onOpenRanks, embedded: true)
                }
            }
        }
        .environment(\.locale, appLocale)
        .onAppear { referenceDate = Date() }
#if DEBUG
        .onAppear { applyUIAuditSectionIfRequested() }
#endif
        .onReceive(store.objectWillChange) { _ in referenceDate = Date() }
        .onReceive(GymDayChange.publisher) { _ in referenceDate = Date() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { referenceDate = Date() }
        }
        .onChange(of: section) { _, newSection in
            if newSection != .exercises { exerciseToOpen = nil }
        }
    }

#if DEBUG
    /// UI-audit: switches the segmented section for the Progress routes. The nested
    /// hosts (`ExerciseProgressView`, `AchievementGallery`, `WeeklyReviewCard`) consume
    /// their own sheet routes; overview scrolling is handled in `overview`.
    private func applyUIAuditSectionIfRequested() {
        switch UIAuditRouter.shared.pendingPresentation {
        case .progressExerciseSelector?:
            section = .exercises
        case .achievementDetail?:
            section = .goals
        case .progressExercises?, .progressGoals?:
            guard let route = UIAuditRouter.shared.consume(anyOf: [.progressExercises, .progressGoals]) else { return }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(700))
                section = route == .progressExercises ? .exercises : .goals
            }
        default:
            break
        }
    }

    /// UI-audit: scrolls the overview to the heatmap or muscle map card.
    private func scrollToUIAuditCardIfRequested(_ proxy: ScrollViewProxy) async {
        guard let route = UIAuditRouter.shared.consume(anyOf: [.activityHeatmap, .muscleMap]) else { return }
        try? await Task.sleep(for: .milliseconds(700))
        proxy.scrollTo(route == .activityHeatmap ? "ui-audit-activity-heatmap" : "ui-audit-muscle-map", anchor: .top)
    }
#endif

    @ViewBuilder
    private var progressSectionControl: some View {
        let label = gymText(
            "Progress section",
            "Розділ прогресу",
            "Раздел прогресса",
            languageCode: languageCode
        )
        if dynamicTypeSize >= .xxLarge {
            Menu {
                ForEach(Section.allCases) { item in
                    Button {
                        section = item
                    } label: {
                        if section == item {
                            Label(item.title(languageCode), systemImage: "checkmark")
                        } else {
                            Text(item.title(languageCode))
                        }
                    }
                }
            } label: {
                HStack(spacing: GymTheme.Spacing.small) {
                    Text(section.title(languageCode))
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: GymTheme.Spacing.small)
                    Image(systemName: "chevron.up.chevron.down")
                        .foregroundStyle(GymTheme.textSecondary)
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(label)
            .accessibilityValue(section.title(languageCode))
        } else {
            GymSegmentedControl(
                label,
                selection: $section,
                options: Section.allCases.map { ($0, $0.title(languageCode)) },
                menuFallback: false
            )
        }
    }

    private var overview: some View {
        ScrollViewReader { proxy in
        ScrollView {
            LazyVStack(spacing: GymTheme.contentSpacing) {
                if store.workoutSummaries.isEmpty {
                    emptyOverview
                } else {
                    // One profile read per evaluation; every derived value below is
                    // memoized on the store revision plus the inputs it depends on.
                    let profile = trainingProfile
                    let key = overviewKey(profile: profile)
                    let streakWeeks = weeklyStreakWeeks(key)

                    WeeklyReviewCard(store: store, weeklyStreakWeeks: streakWeeks)

                    ProgressStrengthSection(rows: strengthRows(key)) { exerciseID in
                        exerciseToOpen = exerciseID
                        section = .exercises
                    }

                    WorkoutActivityHeatmap(
                        month: selectedMonth,
                        sessions: store.workoutSummaries,
                        now: referenceDate,
                        calendar: calendar,
                        isCurrentMonth: monthOffset == 0,
                        onPreviousMonth: { monthOffset -= 1 },
                        onCurrentMonth: { monthOffset = 0 },
                        onNextMonth: { monthOffset = min(0, monthOffset + 1) }
                    )
#if DEBUG
                    .id("ui-audit-activity-heatmap")
#endif

                    WorkoutMuscleLoadCard(
                        period: $musclePeriod,
                        selectedMuscleID: $selectedMuscleID,
                        data: muscleDashboardData(key),
                        untrainedMuscleLabels: untrainedMuscleLabels(key)
                    )
#if DEBUG
                    .id("ui-audit-muscle-map")
#endif

                    levelRow(gamification(key))
                }
            }
            .padding(.horizontal, GymTheme.screenHorizontalInset)
            .padding(.top, GymTheme.contentSpacing)
            .padding(.bottom, GymTheme.screenBottomInset)
        }
        .scrollIndicators(.hidden)
#if DEBUG
        .task { await scrollToUIAuditCardIfRequested(proxy) }
#endif
        }
    }

    /// Nothing is saved yet: one message and one action instead of a wall of zero tiles.
    private var emptyOverview: some View {
        GymPanel {
            VStack(alignment: .leading, spacing: 12) {
                Text(gymText(
                    "Progress starts with your first saved set",
                    "Прогрес починається з першого збереженого підходу",
                    "Прогресс начинается с первого сохранённого подхода",
                    languageCode: languageCode
                ))
                .font(.title3.weight(.semibold))
                .foregroundStyle(GymTheme.textPrimary)
                .accessibilityAddTraits(.isHeader)
                Text(gymText(
                    "Finish a workout to unlock your calendar, muscle map, and exercise trends.",
                    "Завершіть тренування, щоб відкрити календар, карту м’язів і тренди вправ.",
                    "Завершите тренировку, чтобы открыть календарь, карту мышц и динамику упражнений.",
                    languageCode: languageCode
                ))
                .font(.subheadline)
                .foregroundStyle(GymTheme.textSecondary)
                Button(action: onStartWorkout) {
                    Text(gymText("Start workout", "Почати тренування", "Начать тренировку", languageCode: languageCode))
                }
                .buttonStyle(GymPrimaryButtonStyle())
            }
        }
    }

    /// Level, title and total XP demoted to one row at the bottom; opens ranks and missions.
    private func levelRow(_ snapshot: GamificationSnapshot) -> some View {
        let progression = snapshot.progression
        let title = RankCatalog.title(forLevel: progression.level, languageCode: languageCode)
        let level = gymText("Level", "Рівень", "Уровень", languageCode: languageCode)
        return ProgressGroup {
            Button(action: onOpenRanks) {
                ProgressRowLabel(
                    title: "\(level) \(progression.level)\u{00A0}· \(title)",
                    value: "\(progression.totalXP.formatted(.number.locale(gymAppLocale()))) XP"
                )
            }
            .buttonStyle(.plain)
            .accessibilityHint(gymText(
                "Opens ranks and missions", "Відкриває ранги та місії", "Открывает ранги и миссии",
                languageCode: languageCode
            ))
        }
    }

    private var trainingProfile: TrainingProfile {
        TrainingProfileStore().load(accountStorageKey: store.accountStorageKey)
    }

    private var selectedMonth: Date {
        calendar.date(byAdding: .month, value: monthOffset, to: referenceDate) ?? referenceDate
    }

    private var selectedMonthInterval: DateInterval {
        calendar.dateInterval(of: .month, for: selectedMonth)
            ?? DateInterval(start: calendar.startOfDay(for: selectedMonth), duration: 1)
    }

    private func overviewKey(profile: TrainingProfile) -> ProgressOverviewKey {
        ProgressOverviewKey(
            revision: store.derivedDataRevision,
            accountStorageKey: store.accountStorageKey,
            referenceDate: referenceDate,
            calendar: calendar,
            languageCode: languageCode,
            workoutsPerWeek: profile.workoutsPerWeek
        )
    }

    private func gamification(_ key: ProgressOverviewKey) -> GamificationSnapshot {
        memo.gamification.value(for: key) {
            GamificationEngine.buildSnapshot(
                sessions: store.workoutSummaries,
                targetTrainingDays: key.workoutsPerWeek,
                now: referenceDate,
                calendar: calendar
            )
        }
    }

    private func strengthRows(_ key: ProgressOverviewKey) -> [ProgressStrengthRow] {
        memo.strength.value(for: key) {
            ProgressStrengthTrend.rows(
                history: store.allExerciseHistory(),
                now: referenceDate,
                calendar: calendar
            )
        }
    }

    private func weeklyStreakWeeks(_ key: ProgressOverviewKey) -> Int {
        memo.weeklyStreak.value(for: key) {
            WeeklyStreakCalculator.current(
                sessions: store.workoutSummaries,
                targetTrainingDays: key.workoutsPerWeek,
                now: referenceDate,
                calendar: calendar
            )
        }
    }

    private func untrainedMuscleLabels(_ key: ProgressOverviewKey) -> [String] {
        memo.untrainedMuscles.value(for: key) {
            WorkoutDashboardDataBuilder.untrainedMuscleLabels(
                history: store.allExerciseHistory(),
                workoutDates: store.workoutSummaries.map(\.date),
                mappings: store.muscleMappings,
                now: referenceDate,
                calendar: calendar
            )
        }
    }

    private func muscleDashboardData(_ key: ProgressOverviewKey) -> WorkoutMuscleDashboardData {
        let periodKey = ProgressMuscleKey(base: key, period: musclePeriod, selectedMuscleID: nil)
        let history = memo.muscleHistory.value(for: periodKey) {
            WorkoutDashboardDataBuilder.filteredHistory(
                store.allExerciseHistory(),
                for: musclePeriod,
                now: referenceDate,
                calendar: calendar
            )
        }
        let dataKey = ProgressMuscleKey(base: key, period: musclePeriod, selectedMuscleID: selectedMuscleID)
        return memo.muscleData.value(for: dataKey) {
            WorkoutDashboardDataBuilder.muscleData(
                history: history,
                mappings: store.muscleMappings,
                selectedMuscleID: selectedMuscleID
            )
        }
    }

    private var appLocale: Locale {
        AppLanguage(rawValue: languageCode)?.locale ?? AppLanguage.english.locale
    }
}

/// Default exercise for Progress → Exercises: the one with the most logged
/// sessions, ties broken by the most recent session; falls back to the first
/// exercise in the sorted list.
enum ProgressDefaultExercise {
    static func id(workouts: [WorkoutSession], sortedExercises: [Exercise]) -> UUID? {
        let known = Set(sortedExercises.map(\.id))
        var stats: [UUID: (sessions: Int, latest: Date)] = [:]
        for workout in workouts {
            var seen = Set<UUID>()
            for block in workout.exercises where known.contains(block.exerciseID) && !block.sets.isEmpty {
                guard seen.insert(block.exerciseID).inserted else { continue }
                let current = stats[block.exerciseID]
                stats[block.exerciseID] = (
                    (current?.sessions ?? 0) + 1,
                    max(current?.latest ?? .distantPast, workout.date)
                )
            }
        }
        // Walk in sorted order so any remaining tie resolves to the first name.
        var best: (id: UUID, sessions: Int, latest: Date)?
        for exercise in sortedExercises {
            guard let entry = stats[exercise.id] else { continue }
            if let current = best,
               (entry.sessions, entry.latest) <= (current.sessions, current.latest) {
                continue
            }
            best = (exercise.id, entry.sessions, entry.latest)
        }
        return best?.id ?? sortedExercises.first?.id
    }
}

@MainActor
struct ExerciseProgressView: View {
    @AppStorage("app-language") private var languageCode = AppLanguage.firstRunDefault.rawValue
    @Environment(\.calendar) private var calendar
    @ObservedObject private var store: WorkoutStore

    @State private var referenceDate = Date()
    @State private var monthOffset = 0
    @State private var selectedExerciseID: UUID?
    /// Set once the user chooses an exercise themselves; until then the
    /// default (most-logged exercise) may be re-applied as workouts change.
    @State private var userPickedExercise = false
    @State private var showingExerciseSelector = false
    /// Record-breaking sets of the selected exercise, replayed off the main actor whenever
    /// the exercise or the workout history changes.
    @State private var personalRecords: [PersonalRecordHistoryEvent] = []
    @State private var showsAllPersonalRecords = false
    @State private var personalRecordsTask: Task<Void, Never>?
    private let showsHeader: Bool

    private let onStartWorkout: () -> Void

    init(
        store: WorkoutStore,
        showsHeader: Bool = true,
        initialExerciseID: UUID? = nil,
        onStartWorkout: @escaping () -> Void = {}
    ) {
        self.store = store
        self.showsHeader = showsHeader
        // An exercise opened from a Progress overview row counts as the user's own pick.
        _selectedExerciseID = State(initialValue: initialExerciseID)
        _userPickedExercise = State(initialValue: initialExerciseID != nil)
        self.onStartWorkout = onStartWorkout
    }

    private func loggedSessionsText(_ count: Int) -> String {
        let number = count.formatted(.number.locale(gymAppLocale()))
        return "\(number) " + gymPlural(
            count,
            en: ("logged session", "logged sessions"),
            uk: ("записане тренування", "записані тренування", "записаних тренувань"),
            ru: ("записанная тренировка", "записанные тренировки", "записанных тренировок"),
            languageCode: languageCode
        )
    }

    var body: some View {
        // One history pass per render; every section below reads this snapshot.
        let snapshot = makeSnapshot()
        return GymBackground {
            ScrollView {
                LazyVStack(spacing: GymTheme.contentSpacing) {
                    if showsHeader {
                        GymScreenHeader(
                            title: t("Progress", "Прогрес", "Прогресс")
                        )
                    }

                    GymMonthNavigator(
                        month: selectedMonth,
                        isCurrentMonth: monthOffset == 0,
                        locale: appLocale,
                        onPrevious: { monthOffset -= 1 },
                        onCurrent: { monthOffset = 0 },
                        onNext: { monthOffset = min(0, monthOffset + 1) }
                    )

                    exerciseSelector

                    // Everything below the selector depends on the month, so it
                    // follows the finger when the month changes by swipe.
                    LazyVStack(spacing: GymTheme.contentSpacing) {
                        if let selectedExercise {
                            muscleBreakdown(for: selectedExercise)
                            if !snapshot.monthHistory.isEmpty {
                                summaryCard(snapshot)
                            }
                            personalRecordsCard
                            if !snapshot.monthHistory.isEmpty {
                                spotlightCard(for: selectedExercise, snapshot)
                                ExerciseProgressChartsCard(
                                    points: snapshot.progressPoints,
                                    languageCode: languageCode,
                                    locale: appLocale
                                )
                            }
                            historySection(snapshot)
                        } else {
                            noExerciseState
                        }
                    }
                    .gymTrackedPageSwipe(canGoPrevious: monthOffset > -1_200, canGoNext: monthOffset < 0) { direction in
                        switch direction {
                        case .previous: monthOffset -= 1
                        case .next: monthOffset = min(0, monthOffset + 1)
                        }
                    }
                }
                .padding(.horizontal, GymTheme.screenHorizontalInset)
                .padding(.top, GymTheme.screenVerticalInset)
                .padding(.bottom, GymTheme.screenBottomInset)
            }
            .scrollIndicators(.hidden)
        }
        .environment(\.locale, appLocale)
        .onAppear {
            selectDefaultExerciseIfNeeded()
            refreshPersonalRecords()
        }
        .onChange(of: selectedExerciseID) { _, _ in
            showsAllPersonalRecords = false
            refreshPersonalRecords()
        }
        .onDisappear { personalRecordsTask?.cancel() }
#if DEBUG
        .task {
            // UI-audit: opens the exercise selector sheet for `progress-exercise-selector`.
            guard UIAuditRouter.shared.consume(.progressExerciseSelector) else { return }
            try? await Task.sleep(for: .milliseconds(700))
            showingExerciseSelector = true
        }
#endif
        .onChange(of: store.exercises) { _, _ in selectDefaultExerciseIfNeeded() }
        .onChange(of: store.workouts) { _, _ in
            selectDefaultExerciseIfNeeded()
            refreshPersonalRecords()
        }
        .sheet(isPresented: $showingExerciseSelector) {
            ProgressExerciseSelectorSheet(
                store: store,
                selectedExerciseID: Binding(
                    get: { selectedExerciseID },
                    set: { newValue in
                        selectedExerciseID = newValue
                        userPickedExercise = true
                    }
                ),
                languageCode: languageCode
            )
        }
    }

    private var exerciseSelector: some View {
        GymPanel {
            VStack(alignment: .leading, spacing: 12) {
                GymSectionTitle(
                    title: gymText(
                        "Choose an exercise",
                        "Обрати вправу",
                        "Выбрать упражнение",
                        languageCode: languageCode
                    )
                )

                if sortedExercises.isEmpty {
                    Text(t("Add an exercise and log a workout to see progress.", "Додайте вправу й запишіть тренування, щоб побачити прогрес.", "Добавьте упражнение и запишите тренировку, чтобы увидеть прогресс."))
                        .font(.subheadline)
                        .foregroundStyle(GymTheme.textSecondary)
                } else if let selectedExercise {
                    GymAdaptiveStack(rowAlignment: .center, spacing: 12, columnSpacing: 8) {
                        ExerciseMediaButton(
                            rawExerciseName: selectedExercise.name,
                            catalogKey: selectedExercise.catalogKey,
                            exerciseID: selectedExercise.id,
                            ownerKey: store.accountStorageKey
                        )

                        Button {
                            showingExerciseSelector = true
                        } label: {
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(gymExerciseName(selectedExercise))
                                        .font(.headline)
                                        .foregroundStyle(GymTheme.textPrimary)
                                        .fixedSize(horizontal: false, vertical: true)
                                    Text(loggedSessionsText(store.progressStats(exerciseID: selectedExercise.id).sessionCount))
                                    .font(.caption)
                                    .foregroundStyle(GymTheme.textSecondary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)

                                Image(systemName: "magnifyingglass")
                                    .font(.headline)
                                    .foregroundStyle(GymTheme.primary)
                                    .frame(width: 38, height: 38)
                                    .background(GymTheme.primary.opacity(0.1), in: Circle())
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(gymText(
                            "Change exercise",
                            "Змінити вправу",
                            "Сменить упражнение",
                            languageCode: languageCode
                        ))
                        .accessibilityValue(gymExerciseName(selectedExercise))
                    }
                } else {
                    Button {
                        showingExerciseSelector = true
                    } label: {
                        Label(
                            gymText(
                                "Search exercises",
                                "Пошук вправ",
                                "Поиск упражнений",
                                languageCode: languageCode
                            ),
                            systemImage: "magnifyingglass"
                        )
                    }
                    .buttonStyle(GymSecondaryButtonStyle())
                }
            }
        }
    }

    private func muscleBreakdown(for exercise: Exercise) -> some View {
        let contributions = muscleContributions(for: exercise)
        return GymPanel(highlighted: !contributions.isEmpty) {
            VStack(alignment: .leading, spacing: 12) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 10) {
                        Text(t("Muscle Breakdown", "Розподіл по м’язах", "Распределение по мышцам"))
                            .font(.headline)
                            .lineLimit(2)
                            .accessibilityAddTraits(.isHeader)
                        Spacer(minLength: 8)
                        muscleGroupsPill(contributions.count)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(t("Muscle Breakdown", "Розподіл по м’язах", "Распределение по мышцам"))
                            .font(.headline)
                            .lineLimit(2)
                            .accessibilityAddTraits(.isHeader)
                        muscleGroupsPill(contributions.count)
                    }
                }

                if contributions.isEmpty {
                    Text(t("No muscle mapping is available for this exercise yet.", "Для цієї вправи ще немає мапи м’язів.", "Для этого упражнения пока нет сопоставления с мышцами."))
                        .font(.subheadline)
                        .foregroundStyle(GymTheme.textSecondary)
                } else {
                    ForEach(contributions) { contribution in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(contribution.label)
                                    .font(.subheadline.weight(.medium))
                                Spacer(minLength: 8)
                                Text(contribution.weight, format: .percent.precision(.fractionLength(0)))
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(GymTheme.textSecondary)
                            }
                            SwiftUI.ProgressView(value: contribution.weight, total: 1)
                                .tint(GymTheme.heroAccent)
                                .accessibilityLabel(contribution.label)
                                .accessibilityValue(
                                    contribution.weight.formatted(.percent.locale(gymAppLocale()).precision(.fractionLength(0)))
                                )
                        }
                    }
                }
            }
        }
    }

    private func muscleGroupsPill(_ count: Int) -> some View {
        GymInfoPill(
            gymCount(
                count,
                englishOne: "group",
                englishMany: "groups",
                ukrainianOne: "група",
                ukrainianFew: "групи",
                ukrainianMany: "груп",
                languageCode: languageCode
            ),
            systemImage: "figure.strengthtraining.traditional"
        )
    }

    private func summaryCard(_ snapshot: ExerciseProgressSnapshot) -> some View {
        GymPanel {
            VStack(alignment: .leading, spacing: 12) {
                Text(t("Progress Summary", "Зведення прогресу", "Сводка прогресса"))
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Text(t("Volume = weight × reps across all completed sets.", "Обсяг = вага × повтори в усіх виконаних підходах.", "Объём = вес × повторения во всех завершённых подходах."))
                    .font(.caption)
                    .foregroundStyle(GymTheme.textSecondary)

                LazyVGrid(
                    columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)],
                    spacing: 8
                ) {
                    GymMetricTile(
                        label: t("Sessions", "Тренування", "Тренировки"),
                        value: snapshot.progressPoints.count.formatted(.number.locale(gymAppLocale()))
                    )
                    GymMetricTile(
                        label: t("Total Sets", "Підходи", "Всего подходов"),
                        value: snapshot.monthHistory.count.formatted(.number.locale(gymAppLocale()))
                    )
                    GymMetricTile(
                        label: t("Total Reps", "Повторів", "Всего повторений"),
                        value: snapshot.totalReps.formatted(.number.locale(gymAppLocale()))
                    )
                    GymMetricTile(
                        label: t("Best Weight", "Найкраща вага", "Лучший вес"),
                        value: snapshot.bestWeight.map(formatWeight) ?? "—",
                        emphasized: true
                    )
                    GymMetricTile(
                        label: t("Average Max", "Середній максимум", "Средний максимум"),
                        value: snapshot.averageMaximumWeight.map(formatWeight) ?? "—"
                    )
                    GymMetricTile(
                        label: t("Total Volume", "Загальний обсяг", "Общий объём"),
                        value: gymVolumeText(snapshot.totalVolume, compact: true)
                    )
                }
            }
        }
    }

    private func spotlightCard(for exercise: Exercise, _ snapshot: ExerciseProgressSnapshot) -> some View {
        GymHeroPanel {
            VStack(alignment: .leading, spacing: 14) {
                Text(gymExerciseName(exercise))
                    .font(.title.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(spotlightSubtitle(snapshot))
                    .font(.subheadline)
                    .foregroundStyle(GymTheme.onHeroSecondary)

                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 130), spacing: 8)],
                    spacing: 8
                ) {
                    GymMetricTile(
                        label: t("Month best", "Найкраще за місяць", "Лучшее за месяц"),
                        value: snapshot.bestWeight.map(formatWeight) ?? "—",
                        emphasized: true,
                        onHero: true
                    )
                    GymMetricTile(
                        label: t("Month volume", "Обсяг за місяць", "Объём за месяц"),
                        value: gymVolumeText(snapshot.totalVolume, compact: true),
                        onHero: true
                    )
                }

                VStack(alignment: .leading, spacing: 8) {
                    spotlightPill(weightDeltaLabel(snapshot))
                    spotlightPill(volumeDeltaLabel(snapshot))
                }

                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 130), spacing: 8)],
                    spacing: 8
                ) {
                    GymMetricTile(
                        label: t("Best", "Найкращий", "Лучший"),
                        value: snapshot.allTimeBestWeight.map { formatWeight($0) } ?? "—",
                        onHero: true
                    )
                    GymMetricTile(
                        label: t("Consistency", "Регулярність", "Регулярность"),
                        value: t("\(snapshot.progressPoints.count) this month", "\(snapshot.progressPoints.count) цього місяця", "\(snapshot.progressPoints.count) в этом месяце"),
                        onHero: true
                    )
                }
            }
        }
    }

    private func spotlightPill(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(GymTheme.onHero)
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .background(GymTheme.heroTile, in: Capsule())
            .overlay { Capsule().strokeBorder(GymTheme.heroOutline, lineWidth: 1) }
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func historySection(_ snapshot: ExerciseProgressSnapshot) -> some View {
        let latestOffset = snapshot.historyGroups.isEmpty
            ? latestProgressDataMonthOffset(
                sessionDates: snapshot.sessionDates, now: referenceDate, calendar: calendar
            )
            : nil
        if let latestOffset, latestOffset != monthOffset {
            GymPanel {
                GymContentUnavailableView {
                    Label(t("No sets this month", "За цей місяць записів немає", "За этот месяц записей нет"), systemImage: "chart.xyaxis.line")
                } description: {
                    EmptyView()
                } actions: {
                    Button(t("Show latest month with data", "Показати останній місяць із записами", "Показать последний месяц с записями")) {
                        monthOffset = latestOffset
                    }
                    .buttonStyle(GymPrimaryButtonStyle())
                }
                .frame(maxWidth: .infinity)
            }
        } else if snapshot.historyGroups.isEmpty {
            GymPanel {
                GymContentUnavailableView {
                    Label(t("No progress this month", "Немає прогресу за цей місяць", "В этом месяце прогресса пока нет"), systemImage: "chart.xyaxis.line")
                } description: {
                    Text(t("Log sets for the selected exercise to unlock trends.", "Додайте підходи для вибраної вправи, щоб відкрити тренди.", "Запишите подходы выбранного упражнения, чтобы открыть тренды."))
                }
                .frame(maxWidth: .infinity)
            }
        } else {
            GymSectionTitle(
                title: gymText(
                    "Workout History",
                    "Історія тренувань",
                    "Журнал тренировок",
                    languageCode: languageCode
                )
            )
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)

            ForEach(snapshot.historyGroups) { group in
                historyCard(group)
            }
        }
    }

    private func historyCard(_ group: ExerciseHistoryGroup) -> some View {
        GymPanel {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(gymShortDate(group.date))
                        .font(.headline)
                    Spacer(minLength: 8)
                    GymInfoPill(
                        gymCount(
                            group.entries.count,
                            englishOne: "set",
                            englishMany: "sets",
                            ukrainianOne: "підхід",
                            ukrainianFew: "підходи",
                            ukrainianMany: "підходів",
                            languageCode: languageCode
                        ),
                        systemImage: "list.number"
                    )
                }

                Text(
                    t(
                        "\(group.totalReps) \(group.totalReps == 1 ? "rep" : "reps") • \(gymVolumeText(group.totalVolume, compact: true)) volume",
                        "\(group.totalReps) повт. • обсяг \(gymVolumeText(group.totalVolume, compact: true))",
                        "\(group.totalReps) повт. • объём \(gymVolumeText(group.totalVolume, compact: true))"
                    )
                )
                .font(.caption)
                .foregroundStyle(GymTheme.textSecondary)

                Divider()

                ForEach(Array(group.entries.enumerated()), id: \.element.id) { index, entry in
                    setRow(entry, index: index)
                    if index < group.entries.count - 1 {
                        Divider().opacity(0.55)
                    }
                }
            }
        }
    }

    private func setRow(_ entry: ExerciseHistoryEntry, index: Int) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                Text(t("Set \(index + 1)", "Підхід \(index + 1)", "Подход \(index + 1)"))
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: 4)
                Text(formatWeight(entry.weight))
                Text(t("\(entry.reps) \(entry.reps == 1 ? "rep" : "reps")", "\(entry.reps) повт.", "\(entry.reps) повт."))
            }
            VStack(alignment: .leading, spacing: 8) {
                Text(t("Set \(index + 1)", "Підхід \(index + 1)", "Подход \(index + 1)"))
                    .font(.subheadline.weight(.semibold))
                Text("\(formatWeight(entry.weight)) • \(t("\(entry.reps) \(entry.reps == 1 ? "rep" : "reps")", "\(entry.reps) повт.", "\(entry.reps) повт."))")
                    .font(.subheadline)
            }
        }
        .foregroundStyle(GymTheme.textPrimary)
        .accessibilityElement(children: .contain)
    }

    private var noExerciseState: some View {
        GymPanel {
            GymContentUnavailableView {
                Label(t("No exercises yet", "Ще немає вправ", "Упражнений ещё нет"), systemImage: "dumbbell")
            } description: {
                Text(t("Create an exercise and log a workout first.", "Спочатку створіть вправу й запишіть тренування.", "Сначала создайте упражнение и запишите тренировку."))
            } actions: {
                Button(action: onStartWorkout) {
                    Text(t("Start workout", "Почати тренування", "Начать тренировку"))
                }
                .buttonStyle(GymPrimaryButtonStyle())
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var appLocale: Locale {
        AppLanguage(rawValue: languageCode)?.locale ?? AppLanguage.english.locale
    }

    private var sortedExercises: [Exercise] {
        store.exercises.sorted {
            gymExerciseName($0).localizedCaseInsensitiveCompare(gymExerciseName($1)) == .orderedAscending
        }
    }

    private var selectedExercise: Exercise? {
        selectedExerciseID.flatMap(store.exercise(id:))
    }

    private var selectedMonth: Date {
        calendar.date(byAdding: .month, value: monthOffset, to: referenceDate) ?? referenceDate
    }

    private var selectedMonthInterval: DateInterval {
        calendar.dateInterval(of: .month, for: selectedMonth) ??
            DateInterval(start: calendar.startOfDay(for: selectedMonth), duration: 1)
    }

    private var previousMonthInterval: DateInterval {
        let previous = calendar.date(byAdding: .month, value: -1, to: selectedMonth) ?? selectedMonth
        return calendar.dateInterval(of: .month, for: previous) ??
            DateInterval(start: calendar.startOfDay(for: previous), duration: 1)
    }

    /// Replays the whole history of the selected exercise off the main actor; a newer
    /// request cancels an older one so a stale result never lands.
    private func refreshPersonalRecords() {
        personalRecordsTask?.cancel()
        guard let exerciseID = selectedExerciseID else {
            personalRecords = []
            return
        }
        let history = store.exerciseHistory(exerciseID: exerciseID)
        personalRecordsTask = Task {
            let events = await Task.detached(priority: .userInitiated) {
                PersonalRecordHistory.replay(history)
            }.value
            guard !Task.isCancelled else { return }
            personalRecords = events
        }
    }

    private static let collapsedPersonalRecordCount = 5

    @ViewBuilder
    private var personalRecordsCard: some View {
        if !personalRecords.isEmpty {
            let visible = showsAllPersonalRecords
                ? personalRecords
                : Array(personalRecords.prefix(Self.collapsedPersonalRecordCount))
            GymPanel {
                VStack(alignment: .leading, spacing: 8) {
                    Text(t("Personal records", "Особисті рекорди", "Личные рекорды"))
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)

                    ForEach(Array(visible.enumerated()), id: \.element.id) { index, record in
                        if index > 0 { Divider().opacity(0.55) }
                        personalRecordRow(record)
                    }

                    if personalRecords.count > Self.collapsedPersonalRecordCount {
                        Button {
                            showsAllPersonalRecords.toggle()
                        } label: {
                            Text(showsAllPersonalRecords
                                 ? t("Show less", "Показати менше", "Показать меньше")
                                 : t("Show all", "Показати всі", "Показать все"))
                                .font(.subheadline.weight(.semibold))
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(GymTheme.primary)
                        .frame(minHeight: 44, alignment: .leading)
                    }
                }
            }
        }
    }

    private func personalRecordRow(_ record: PersonalRecordHistoryEvent) -> some View {
        let kindLabel = record.kind == .weight
            ? t("Weight PR", "Рекорд ваги", "Рекорд веса")
            : t("Estimated 1RM PR", "Рекорд розрахункового 1ПМ", "Рекорд расчётного 1ПМ")
        let value = "\(formatWeight(record.weight)) × \(record.reps)"
        return HStack(spacing: 12) {
            Image(systemName: "trophy.fill")
                .font(.subheadline)
                .foregroundStyle(GymTheme.primary)
                .frame(width: 20)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(gymShortDate(record.date))
                    .font(.subheadline)
                    .foregroundStyle(GymTheme.textPrimary)
                Text(kindLabel)
                    .font(.caption)
                    .foregroundStyle(GymTheme.textSecondary)
            }
            Spacer(minLength: 8)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(GymTheme.textPrimary)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private func makeSnapshot() -> ExerciseProgressSnapshot {
        guard let selectedExerciseID else { return .empty }
        return ExerciseProgressSnapshot(
            fullHistory: store.exerciseHistory(exerciseID: selectedExerciseID),
            monthInterval: selectedMonthInterval,
            previousMonthInterval: previousMonthInterval
        )
    }

    private func spotlightSubtitle(_ snapshot: ExerciseProgressSnapshot) -> String {
        let sessionsPhrase = gymCount(
            snapshot.progressPoints.count,
            englishOne: "session",
            englishMany: "sessions",
            ukrainianOne: "тренування",
            ukrainianFew: "тренування",
            ukrainianMany: "тренувань",
            languageCode: languageCode
        )
        return gymText(
            "\(sessionsPhrase) in the selected month.",
            "\(sessionsPhrase) у вибраному місяці.",
            "\(sessionsPhrase) в выбранном месяце.",
            languageCode: languageCode
        )
    }

    private func weightDeltaLabel(_ snapshot: ExerciseProgressSnapshot) -> String {
        deltaLabel(
            current: snapshot.bestWeight,
            previous: snapshot.previousMonthPoints.map(\.maxWeight).max(),
            unit: t("kg", "кг", "кг"),
            metric: t("best weight", "найкраща вага", "лучший вес")
        )
    }

    private func volumeDeltaLabel(_ snapshot: ExerciseProgressSnapshot) -> String {
        deltaLabel(
            current: snapshot.monthHistory.isEmpty ? nil : snapshot.totalVolume,
            previous: snapshot.previousMonthHistory.isEmpty ? nil : snapshot.previousVolume,
            unit: t("volume", "обсягу", "объёма"),
            metric: t("volume", "обсяг", "объём")
        )
    }

    private func muscleContributions(for exercise: Exercise) -> [ExerciseMuscleContribution] {
        let manual = MuscleMappingEngine.manualContributionMap(from: store.muscleMappings)
        let labelByID = Dictionary(
            uniqueKeysWithValues: MuscleMappingEngine.muscleDefinitions.map { definition in
                (
                    definition.id,
                    gymText(definition.titleEn, definition.titleUk, definition.titleRu, languageCode: languageCode)
                )
            }
        )
        return MuscleMappingEngine.contributions(for: exercise.name, manualMappings: manual)
            .map {
                ExerciseMuscleContribution(
                    id: $0.muscleID,
                    label: labelByID[$0.muscleID] ?? $0.muscleID,
                    weight: $0.weight
                )
            }
            .sorted { $0.weight > $1.weight }
    }

    private func deltaLabel(
        current: Double?,
        previous: Double?,
        unit: String,
        metric: String
    ) -> String {
        guard let current else {
            return t("No \(metric) in this month", "Немає показника «\(metric)» цього місяця", "Нет показателя «\(metric)» в этом месяце")
        }
        guard let previous else {
            return t("First month for \(metric)", "Перший місяць для «\(metric)»", "Первый месяц для «\(metric)»")
        }
        let delta = current - previous
        if abs(delta) < 0.05 {
            return t("No change vs prior month", "Без змін до попереднього місяця", "Как в прошлом месяце")
        }
        let prefix = delta > 0 ? "+" : "−"
        return t(
            "\(prefix)\(formatNumber(abs(delta))) \(unit) vs prior month",
            "\(prefix)\(formatNumber(abs(delta))) \(unit) до попереднього місяця",
            "\(prefix)\(formatNumber(abs(delta))) \(unit) к прошлому месяцу"
        )
    }

    private func selectDefaultExerciseIfNeeded() {
        guard !store.exercises.isEmpty else {
            selectedExerciseID = nil
            return
        }
        if let selectedExerciseID,
           store.exercises.contains(where: { $0.id == selectedExerciseID }) {
            // Keep an explicit pick; re-derive only while the default is in use.
            guard !userPickedExercise else { return }
        }
        selectedExerciseID = ProgressDefaultExercise.id(
            workouts: store.workouts,
            sortedExercises: sortedExercises
        )
    }

    private func formatWeight(_ value: Double) -> String {
        "\(formatDecimal(value, maximumFractionDigits: 1)) \(t("kg", "кг", "кг"))"
    }

    private func formatNumber(_ value: Double) -> String {
        value.formatted(
            .number
                .locale(appLocale)
                .notation(.compactName)
                .precision(.fractionLength(0 ... 1))
        )
    }

    private func formatDecimal(_ value: Double, maximumFractionDigits: Int) -> String {
        value.formatted(
            .number
                .locale(appLocale)
                .precision(.fractionLength(0 ... maximumFractionDigits))
        )
    }

    private func t(_ english: String, _ ukrainian: String, _ russian: String) -> String {
        gymText(english, ukrainian, russian, languageCode: languageCode)
    }
}

@MainActor
private struct ProgressExerciseSelectorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: WorkoutStore
    @Binding var selectedExerciseID: UUID?

    @State private var searchText = ""

    let languageCode: String

    private var sessionCounts: [UUID: Int] {
        Dictionary(
            uniqueKeysWithValues: store.exercises.map { exercise in
                (exercise.id, store.progressStats(exerciseID: exercise.id).sessionCount)
            }
        )
    }

    private var filteredExercises: [Exercise] {
        ExerciseFilterEngine.filtered(
            exercises: store.exercises,
            query: searchText,
            bodyFilter: .all,
            muscleFilter: nil,
            favoritesOnly: false,
            sortMode: .name,
            muscleMappings: store.muscleMappings,
            sessionCounts: sessionCounts
        )
    }

    var body: some View {
        NavigationStack {
            List {
                if filteredExercises.isEmpty {
                    GymContentUnavailableView.search(text: searchText)
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                } else {
                    ForEach(filteredExercises) { exercise in
                        exerciseRow(exercise)
                    }
                }
            }
            .listStyle(.plain)
            .searchable(
                text: $searchText,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: gymText(
                    "Search exercises",
                    "Пошук вправ",
                    "Поиск упражнений",
                    languageCode: languageCode
                )
            )
            .navigationTitle(gymText(
                "Choose exercise",
                "Обрати вправу",
                "Выбрать упражнение",
                languageCode: languageCode
            ))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(gymText(
                        "Cancel",
                        "Скасувати",
                        "Отмена",
                        languageCode: languageCode
                    )) {
                        dismiss()
                    }
                }
            }
        }
        .gymSheetPresentation()
    }

    private func exerciseRow(_ exercise: Exercise) -> some View {
        HStack(spacing: 12) {
            ExerciseMediaButton(
                rawExerciseName: exercise.name,
                catalogKey: exercise.catalogKey,
                exerciseID: exercise.id,
                ownerKey: store.accountStorageKey
            )

            Button {
                selectedExerciseID = exercise.id
                dismiss()
            } label: {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(gymExerciseName(exercise))
                            .font(.headline)
                            .foregroundStyle(GymTheme.textPrimary)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)

                        if let reason = ExerciseFilterEngine.localizedMatchReason(
                            for: exercise,
                            query: searchText,
                            muscleMappings: store.muscleMappings,
                            languageCode: languageCode
                        ) {
                            Text(reason)
                                .font(.caption)
                                .foregroundStyle(GymTheme.textSecondary)
                                .multilineTextAlignment(.leading)
                        } else {
                            Text(gymText(
                                "\(sessionCounts[exercise.id, default: 0]) \(sessionCounts[exercise.id, default: 0] == 1 ? "session" : "sessions")",
                                "Тренувань: \(sessionCounts[exercise.id, default: 0])",
                                "Тренировок: \(sessionCounts[exercise.id, default: 0])",
                                languageCode: languageCode
                            ))
                            .font(.caption)
                            .foregroundStyle(GymTheme.textSecondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    if selectedExerciseID == exercise.id {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.title3)
                            .foregroundStyle(GymTheme.primary)
                            .accessibilityHidden(true)
                    } else {
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(GymTheme.textSecondary)
                            .accessibilityHidden(true)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(gymExerciseName(exercise))
            .accessibilityValue(gymText(
                "\(sessionCounts[exercise.id, default: 0]) \(sessionCounts[exercise.id, default: 0] == 1 ? "session" : "sessions")",
                "Тренувань: \(sessionCounts[exercise.id, default: 0])",
                "Тренировок: \(sessionCounts[exercise.id, default: 0])",
                languageCode: languageCode
            ))
            .accessibilityAddTraits(selectedExerciseID == exercise.id ? .isSelected : [])
        }
        .padding(.vertical, 4)
    }
}

private struct ExerciseMuscleContribution: Identifiable, Hashable {
    let id: String
    let label: String
    let weight: Double
}

struct ExerciseProgressPoint: Identifiable, Hashable {
    var id: UUID { workoutID }

    let workoutID: UUID
    let date: Date
    let maxWeight: Double
    let totalVolume: Double
    let totalReps: Int
    /// Best estimated 1RM among this session's sets; nil when no set has a positive weight.
    let estimatedOneRepMax: Double?

    static func make(from history: [ExerciseHistoryEntry]) -> [ExerciseProgressPoint] {
        Dictionary(grouping: history, by: \.workoutID)
            .values
            .compactMap { entries in
                guard let first = entries.first else { return nil }
                return ExerciseProgressPoint(
                    workoutID: first.workoutID,
                    date: first.sessionDate,
                    maxWeight: entries.map(\.weight).max() ?? 0,
                    totalVolume: entries.reduce(0) { $0 + $1.volume },
                    totalReps: entries.reduce(0) { $0 + $1.reps },
                    estimatedOneRepMax: sessionEstimatedOneRepMax(entries)
                )
            }
            .sorted { $0.date < $1.date }
    }

    /// Best estimated 1RM among one session's sets, from the shared `GymOneRepMax` formula.
    /// A set without a positive weight (0 kg, bodyweight) has no estimate.
    static func sessionEstimatedOneRepMax(_ entries: [ExerciseHistoryEntry]) -> Double? {
        entries
            .filter { $0.weight > 0 }
            .map { GymOneRepMax.estimate(weight: $0.weight, reps: $0.reps) }
            .max()
    }

    /// Sessions of the latest `window` with an estimated 1RM, oldest first. Empty when fewer
    /// than two have one, because a trend needs two sessions.
    static func oneRepMaxSeries(in points: [ExerciseProgressPoint], window: Int = 8) -> [ExerciseProgressPoint] {
        let withEstimate = points.suffix(window).filter { $0.estimatedOneRepMax != nil }
        return withEstimate.count >= 2 ? withEstimate : []
    }

    /// Best estimated 1RM across every given session (the whole month, not just the chart window).
    static func bestOneRepMax(in points: [ExerciseProgressPoint]) -> Double? {
        points.compactMap(\.estimatedOneRepMax).max()
    }

    /// Heaviest set across every given session (the whole month, not just the chart window).
    static func peakWeight(in points: [ExerciseProgressPoint]) -> Double {
        points.map(\.maxWeight).max() ?? 0
    }
}

/// Everything the progress screen derives from the selected exercise's history
/// and month, computed once per render.
private struct ExerciseProgressSnapshot {
    /// Every session of the exercise, not only the shown month.
    let sessionDates: [Date]
    let monthHistory: [ExerciseHistoryEntry]
    let previousMonthHistory: [ExerciseHistoryEntry]
    let progressPoints: [ExerciseProgressPoint]
    let previousMonthPoints: [ExerciseProgressPoint]
    let historyGroups: [ExerciseHistoryGroup]
    let totalReps: Int
    let totalVolume: Double
    let previousVolume: Double
    let bestWeight: Double?
    let averageMaximumWeight: Double?
    let allTimeBestWeight: Double?

    static let empty = ExerciseProgressSnapshot(
        fullHistory: [],
        monthInterval: DateInterval(start: .distantPast, duration: 0),
        previousMonthInterval: DateInterval(start: .distantPast, duration: 0)
    )

    init(
        fullHistory: [ExerciseHistoryEntry],
        monthInterval: DateInterval,
        previousMonthInterval: DateInterval
    ) {
        let month = fullHistory.filter { monthInterval.contains($0.sessionDate) }
        let previous = fullHistory.filter { previousMonthInterval.contains($0.sessionDate) }
        let points = ExerciseProgressPoint.make(from: month)
        sessionDates = fullHistory.map(\.sessionDate)
        monthHistory = month
        previousMonthHistory = previous
        progressPoints = points
        previousMonthPoints = ExerciseProgressPoint.make(from: previous)
        historyGroups = Dictionary(grouping: month, by: \.workoutID)
            .values
            .compactMap(ExerciseHistoryGroup.init)
            .sorted { $0.date > $1.date }
        totalReps = month.reduce(0) { $0 + $1.reps }
        totalVolume = month.reduce(0) { $0 + $1.volume }
        previousVolume = previous.reduce(0) { $0 + $1.volume }
        bestWeight = points.map(\.maxWeight).max()
        averageMaximumWeight = points.isEmpty
            ? nil
            : points.reduce(0) { $0 + $1.maxWeight } / Double(points.count)
        allTimeBestWeight = fullHistory.map(\.weight).max()
    }
}

private struct ExerciseHistoryGroup: Identifiable {
    var id: UUID { workoutID }

    let workoutID: UUID
    let date: Date
    let entries: [ExerciseHistoryEntry]

    init?(_ entries: [ExerciseHistoryEntry]) {
        guard let first = entries.first else { return nil }
        self.workoutID = first.workoutID
        self.date = first.sessionDate
        self.entries = entries.sorted { $0.setOrderIndex < $1.setOrderIndex }
    }

    var totalReps: Int { entries.reduce(0) { $0 + $1.reps } }
    var totalVolume: Double { entries.reduce(0) { $0 + $1.volume } }
}

/// Trend between the first and last chart point. One point has nothing to compare against,
/// so it is "none" rather than "steady".
enum ExerciseProgressTrend: Equatable {
    case none
    case steady
    case change(Double)

    static func classify(start: Double?, end: Double?, pointCount: Int) -> ExerciseProgressTrend {
        guard pointCount >= 2, let start, let end else { return .none }
        let delta = end - start
        return abs(delta) < 0.05 ? .steady : .change(delta)
    }
}

private struct ExerciseProgressChartsCard: View {
    let points: [ExerciseProgressPoint]
    let languageCode: String
    let locale: Locale

    private var chartPoints: [ExerciseProgressPoint] { Array(points.suffix(8)) }
    private var oneRepMaxPoints: [ExerciseProgressPoint] { ExerciseProgressPoint.oneRepMaxSeries(in: points) }
    private var latestPointID: UUID? { chartPoints.last?.id }

    var body: some View {
        GymPanel(highlighted: true) {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(t("Visual Trends", "Візуальні тренди", "Визуальные тренды"))
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    Text(chartsSubtitle)
                        .font(.caption)
                        .foregroundStyle(GymTheme.textSecondary)
                }

                if chartPoints.isEmpty {
                    Text(t("No chart data", "Немає даних для графіка", "Нет данных для графика"))
                        .font(.subheadline)
                        .foregroundStyle(GymTheme.textSecondary)
                } else {
                    weightChart
                    volumeChart
                    if !oneRepMaxPoints.isEmpty {
                        oneRepMaxChart
                    }

                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 130), spacing: 8)],
                        spacing: 8
                    ) {
                        GymMetricTile(
                            label: t("Peak weight", "Пікова вага", "Пиковый вес"),
                            value: formatWeight(ExerciseProgressPoint.peakWeight(in: points))
                        )
                        GymMetricTile(
                            label: t("Avg volume", "Сер. обсяг", "Сред. объём"),
                            value: formatNumber(
                                chartPoints.reduce(0) { $0 + $1.totalVolume } /
                                    Double(max(1, chartPoints.count))
                            )
                        )
                        if let bestOneRepMax = ExerciseProgressPoint.bestOneRepMax(in: points) {
                            GymMetricTile(
                                label: t("Best est. 1RM", "Найкр. розрах. 1ПМ", "Лучш. расчётный 1ПМ"),
                                value: formatWeight(bestOneRepMax)
                            )
                        }
                    }
                }
            }
        }
    }

    private var weightChart: some View {
        lineChart(
            title: t("Max Weight Trend", "Тренд максимальної ваги", "Динамика максимального веса"),
            trendLabel: weightTrendLabel,
            valueName: t("Max weight", "Максимальна вага", "Максимальный вес"),
            chartLabel: t("Maximum weight chart", "Графік максимальної ваги", "График максимального веса"),
            points: chartPoints,
            value: \.maxWeight
        )
    }

    private var oneRepMaxChart: some View {
        lineChart(
            title: t("Estimated 1RM", "Розрахунковий 1ПМ", "Расчётный 1ПМ"),
            trendLabel: oneRepMaxTrendLabel,
            valueName: t("Estimated 1RM", "Розрахунковий 1ПМ", "Расчётный 1ПМ"),
            chartLabel: t("Estimated 1RM chart", "Графік розрахункового 1ПМ", "График расчётного 1ПМ"),
            points: oneRepMaxPoints,
            value: { $0.estimatedOneRepMax ?? 0 }
        )
    }

    private func lineChart(
        title: String,
        trendLabel: String,
        valueName: String,
        chartLabel: String,
        points: [ExerciseProgressPoint],
        value: @escaping (ExerciseProgressPoint) -> Double
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline.weight(.semibold))
            Text(trendLabel)
                .font(.caption)
                .foregroundStyle(GymTheme.textSecondary)

            Chart(points) { point in
                AreaMark(
                    x: .value(t("Session", "Тренування", "Тренировка"), point.date),
                    yStart: .value(t("Baseline", "Основа", "Базовый уровень"), 0),
                    yEnd: .value(valueName, value(point))
                )
                .foregroundStyle(GymTheme.primary.opacity(0.1))

                LineMark(
                    x: .value(t("Session", "Тренування", "Тренировка"), point.date),
                    y: .value(valueName, value(point))
                )
                .interpolationMethod(.catmullRom)
                .foregroundStyle(GymTheme.primary)
                .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))

                PointMark(
                    x: .value(t("Session", "Тренування", "Тренировка"), point.date),
                    y: .value(valueName, value(point))
                )
                .foregroundStyle(GymTheme.heroAccent)
                .symbolSize(point.id == points.last?.id ? 75 : 40)
                .accessibilityLabel(gymFormattedDate(point.date, date: .long, time: .omitted))
                .accessibilityValue(formatWeight(value(point)))
            }
            .chartYScale(domain: .automatic(includesZero: true))
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: min(4, points.count))) {
                    AxisGridLine().foregroundStyle(GymTheme.outline.opacity(0.25))
                    AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading) {
                    AxisGridLine().foregroundStyle(GymTheme.outline.opacity(0.25))
                    AxisValueLabel()
                }
            }
            .frame(minHeight: 210)
            .environment(\.locale, locale)
            .accessibilityLabel(chartLabel)
            .accessibilityValue(trendLabel)
        }
    }

    private var volumeChart: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(t("Volume by Session", "Обсяг по тренуваннях", "Объём по тренировкам"))
                .font(.subheadline.weight(.semibold))
            Text(volumeTrendLabel)
                .font(.caption)
                .foregroundStyle(GymTheme.textSecondary)

            Chart(chartPoints) { point in
                BarMark(
                    x: .value(t("Session", "Тренування", "Тренировка"), point.date),
                    y: .value(t("Volume", "Обсяг", "Объём"), point.totalVolume)
                )
                .foregroundStyle(
                    point.id == latestPointID
                        ? GymTheme.heroAccent
                        : GymTheme.heroAccent.opacity(0.45)
                )
                .cornerRadius(7)
                .accessibilityLabel(gymFormattedDate(point.date, date: .long, time: .omitted))
                .accessibilityValue(
                    t(
                        "\(gymVolumeText(point.totalVolume, compact: true)) volume, \(point.totalReps) \(point.totalReps == 1 ? "rep" : "reps")",
                        "обсяг \(gymVolumeText(point.totalVolume, compact: true)), \(point.totalReps) повт.",
                        "объём \(gymVolumeText(point.totalVolume, compact: true)), \(point.totalReps) повт."
                    )
                )
            }
            .chartYScale(domain: .automatic(includesZero: true))
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: min(4, chartPoints.count))) {
                    AxisGridLine().foregroundStyle(GymTheme.outline.opacity(0.25))
                    AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading) {
                    AxisGridLine().foregroundStyle(GymTheme.outline.opacity(0.25))
                    AxisValueLabel()
                }
            }
            .frame(minHeight: 210)
            .environment(\.locale, locale)
            .accessibilityLabel(t("Session volume chart", "Графік обсягу тренувань", "График объёма по тренировкам"))
            .accessibilityValue(volumeTrendLabel)
        }
    }

    private var weightTrendLabel: String {
        trendLabel(
            start: chartPoints.first?.maxWeight,
            end: chartPoints.last?.maxWeight,
            unit: t("kg", "кг", "кг")
        )
    }

    private var oneRepMaxTrendLabel: String {
        trendLabel(
            start: oneRepMaxPoints.first?.estimatedOneRepMax,
            end: oneRepMaxPoints.last?.estimatedOneRepMax,
            unit: t("kg", "кг", "кг"),
            pointCount: oneRepMaxPoints.count
        )
    }

    private var volumeTrendLabel: String {
        trendLabel(
            start: chartPoints.first?.totalVolume,
            end: chartPoints.last?.totalVolume,
            unit: t("volume", "обсягу", "объёма")
        )
    }

    private func trendLabel(start: Double?, end: Double?, unit: String, pointCount: Int? = nil) -> String {
        switch ExerciseProgressTrend.classify(start: start, end: end, pointCount: pointCount ?? chartPoints.count) {
        case .none:
            return t("No trend yet", "Тренду ще немає", "Пока нет тренда")
        case .steady:
            return t("Holding steady", "Стабільно", "Стабильно")
        case let .change(delta):
            let prefix = delta > 0 ? "+" : "−"
            return t(
                "\(prefix)\(formatNumber(abs(delta))) \(unit) vs first session",
                "\(prefix)\(formatNumber(abs(delta))) \(unit) до першого тренування",
                "\(prefix)\(formatNumber(abs(delta))) \(unit) к первой тренировке"
            )
        }
    }

    private func formatWeight(_ value: Double) -> String {
        "\(value.formatted(.number.locale(locale).precision(.fractionLength(0 ... 1)))) \(t("kg", "кг", "кг"))"
    }

    private func formatNumber(_ value: Double) -> String {
        value.formatted(
            .number
                .locale(locale)
                .notation(.compactName)
                .precision(.fractionLength(0 ... 1))
        )
    }

    private func t(_ english: String, _ ukrainian: String, _ russian: String) -> String {
        gymText(english, ukrainian, russian, languageCode: languageCode)
    }

    private var chartsSubtitle: String {
        let sessionsPhrase = gymCount(
            chartPoints.count,
            englishOne: "session",
            englishMany: "sessions",
            ukrainianOne: "тренування",
            ukrainianFew: "тренування",
            ukrainianMany: "тренувань",
            languageCode: languageCode
        )
        return gymText(
            "Last \(sessionsPhrase) in the selected month.",
            "Останні \(sessionsPhrase) у вибраному місяці.",
            "Последние \(sessionsPhrase) в выбранном месяце.",
            languageCode: languageCode
        )
    }
}
