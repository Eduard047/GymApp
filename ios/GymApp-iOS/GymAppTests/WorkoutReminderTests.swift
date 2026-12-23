import UserNotifications
import XCTest
@testable import GymApp

/// Runs shared/workout-reminders-v1.json (the same cases the Android suite runs) plus the iPhone
/// store, scheduler and account handling of workout reminders.
@MainActor
final class WorkoutReminderTests: XCTestCase {
    // MARK: Shared vectors

    private struct Fixture: Decodable {
        struct Case: Decodable {
            let name: String
            let zone: String
            let now: String
            let weekdays: [Int]
            let hour: Int
            let minute: Int
            let trainedToday: Bool
            let count: Int
            let first: [String]
            let last: String?
        }

        let horizonDays: Int
        let defaultHour: Int
        let defaultMinute: Int
        let defaultWeekdaysByWorkoutsPerWeek: [String: [Int]]
        let cases: [Case]
    }

    private func loadFixture() throws -> Fixture {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("shared/workout-reminders-v1.json")
        return try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
    }

    private func calendar(zone: String) throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: zone))
        return calendar
    }

    private func date(_ value: String) throws -> Date {
        try XCTUnwrap(ISO8601DateFormatter().date(from: value), value)
    }

    func testSharedScheduleVectors() throws {
        let fixture = try loadFixture()
        XCTAssertEqual(fixture.horizonDays, WorkoutReminderSchedule.horizonDays)
        XCTAssertEqual(fixture.defaultHour, WorkoutReminderSchedule.defaultHour)
        XCTAssertEqual(fixture.defaultMinute, WorkoutReminderSchedule.defaultMinute)
        XCTAssertEqual(
            Dictionary(uniqueKeysWithValues: fixture.defaultWeekdaysByWorkoutsPerWeek.map { (Int($0.key)!, $0.value) }),
            WorkoutReminderSchedule.defaultWeekdaysByWorkoutsPerWeek
        )
        XCTAssertFalse(fixture.cases.isEmpty)
        for item in fixture.cases {
            let dates = WorkoutReminderSchedule.dates(
                weekdays: item.weekdays,
                hour: item.hour,
                minute: item.minute,
                now: try date(item.now),
                trainedToday: item.trainedToday,
                calendar: try calendar(zone: item.zone)
            )
            XCTAssertEqual(dates.count, item.count, item.name)
            XCTAssertEqual(Array(dates.prefix(item.first.count)), try item.first.map(date), item.name)
            XCTAssertEqual(dates.last, try item.last.map(date), item.name)
        }
    }

    // MARK: Weekdays and defaults

    func testWeekdayNumberingMapsSundayFirstToISO() {
        XCTAssertEqual((1 ... 7).map { WorkoutReminderSchedule.isoWeekday(calendarWeekday: $0) }, [7, 1, 2, 3, 4, 5, 6])
        XCTAssertEqual((1 ... 7).map { WorkoutReminderSchedule.calendarWeekday(isoWeekday: $0) }, [2, 3, 4, 5, 6, 7, 1])
    }

    private func program(status: String, weekdays: [Int]) -> TrainingProgram {
        TrainingProgram(
            id: UUID(),
            createdAt: Date(),
            days: weekdays.count,
            goal: "test",
            status: status,
            slots: [],
            selectedWeekdays: weekdays
        )
    }

    func testFirstEnableUsesActiveProgramElseSharedDefaultAndNeverOverwritesASavedChoice() {
        // Program numbering: 1 = Sunday, 3 = Tuesday, 7 = Saturday.
        let active = program(status: "active", weekdays: [1, 3, 7])
        XCTAssertEqual(
            WorkoutReminderSettings.enabling(nil, program: active, workoutsPerWeek: 3),
            WorkoutReminderSettings(enabled: true, weekdays: [2, 6, 7], hour: 18, minute: 0)
        )
        XCTAssertEqual(
            WorkoutReminderSettings.enabling(nil, program: program(status: "paused", weekdays: [1]), workoutsPerWeek: 4)
                .weekdays,
            [1, 2, 4, 5]
        )
        XCTAssertEqual(
            WorkoutReminderSettings.enabling(nil, program: nil, workoutsPerWeek: 2).weekdays,
            [1, 4]
        )
        let saved = WorkoutReminderSettings(enabled: false, weekdays: [5], hour: 7, minute: 45)
        XCTAssertEqual(
            WorkoutReminderSettings.enabling(saved, program: active, workoutsPerWeek: 3),
            WorkoutReminderSettings(enabled: true, weekdays: [5], hour: 7, minute: 45)
        )
    }

    func testLastSelectedDayCannotBeCleared() {
        let settings = WorkoutReminderSettings(enabled: true, weekdays: [3], hour: 18, minute: 0)
        XCTAssertEqual(settings.toggling(weekday: 3), settings)
        XCTAssertEqual(settings.toggling(weekday: 1).weekdays, [1, 3])
        XCTAssertEqual(settings.toggling(weekday: 1).toggling(weekday: 3).weekdays, [1])
        XCTAssertEqual(settings.toggling(weekday: 9), settings)
    }

    // MARK: Store

    private func temporaryDefaults() -> UserDefaults {
        let name = "WorkoutReminderTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: name) }
        return defaults
    }

    func testStoreIsPerOwner() {
        let store = WorkoutReminderStore(defaults: temporaryDefaults())
        let settings = WorkoutReminderSettings(enabled: true, weekdays: [1, 3], hour: 7, minute: 30)
        XCTAssertNil(store.load(accountStorageKey: "local_a"))
        XCTAssertTrue(store.save(settings, accountStorageKey: "local_a"))
        XCTAssertEqual(store.load(accountStorageKey: "local_a"), settings)
        XCTAssertNil(store.load(accountStorageKey: "local_b"))
        store.clear(accountStorageKey: "local_b")
        XCTAssertEqual(store.load(accountStorageKey: "local_a"), settings)
        store.clear(accountStorageKey: "local_a")
        XCTAssertNil(store.load(accountStorageKey: "local_a"))
    }

    func testCorruptOrOutOfRangeDataReadsAsOff() {
        let defaults = temporaryDefaults()
        let store = WorkoutReminderStore(defaults: defaults)
        let key = WorkoutReminderStore.keyPrefix + "local_a"
        func envelope(_ version: Int = 1, _ weekdays: String = "[1]", _ hour: Int = 18, _ minute: Int = 0) -> String {
            "{\"version\":\(version),\"enabled\":true,\"weekdays\":\(weekdays),\"hour\":\(hour),\"minute\":\(minute)}"
        }
        defaults.set(Data(envelope().utf8), forKey: key)
        XCTAssertNotNil(store.load(accountStorageKey: "local_a"))
        for bad in [
            "not json",
            envelope(2),
            envelope(1, "[]"),
            envelope(1, "[0]"),
            envelope(1, "[8]"),
            envelope(1, "[1,1]"),
            envelope(1, "[1]", 24),
            envelope(1, "[1]", 18, 60),
            envelope(1, "[1]", -1),
            envelope() + String(repeating: " ", count: 600)
        ] {
            defaults.set(Data(bad.utf8), forKey: key)
            XCTAssertNil(store.load(accountStorageKey: "local_a"), bad)
        }
        defaults.set("a string", forKey: key)
        XCTAssertNil(store.load(accountStorageKey: "local_a"))
        XCTAssertFalse(store.save(
            WorkoutReminderSettings(enabled: true, weekdays: [], hour: 18, minute: 0),
            accountStorageKey: "local_a"
        ))
        XCTAssertFalse(store.save(
            WorkoutReminderSettings(enabled: true, weekdays: [1], hour: 18, minute: 0),
            accountStorageKey: " "
        ))
    }

    // MARK: Requests and routing

    private func requests(count: Int) throws -> [UNNotificationRequest] {
        let calendar = try calendar(zone: "Europe/Kyiv")
        let start = try date("2027-05-01T18:00:00+03:00")
        return WorkoutReminderScheduler.requests(
            dates: (0 ..< count).compactMap { calendar.date(byAdding: .day, value: $0, to: start) },
            calendar: calendar,
            languageCode: "en"
        )
    }

    func testRequestsAreOneOffWallClockTriggersWithFixedText() throws {
        let request = try XCTUnwrap(requests(count: 1).first)
        XCTAssertEqual(request.identifier, "gymapp.reminder.2027-05-01")
        XCTAssertEqual(request.content.title, "Workout day")
        XCTAssertEqual(request.content.body, "Open the app when you’re ready to start.")
        let trigger = try XCTUnwrap(request.trigger as? UNCalendarNotificationTrigger)
        XCTAssertFalse(trigger.repeats)
        XCTAssertEqual(trigger.dateComponents.year, 2027)
        XCTAssertEqual(trigger.dateComponents.month, 5)
        XCTAssertEqual(trigger.dateComponents.day, 1)
        XCTAssertEqual(trigger.dateComponents.hour, 18)
        XCTAssertEqual(trigger.dateComponents.minute, 0)
        XCTAssertNil(trigger.dateComponents.timeZone)

        XCTAssertTrue(WorkoutReminderRouting.isReminder(identifier: request.identifier, trigger: trigger))
        XCTAssertFalse(WorkoutReminderRouting.isReminder(identifier: "gymapp.rest.x", trigger: trigger))
        XCTAssertFalse(WorkoutReminderRouting.isReminder(identifier: request.identifier, trigger: nil))
        XCTAssertFalse(ActiveWorkoutDeepLink.isRestNotification(identifier: request.identifier))
        XCTAssertFalse(request.identifier.hasPrefix(NativePushSystemController.notificationIdentifierPrefix))
        XCTAssertEqual(WorkoutReminderRouting.presentationOptions(hasActiveWorkout: true), [])
        XCTAssertEqual(WorkoutReminderRouting.presentationOptions(hasActiveWorkout: false), [.banner, .list, .sound])
    }

    func testReminderTapIsTakenOnce() {
        let now = Date()
        WorkoutReminderRouting.noteTap(now: now)
        // The host app's own tab shell may be listening to the same notification.
        _ = WorkoutReminderRouting.takeTap(now: now)
        XCTAssertFalse(WorkoutReminderRouting.takeTap(now: now))
    }

    // MARK: Scheduler

    private let foreign: Set<String> = ["gymapp.rest.t1", "gymapp.push.v1.a", "other"]

    private func reminderIDs(_ identifiers: Set<String>) -> Set<String> {
        identifiers.filter { $0.hasPrefix(WorkoutReminderScheduler.identifierPrefix) }
    }

    func testOnlyItsOwnPrefixIsRemoved() async throws {
        let center = FakeReminderCenter()
        center.pending = foreign.union(["gymapp.reminder.old"])
        center.delivered = foreign.union(["gymapp.reminder.shown"])
        let scheduler = WorkoutReminderScheduler(center: center)

        await scheduler.replace(with: try requests(count: 2)).value
        XCTAssertEqual(center.pending, foreign.union(["gymapp.reminder.2027-05-01", "gymapp.reminder.2027-05-02"]))
        XCTAssertEqual(center.delivered, foreign.union(["gymapp.reminder.shown"]))

        await scheduler.cancelAll().value
        XCTAssertEqual(center.pending, foreign)
        XCTAssertEqual(center.delivered, foreign)
    }

    func testAtMostTwentyEightAndNothingWithoutPermission() async throws {
        let center = FakeReminderCenter()
        let scheduler = WorkoutReminderScheduler(center: center)
        await scheduler.replace(with: try requests(count: 40)).value
        XCTAssertEqual(center.pending.count, 28)

        for status in [UNAuthorizationStatus.denied, .notDetermined] {
            center.status = status
            await scheduler.replace(with: try requests(count: 3)).value
            XCTAssertTrue(center.pending.isEmpty)
        }
    }

    /// A refresh for the old owner is stuck inside `add` when the account changes.
    func testStaleRefreshCannotAddAfterAnOwnerChange() async throws {
        let center = FakeReminderCenter()
        center.pending = foreign
        let scheduler = WorkoutReminderScheduler(center: center)
        center.suspendsNextAdd = true
        let stale = scheduler.replace(with: try requests(count: 5))
        let suspended = await waitUntil { center.suspendedAdd != nil }
        XCTAssertTrue(suspended)

        let cancel = scheduler.cancelAll()
        center.resumeAdd()
        await stale.value
        await cancel.value

        XCTAssertEqual(center.pending, foreign)
        XCTAssertEqual(center.addedCount, 1)
    }

    /// A queued owner change that is overtaken still clears the old owner's shown reminders.
    func testQueuedDeliveredRemovalSurvivesANewerRefresh() async throws {
        let center = FakeReminderCenter()
        center.delivered = ["gymapp.reminder.shown"]
        let scheduler = WorkoutReminderScheduler(center: center)
        scheduler.cancelAll()
        await scheduler.replace(with: try requests(count: 1)).value
        XCTAssertTrue(center.delivered.isEmpty)
        XCTAssertEqual(center.pending, ["gymapp.reminder.2027-05-01"])
    }

    // MARK: Account handling

    func testRefreshFollowsTrainingStateAndTheActiveOwner() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("reminders-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let defaults = temporaryDefaults()
        let first = AppAccountSession.local(id: "aaaaaaaa-2222-4333-8444-555555555555", displayName: "First")
        let second = AppAccountSession.local(id: "bbbbbbbb-2222-4333-8444-555555555555", displayName: "Second")
        let store = WorkoutReminderStore(defaults: defaults)
        XCTAssertTrue(store.save(
            WorkoutReminderSettings(enabled: true, weekdays: Array(1 ... 7), hour: 23, minute: 59),
            accountStorageKey: first.storageKey
        ))

        let center = FakeReminderCenter()
        center.pending = foreign
        let auth = AuthService(keychain: ReminderTestKeychain(), defaults: defaults)
        try auth.installSessionForTesting(first)
        let appState = try AppState(
            auth: auth,
            defaults: defaults,
            workoutDirectoryURL: directory,
            workoutReminders: WorkoutReminderScheduler(center: center)
        )
        let ready = await waitUntil { appState.isAccountReady }
        XCTAssertTrue(ready)

        // Noon today, so "today" always has a later reminder.
        let now = try XCTUnwrap(Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date()))
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = .current
        let parts = gregorian.dateComponents([.year, .month, .day], from: now)
        let today = String(format: "gymapp.reminder.%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)

        await appState.refreshWorkoutReminders(now: now)?.value
        XCTAssertEqual(reminderIDs(center.pending).count, 28)
        XCTAssertTrue(center.pending.contains(today))

        let exercise = try appState.workoutStore.addExercise(name: "Reminder Lift")
        let workout = try appState.workoutStore.createWorkout(
            date: now,
            exercises: [WorkoutExerciseDraft(exerciseID: exercise.id, sets: [WorkoutSetDraft(weight: 50, reps: 5)])]
        )
        await appState.refreshWorkoutReminders(now: now)?.value
        XCTAssertFalse(center.pending.contains(today))
        XCTAssertEqual(reminderIDs(center.pending).count, 27)

        try appState.workoutStore.deleteWorkout(id: workout.id)
        await appState.refreshWorkoutReminders(now: now)?.value
        XCTAssertTrue(center.pending.contains(today))

        center.delivered = ["gymapp.reminder.shown", "gymapp.rest.t1"]
        // The store rejects a future workout date, and noon may still be ahead.
        try appState.activeWorkoutStore.start(
            workoutDate: Date(),
            note: nil,
            exercises: [ActiveWorkoutExercise(exerciseID: exercise.id, sets: [ActiveWorkoutSet(weight: 50, reps: 5)])],
            workoutStore: appState.workoutStore
        )
        await appState.refreshWorkoutReminders(now: now)?.value
        XCTAssertFalse(center.pending.contains(today))
        XCTAssertEqual(center.delivered, ["gymapp.rest.t1"])
        XCTAssertTrue(WorkoutReminderRouting.presentationOptions(hasActiveWorkout: true).isEmpty)

        // Another profile without settings: nothing of the first owner stays, and it cannot be edited.
        try auth.installSessionForTesting(second)
        let switched = await waitUntil {
            appState.isAccountReady
                && appState.activeAccountStorageKey == second.storageKey
                && self.reminderIDs(center.pending).isEmpty
        }
        XCTAssertTrue(switched)
        XCTAssertFalse(appState.saveWorkoutReminderSettings(
            WorkoutReminderSettings(enabled: true, weekdays: [1], hour: 1, minute: 0),
            accountStorageKey: first.storageKey
        ))
        await appState.refreshWorkoutReminders(now: now)?.value
        XCTAssertTrue(reminderIDs(center.pending).isEmpty)
        XCTAssertTrue(center.pending.isSuperset(of: foreign))

        // Deleting a profile erases its reminder settings.
        XCTAssertTrue(appState.saveWorkoutReminderSettings(
            WorkoutReminderSettings(enabled: true, weekdays: Array(1 ... 7), hour: 23, minute: 59),
            accountStorageKey: second.storageKey
        ))
        let scheduled = await waitUntil { !self.reminderIDs(center.pending).isEmpty }
        XCTAssertTrue(scheduled)
        try await appState.deleteCurrentAccountAndData(
            expectedStorageKey: second.storageKey,
            expectedCloudUserID: nil
        )
        XCTAssertNil(store.load(accountStorageKey: second.storageKey))
        XCTAssertNotNil(store.load(accountStorageKey: first.storageKey))
        let cleared = await waitUntil { self.reminderIDs(center.pending).isEmpty }
        XCTAssertTrue(cleared)
    }

    private func waitUntil(_ condition: () -> Bool) async -> Bool {
        for _ in 0 ..< 500 {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return condition()
    }
}

@MainActor
private final class FakeReminderCenter: RestNotificationCenterClient {
    var status = UNAuthorizationStatus.authorized
    var pending: Set<String> = []
    var delivered: Set<String> = []
    var suspendsNextAdd = false
    private(set) var suspendedAdd: CheckedContinuation<Void, Never>?
    private(set) var addedCount = 0

    func authorizationStatus() async -> UNAuthorizationStatus { status }
    func requestAuthorization() async -> Bool { status == .authorized }

    func add(_ request: UNNotificationRequest) async throws {
        if suspendsNextAdd {
            suspendsNextAdd = false
            await withCheckedContinuation { suspendedAdd = $0 }
            suspendedAdd = nil
        }
        addedCount += 1
        pending.insert(request.identifier)
    }

    func resumeAdd() {
        suspendedAdd?.resume()
    }

    func removePendingNotificationRequests(withIdentifiers identifiers: [String]) {
        pending.subtract(identifiers)
    }

    func removeDeliveredNotifications(withIdentifiers identifiers: [String]) {
        delivered.subtract(identifiers)
    }

    func pendingNotificationIdentifiers() async -> [String] { Array(pending) }
    func deliveredNotificationIdentifiers() async -> [String] { Array(delivered) }
}

private final class ReminderTestKeychain: KeychainStoring {
    private var values: [String: Data] = [:]

    func save(_ data: Data, account: String) throws { values[account] = data }
    func read(account: String) throws -> Data? { values[account] }
    func delete(account: String) throws { values.removeValue(forKey: account) }
}
