import XCTest
@testable import GymApp

/// Runs shared/home-widget-v1.json (the same display cases the Android suite runs) plus the
/// iPhone snapshot file, publisher, links and account handling.
@MainActor
final class HomeWidgetTests: XCTestCase {
    private struct Fixture: Decodable {
        struct Snapshot: Decodable {
            let trainedEpochDays: [Int64]
            let weeklyTarget: Int
            let nextTitle: String?
            let active: Bool
            let savedEpochDay: Int64
            let titleTodayOnly: Bool?
        }
        struct Expected: Decodable {
            let state: String
            let trainedWeekdays: [Int]?
            let trained: Int?
            let target: Int?
            let nextTitle: String?
            let doneToday: Bool?
        }
        struct Case: Decodable {
            let name: String
            let todayEpochDay: Int64
            let snapshot: Snapshot?
            let expected: Expected
        }
        let version: Int
        let nextWorkoutMaximumAgeDays: Int64
        let cases: [Case]
    }

    private func temporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("home-widget-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        return directory
    }

    private func defaults() throws -> UserDefaults {
        let suite = "home-widget-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: suite) }
        return defaults
    }

    private func week(title: String? = "Legs", target: Int = 4, days: [Int64] = [20_808]) -> HomeWidgetSnapshot {
        HomeWidgetSnapshot(language: "en", week: .init(
            trainedEpochDays: days,
            weeklyTarget: target,
            nextTitle: title,
            active: false,
            savedEpochDay: 20_810
        ))
    }

    // MARK: Shared vectors

    func testSharedDisplayCases() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("shared/home-widget-v1.json")
        let fixture = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
        XCTAssertEqual(fixture.version, HomeWidgetSnapshot.version)
        XCTAssertEqual(fixture.nextWorkoutMaximumAgeDays, HomeWidgetDisplay.nextTitleMaximumAgeDays)
        XCTAssertFalse(fixture.cases.isEmpty)
        for item in fixture.cases {
            let week = item.snapshot.map {
                HomeWidgetSnapshot.Week(
                    trainedEpochDays: $0.trainedEpochDays,
                    weeklyTarget: $0.weeklyTarget,
                    nextTitle: $0.nextTitle,
                    active: $0.active,
                    savedEpochDay: $0.savedEpochDay,
                    titleTodayOnly: $0.titleTodayOnly ?? false
                )
            }
            let display = HomeWidgetDisplay.make(week: week, todayEpochDay: item.todayEpochDay)
            let expected = item.expected
            let weekdays = expected.trainedWeekdays ?? []
            XCTAssertEqual(weekdays.count, expected.trained ?? 0, item.name)
            switch display {
            case .signedOut:
                XCTAssertEqual(expected.state, "signedOut", item.name)
                XCTAssertNil(expected.target, item.name)
                XCTAssertNil(expected.nextTitle, item.name)
                XCTAssertNil(expected.doneToday, item.name)
            case let .active(trainedWeekdays, target):
                XCTAssertEqual(expected.state, "active", item.name)
                XCTAssertEqual(trainedWeekdays, weekdays, item.name)
                XCTAssertEqual(target, expected.target, item.name)
                XCTAssertNil(expected.nextTitle, item.name)
                XCTAssertEqual(expected.doneToday, false, item.name)
            case let .week(trainedWeekdays, target, next):
                XCTAssertEqual(expected.state, "week", item.name)
                XCTAssertEqual(trainedWeekdays, weekdays, item.name)
                XCTAssertEqual(target, expected.target, item.name)
                let title: String? = switch next {
                case .todayOnly(let value), .title(let value): value
                case .doneToday, .unknown: nil
                }
                XCTAssertEqual(title, expected.nextTitle, item.name)
                XCTAssertEqual(next == .doneToday, expected.doneToday, item.name)
            }
        }
    }

    func testTitlesAboutTodayOnlyAndTheMissingFlag() throws {
        var snapshot = week(title: "Rest today")
        snapshot.week?.titleTodayOnly = true
        XCTAssertEqual(
            HomeWidgetDisplay.make(week: snapshot.week, todayEpochDay: 20_810),
            .week(trainedWeekdays: [1], target: 4, next: .todayOnly("Rest today"))
        )
        XCTAssertEqual(
            HomeWidgetDisplay.make(week: snapshot.week, todayEpochDay: 20_811),
            .week(trainedWeekdays: [1], target: 4, next: .unknown)
        )

        let legacy = #"{"version":1,"language":"en","week":{"trainedEpochDays":[],"weeklyTarget":4,"active":false,"savedEpochDay":20810}}"#
        let decoded = try JSONDecoder().decode(HomeWidgetSnapshot.self, from: Data(legacy.utf8))
        XCTAssertEqual(decoded.week?.titleTodayOnly, false)
        XCTAssertTrue(decoded.isValid)

        XCTAssertTrue(TodayNextTitle.rest.isTodayOnly)
        XCTAssertTrue(TodayNextTitle.recovery.isTodayOnly)
        XCTAssertFalse(TodayNextTitle.focus(.legs).isTodayOnly)
    }

    func testDaysFollowTheLocalCalendar() throws {
        let kyiv = try XCTUnwrap(TimeZone(identifier: "Europe/Kyiv"))
        let calendar = HomeWidgetCalendar.gregorian(timeZone: kyiv)
        // 00:30 on Monday 2026-12-21 in Kyiv is still Sunday in UTC.
        let date = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-20T22:30:00Z"))
        let day = HomeWidgetCalendar.epochDay(for: date, timeZone: kyiv)
        XCTAssertEqual(day, 20_808)
        XCTAssertEqual(day, calendar.gymEpochDay(for: date))
        XCTAssertEqual(HomeWidgetCalendar.isoWeekday(epochDay: day), 1)

        let dates = HomeWidgetCalendar.timelineDates(now: date, calendar: calendar)
        XCTAssertEqual(dates.count, 9)
        XCTAssertEqual(dates.first, date)
        XCTAssertEqual(
            dates.map { HomeWidgetCalendar.epochDay(for: $0, timeZone: kyiv) },
            Array(20_808 ... 20_816)
        )
        XCTAssertTrue(dates.dropFirst().allSatisfy { calendar.startOfDay(for: $0) == $0 })
    }

    // MARK: File

    func testSnapshotFileRoundTripsAndIsExcludedFromBackup() throws {
        let directory = try temporaryDirectory()
        try HomeWidgetStore.save(week(), directory: directory)
        XCTAssertEqual(HomeWidgetStore.load(directory: directory), week())
        let url = directory.appendingPathComponent(HomeWidgetStore.fileName)
        XCTAssertEqual(try url.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)
        XCTAssertNil(HomeWidgetStore.load(directory: nil))

        let object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        )
        XCTAssertEqual(Set(object.keys), ["version", "language", "week"])
        XCTAssertEqual(
            Set(try XCTUnwrap(object["week"] as? [String: Any]).keys),
            ["trainedEpochDays", "weeklyTarget", "nextTitle", "active", "savedEpochDay", "titleTodayOnly"]
        )
    }

    func testDamagedOrOutOfBoundsFilesReadAsSignedOut() throws {
        let directory = try temporaryDirectory()
        let url = directory.appendingPathComponent(HomeWidgetStore.fileName)
        XCTAssertNil(HomeWidgetStore.load(directory: directory))
        let valid = #"{"version":1,"language":"en","week":null}"#
        for damaged in [
            "",
            "not json",
            "{}",
            valid.replacingOccurrences(of: "\"version\":1", with: "\"version\":2"),
            valid.replacingOccurrences(of: "\"en\"", with: "\"de\""),
            valid + String(repeating: " ", count: HomeWidgetStore.maximumBytes),
        ] {
            try Data(damaged.utf8).write(to: url)
            XCTAssertNil(HomeWidgetStore.load(directory: directory), String(damaged.prefix(60)))
        }
        for invalid in [
            week(title: String(repeating: "a", count: HomeWidgetSnapshot.maximumTitleLength + 1)),
            week(title: ""),
            week(target: 0),
            week(target: 15),
            week(days: [-1]),
            week(days: [Int64.max]),
            week(days: Array(repeating: 20_808, count: 32)),
        ] {
            try JSONEncoder().encode(invalid).write(to: url)
            XCTAssertNil(HomeWidgetStore.load(directory: directory))
        }
        let long = String(repeating: "a", count: 500)
        XCTAssertEqual(HomeWidgetSnapshot.cappedTitle(long)?.count, HomeWidgetSnapshot.maximumTitleLength)
        XCTAssertNil(HomeWidgetSnapshot.cappedTitle(""))
    }

    // MARK: Publisher

    func testPublisherWritesAndReloadsOnlyWhenTheContentChanges() async throws {
        let directory = try temporaryDirectory()
        var reloads = 0
        let publisher = HomeWidgetPublisher(
            directoryURL: directory,
            defaults: try defaults(),
            debounce: .milliseconds(20),
            reload: { reloads += 1 }
        )
        publisher.write(week())
        publisher.write(week())
        XCTAssertEqual(reloads, 1)
        publisher.write(week(title: "Push"))
        XCTAssertEqual(reloads, 2)

        // A burst is one write of the latest state.
        publisher.schedule { self.week(title: "One") }
        await publisher.schedule { self.week(title: "Two") }.value
        XCTAssertEqual(reloads, 3)
        XCTAssertEqual(HomeWidgetStore.load(directory: directory)?.week?.nextTitle, "Two")

        await publisher.schedule { nil }.value
        XCTAssertEqual(reloads, 3)
    }

    func testEraseReplacesTheOwnersDataAtOnceAndDropsAPendingWrite() async throws {
        let directory = try temporaryDirectory()
        let publisher = HomeWidgetPublisher(
            directoryURL: directory,
            defaults: try defaults(),
            debounce: .milliseconds(20),
            reload: {}
        )
        publisher.noteTitle(TodayWidgetTitle(accountStorageKey: "local-a", title: .focus(.legs), epochDay: 20_810))
        XCTAssertEqual(publisher.title(accountStorageKey: "local-a")?.title, .focus(.legs))
        XCTAssertNil(publisher.title(accountStorageKey: "local-b"))
        publisher.write(week())

        let pending = publisher.schedule { self.week(title: "Old owner") }
        publisher.eraseOwner(language: "uk")
        XCTAssertEqual(HomeWidgetStore.load(directory: directory), HomeWidgetSnapshot(language: "uk", week: nil))
        XCTAssertNil(publisher.title(accountStorageKey: "local-a"))
        await pending.value
        XCTAssertNil(HomeWidgetStore.load(directory: directory)?.week)
    }

    func testWithoutTheAppGroupNothingIsWritten() throws {
        var reloads = 0
        let publisher = HomeWidgetPublisher(directoryURL: nil, defaults: try defaults(), reload: { reloads += 1 })
        publisher.write(week())
        publisher.eraseOwner(language: "en")
        XCTAssertEqual(reloads, 0)
    }

    // MARK: Links and titles

    func testOnlyTheExactLinksAreAccepted() throws {
        XCTAssertTrue(HomeWidgetDeepLink.isTodayURL(try XCTUnwrap(URL(string: HomeWidgetDeepLink.today))))
        XCTAssertTrue(ActiveWorkoutDeepLink.isActiveWorkoutURL(
            try XCTUnwrap(URL(string: HomeWidgetDeepLink.activeWorkout))
        ))
        for other in [
            "com.setforge.gymapp.ios://today/",
            "com.setforge.gymapp.ios://today/x",
            "com.setforge.gymapp.ios://today?a=1",
            "com.setforge.gymapp.ios://today#a",
            "com.setforge.gymapp.ios://user@today",
            "com.setforge.gymapp.ios://today:1",
            "com.setforge.gymapp.ios://TODAY",
            "https://today",
            HomeWidgetDeepLink.activeWorkout,
        ] {
            XCTAssertFalse(HomeWidgetDeepLink.isTodayURL(try XCTUnwrap(URL(string: other))), other)
        }
    }

    func testWeekdayNamesStartOnMonday() {
        let names = { (language: String) in
            (1 ... 7).map { HomeWidgetText.weekdayName(isoWeekday: $0, language: language) }
        }
        XCTAssertEqual(names("en"), ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"])
        XCTAssertEqual(names("uk"), ["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Нд"])
        XCTAssertEqual(names("ru"), ["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"])
        XCTAssertEqual(HomeWidgetText.weekdayName(isoWeekday: 0, language: "en"), "")
        XCTAssertEqual(HomeWidgetText.weekdayName(isoWeekday: 8, language: "en"), "")
    }

    func testTheTitleIsTheOneTodayShows() {
        XCTAssertEqual(TodayNextTitle(decision: .train, focus: .upper)?.text(languageCode: "en"), "Upper body")
        XCTAssertEqual(TodayNextTitle(decision: .train, focus: .upper)?.text(languageCode: "uk"), "Верх тіла")
        XCTAssertEqual(TodayNextTitle(decision: .rest, focus: .upper)?.text(languageCode: "ru"), "Сегодня отдых")
        XCTAssertEqual(TodayNextTitle(decision: .recovery, focus: nil)?.text(languageCode: "en"), "Recovery plan")
        XCTAssertNil(TodayNextTitle(decision: .train, focus: nil))
    }

    // MARK: Account handling

    func testSnapshotFollowsTheActiveOwner() async throws {
        let directory = try temporaryDirectory()
        let shared = try temporaryDirectory()
        let defaults = try defaults()
        defaults.set("en", forKey: "app-language")
        let first = AppAccountSession.local(id: "aaaaaaaa-2222-4333-8444-555555555555", displayName: "First")
        let second = AppAccountSession.local(id: "bbbbbbbb-2222-4333-8444-555555555555", displayName: "Second")
        let auth = AuthService(keychain: HomeWidgetTestKeychain(), defaults: defaults)
        try auth.installSessionForTesting(first)
        let publisher = HomeWidgetPublisher(
            directoryURL: shared,
            defaults: defaults,
            debounce: .milliseconds(20),
            reload: {}
        )
        let appState = try AppState(
            auth: auth,
            defaults: defaults,
            workoutDirectoryURL: directory,
            homeWidget: publisher
        )
        let load = { HomeWidgetStore.load(directory: shared) }
        let ready = await waitUntil { appState.isAccountReady && load()?.week != nil }
        XCTAssertTrue(ready)
        XCTAssertEqual(load()?.week?.trainedEpochDays, [])
        XCTAssertNil(load()?.week?.nextTitle)

        let today = HomeWidgetCalendar.epochDay(for: Date())
        appState.noteTodayWidgetTitle(TodayWidgetTitle(
            accountStorageKey: first.storageKey, title: .focus(.legs), epochDay: today
        ))
        let titled = await waitUntil { load()?.week?.nextTitle == "Legs" }
        XCTAssertTrue(titled)

        // The in-app language and the weekly target are picked up from defaults.
        defaults.set("uk", forKey: "app-language")
        XCTAssertTrue(TrainingProfileStore(defaults: defaults).save(
            TrainingProfile(workoutsPerWeek: 5),
            accountStorageKey: first.storageKey
        ))
        let settings = await waitUntil {
            load()?.language == "uk" && load()?.week?.nextTitle == "Ноги" && load()?.week?.weeklyTarget == 5
        }
        XCTAssertTrue(settings)

        // Rest is saved as a title about today only.
        appState.noteTodayWidgetTitle(TodayWidgetTitle(
            accountStorageKey: first.storageKey, title: .rest, epochDay: today
        ))
        let rest = await waitUntil { load()?.week?.titleTodayOnly == true }
        XCTAssertTrue(rest)

        // A logged workout fills today, and the widget says the workout is complete.
        let exercise = try appState.workoutStore.addExercise(name: "Widget Lift")
        _ = try appState.workoutStore.createWorkout(
            date: Date(),
            exercises: [WorkoutExerciseDraft(exerciseID: exercise.id, sets: [WorkoutSetDraft(weight: 50, reps: 5)])]
        )
        let trained = await waitUntil { load()?.week?.trainedEpochDays == [today] }
        XCTAssertTrue(trained)
        XCTAssertEqual(
            HomeWidgetDisplay.make(week: load()?.week, todayEpochDay: today),
            .week(
                trainedWeekdays: [HomeWidgetCalendar.isoWeekday(epochDay: today)],
                target: 5,
                next: .doneToday
            )
        )

        try appState.activeWorkoutStore.start(
            workoutDate: Date(),
            note: nil,
            exercises: [ActiveWorkoutExercise(exerciseID: exercise.id, sets: [ActiveWorkoutSet(weight: 50, reps: 5)])],
            workoutStore: appState.workoutStore
        )
        let running = await waitUntil { load()?.week?.active == true }
        XCTAssertTrue(running)

        // Another profile: nothing of the first owner stays.
        try auth.installSessionForTesting(second)
        XCTAssertNotEqual(load()?.week?.active, true)
        let switched = await waitUntil {
            appState.isAccountReady && load()?.week?.trainedEpochDays == []
        }
        XCTAssertTrue(switched)
        XCTAssertNil(load()?.week?.nextTitle)
        appState.noteTodayWidgetTitle(TodayWidgetTitle(
            accountStorageKey: first.storageKey, title: .focus(.legs), epochDay: today
        ))
        XCTAssertNil(publisher.title(accountStorageKey: second.storageKey))

        try await appState.deleteCurrentAccountAndData(
            expectedStorageKey: second.storageKey,
            expectedCloudUserID: nil
        )
        let erased = await waitUntil { load() != nil && load()?.week == nil }
        XCTAssertTrue(erased)
    }

    private func waitUntil(_ condition: () -> Bool) async -> Bool {
        for _ in 0 ..< 500 {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return condition()
    }
}

private final class HomeWidgetTestKeychain: KeychainStoring {
    private var values: [String: Data] = [:]

    func save(_ data: Data, account: String) throws { values[account] = data }
    func read(account: String) throws -> Data? { values[account] }
    func delete(account: String) throws { values.removeValue(forKey: account) }
}
