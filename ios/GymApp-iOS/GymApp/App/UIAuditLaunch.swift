#if DEBUG
import CryptoKit
import Foundation

// DEBUG-only launch hooks for the local UI-audit capture scripts. Nothing in this
// file (or its call sites) is compiled into Release builds.
//
// Launch arguments (all optional; any `-uiAudit*` argument also skips the intro
// splash and suppresses the first-run tutorial overlay):
//   -uiAuditSeed <absolute path to GymApp backup JSON>
//   -uiAuditRoute <screen_id>            see `UIAuditRoute`
//   -uiAuditLanguage en|ru|uk
// Unknown values are logged once and ignored; the app launches normally.

/// Screen ids understood by `-uiAuditRoute`. Add cases here and handle them in
/// `MainTabShell.applyUIAuditRoute` to expose more screens.
enum UIAuditRoute: String, CaseIterable {
    case today
    case exercises
    case progressOverview = "progress-overview"
    case profile
    case settings
    case workoutDetail = "workout-detail"
    case workoutPlan = "workout-plan"
    case exercisePicker = "exercise-picker"
    case workoutActive = "workout-active"
    case workoutSummary = "workout-summary"
    // Sheets, popovers, and dialogs: the router opens the host screen, which then
    // presents its own route once (see `UIAuditRouter.pendingPresentation`).
    case workoutTemplates = "workout-templates"
    case exerciseReplace = "exercise-replace"
    case workoutShare = "workout-share"
    case workoutActiveMenu = "workout-active-menu"
    case workoutAdaptation = "workout-adaptation"
    case plateCalculator = "plate-calculator"
    case finishExerciseDialog = "finish-exercise-dialog"
    case finishWorkoutDialog = "finish-workout-dialog"
    // Seed an Apple Health workout overlapping the active draft (local audit profile only).
    // watch-overlap-dialog: shows the overlap question directly. finish-workout-overlap: shows
    // "Finish workout?", then runs its Finish action the way the alert button does, so the
    // overlap question opens from inside that alert's action.
    case watchOverlapDialog = "watch-overlap-dialog"
    case finishWorkoutOverlap = "finish-workout-overlap"
    case discardActiveWorkoutDialog = "discard-active-workout-dialog"
    case removeExerciseDialog = "remove-exercise-dialog"
    case deleteSetDialog = "delete-set-dialog"
    case discardPlanDialog = "discard-plan-dialog"
    case clearPlanDialog = "clear-plan-dialog"
    case deleteWorkoutDialog = "delete-workout-dialog"
    case continueWorkoutBar = "continue-workout-bar"
    // Batch B1: Today + Progress. Hosts: `WorkoutsView`, `ProgressHubView` (and the
    // children it embeds), `WeeklyReviewCard`, `ExerciseProgressView`, `AchievementGallery`.
    case todayHistory = "today-history"
    case trainingSettings = "training-settings"
    case weeklyReview = "weekly-review"
    case weeklyTargetEditor = "weekly-target-editor"
    case weeklyEvidence = "weekly-evidence"
    case activityHeatmap = "activity-heatmap"
    case muscleMap = "muscle-map"
    case ranks
    case progressExercises = "progress-exercises"
    case progressExerciseSelector = "progress-exercise-selector"
    case progressGoals = "progress-goals"
    case achievementDetail = "achievement-detail"
    // Batch B2: Exercises, Profile, and the signed-out Auth screen. Hosts:
    // `ExercisesView`, `ProfileView`, `AccountSettingsView`, `AuthView`. The three
    // SwiftUI `Menu` screens (exercise-filters, exercise-actions, language-menu)
    // and the first-run tutorial (`--screenshot-tutorial-step=N`) have no route here.
    case exerciseEditor = "exercise-editor"
    case exerciseHistory = "exercise-history"
    case exerciseMuscleMapping = "exercise-muscle-mapping"
    case exerciseDeleteDialog = "exercise-delete-dialog"
    case accountSettings = "account-settings"
    case accountDeleteDialog = "account-delete-dialog"
    case backupTools = "backup-tools"
    case signIn = "sign-in"
    case offlineProfileSheet = "offline-profile-sheet"

    /// Routes captured on the signed-out Auth screen: the bootstrap seeds the local
    /// "UI Audit" profile (so it appears in the saved-profiles list), then leaves it.
    var requiresSignedOut: Bool { self == .signIn || self == .offlineProfileSheet }
}

/// Hands the requested route from the launch bootstrap (which runs after the
/// optional seed import) to `MainTabShell`. `@Published` replays the current
/// value on subscription, so the shell may appear before or after it is set.
@MainActor
final class UIAuditRouter: ObservableObject {
    static let shared = UIAuditRouter()
    @Published var route: UIAuditRoute?
    /// Sheet/dialog route to present once its host screen (plan editor, active
    /// workout, workout detail, plate button) appears. The host calls `consume`
    /// from a `#if DEBUG` block, waits for the screen to settle, then flips its
    /// own presentation state. Dialogs are only presented, never confirmed.
    /// `@Published` so a host that is already on screen (Today) can react to a
    /// route set after it appeared; subscribers replay the current value.
    @Published var pendingPresentation: UIAuditRoute?

    /// Returns true (and clears the pending route) when it is `route`.
    func consume(_ route: UIAuditRoute) -> Bool {
        guard pendingPresentation == route else { return false }
        pendingPresentation = nil
        return true
    }

    /// Like `consume`, for hosts that serve several routes.
    func consume(anyOf routes: [UIAuditRoute]) -> UIAuditRoute? {
        guard let pending = pendingPresentation, routes.contains(pending) else { return nil }
        pendingPresentation = nil
        return pending
    }
    private init() {}
}

enum UIAuditLaunch {
    static let seedFlag = "-uiAuditSeed"
    static let routeFlag = "-uiAuditRoute"
    static let languageFlag = "-uiAuditLanguage"
    static let documentsSeedFileName = "ui-audit-seed.json"
    static let profileName = "UI Audit"
    private static let seedHashKeyPrefix = "ui-audit.seed-sha256."

    static var arguments: [String] { ProcessInfo.processInfo.arguments }

    /// True when any `-uiAudit*` launch argument is present.
    static var isActive: Bool {
        arguments.contains { $0.hasPrefix("-uiAudit") }
    }

    static func value(for flag: String) -> String? {
        guard let index = arguments.firstIndex(of: flag),
              arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1]
    }

    static func log(_ message: String) {
        NSLog("[ui-audit] %@", message)
    }

    /// Runs from `GymAppIOS.init()`, before any view reads `@AppStorage`.
    /// The language override lives in the volatile argument domain, so it is
    /// never written to the persisted preferences and applies to this launch only.
    static func applyEarlyOverrides() {
        guard isActive else { return }
        guard arguments.contains(languageFlag) else { return }
        guard let raw = value(for: languageFlag),
              AppLanguage(rawValue: raw) != nil else {
            log("ignoring \(languageFlag): expected en|ru|uk")
            return
        }
        let defaults = UserDefaults.standard
        var domain = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
        domain["app-language"] = raw
        defaults.setVolatileDomain(domain, forName: UserDefaults.argumentDomain)
    }

    static func requestedRoute() -> UIAuditRoute? {
        guard arguments.contains(routeFlag) else { return nil }
        guard let raw = value(for: routeFlag), let route = UIAuditRoute(rawValue: raw) else {
            log("ignoring \(routeFlag): unknown screen id; supported: "
                + UIAuditRoute.allCases.map(\.rawValue).joined(separator: ", "))
            return nil
        }
        return route
    }

    static func seedHashKey(storageKey: String) -> String {
        seedHashKeyPrefix + storageKey
    }

    /// Reads the seed through the same bounded reader the Profile import uses.
    /// Falls back to `Documents/ui-audit-seed.json` when the path is unreadable.
    static func readSeed(path: String) -> Data? {
        let limit = BackupImportLimits.standard.maximumFileBytes
        var candidates = [URL(fileURLWithPath: path)]
        if let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            candidates.append(documents.appendingPathComponent(documentsSeedFileName))
        }
        for url in candidates {
            if let data = try? BackupFileReader.read(from: url, maximumBytes: limit) {
                return data
            }
        }
        return nil
    }

    static func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

extension AppState {
    /// DEBUG-only: optional seed import into the local "UI Audit" profile, then
    /// publishes the requested route. Never touches a cloud account or Keychain.
    func bootstrapUIAuditIfRequested() async {
        guard UIAuditLaunch.isActive else { return }
        if UIAuditLaunch.arguments.contains(UIAuditLaunch.seedFlag) {
            await seedUIAuditProfile()
        }
        startQAAuditSeeds()
        if let route = UIAuditLaunch.requestedRoute() {
            if route.requiresSignedOut {
                await leaveUIAuditProfileForAuthRoute(route)
            } else {
                UIAuditRouter.shared.route = route
            }
        }
    }

    /// `sign-in` / `offline-profile-sheet`: signs out of the local "UI Audit" profile
    /// only (its data stays on the device, like Account > Leave profile) so the Auth
    /// screen shows. Never touches a cloud session or another local profile.
    private func leaveUIAuditProfileForAuthRoute(_ route: UIAuditRoute) async {
        if let session = auth.session {
            guard case .local(_, let name) = session, name == UIAuditLaunch.profileName else {
                UIAuditLaunch.log("\(route.rawValue): active session is not the local \"\(UIAuditLaunch.profileName)\" profile; not signed out")
                return
            }
            guard await signOut() else {
                UIAuditLaunch.log("\(route.rawValue): could not leave the local profile")
                return
            }
        }
        if route == .offlineProfileSheet {
            UIAuditRouter.shared.pendingPresentation = route
        }
    }

    private func seedUIAuditProfile() async {
        guard let path = UIAuditLaunch.value(for: UIAuditLaunch.seedFlag) else {
            UIAuditLaunch.log("ignoring \(UIAuditLaunch.seedFlag): missing path")
            return
        }
        guard let data = UIAuditLaunch.readSeed(path: path) else {
            UIAuditLaunch.log("seed unreadable at the given path and in Documents/\(UIAuditLaunch.documentsSeedFileName); launching normally")
            return
        }
        do {
            if auth.session == nil {
                if let saved = auth.savedLocalProfiles.first(where: {
                    $0.displayName == UIAuditLaunch.profileName
                }) {
                    try auth.continueOffline(profileID: saved.id)
                } else {
                    try auth.continueOffline(displayName: UIAuditLaunch.profileName)
                }
            }
            // Only the dedicated local audit profile may be seeded: never a cloud
            // account and never another local profile's data.
            guard let session = auth.session,
                  case .local(_, let name) = session,
                  name == UIAuditLaunch.profileName else {
                UIAuditLaunch.log("active session is not the local \"\(UIAuditLaunch.profileName)\" profile; seed skipped")
                return
            }
            await activate(session)
            guard isAccountReady else {
                UIAuditLaunch.log("account not ready; seed skipped")
                return
            }
            let hash = UIAuditLaunch.sha256Hex(data)
            let hashKey = UIAuditLaunch.seedHashKey(storageKey: session.storageKey)
            if UserDefaults.standard.string(forKey: hashKey) == hash,
               !workoutStore.workouts.isEmpty {
                return
            }
            // Same validation and bounds as Profile > backup > import; replacing
            // makes re-seeding with a regenerated file idempotent.
            _ = try workoutStore.restoreBackup(data: data, activeOwner: backupOwner)
            _ = try? workoutStore.seedBuiltInExercises()
            _ = try? workoutStore.seedDefaultMuscleMappings()
            UserDefaults.standard.set(hash, forKey: hashKey)
        } catch {
            UIAuditLaunch.log("seed import failed: \(gymErrorMessage(error)); launching normally")
        }
    }
}

// MARK: - QA audit 2026-11-24 (wearables): card-state presets and one imported workout

/// DEBUG-only launch arguments for the wearables QA audit:
///   -qaWatches a|b|c|d|e|f   forces the Garmin / Health data / Apple Watch states
///   -qaWatches g             Apple Watch paired, GymApp not installed on it
///   -qaWatches h             Garmin watch linked to another account (Relink row)
///   -qaRelinkDialog 1        with `h`: presents the relink confirmation dialog
///   -qaOpen watches|health|healthapp opens the Watches or Apple Health screen or the HealthApp sheet from Profile
///   -qaHealthImport 1        adds one Apple Health workout through the importer's own store call
enum QAAuditSeed {
    static var watchesPreset: String? { UIAuditLaunch.value(for: "-qaWatches") }
    static var open: String? { UIAuditLaunch.value(for: "-qaOpen") }
    static var wantsHealthImport: Bool { UIAuditLaunch.value(for: "-qaHealthImport") != nil }
    /// -qaScroll devices|bottom|garmin: scrolls Profile / Watches / the plan editor for a screenshot.
    static var scroll: String? { UIAuditLaunch.value(for: "-qaScroll") }
    static var wantsRelinkDialog: Bool { UIAuditLaunch.value(for: "-qaRelinkDialog") != nil }
    /// Set once `-qaOpen` has pushed/presented its target, so it fires once per launch.
    @MainActor static var didOpen = false
}

extension AppState {
    func startQAAuditSeeds() {
        if QAAuditSeed.wantsHealthImport { seedQAHealthImport() }
        guard let preset = QAAuditSeed.watchesPreset else { return }
        Task { @MainActor in
            // Re-applied for ~15 s: a refresh on screen open would overwrite a single write.
            for _ in 0..<60 {
                healthImport.applyQAPreset(preset)
                garminPhoneSync.applyQAPreset(preset)
                watchSync.applyQAPreset(preset)
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
    }

    private func seedQAHealthImport() {
        let language = UserDefaults.standard.string(forKey: "app-language") ?? "en"
        let note = HealthImportRules.buildNote(
            type: "traditionalStrengthTraining",
            durationSeconds: 2_825,
            gymCalories: 356,
            averageHeartRate: 124,
            maximumHeartRate: 158,
            languageCode: language
        )
        guard !workoutStore.workouts.contains(where: { $0.note == note }) else { return }
        do {
            _ = try workoutStore.createImportedActivityWorkout(
                date: Date().addingTimeInterval(-3_600),
                note: note,
                durationSeconds: 2_825,
                gymCalories: 356,
                averageHeartRate: 124,
                maximumHeartRate: 158
            )
        } catch {
            UIAuditLaunch.log("qa health import failed: \(gymErrorMessage(error))")
        }
    }
}
#endif
