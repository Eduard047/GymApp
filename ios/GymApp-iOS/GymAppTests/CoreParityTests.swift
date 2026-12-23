import Combine
import ConnectIQ
import SwiftUI
import CryptoKit
import Foundation
import UserNotifications
import XCTest
@testable import GymApp

@MainActor
final class CoreParityTests: XCTestCase {
    func testExerciseProgressTrendNeedsTwoPointsAndIdenticalPointsHoldSteady() {
        XCTAssertEqual(ExerciseProgressTrend.classify(start: 100, end: 100, pointCount: 1), .none)
        XCTAssertEqual(ExerciseProgressTrend.classify(start: nil, end: nil, pointCount: 0), .none)
        XCTAssertEqual(ExerciseProgressTrend.classify(start: 100, end: 100, pointCount: 2), .steady)
        XCTAssertEqual(ExerciseProgressTrend.classify(start: 100, end: 102.5, pointCount: 2), .change(2.5))
    }

    func testGarminLegacyCloudCardRendersOnlyForCloudAccountsWithARegisteredDevice() {
        XCTAssertFalse(GarminLegacyCloudCardPolicy.isVisible(isCloudAccount: true, cloudDeviceCount: 0))
        XCTAssertTrue(GarminLegacyCloudCardPolicy.isVisible(isCloudAccount: true, cloudDeviceCount: 1))
        XCTAssertTrue(GarminLegacyCloudCardPolicy.isVisible(isCloudAccount: true, cloudDeviceCount: 3))
        XCTAssertFalse(GarminLegacyCloudCardPolicy.isVisible(isCloudAccount: false, cloudDeviceCount: 1))
        XCTAssertFalse(GarminLegacyCloudCardPolicy.isVisible(isCloudAccount: false, cloudDeviceCount: 0))
    }

    func testAddExerciseAtAccountLimitThrowsExerciseLimitReached() throws {
        let storageKey = "exercise-limit-account"
        let store = try WorkoutStore(
            accountStorageKey: storageKey,
            directoryURL: try temporaryDirectory(named: storageKey)
        )
        let limit = BackupImportLimits.standard.maximumExercises
        var index = 0
        while store.exercises.count < limit {
            _ = try store.addExercise(name: "Limit probe \(index)")
            index += 1
        }
        XCTAssertThrowsError(try store.addExercise(name: "One too many")) { error in
            XCTAssertEqual(error as? WorkoutStoreError, .exerciseLimitReached)
        }
        XCTAssertEqual(store.exercises.count, limit)
        XCTAssertEqual(
            WorkoutStoreError.exerciseLimitReached.errorDescription,
            "You've reached the exercise limit."
        )
    }

    func testAddExerciseStoresRussianBuiltInNameAsBuiltInAndRefusesDuplicate() throws {
        let storageKey = "add-exercise-russian-built-in"
        let store = try WorkoutStore(
            accountStorageKey: storageKey,
            directoryURL: try temporaryDirectory(named: storageKey)
        )
        let created = try store.addExercise(name: "  приседания   со штангой ", languageCode: "ru")
        XCTAssertEqual(created.name, "Squat")
        XCTAssertEqual(created.catalogKey, "squat")
        // The built-in is now in the list: the usual duplicate error, in Russian and in English.
        XCTAssertThrowsError(try store.addExercise(name: "Приседания со штангой", languageCode: "ru")) { error in
            XCTAssertEqual(error as? WorkoutStoreError, .duplicateExerciseName)
        }
        XCTAssertThrowsError(try store.addExercise(name: "Squat", languageCode: "ru")) { error in
            XCTAssertEqual(error as? WorkoutStoreError, .duplicateExerciseName)
        }
        // Other UI languages and non-catalog Russian names stay custom.
        let custom = try store.addExercise(name: "Становая тяга", languageCode: "uk")
        XCTAssertEqual(custom.name, "Становая тяга")
        XCTAssertNil(custom.catalogKey)
        let partial = try store.addExercise(name: "Приседания", languageCode: "ru")
        XCTAssertNil(partial.catalogKey)
    }

    func testRestNotificationsCountAsDeniedOnlyWhenExplicitlyDenied() {
        XCTAssertTrue(RestTimerManager.notificationsDenied(for: .denied))
        XCTAssertFalse(RestTimerManager.notificationsDenied(for: .notDetermined))
        XCTAssertFalse(RestTimerManager.notificationsDenied(for: .authorized))
        XCTAssertFalse(RestTimerManager.notificationsDenied(for: .provisional))
        XCTAssertFalse(RestTimerManager.notificationsDenied(for: .ephemeral))
    }

    func testExerciseHistoryGroupingKeepsSameDaySessionsApartWithAscendingSets() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let exerciseID = UUID()
        let morningWorkout = UUID()
        let eveningWorkout = UUID()
        let morning = Date(timeIntervalSince1970: 1_760_000_000)
        let evening = morning.addingTimeInterval(8 * 3_600)
        func entry(_ workout: UUID, _ date: Date, _ index: Int, _ weight: Double, _ reps: Int) -> ExerciseHistoryEntry {
            ExerciseHistoryEntry(
                setID: UUID(),
                workoutID: workout,
                sessionDate: date,
                exerciseID: exerciseID,
                exerciseName: "Bench Press",
                weight: weight,
                reps: reps,
                setOrderIndex: index
            )
        }
        // Store order is descending within a session, like the previous sheet sort.
        let months = ExerciseHistoryGrouping.months(
            from: [
                entry(morningWorkout, morning, 1, 60, 8),
                entry(eveningWorkout, evening, 2, 70, 5),
                entry(morningWorkout, morning, 0, 50, 10),
                entry(eveningWorkout, evening, 0, 65, 6),
                entry(eveningWorkout, evening, 1, 67.5, 5)
            ],
            calendar: calendar
        )

        XCTAssertEqual(months.count, 1)
        let sessions = months[0].sessions
        XCTAssertEqual(sessions.map(\.id), [eveningWorkout, morningWorkout])
        XCTAssertEqual(sessions[0].sets.map(\.setOrderIndex), [0, 1, 2])
        XCTAssertEqual(sessions[1].sets.map(\.setOrderIndex), [0, 1])
        XCTAssertEqual(sessions[0].setCount, 3)
        XCTAssertEqual(sessions[0].maxWeight, 70)
        let expectedEveningVolume: Double = 65.0 * 6.0 + 67.5 * 5.0 + 70.0 * 5.0
        XCTAssertEqual(sessions[0].volume, expectedEveningVolume, accuracy: 0.0001)
        let expectedMorningVolume: Double = 50.0 * 10.0 + 60.0 * 8.0
        XCTAssertEqual(sessions[1].volume, expectedMorningVolume, accuracy: 0.0001)
    }

    func testExerciseHistoryGroupingSplitsMonthsNewestFirst() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int) -> Date {
            calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
        }
        func entry(_ workout: UUID, _ when: Date) -> ExerciseHistoryEntry {
            ExerciseHistoryEntry(
                setID: UUID(),
                workoutID: workout,
                sessionDate: when,
                exerciseID: UUID(),
                exerciseName: "Squat",
                weight: 100,
                reps: 5,
                setOrderIndex: 0
            )
        }
        let december = UUID()
        let lateNovember = UUID()
        let earlyNovember = UUID()
        let months = ExerciseHistoryGrouping.months(
            from: [
                entry(earlyNovember, date(2025, 11, 1, 0)),
                entry(december, date(2025, 12, 1, 0)),
                entry(lateNovember, date(2025, 11, 30, 23))
            ],
            calendar: calendar
        )

        XCTAssertEqual(months.map(\.id), [202_512, 202_511])
        XCTAssertEqual(months[0].sessions.map(\.id), [december])
        XCTAssertEqual(months[1].sessions.map(\.id), [lateNovember, earlyNovember])
        XCTAssertTrue(ExerciseHistoryGrouping.months(from: [], calendar: calendar).isEmpty)
    }

    func testBackupExerciseOrderingMatchesPortableSQLiteNoCaseAcrossScripts() {
        let input = [
            "тяга custom",
            "Присідання custom",
            "deadlift custom",
            "Жим custom",
            "Élévation custom",
            "bench custom",
            "Bench custom",
            "A custom",
            "🏋️ custom"
        ].map { BackupExercise(name: $0) }

        XCTAssertEqual(
            input.sorted(by: BackupExercisePortableWireOrder.precedes).map(\.name),
            [
                "A custom",
                "Bench custom",
                "bench custom",
                "deadlift custom",
                "Élévation custom",
                "Жим custom",
                "Присідання custom",
                "тяга custom",
                "🏋️ custom"
            ]
        )
    }

    func testExerciseIdentityNormalizerMatchesAndroidUnicodeRulesWithoutBroadFolding() {
        let composed = "Bíceps"
        let decomposed = "Bi\u{301}ceps"
        XCTAssertEqual(
            normalizeExerciseIdentityName(composed),
            normalizeExerciseIdentityName(decomposed)
        )
        XCTAssertEqual(normalizeExerciseIdentityName("  A\tB\nC  "), "a b c")
        XCTAssertEqual(normalizeExerciseIdentityName("A\u{00A0}B"), "a b")
        XCTAssertEqual(normalizeExerciseIdentityName("A\u{0085}B"), "a b")
        XCTAssertEqual(normalizeExerciseIdentityName("A\u{001C}B"), "a b")
        XCTAssertEqual(normalizeExerciseIdentityName("A\u{2007}B"), "a b")
        XCTAssertEqual(normalizeExerciseIdentityName("A\u{202F}B"), "a b")
        XCTAssertEqual(normalizeExerciseIdentityName("ЁʼТЕСТ’"), "е'тест'")
        XCTAssertEqual(
            MuscleMappingEngine.normalizeExerciseName("A\u{00A0}B"),
            normalizeExerciseIdentityName("A B")
        )
        XCTAssertNotEqual(
            normalizeExerciseIdentityName("Biceps"),
            normalizeExerciseIdentityName("Bíceps")
        )
        XCTAssertNotEqual(
            normalizeExerciseIdentityName("Biceps"),
            normalizeExerciseIdentityName("Ｂiceps")
        )

        var keyByNormalizedAlias: [String: String] = [:]
        for definition in BuiltInExerciseCatalog.definitions {
            let aliases = [definition.englishName, definition.ukrainianName] +
                definition.legacyAliases
            for alias in aliases {
                let normalized = normalizeExerciseIdentityName(alias)
                if let prior = keyByNormalizedAlias[normalized] {
                    XCTFail("Alias collision between \(prior) and \(definition.key): \(alias)")
                } else {
                    keyByNormalizedAlias[normalized] = definition.key
                }
                XCTAssertEqual(
                    BuiltInExerciseCatalog.canonicalKey(forName: alias),
                    definition.key
                )
                XCTAssertEqual(MuscleMappingEngine.normalizeExerciseName(alias), normalized)
            }
        }
    }

    func testCloudWorkoutIdentityUsesExactUTF8WireAfterCanonicalValidation() throws {
        func backup(name: String) -> GymBackup {
            GymBackup(
                exportedAt: 1_750_000_000_000,
                diagnostics: false,
                owner: nil,
                exercises: [BackupExercise(name: name)],
                sessions: [
                    BackupSession(
                        date: 1_750_000_000_000,
                        exercises: [
                            BackupWorkoutExercise(
                                name: name,
                                sets: [BackupSet(weight: -0.0, reps: 8)]
                            )
                        ]
                    )
                ],
                summary: nil
            )
        }

        let composedName = "Café exact custom"
        let decomposedName = "Cafe\u{301} exact custom"
        XCTAssertNotEqual(
            try AppState.cloudWorkoutIdentity(backup(name: composedName)),
            try AppState.cloudWorkoutIdentity(backup(name: decomposedName))
        )

        let duplicatePortableIdentity = GymBackup(
            exportedAt: 1_750_000_000_000,
            diagnostics: false,
            owner: nil,
            exercises: [
                BackupExercise(name: composedName),
                BackupExercise(name: decomposedName)
            ],
            sessions: [],
            summary: nil
        )
        XCTAssertThrowsError(
            try AppState.cloudWorkoutIdentity(duplicatePortableIdentity)
        )
    }

    func testCloudIdentityCanonicalizesRawExerciseWireAndRoundTripsRestore() throws {
        let storageKey = "raw-wire-canonical-target"
        let owner: [String: Any] = ["accountId": storageKey, "remote": false]

        func rawBackup(customCatalogKey: String) throws -> Data {
            try JSONSerialization.data(
                withJSONObject: [
                    "schemaVersion": GymBackup.currentSchemaVersion,
                    "exportedAt": 1_750_000_000_000 as Int64,
                    "app": "GymApp",
                    "diagnostics": false,
                    "owner": owner,
                    "exercises": [
                        ["name": "  Custom Wire  ", "catalogKey": customCatalogKey],
                        ["name": "  Squat  ", "catalogKey": "   "]
                    ],
                    "sessions": [[
                        "startedAt": 1_750_000_000_000 as Int64,
                        "note": "  canonical note  ",
                        "exercises": [
                            [
                                "name": "  Custom Wire  ",
                                "catalogKey": customCatalogKey,
                                "sets": [
                                    ["weight": -0.0, "reps": 10],
                                    ["weight": 42.5, "reps": 9]
                                ]
                            ],
                            [
                                "name": "  Squat  ",
                                "catalogKey": "not-a-real-catalog-key",
                                "sets": [["weight": 80.0, "reps": 8]]
                            ]
                        ]
                    ]]
                ],
                options: [.sortedKeys]
            )
        }

        let hostileData = try rawBackup(customCatalogKey: "bench_press")
        let blankKeyData = try rawBackup(customCatalogKey: "   ")
        let hostileBackup = try JSONDecoder().decode(GymBackup.self, from: hostileData)
        let blankKeyBackup = try JSONDecoder().decode(GymBackup.self, from: blankKeyData)
        let hostileIdentity = try AppState.cloudWorkoutIdentity(hostileBackup)

        XCTAssertEqual(hostileIdentity, try AppState.cloudWorkoutIdentity(blankKeyBackup))
        XCTAssertEqual(hostileIdentity.configuredExercises.count, 1)
        XCTAssertEqual(hostileIdentity.configuredExercises.first?.name, "Custom Wire")
        XCTAssertNil(hostileIdentity.configuredExercises.first?.catalogKey)
        XCTAssertEqual(
            hostileIdentity.sessions.first?.exercises?.map(\.name),
            ["Custom Wire", "Squat"]
        )
        XCTAssertEqual(
            hostileIdentity.sessions.first?.exercises?.map(\.catalogKey),
            [nil, "squat"]
        )
        XCTAssertEqual(hostileIdentity.sessions.first?.date, 1_750_000_000_000)
        XCTAssertNil(hostileIdentity.sessions.first?.startedAt)
        XCTAssertEqual(hostileIdentity.sessions.first?.note, "canonical note")
        XCTAssertEqual(
            hostileIdentity.sessions.first?.exercises?.first?.sets.first?.weight.bitPattern,
            0.0.bitPattern
        )

        let store = try WorkoutStore(
            accountStorageKey: storageKey,
            directoryURL: try temporaryDirectory(named: storageKey)
        )
        _ = try store.restoreBackup(
            data: hostileData,
            activeOwner: BackupOwner(accountID: storageKey, remote: false)
        )
        let exported = try store.makeBackup(
            owner: BackupOwner(accountID: storageKey, remote: false)
        )
        XCTAssertEqual(hostileIdentity, try AppState.cloudWorkoutIdentity(exported))

        let keyOnlyData = try JSONSerialization.data(
            withJSONObject: [
                "schemaVersion": GymBackup.currentSchemaVersion,
                "exportedAt": 1_750_000_000_000 as Int64,
                "app": "GymApp",
                "diagnostics": false,
                "owner": owner,
                "exercises": [["name": "   ", "catalogKey": " SQUAT "]],
                "sessions": [[
                    "date": 1_750_000_000_000 as Int64,
                    "exercises": [[
                        "name": "   ",
                        "catalogKey": " SQUAT ",
                        "sets": [["weight": 80.0, "reps": 8]]
                    ]]
                ]]
            ],
            options: [.sortedKeys]
        )
        let keyOnlyBackup = try JSONDecoder().decode(GymBackup.self, from: keyOnlyData)
        let keyOnlyIdentity = try AppState.cloudWorkoutIdentity(keyOnlyBackup)
        XCTAssertEqual(keyOnlyIdentity.sessions.first?.exercises?.first?.name, "Squat")
        XCTAssertEqual(keyOnlyIdentity.sessions.first?.exercises?.first?.catalogKey, "squat")
        _ = try store.restoreBackup(
            data: keyOnlyData,
            activeOwner: BackupOwner(accountID: storageKey, remote: false)
        )
        XCTAssertEqual(store.exercises.map(\.name), ["Squat"])
        XCTAssertEqual(
            keyOnlyIdentity,
            try AppState.cloudWorkoutIdentity(store.makeBackup(
                owner: BackupOwner(accountID: storageKey, remote: false)
            ))
        )

        let invalidBlankName = GymBackup(
            exportedAt: 1_750_000_000_000,
            diagnostics: false,
            owner: nil,
            exercises: [BackupExercise(name: "   ", catalogKey: "not-real")],
            sessions: [],
            summary: nil
        )
        XCTAssertThrowsError(try AppState.cloudWorkoutIdentity(invalidBlankName))

        let duplicateData = try JSONSerialization.data(
            withJSONObject: [
                "schemaVersion": GymBackup.currentSchemaVersion,
                "exportedAt": 1_750_000_000_000 as Int64,
                "app": "GymApp",
                "diagnostics": false,
                "exercises": [
                    ["name": "  Custom Wire  ", "catalogKey": "bench_press"],
                    ["name": "Custom\u{00A0}Wire", "catalogKey": "   "]
                ],
                "sessions": []
            ],
            options: [.sortedKeys]
        )
        let duplicate = try JSONDecoder().decode(GymBackup.self, from: duplicateData)
        XCTAssertThrowsError(try AppState.cloudWorkoutIdentity(duplicate))

        for duplicateNames in [
            ["Bíceps", "Bi\u{301}ceps"],
            ["ASCII Space", "ASCII\u{00A0}Space"]
        ] {
            let backup = GymBackup(
                exportedAt: 1_750_000_000_000,
                diagnostics: false,
                owner: nil,
                exercises: duplicateNames.map { BackupExercise(name: $0) },
                sessions: [],
                summary: nil
            )
            XCTAssertThrowsError(try AppState.cloudWorkoutIdentity(backup))
        }

        let strictDistinct = GymBackup(
            exportedAt: 1_750_000_000_000,
            diagnostics: false,
            owner: nil,
            exercises: ["Biceps", "Bíceps", "Ｂiceps"].map { BackupExercise(name: $0) },
            sessions: [],
            summary: nil
        )
        XCTAssertNoThrow(try AppState.cloudWorkoutIdentity(strictDistinct))
    }

    func testAuthoritativeRestorePreservesIdenticalSessionMultiplicityWhileMergeDedupes() throws {
        let storageKey = "identical-session-restore"
        let owner = BackupOwner(accountID: storageKey, remote: false)
        let session = BackupSession(
            date: 1_750_000_000_000,
            exercises: [
                BackupWorkoutExercise(
                    name: "Repeated session custom",
                    sets: [BackupSet(weight: 55, reps: 8)]
                )
            ]
        )
        let duplicateBackup = GymBackup(
            exportedAt: 1_750_000_000_000,
            diagnostics: false,
            owner: owner,
            exercises: [BackupExercise(name: "Repeated session custom")],
            sessions: [session, session],
            summary: nil
        )
        let data = try JSONEncoder().encode(duplicateBackup)
        let restored = try WorkoutStore(
            accountStorageKey: storageKey,
            directoryURL: try temporaryDirectory(named: storageKey)
        )

        let restoreResult = try restored.restoreBackup(data: data, activeOwner: owner)
        let exported = try restored.makeBackup(owner: owner)

        XCTAssertEqual(restoreResult.importedSessions, 2)
        XCTAssertEqual(restoreResult.skippedDuplicateSessions, 0)
        XCTAssertEqual(restored.workouts.count, 2)
        XCTAssertEqual(exported.sessions, [session, session])
        XCTAssertEqual(
            try AppState.cloudWorkoutIdentity(exported),
            try AppState.cloudWorkoutIdentity(duplicateBackup)
        )
        var singleSessionBackup = duplicateBackup
        singleSessionBackup.sessions = [session]
        XCTAssertNotEqual(
            try AppState.cloudWorkoutIdentity(duplicateBackup),
            try AppState.cloudWorkoutIdentity(singleSessionBackup)
        )

        let mergeKey = "identical-session-merge"
        let mergeOwner = BackupOwner(accountID: mergeKey, remote: false)
        var mergeBackup = duplicateBackup
        mergeBackup.owner = mergeOwner
        let merged = try WorkoutStore(
            accountStorageKey: mergeKey,
            directoryURL: try temporaryDirectory(named: mergeKey)
        )
        let mergeResult = try merged.importBackup(
            data: JSONEncoder().encode(mergeBackup),
            activeOwner: mergeOwner
        )
        XCTAssertEqual(mergeResult.importedSessions, 1)
        XCTAssertEqual(mergeResult.skippedDuplicateSessions, 1)
        XCTAssertEqual(merged.workouts.count, 1)
    }

    func testLegacyPortableNameCollisionOpensAndSavesWithoutLossButCloudFailsClosed() throws {
        struct LegacyPersistedEnvelope: Encodable {
            let schemaVersion: Int
            let accountStorageKey: String
            let savedAt: Date
            let snapshot: WorkoutDataSnapshot
            let favoriteExerciseIDs: [UUID]
        }

        let storageKey = "legacy-portable-name-collision"
        let directory = try temporaryDirectory(named: storageKey)
        let placeholder = try WorkoutStore(
            accountStorageKey: storageKey,
            directoryURL: directory
        )
        // Both names were valid and distinct under the exact pre-portable iOS key,
        // while the shared Android/iOS identity intentionally treats them as equal.
        let first = Exercise(name: "Legacy  Custom")
        let second = Exercise(name: "Legacy Custom")
        let firstWorkout = WorkoutSession(
            date: Date(timeIntervalSince1970: 1_740_000_000),
            exercises: [
                WorkoutExercise(
                    exerciseID: first.id,
                    sets: [WorkoutSet(weight: 40, reps: 10)]
                )
            ]
        )
        let secondWorkout = WorkoutSession(
            date: Date(timeIntervalSince1970: 1_750_000_000),
            exercises: [
                WorkoutExercise(
                    exerciseID: second.id,
                    sets: [WorkoutSet(weight: 45, reps: 8)]
                )
            ]
        )
        let envelope = LegacyPersistedEnvelope(
            schemaVersion: 2,
            accountStorageKey: storageKey,
            savedAt: Date(timeIntervalSince1970: 1_750_000_100),
            snapshot: WorkoutDataSnapshot(
                exercises: [first, second],
                workouts: [firstWorkout, secondWorkout]
            ),
            favoriteExerciseIDs: []
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .millisecondsSince1970
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(envelope).write(to: placeholder.storageURL, options: .atomic)

        let reopened = try WorkoutStore(accountStorageKey: storageKey, directoryURL: directory)
        XCTAssertEqual(Set(reopened.exercises.map(\.id)), Set([first.id, second.id]))
        XCTAssertEqual(
            Set(reopened.workouts.flatMap { $0.exercises.map(\.exerciseID) }),
            Set([first.id, second.id])
        )
        XCTAssertEqual(reopened.exerciseHistory(exerciseID: first.id).map(\.weight), [40])
        XCTAssertEqual(reopened.exerciseHistory(exerciseID: second.id).map(\.weight), [45])

        _ = try reopened.toggleExerciseFavorite(id: first.id)
        let afterUnrelatedSave = try WorkoutStore(
            accountStorageKey: storageKey,
            directoryURL: directory
        )
        XCTAssertEqual(Set(afterUnrelatedSave.exercises.map(\.id)), Set([first.id, second.id]))
        XCTAssertEqual(afterUnrelatedSave.exerciseHistory(exerciseID: first.id).map(\.weight), [40])
        XCTAssertEqual(afterUnrelatedSave.exerciseHistory(exerciseID: second.id).map(\.weight), [45])

        XCTAssertThrowsError(try afterUnrelatedSave.addExercise(name: "Legacy\u{2007}Custom")) { error in
            XCTAssertEqual(error as? WorkoutStoreError, .duplicateExerciseName)
        }
        let namedWorkout = try XCTUnwrap(try afterUnrelatedSave.createWorkout(
            date: Date(timeIntervalSince1970: 1_760_000_000),
            namedSets: [
                NamedWorkoutSetDraft(exerciseName: "Legacy  Custom", weight: 50, reps: 6)
            ]
        ))
        XCTAssertEqual(namedWorkout.exercises.first?.exerciseID, first.id)
        XCTAssertEqual(afterUnrelatedSave.exercises.count, 2)
        let snapshotBeforeAmbiguousImport = afterUnrelatedSave.snapshot
        XCTAssertThrowsError(try afterUnrelatedSave.createWorkout(
            date: Date(timeIntervalSince1970: 1_770_000_000),
            namedSets: [
                NamedWorkoutSetDraft(
                    exerciseName: "Legacy\u{2007}Custom",
                    weight: 55,
                    reps: 5
                )
            ]
        )) { error in
            XCTAssertEqual(error as? WorkoutStoreError, .duplicateExerciseName)
        }
        XCTAssertEqual(afterUnrelatedSave.snapshot, snapshotBeforeAmbiguousImport)

        let manualBackup = try afterUnrelatedSave.makeBackup(
            owner: BackupOwner(accountID: storageKey, remote: false)
        )
        XCTAssertEqual(manualBackup.exercises.count, 2)
        XCTAssertEqual(
            Set(manualBackup.exercises.map(\.name)),
            Set(["Legacy  Custom", "Legacy Custom"])
        )
        XCTAssertThrowsError(try AppState.cloudWorkoutIdentity(manualBackup))
        XCTAssertThrowsError(try afterUnrelatedSave.exportCloudBackupData(
            owner: BackupOwner(accountID: storageKey, remote: false)
        ))

        let savedAgain = try WorkoutStore(accountStorageKey: storageKey, directoryURL: directory)
        XCTAssertEqual(Set(savedAgain.exercises.map(\.id)), Set([first.id, second.id]))
        XCTAssertEqual(savedAgain.workouts.count, 3)
        XCTAssertTrue(savedAgain.exercise(id: first.id)?.isFavorite == true)
        XCTAssertEqual(
            Set(savedAgain.workouts.flatMap { $0.exercises.map(\.exerciseID) }),
            Set([first.id, second.id])
        )
        XCTAssertTrue(savedAgain.exerciseHistory(exerciseID: first.id).map(\.weight).contains(40))
        XCTAssertTrue(savedAgain.exerciseHistory(exerciseID: second.id).map(\.weight).contains(45))

        let secondOnlyBackup = GymBackup(
            exportedAt: 1_780_000_000_000,
            diagnostics: false,
            owner: BackupOwner(accountID: storageKey, remote: false),
            exercises: [BackupExercise(name: second.name)],
            sessions: [],
            summary: nil
        )
        _ = try savedAgain.restoreBackup(
            data: JSONEncoder().encode(secondOnlyBackup),
            activeOwner: BackupOwner(accountID: storageKey, remote: false)
        )
        XCTAssertEqual(savedAgain.exercises.map(\.name), [second.name])
        XCTAssertFalse(try XCTUnwrap(savedAgain.exercises.first).isFavorite)

        let builtInStorageKey = "legacy-catalog-favorite-collision"
        let builtInDirectory = try temporaryDirectory(named: builtInStorageKey)
        let builtInPlaceholder = try WorkoutStore(
            accountStorageKey: builtInStorageKey,
            directoryURL: builtInDirectory
        )
        let englishBench = Exercise(name: "Bench Press")
        let ukrainianBench = Exercise(name: "Жим штанги лежачи")
        let builtInEnvelope = LegacyPersistedEnvelope(
            schemaVersion: 2,
            accountStorageKey: builtInStorageKey,
            savedAt: Date(timeIntervalSince1970: 1_780_000_100),
            snapshot: WorkoutDataSnapshot(exercises: [englishBench, ukrainianBench]),
            favoriteExerciseIDs: [englishBench.id]
        )
        try encoder.encode(builtInEnvelope).write(
            to: builtInPlaceholder.storageURL,
            options: .atomic
        )
        let builtInLegacy = try WorkoutStore(
            accountStorageKey: builtInStorageKey,
            directoryURL: builtInDirectory
        )
        let ukrainianOnlyBackup = GymBackup(
            exportedAt: 1_790_000_000_000,
            diagnostics: false,
            owner: BackupOwner(accountID: builtInStorageKey, remote: false),
            exercises: [BackupExercise(name: ukrainianBench.name)],
            sessions: [],
            summary: nil
        )
        _ = try builtInLegacy.restoreBackup(
            data: JSONEncoder().encode(ukrainianOnlyBackup),
            activeOwner: BackupOwner(accountID: builtInStorageKey, remote: false)
        )
        XCTAssertEqual(builtInLegacy.exercises.map(\.name), [ukrainianBench.name])
        XCTAssertFalse(try XCTUnwrap(builtInLegacy.exercises.first).isFavorite)
    }

    func testCloudWorkoutIdentityIgnoresCatalogPermutationButNotWorkoutChanges() throws {
        let firstExercise = BackupExercise(name: "Bench custom")
        let secondExercise = BackupExercise(name: "Жим custom")
        let originalSession = BackupSession(
            date: 1_750_000_000_000,
            exercises: [
                BackupWorkoutExercise(
                    name: firstExercise.name,
                    sets: [
                        BackupSet(weight: 80, reps: 8),
                        BackupSet(weight: 82.5, reps: 6)
                    ]
                ),
                BackupWorkoutExercise(
                    name: secondExercise.name,
                    sets: [BackupSet(weight: 40, reps: 10)]
                )
            ]
        )
        let original = GymBackup(
            exportedAt: 1_750_000_000_000,
            diagnostics: false,
            owner: nil,
            exercises: [firstExercise, secondExercise],
            sessions: [originalSession],
            summary: nil
        )
        let permuted = GymBackup(
            exportedAt: original.exportedAt,
            diagnostics: false,
            owner: nil,
            exercises: [secondExercise, firstExercise],
            sessions: [originalSession],
            summary: nil
        )
        let changedWorkout = GymBackup(
            exportedAt: original.exportedAt,
            diagnostics: false,
            owner: nil,
            exercises: [secondExercise, firstExercise],
            sessions: [
                BackupSession(
                    date: 1_750_000_000_000,
                    exercises: [
                        BackupWorkoutExercise(
                            name: firstExercise.name,
                            sets: [
                                BackupSet(weight: 80, reps: 9),
                                BackupSet(weight: 82.5, reps: 6)
                            ]
                        ),
                        BackupWorkoutExercise(
                            name: secondExercise.name,
                            sets: [BackupSet(weight: 40, reps: 10)]
                        )
                    ]
                )
            ],
            summary: nil
        )
        var changedBlockOrder = original
        changedBlockOrder.sessions[0].exercises?.reverse()
        var changedSetOrder = original
        changedSetOrder.sessions[0].exercises?[0].sets.reverse()

        XCTAssertEqual(
            try AppState.cloudWorkoutIdentity(original),
            try AppState.cloudWorkoutIdentity(permuted)
        )
        XCTAssertNotEqual(
            try AppState.cloudWorkoutIdentity(original),
            try AppState.cloudWorkoutIdentity(changedWorkout)
        )
        XCTAssertNotEqual(
            try AppState.cloudWorkoutIdentity(original),
            try AppState.cloudWorkoutIdentity(changedBlockOrder)
        )
        XCTAssertNotEqual(
            try AppState.cloudWorkoutIdentity(original),
            try AppState.cloudWorkoutIdentity(changedSetOrder)
        )
    }

    func testRestoreRejectsDuplicateCatalogIdentitiesBeforeChangingStore() throws {
        let storageKey = "duplicate-catalog-identity-target"
        let store = try WorkoutStore(
            accountStorageKey: storageKey,
            directoryURL: try temporaryDirectory(named: storageKey)
        )
        let preservedExercise = try store.addExercise(name: "Preserved custom exercise")
        _ = try store.createWorkout(
            date: Date(timeIntervalSince1970: 1_740_000_000),
            exercises: [
                WorkoutExerciseDraft(
                    exerciseID: preservedExercise.id,
                    sets: [.init(weight: 55, reps: 8)]
                )
            ]
        )
        let originalSnapshot = store.snapshot
        let owner = BackupOwner(accountID: storageKey, remote: false)
        let lighter = try MachineLoadProfile(
            direction: .higherIsHarder,
            allowedWeightsKg: [10, 20]
        )
        let heavier = try MachineLoadProfile(
            direction: .higherIsHarder,
            allowedWeightsKg: [15, 25]
        )

        for profiles in [[lighter, heavier], [heavier, lighter]] {
            let backup = GymBackup(
                exportedAt: 1_750_000_000_000,
                diagnostics: false,
                owner: owner,
                exercises: profiles.map {
                    BackupExercise(name: "Duplicate custom", machineLoadProfile: $0)
                },
                sessions: [],
                summary: nil
            )
            let data = try JSONEncoder().encode(backup)

            XCTAssertThrowsError(
                try store.restoreBackup(data: data, activeOwner: owner)
            )
            XCTAssertEqual(store.snapshot, originalSnapshot)
        }

        let aliasBackup = GymBackup(
            exportedAt: 1_750_000_000_000,
            diagnostics: false,
            owner: owner,
            exercises: [
                BackupExercise(name: "Squat"),
                BackupExercise(name: "Присідання зі штангою")
            ],
            sessions: [],
            summary: nil
        )
        XCTAssertThrowsError(
            try store.restoreBackup(data: JSONEncoder().encode(aliasBackup), activeOwner: owner)
        )
        XCTAssertThrowsError(try AppState.cloudWorkoutIdentity(aliasBackup))
        XCTAssertEqual(store.snapshot, originalSnapshot)
    }

    func testEqualTimestampSessionsKeepStoredOrderAcrossBackupRoundTrip() throws {
        let sourceDirectory = try temporaryDirectory(named: "equal-timestamp-source")
        let source = try WorkoutStore(
            accountStorageKey: "equal-timestamp-source",
            directoryURL: sourceDirectory
        )
        let first = try source.addExercise(name: "First timestamp custom")
        let second = try source.addExercise(name: "Second timestamp custom")
        let third = try source.addExercise(name: "Third timestamp custom")
        let sharedDate = Date(timeIntervalSince1970: 1_750_000_000)
        let firstSession = try source.createWorkout(
            date: sharedDate,
            exercises: [
                WorkoutExerciseDraft(
                    exerciseID: first.id,
                    sets: [.init(weight: 50, reps: 8)]
                )
            ]
        )
        let secondSession = try source.createWorkout(
            date: sharedDate,
            exercises: [
                WorkoutExerciseDraft(
                    exerciseID: second.id,
                    sets: [.init(weight: 60, reps: 6)]
                )
            ]
        )
        let thirdSession = try source.createWorkout(
            date: sharedDate,
            exercises: [
                WorkoutExerciseDraft(
                    exerciseID: third.id,
                    sets: [.init(weight: 70, reps: 5)]
                )
            ]
        )
        let expectedWorkoutIDs = [firstSession.id, secondSession.id, thirdSession.id]
        XCTAssertEqual(source.workouts.map(\.id), expectedWorkoutIDs)

        let reopenedSource = try WorkoutStore(
            accountStorageKey: "equal-timestamp-source",
            directoryURL: sourceDirectory
        )
        XCTAssertEqual(reopenedSource.workouts.map(\.id), expectedWorkoutIDs)
        _ = try reopenedSource.toggleExerciseFavorite(id: second.id)
        let savedAgainSource = try WorkoutStore(
            accountStorageKey: "equal-timestamp-source",
            directoryURL: sourceDirectory
        )
        XCTAssertEqual(savedAgainSource.workouts.map(\.id), expectedWorkoutIDs)

        let owner = BackupOwner(accountID: "equal-timestamp-target", remote: false)
        let before = try savedAgainSource.makeBackup(owner: owner)
        let beforeIdentity = try AppState.cloudWorkoutIdentity(before)
        let target = try WorkoutStore(
            accountStorageKey: "equal-timestamp-target",
            directoryURL: try temporaryDirectory(named: "equal-timestamp-target")
        )
        _ = try target.restoreBackup(
            data: JSONEncoder().encode(before),
            activeOwner: owner
        )
        let after = try target.makeBackup(owner: owner)

        XCTAssertEqual(
            before.sessions.compactMap { $0.exercises?.first?.name },
            ["First timestamp custom", "Second timestamp custom", "Third timestamp custom"]
        )
        XCTAssertEqual(after.sessions, before.sessions)
        XCTAssertEqual(try AppState.cloudWorkoutIdentity(after), beforeIdentity)
    }

    func testNativeDuplicateWorkoutBlocksRestoreSeparatelyInOriginalOrder() throws {
        let storageKey = "duplicate-native-blocks"
        let owner = BackupOwner(accountID: storageKey, remote: false)
        let catalogProfile = try MachineLoadProfile(
            direction: .higherIsHarder,
            allowedWeightsKg: [40, 55]
        )
        let backup = GymBackup(
            exportedAt: 1_750_000_000_000,
            diagnostics: false,
            owner: owner,
            exercises: [
                BackupExercise(
                    name: "Repeated block custom",
                    machineLoadProfile: catalogProfile
                )
            ],
            sessions: [
                BackupSession(
                    date: 1_750_000_000_000,
                    exercises: [
                        BackupWorkoutExercise(
                            name: "Repeated block custom",
                            machineLoadProfile: catalogProfile,
                            sets: [BackupSet(weight: 40, reps: 10)]
                        ),
                        BackupWorkoutExercise(
                            name: "Repeated block custom",
                            machineLoadProfile: catalogProfile,
                            sets: [BackupSet(weight: 55, reps: 6)]
                        )
                    ]
                )
            ],
            summary: nil
        )
        var withoutRedundantProfiles = backup
        withoutRedundantProfiles.sessions[0].exercises?[0].machineLoadProfile = nil
        withoutRedundantProfiles.sessions[0].exercises?[1].machineLoadProfile = nil
        XCTAssertEqual(
            try AppState.cloudWorkoutIdentity(backup),
            try AppState.cloudWorkoutIdentity(withoutRedundantProfiles)
        )
        let store = try WorkoutStore(
            accountStorageKey: storageKey,
            directoryURL: try temporaryDirectory(named: storageKey)
        )
        _ = try store.restoreBackup(
            data: JSONEncoder().encode(backup),
            activeOwner: owner
        )

        let blocks = try XCTUnwrap(store.workouts.first?.exercises)
        XCTAssertEqual(blocks.count, 2)
        XCTAssertEqual(blocks.map { $0.sets.map(\.weight) }, [[40], [55]])
        XCTAssertEqual(store.exercises.first?.machineLoadProfile, catalogProfile)
        let exported = try store.makeBackup(owner: owner)
        XCTAssertEqual(
            exported.sessions.first?.exercises?.map {
                $0.sets.map(\.weight)
            },
            [[40], [55]]
        )
        XCTAssertEqual(
            try AppState.cloudWorkoutIdentity(backup),
            try AppState.cloudWorkoutIdentity(exported)
        )
    }

    func testNestedLoadProfileMismatchOrOrphanRejectsWithoutChangingStore() throws {
        let storageKey = "nested-profile-rejection"
        let owner = BackupOwner(accountID: storageKey, remote: false)
        let store = try WorkoutStore(
            accountStorageKey: storageKey,
            directoryURL: try temporaryDirectory(named: storageKey)
        )
        _ = try store.addExercise(name: "Preserved nested profile custom")
        let originalSnapshot = store.snapshot
        let catalogProfile = try MachineLoadProfile(
            direction: .higherIsHarder,
            allowedWeightsKg: [10, 20]
        )
        let conflictingProfile = try MachineLoadProfile(
            direction: .higherIsHarder,
            allowedWeightsKg: [15, 25]
        )
        let mismatched = GymBackup(
            exportedAt: 1_750_000_000_000,
            diagnostics: false,
            owner: owner,
            exercises: [
                BackupExercise(name: "Configured custom", machineLoadProfile: catalogProfile)
            ],
            sessions: [
                BackupSession(
                    date: 1_750_000_000_000,
                    exercises: [
                        BackupWorkoutExercise(
                            name: "Configured custom",
                            machineLoadProfile: conflictingProfile,
                            sets: [BackupSet(weight: 15, reps: 8)]
                        )
                    ]
                )
            ],
            summary: nil
        )
        let orphan = GymBackup(
            exportedAt: 1_750_000_000_000,
            diagnostics: false,
            owner: owner,
            exercises: [],
            sessions: [
                BackupSession(
                    date: 1_750_000_000_000,
                    exercises: [
                        BackupWorkoutExercise(
                            name: "Orphan custom",
                            machineLoadProfile: catalogProfile,
                            sets: [BackupSet(weight: 10, reps: 8)]
                        )
                    ]
                )
            ],
            summary: nil
        )

        for rejected in [mismatched, orphan] {
            XCTAssertThrowsError(try AppState.cloudWorkoutIdentity(rejected))
            XCTAssertThrowsError(
                try store.restoreBackup(data: JSONEncoder().encode(rejected), activeOwner: owner)
            )
            XCTAssertEqual(store.snapshot, originalSnapshot)
        }
    }

    func testNegativeZeroNormalizesInMachineProfilesAndImportedSets() throws {
        let profile = try MachineLoadProfile(
            direction: .higherIsHarder,
            allowedWeightsKg: [-0.0, 5.0]
        )
        XCTAssertEqual(profile.allowedWeightsKg[0].bitPattern, 0.0.bitPattern)

        let storageKey = "negative-zero-import"
        let owner = BackupOwner(accountID: storageKey, remote: false)
        let backup = GymBackup(
            exportedAt: 1_750_000_000_000,
            diagnostics: false,
            owner: owner,
            exercises: [BackupExercise(name: "Zero custom", machineLoadProfile: profile)],
            sessions: [
                BackupSession(
                    date: 1_750_000_000_000,
                    exercises: [
                        BackupWorkoutExercise(
                            name: "Zero custom",
                            sets: [BackupSet(weight: -0.0, reps: 8)]
                        )
                    ]
                )
            ],
            summary: nil
        )
        let store = try WorkoutStore(
            accountStorageKey: storageKey,
            directoryURL: try temporaryDirectory(named: storageKey)
        )
        _ = try store.restoreBackup(
            data: JSONEncoder().encode(backup),
            activeOwner: owner
        )

        XCTAssertEqual(
            try XCTUnwrap(store.workouts.first?.exercises.first?.sets.first?.weight).bitPattern,
            0.0.bitPattern
        )
    }

    func testCloudExportUsesPortableOwnerIDInsteadOfLocalStorageAlias() async throws {
        let directory = try temporaryDirectory(named: "portable-cloud-owner")
        let defaults = temporaryDefaults(named: "portable-cloud-owner")
        let auth = AuthService(keychain: InMemoryKeychainStore(), defaults: defaults)
        let cloud = cloudSession(userID: "00000000-0000-4000-8000-0000000000a1")
        let session = AppAccountSession.cloud(cloud)
        let remote = try remoteBackupData(
            exerciseName: "Portable Owner Exercise",
            owner: BackupOwner(
                accountID: cloud.userID,
                userID: cloud.userID,
                email: cloud.email,
                remote: true
            )
        )
        try auth.installSessionForTesting(session)
        let appState = try AppState(
            auth: auth,
            defaults: defaults,
            workoutDirectoryURL: directory,
            remoteStateLoader: { requestedUserID in
                XCTAssertEqual(requestedUserID, cloud.userID)
                return remote
            }
        )

        let accountReady = await waitUntil { appState.isAccountReady }
        XCTAssertTrue(accountReady)
        XCTAssertEqual(appState.workoutStore.accountStorageKey, session.storageKey)
        let root = try XCTUnwrap(
            JSONSerialization.jsonObject(with: appState.exportBackup()) as? [String: Any]
        )
        let owner = try XCTUnwrap(root["owner"] as? [String: Any])
        XCTAssertEqual(owner["accountId"] as? String, cloud.userID)
        XCTAssertEqual(owner["userId"] as? String, cloud.userID)
        XCTAssertEqual(owner["remote"] as? Bool, true)
    }

    func testHistoricalMonthKeepsTheBestWeeklyStreakReachedInThatMonth() throws {
        let calendar = utcCalendar()
        let dates = [
            (1, 6), (2, 6), (4, 6),
            (9, 6), (11, 6), (12, 6),
            (15, 6), (16, 6)
        ]
        let sessions = try dates.map { day, month in
            WorkoutSessionSummary(
                workoutID: UUID(),
                date: try utcDate(year: 2026, month: month, day: day, calendar: calendar),
                note: nil,
                exerciseCount: 1,
                setCount: 1,
                totalVolume: 100
            )
        }

        XCTAssertEqual(
            WeeklyStreakCalculator.bestDuringPeriod(
                sessions: sessions,
                from: try utcDate(year: 2026, month: 6, day: 1, calendar: calendar),
                through: try utcDate(year: 2026, month: 6, day: 30, calendar: calendar),
                calendar: calendar
            ),
            2
        )
        XCTAssertEqual(
            WeeklyStreakCalculator.current(
                sessions: sessions,
                now: try utcDate(year: 2026, month: 7, day: 23, calendar: calendar),
                calendar: calendar
            ),
            0
        )
    }

    func testPreviousWorkoutPickerSkipsActivityOnlySessionsNewestFirstAndCapsAtSixty() {
        let exerciseID = UUID()
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        func workout(_ offset: Int, sets: Int, duration: Int? = nil) -> WorkoutSession {
            WorkoutSession(
                date: base.addingTimeInterval(TimeInterval(offset) * 86_400),
                durationSeconds: duration,
                exercises: sets == 0 ? [] : [
                    WorkoutExercise(
                        exerciseID: exerciseID,
                        sets: (0..<sets).map { _ in WorkoutSet(weight: 50, reps: 5) }
                    )
                ]
            )
        }

        let activityOnly = workout(500, sets: 0, duration: 1_800)
        let emptyExercise = WorkoutSession(
            date: base.addingTimeInterval(501 * 86_400),
            exercises: [WorkoutExercise(exerciseID: exerciseID, sets: [])]
        )
        let lifting = (0..<70).map { workout($0, sets: 3) }
        let input = ([activityOnly, emptyExercise] + lifting).shuffled()

        let picked = WorkoutStore.pickableWorkoutTemplates(from: input)

        XCTAssertEqual(picked.count, WorkoutStore.workoutTemplatePickerLimit)
        XCTAssertEqual(WorkoutStore.workoutTemplatePickerLimit, 60)
        XCTAssertTrue(picked.allSatisfy { $0.setCount > 0 })
        XCTAssertFalse(picked.contains { $0.id == activityOnly.id || $0.id == emptyExercise.id })
        XCTAssertEqual(picked.map(\.date), picked.map(\.date).sorted(by: >))
        XCTAssertEqual(picked.first?.id, lifting[69].id)
        XCTAssertEqual(picked.last?.id, lifting[10].id)
        XCTAssertEqual(
            WorkoutStore.pickableWorkoutTemplates(from: [activityOnly, emptyExercise]).count,
            0
        )
    }

    func testHistoricalMonthIgnoresSessionsAfterThePeriodEnd() throws {
        let calendar = utcCalendar()
        let dates = [
            (22, 6), (23, 6), (24, 6),
            (29, 6), (30, 6), (1, 7)
        ]
        let sessions = try dates.map { day, month in
            WorkoutSessionSummary(
                workoutID: UUID(),
                date: try utcDate(year: 2026, month: month, day: day, calendar: calendar),
                note: nil,
                exerciseCount: 1,
                setCount: 1,
                totalVolume: 100
            )
        }

        XCTAssertEqual(
            WeeklyStreakCalculator.bestDuringPeriod(
                sessions: sessions,
                from: try utcDate(year: 2026, month: 6, day: 1, calendar: calendar),
                through: try utcDate(year: 2026, month: 6, day: 30, calendar: calendar),
                calendar: calendar
            ),
            1
        )
    }

    func testIOSAuthUsesHTTPSBridgeWithStrictNestedQueryEncoding() throws {
        let state = "abcdefghijklmnopqrstuvwxyzABCDEF"
        let redirect = AuthCallbackRouting.webRedirectURL(state: state, purpose: .recovery)
        let components = try XCTUnwrap(URLComponents(string: redirect))

        XCTAssertEqual(components.scheme, "https")
        XCTAssertEqual(components.host, "gymapptracker.com")
        XCTAssertEqual(components.path, "/auth/ios-callback.html")
        XCTAssertNil(components.queryItems?.first(where: { $0.name == "platform" }))
        XCTAssertEqual(components.queryItems?.first(where: { $0.name == "state" })?.value, state)
        XCTAssertEqual(components.queryItems?.first(where: { $0.name == "purpose" })?.value, "recovery")

        let encoded = AuthCallbackRouting.percentEncodedQueryValue(redirect)
        XCTAssertFalse(encoded.contains("?"))
        XCTAssertFalse(encoded.contains("&"))
        XCTAssertTrue(encoded.contains("%3A%2F%2Fgymapptracker.com%2Fauth%2Fios-callback.html%3F"))
    }

    func testIOSAuthAcceptsOnlyExpectedCodeCallbacksAndRejectsRawTokens() {
        let state = "abcdefghijklmnopqrstuvwxyzABCDEF"
        let custom = URL(
            string: "com.setforge.gymapp.ios://auth/callback/\(state)?code=one-time-code"
        )!
        let universal = URL(
            string: "https://gymapptracker.com/auth/ios-callback.html?state=\(state)&purpose=signup&code=one-time-code"
        )!
        let rawToken = URL(
            string: "com.setforge.gymapp.ios://auth/callback/\(state)?access_token=unsafe&refresh_token=unsafe"
        )!
        let wrongState = URL(
            string: "https://gymapptracker.com/auth/ios-callback.html?state=attacker&purpose=signup&code=one-time-code"
        )!

        XCTAssertFalse(
            AuthCallbackRouting.isExpectedCallback(
                custom,
                state: state,
                purpose: .signup,
                values: AuthCallbackRouting.callbackValues(custom)
            )
        )
        XCTAssertTrue(
            AuthCallbackRouting.isExpectedCallback(
                universal,
                state: state,
                purpose: .signup,
                values: AuthCallbackRouting.callbackValues(universal)
            )
        )
        XCTAssertFalse(
            AuthCallbackRouting.isExpectedCallback(
                rawToken,
                state: state,
                purpose: .signup,
                values: AuthCallbackRouting.callbackValues(rawToken)
            )
        )
        XCTAssertFalse(
            AuthCallbackRouting.isExpectedCallback(
                wrongState,
                state: state,
                purpose: .signup,
                values: AuthCallbackRouting.callbackValues(wrongState)
            )
        )
        let expectedError = URL(
            string: "https://gymapptracker.com/auth/ios-callback.html?state=\(state)&purpose=signup&error=access_denied&error_code=otp_expired&error_description=Expired"
        )!
        XCTAssertTrue(
            AuthCallbackRouting.isExpectedCallback(
                expectedError,
                state: state,
                purpose: .signup,
                values: AuthCallbackRouting.callbackValues(expectedError)
            )
        )
    }

    func testCompactAuthContractHasExactLanguageAndOfflineCopy() {
        XCTAssertEqual(AppLanguage.allCases.map(\.rawValue), ["en", "uk", "ru"])
        XCTAssertEqual(AppLanguage.allCases.map(\.title), ["EN", "UK", "RU"])

        XCTAssertEqual(AuthCompactCopy.offlineTitle(languageCode: "en"), "Profile on this device")
        XCTAssertEqual(AuthCompactCopy.offlineTitle(languageCode: "uk"), "Профіль на цьому пристрої")
        XCTAssertEqual(AuthCompactCopy.offlineTitle(languageCode: "ru"), "Профиль на этом устройстве")
        XCTAssertEqual(
            AuthCompactCopy.offlineConsequence(languageCode: "en"),
            "Workouts are stored only on this device. To keep them safe, make a backup."
        )
        XCTAssertEqual(
            AuthCompactCopy.offlineConsequence(languageCode: "uk"),
            "Тренування зберігаються лише на цьому пристрої. Щоб не втратити їх, робіть резервну копію."
        )
        XCTAssertEqual(
            AuthCompactCopy.offlineConsequence(languageCode: "ru"),
            "Тренировки хранятся только на этом устройстве. Чтобы не потерять их, делайте резервную копию."
        )
        XCTAssertEqual(AuthCompactCopy.profileName(languageCode: "en"), "Profile name")
        XCTAssertEqual(AuthCompactCopy.continueOffline(languageCode: "uk"), "Продовжити без акаунта")
        XCTAssertEqual(AuthCompactCopy.continueOffline(languageCode: "ru"), "Продолжить без аккаунта")
        XCTAssertEqual(AuthCompactCopy.cancel(languageCode: "ru"), "Отмена")
        XCTAssertEqual(AuthCompactCopy.savedProfiles(languageCode: "ru"), "Сохранённые профили")
        XCTAssertEqual(AuthCompactCopy.localPlaceholder(languageCode: "en"), "Local")
        XCTAssertEqual(AuthCompactCopy.localPlaceholder(languageCode: "uk"), "Локальний")
        XCTAssertEqual(AuthCompactCopy.localPlaceholder(languageCode: "ru"), "Локальный")
        XCTAssertEqual(gymDefaultLocalProfileName(languageCode: "uk"), "Локальний")

        XCTAssertEqual(gymLocalized("Sign up", languageCode: "uk"), "Зареєструватися")
        XCTAssertEqual(gymLocalized("Repeat email", languageCode: "ru"), "Повторите email")
        XCTAssertEqual(gymLocalized("Repeat password", languageCode: "ru"), "Повторите пароль")
        XCTAssertEqual(gymLocalized("Continue without an account", languageCode: "ru"), "Продолжить без аккаунта")
        XCTAssertEqual(gymLocalized("Privacy Policy", languageCode: "uk"), "Політика конфіденційності")
        XCTAssertEqual(
            gymLocalized(
                "Workout data is handled under the Privacy Policy.",
                languageCode: "ru"
            ),
            "Данные тренировок обрабатываются согласно Политике конфиденциальности."
        )
        XCTAssertEqual(
            gymLocalized(
                "Workout data is handled under the Privacy Policy.",
                languageCode: "uk"
            ),
            "Дані тренувань обробляються відповідно до Політики конфіденційності."
        )
    }

    func testStoredPublishedMessagesAreLanguageIndependentAndResolveAtRenderTime() {
        // AuthService.message after an incomplete secure sign-out is the English source key.
        let authStored = gymSafeEnglishErrorMessage(AuthServiceError.secureSessionCleanupPending)
        XCTAssertEqual(authStored, AuthServiceError.secureSessionCleanupPending.errorDescription)
        XCTAssertEqual(gymLocalized(authStored, languageCode: "en"), authStored)
        let authUK = gymLocalized(authStored, languageCode: "uk")
        let authRU = gymLocalized(authStored, languageCode: "ru")
        XCTAssertNotEqual(authUK, authStored)
        XCTAssertNotEqual(authRU, authStored)
        XCTAssertNotEqual(authUK, authRU)

        // GarminCloudService.lastMessage after selecting a watch is the English source with the
        // watch name; the same stored value renders in each language.
        let garminStored = "\(gymSelectedGarminWatchPrefix)fenix 6."
        XCTAssertEqual(garminStored, "Selected Garmin watch: fenix 6.")
        XCTAssertEqual(gymLocalized(garminStored, languageCode: "en"), garminStored)
        XCTAssertEqual(gymLocalized(garminStored, languageCode: "uk"), "Вибрано годинник Garmin: fenix 6.")
        XCTAssertEqual(gymLocalized(garminStored, languageCode: "ru"), "Выбраны часы Garmin: fenix 6.")

        // Queued-plan message is an existing catalog key.
        let queued = "Plan queued. Open GymApp on the Garmin watch and choose CLOUD / SYNC."
        XCTAssertNotEqual(gymLocalized(queued, languageCode: "uk"), queued)
        XCTAssertNotEqual(gymLocalized(queued, languageCode: "ru"), queued)
    }

    func testFirstRunLanguageUsesSupportedSystemLocaleWithoutOverridingSavedChoice() {
        XCTAssertEqual(
            AppLanguage.firstRunDefault(preferredLanguages: ["uk-UA", "en-US"]),
            .ukrainian
        )
        XCTAssertEqual(
            AppLanguage.firstRunDefault(preferredLanguages: ["ru-UA"]),
            .russian
        )
        XCTAssertEqual(
            AppLanguage.firstRunDefault(preferredLanguages: ["de-DE", "en-GB"]),
            .english
        )
        XCTAssertEqual(
            AppLanguage.firstRunDefault(preferredLanguages: ["de-DE"]),
            .english
        )

        let defaults = temporaryDefaults(named: "first-run-language")
        XCTAssertEqual(
            gymCurrentLanguageCode(
                defaults: defaults,
                preferredLanguages: ["ru-UA"]
            ),
            "ru"
        )
        defaults.set("uk", forKey: "app-language")
        XCTAssertEqual(
            gymCurrentLanguageCode(
                defaults: defaults,
                preferredLanguages: ["ru-UA"]
            ),
            "uk"
        )
    }

    func testOfflineProfilesUseFreshIDsResumeByExactIDAndRejectDuplicateWithoutMutation() throws {
        let keychain = InMemoryKeychainStore()
        let defaults = temporaryDefaults(named: "offline-profile-index")
        let auth = AuthService(keychain: keychain, defaults: defaults)

        try auth.continueOffline(displayName: " Local ")
        guard case .local(let firstID, let firstName) = auth.session else {
            return XCTFail("Expected a local session")
        }
        XCTAssertNotNil(UUID(uuidString: firstID))
        XCTAssertEqual(firstName, "Local")
        XCTAssertEqual(auth.savedLocalProfiles, [
            SavedLocalProfile(id: firstID, displayName: "Local")
        ])

        try auth.clearSession()
        let profilesBeforeDuplicate = auth.savedLocalProfiles
        XCTAssertThrowsError(try auth.continueOffline(displayName: " local ")) { error in
            guard case AuthServiceError.duplicateLocalProfile = error else {
                return XCTFail("Expected duplicateLocalProfile, got \(error)")
            }
        }
        XCTAssertNil(auth.session)
        XCTAssertEqual(auth.savedLocalProfiles, profilesBeforeDuplicate)

        try auth.continueOffline(profileID: firstID)
        guard case .local(let resumedID, let resumedName) = auth.session else {
            return XCTFail("Expected the saved local session")
        }
        XCTAssertEqual(resumedID, firstID)
        XCTAssertEqual(resumedName, "Local")

        try auth.clearSession()
        let relaunched = AuthService(keychain: keychain, defaults: defaults)
        XCTAssertEqual(relaunched.savedLocalProfiles, profilesBeforeDuplicate)
        try relaunched.continueOffline(profileID: firstID)
        guard case .local(let relaunchedID, _) = relaunched.session else {
            return XCTFail("Expected the relaunched local session")
        }
        XCTAssertEqual(relaunchedID, firstID)
    }

    func testExerciseNameLimitCountsUnicodeScalarsLikeAndroid() throws {
        let storageKey = "exercise-name-scalar-limit"
        let store = try WorkoutStore(
            accountStorageKey: storageKey,
            directoryURL: try temporaryDirectory(named: storageKey)
        )
        // 100 grapheme clusters, 200 Unicode scalars (decomposed "и" + breve).
        let decomposed = String(repeating: "и\u{0306}", count: 100)
        XCTAssertEqual(decomposed.count, 100)
        XCTAssertEqual(decomposed.unicodeScalars.count, 200)
        XCTAssertThrowsError(try store.addExercise(name: decomposed)) { error in
            guard case WorkoutStoreError.invalidExerciseName = error else {
                return XCTFail("Expected invalidExerciseName, got \(error)")
            }
        }

        let atLimit = String(repeating: "и\u{0306}", count: 80)
        XCTAssertEqual(atLimit.unicodeScalars.count, 160)
        XCTAssertEqual(try store.addExercise(name: atLimit).name, atLimit)
    }

    func testOfflineProfileLimitMatchesMobileContractWithoutPartialMutation() throws {
        let keychain = InMemoryKeychainStore()
        let defaults = temporaryDefaults(named: "offline-profile-limit")
        let auth = AuthService(keychain: keychain, defaults: defaults)

        for index in 1 ... 32 {
            try auth.continueOffline(displayName: "Local \(index)")
            try auth.clearSession()
        }
        XCTAssertEqual(auth.savedLocalProfiles.count, 32)

        let profilesBeforeOverflow = auth.savedLocalProfiles
        XCTAssertThrowsError(try auth.continueOffline(displayName: "Local 33")) { error in
            guard case AuthServiceError.localProfileLimitReached = error else {
                return XCTFail("Expected localProfileLimitReached, got \(error)")
            }
        }
        XCTAssertNil(auth.session)
        XCTAssertEqual(auth.savedLocalProfiles, profilesBeforeOverflow)

        let relaunched = AuthService(keychain: keychain, defaults: defaults)
        XCTAssertNil(relaunched.session)
        XCTAssertEqual(relaunched.savedLocalProfiles, profilesBeforeOverflow)
    }

    func testMissingOfflineProfileIDFailsWithoutCreatingSession() throws {
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            defaults: temporaryDefaults(named: "missing-offline-profile")
        )

        XCTAssertThrowsError(try auth.continueOffline(profileID: UUID().uuidString.lowercased())) { error in
            guard case AuthServiceError.localProfileNotFound = error else {
                return XCTFail("Expected localProfileNotFound, got \(error)")
            }
        }
        XCTAssertNil(auth.session)
        XCTAssertTrue(auth.savedLocalProfiles.isEmpty)
    }

    func testOfflineProfileEnvelopeSaveFailureLeavesNoSelectableOrActiveProfile() throws {
        let keychain = InMemoryKeychainStore()
        let defaults = temporaryDefaults(named: "offline-envelope-save-failure")
        keychain.accountsThatFailSave = ["local-profile-index-v1"]
        let auth = AuthService(keychain: keychain, defaults: defaults)

        XCTAssertThrowsError(try auth.continueOffline(displayName: "Local"))
        XCTAssertNil(auth.session)
        XCTAssertTrue(auth.savedLocalProfiles.isEmpty)
        XCTAssertNil(try keychain.read(account: "current-session"))
        XCTAssertNil(try keychain.read(account: "local-profile-index-v1"))

        let relaunched = AuthService(keychain: keychain, defaults: defaults)
        XCTAssertNil(relaunched.session)
        XCTAssertTrue(relaunched.savedLocalProfiles.isEmpty)
    }

    func testOfflineProfileUsesOneEnvelopeAndIgnoresLegacySessionSaveFailure() throws {
        let keychain = InMemoryKeychainStore()
        let defaults = temporaryDefaults(named: "offline-single-envelope")
        keychain.accountsThatFailSave = ["current-session"]
        let auth = AuthService(keychain: keychain, defaults: defaults)

        try auth.continueOffline(displayName: "Local")
        guard case .local(let id, _) = auth.session else {
            return XCTFail("Expected atomic local session")
        }
        XCTAssertNil(try keychain.read(account: "current-session"))
        XCTAssertNotNil(try keychain.read(account: "local-profile-index-v1"))

        let relaunched = AuthService(keychain: keychain, defaults: defaults)
        XCTAssertEqual(relaunched.session, .local(id: id, displayName: "Local"))
        XCTAssertEqual(relaunched.savedLocalProfiles, [
            SavedLocalProfile(id: id, displayName: "Local")
        ])
    }

    func testOfflineProfileBothLegacyAndEnvelopeSaveFailuresCannotCreatePhantom() throws {
        let keychain = InMemoryKeychainStore()
        let defaults = temporaryDefaults(named: "offline-both-save-failure")
        keychain.accountsThatFailSave = ["current-session", "local-profile-index-v1"]
        let auth = AuthService(keychain: keychain, defaults: defaults)

        XCTAssertThrowsError(try auth.continueOffline(displayName: "Local"))
        XCTAssertNil(auth.session)
        XCTAssertTrue(auth.savedLocalProfiles.isEmpty)
        XCTAssertNil(AuthService(keychain: keychain, defaults: defaults).session)
    }

    func testOfflineSignOutEnvelopeFailureCannotRestoreActiveProfile() throws {
        let keychain = InMemoryKeychainStore()
        let defaults = temporaryDefaults(named: "offline-envelope-clear-failure")
        let auth = AuthService(keychain: keychain, defaults: defaults)
        try auth.continueOffline(displayName: "Local")

        keychain.accountsThatFailSave = ["local-profile-index-v1"]
        XCTAssertThrowsError(try auth.clearSession())
        XCTAssertNil(auth.session)

        let relaunched = AuthService(keychain: keychain, defaults: defaults)
        XCTAssertNil(relaunched.session)
        XCTAssertEqual(relaunched.savedLocalProfiles.count, 1)

        keychain.accountsThatFailSave = []
        try relaunched.clearSession()
        XCTAssertNil(AuthService(keychain: keychain, defaults: defaults).session)
    }

    func testCurrentLegacyLocalSessionMigratesIntoBoundedSavedProfileIndex() throws {
        let keychain = InMemoryKeychainStore()
        let defaults = temporaryDefaults(named: "legacy-local-profile-index")
        let id = UUID().uuidString.lowercased()
        try keychain.save(
            JSONEncoder().encode(
                AppAccountSession.local(id: id, displayName: "Legacy Local")
            ),
            account: "current-session"
        )

        let relaunched = AuthService(keychain: keychain, defaults: defaults)

        XCTAssertEqual(relaunched.session, .local(id: id, displayName: "Legacy Local"))
        XCTAssertEqual(relaunched.savedLocalProfiles, [
            SavedLocalProfile(id: id, displayName: "Legacy Local")
        ])
        XCTAssertNil(try keychain.read(account: "current-session"))
        XCTAssertNotNil(try keychain.read(account: "local-profile-index-v1"))
    }

    func testOversizedOfflineProfileIndexFailsNeutral() throws {
        let keychain = InMemoryKeychainStore()
        try keychain.save(
            Data(repeating: 0x41, count: 16 * 1_024 + 1),
            account: "local-profile-index-v1"
        )

        let auth = AuthService(
            keychain: keychain,
            defaults: temporaryDefaults(named: "oversized-offline-profile-index")
        )

        XCTAssertNil(auth.session)
        XCTAssertTrue(auth.savedLocalProfiles.isEmpty)
    }

    func testDeletingOfflineProfileRemovesOnlyItsSavedAccountID() throws {
        let keychain = InMemoryKeychainStore()
        let defaults = temporaryDefaults(named: "remove-offline-profile")
        let auth = AuthService(keychain: keychain, defaults: defaults)
        try auth.continueOffline(displayName: "First")
        let first = try XCTUnwrap(auth.savedLocalProfiles.first)
        try auth.clearSession()
        try auth.continueOffline(displayName: "Second")
        let second = try XCTUnwrap(auth.savedLocalProfiles.last)
        try auth.clearSession()

        try auth.removeSavedLocalProfile(storageKey: "local_\(first.id)")

        XCTAssertEqual(auth.savedLocalProfiles, [second])
        XCTAssertThrowsError(try auth.continueOffline(profileID: first.id))
        try auth.continueOffline(profileID: second.id)
        XCTAssertEqual(auth.session, .local(id: second.id, displayName: second.displayName))
    }

    func testUnsolicitedAuthCallbackIsRejectedWithoutNetworkAccess() async {
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let keychain = InMemoryKeychainStore()
        let auth = AuthService(keychain: keychain, urlSession: urlSession)
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            return try AuthURLProtocolStub.response(for: request, json: "{}")
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
            try? auth.clearSession()
        }
        try? auth.clearSession()
        let callback = URL(
            string: "com.setforge.gymapp.ios://auth/callback/attacker?access_token=fake&refresh_token=fake"
        )!

        XCTAssertFalse(AuthCallbackRouting.isAuthDestination(callback))
        await auth.handleOpenURL(callback)

        XCTAssertEqual(recorder.requests.count, 0)
        XCTAssertNil(auth.session)
        XCTAssertTrue(auth.messageIsError)
        XCTAssertNil(auth.message)
    }

    func testLocalProfileOpenedDuringSignInIsKeptAndLateCloudSessionRejected() async throws {
        let gate = AuthResponseGate()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let keychain = InMemoryKeychainStore()
        let defaults = temporaryDefaults(named: "sign-in-local-profile-race")
        let auth = AuthService(keychain: keychain, urlSession: urlSession, defaults: defaults)
        let cloudJSON = #"{"access_token":"late-access","refresh_token":"late-refresh","expires_in":3600,"user":{"id":"00000000-0000-0000-0000-000000000031","email":"athlete@example.com","user_metadata":{"display_name":"Athlete"}}}"#
        AuthURLProtocolStub.handler = { request in
            gate.arriveAndWait()
            return try AuthURLProtocolStub.response(for: request, json: cloudJSON)
        }
        defer {
            gate.release()
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
            try? auth.clearSession()
        }

        let signIn = Task { await auth.signIn(email: "athlete@example.com", password: "Password9") }
        let arrived = await gate.waitForArrival()
        XCTAssertTrue(arrived)
        try auth.continueOffline(displayName: "Garage")
        let local = try XCTUnwrap(auth.session)
        gate.release()
        await signIn.value

        XCTAssertEqual(auth.session, local)
        XCTAssertNil(auth.session?.cloud)
        XCTAssertTrue(auth.messageIsError)
        XCTAssertEqual(auth.message, AuthServiceError.sessionChanged.errorDescription)
        XCTAssertNil(try keychain.read(account: "current-session"))
        let relaunched = AuthService(keychain: keychain, urlSession: urlSession, defaults: defaults)
        XCTAssertEqual(relaunched.session, local)
    }

    func testLocalProfileOpenedDuringAuthCallbackIsKeptAndLateCloudSessionRejected() async throws {
        let gate = AuthResponseGate()
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let keychain = InMemoryKeychainStore()
        let defaults = temporaryDefaults(named: "auth-callback-local-profile-race")
        let auth = AuthService(keychain: keychain, urlSession: urlSession, defaults: defaults)
        let cloudJSON = #"{"access_token":"late-access","refresh_token":"late-refresh","expires_in":3600,"user":{"id":"00000000-0000-0000-0000-000000000032","email":"ed@example.com","user_metadata":{"display_name":"Eduard"}}}"#
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            if request.url?.path == "/auth/v1/token" {
                gate.arriveAndWait()
                return try AuthURLProtocolStub.response(for: request, json: cloudJSON)
            }
            return try AuthURLProtocolStub.response(for: request, json: "{}")
        }
        defer {
            gate.release()
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
            try? auth.clearSession()
        }

        await auth.requestPasswordReset(email: "ed@example.com")
        let callback = try recoveryCallbackURL(from: recorder)
        let exchange = Task { await auth.handleOpenURL(callback) }
        let arrived = await gate.waitForArrival()
        XCTAssertTrue(arrived)
        try auth.continueOffline(displayName: "Garage")
        let local = try XCTUnwrap(auth.session)
        gate.release()
        await exchange.value

        XCTAssertEqual(auth.session, local)
        XCTAssertFalse(auth.needsPasswordUpdate)
        XCTAssertTrue(auth.messageIsError)
        XCTAssertEqual(auth.message, AuthServiceError.sessionChanged.errorDescription)
        XCTAssertNil(try keychain.read(account: "current-session"))
        let relaunched = AuthService(keychain: keychain, urlSession: urlSession, defaults: defaults)
        XCTAssertEqual(relaunched.session, local)
    }

    func testAuthCallbackSessionForDifferentEmailIsRejected() async throws {
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let keychain = InMemoryKeychainStore()
        let defaults = temporaryDefaults(named: "auth-callback-email-mismatch")
        let auth = AuthService(keychain: keychain, urlSession: urlSession, defaults: defaults)
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            if request.url?.path == "/auth/v1/token" {
                return try AuthURLProtocolStub.response(
                    for: request,
                    json: #"{"access_token":"other-access","refresh_token":"other-refresh","expires_in":3600,"user":{"id":"00000000-0000-0000-0000-000000000033","email":"other@example.com","user_metadata":{"display_name":"Other"}}}"#
                )
            }
            return try AuthURLProtocolStub.response(for: request, json: "{}")
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
            try? auth.clearSession()
        }

        await auth.requestPasswordReset(email: "ed@example.com")
        await auth.handleOpenURL(try recoveryCallbackURL(from: recorder))

        XCTAssertNil(auth.session)
        XCTAssertFalse(auth.needsPasswordUpdate)
        XCTAssertTrue(auth.messageIsError)
        XCTAssertEqual(auth.message, AuthServiceError.callbackNotExpected.errorDescription)
        XCTAssertNil(try keychain.read(account: "current-session"))
    }

    func testAuthCallbackAcceptsSameEmailWithDifferentCase() async throws {
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let keychain = InMemoryKeychainStore()
        let defaults = temporaryDefaults(named: "auth-callback-email-case")
        let auth = AuthService(keychain: keychain, urlSession: urlSession, defaults: defaults)
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            if request.url?.path == "/auth/v1/token" {
                return try AuthURLProtocolStub.response(
                    for: request,
                    json: #"{"access_token":"case-access","refresh_token":"case-refresh","expires_in":3600,"user":{"id":"00000000-0000-0000-0000-000000000034","email":"Ed@Example.COM","user_metadata":{"display_name":"Eduard"}}}"#
                )
            }
            return try AuthURLProtocolStub.response(for: request, json: "{}")
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
            try? auth.clearSession()
        }

        await auth.requestPasswordReset(email: "ed@example.com")
        await auth.handleOpenURL(try recoveryCallbackURL(from: recorder))

        XCTAssertEqual(auth.session?.cloud?.userID, "00000000-0000-0000-0000-000000000034")
        XCTAssertTrue(auth.needsPasswordUpdate)
        XCTAssertFalse(auth.messageIsError)
    }

    private func recoveryCallbackURL(from recorder: AuthRequestRecorder) throws -> URL {
        let recoverRequest = try XCTUnwrap(recorder.requests.first(where: { $0.url?.path == "/auth/v1/recover" }))
        let recoverURL = try XCTUnwrap(recoverRequest.url)
        let recoverQuery = try XCTUnwrap(URLComponents(url: recoverURL, resolvingAgainstBaseURL: false))
        let redirect = try XCTUnwrap(recoverQuery.queryItems?.first(where: { $0.name == "redirect_to" })?.value)
        let redirectComponents = try XCTUnwrap(URLComponents(string: redirect))
        let state = try XCTUnwrap(redirectComponents.queryItems?.first(where: { $0.name == "state" })?.value)
        return try XCTUnwrap(
            URL(string: "https://gymapptracker.com/auth/ios-callback.html?state=\(state)&purpose=recovery&code=test-auth-code")
        )
    }

    func testPasswordRecoveryCompletesPKCEExchangeAndUpdatesPassword() async throws {
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let session = URLSession(configuration: configuration)
        let keychain = InMemoryKeychainStore()
        let defaults = temporaryDefaults(named: "password-recovery-relaunch")
        let auth = AuthService(keychain: keychain, urlSession: session, defaults: defaults)

        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            let path = request.url?.path ?? ""
            let json: String
            switch path {
            case "/auth/v1/recover":
                json = "{}"
            case "/auth/v1/token":
                if request.url?.query?.contains("grant_type=refresh_token") == true {
                    json = #"{"access_token":"refreshed-access","refresh_token":"refreshed-refresh","expires_in":3600,"user":{"id":"00000000-0000-0000-0000-000000000001","email":"ed@example.com","user_metadata":{"display_name":"Eduard"}}}"#
                } else {
                    json = #"{"access_token":"test-access","refresh_token":"test-refresh","expires_in":0,"user":{"id":"00000000-0000-0000-0000-000000000001","email":"ed@example.com","user_metadata":{"display_name":"Eduard"}}}"#
                }
            case "/auth/v1/user":
                json = #"{"id":"00000000-0000-0000-0000-000000000001"}"#
            default:
                XCTFail("Unexpected auth request: \(request.url?.absoluteString ?? path)")
                json = #"{"message":"unexpected request"}"#
            }
            return try AuthURLProtocolStub.response(for: request, json: json)
        }
        defer {
            AuthURLProtocolStub.handler = nil
            session.invalidateAndCancel()
            try? auth.clearSession()
        }

        await auth.requestPasswordReset(email: " Ed@Example.COM ")
        XCTAssertFalse(auth.messageIsError)
        XCTAssertTrue(auth.message?.contains("newest email") == true)

        let recoverRequest = try XCTUnwrap(recorder.requests.first(where: { $0.url?.path == "/auth/v1/recover" }))
        let recoverURL = try XCTUnwrap(recoverRequest.url)
        let recoverQuery = try XCTUnwrap(URLComponents(url: recoverURL, resolvingAgainstBaseURL: false))
        let redirect = try XCTUnwrap(recoverQuery.queryItems?.first(where: { $0.name == "redirect_to" })?.value)
        let redirectComponents = try XCTUnwrap(URLComponents(string: redirect))
        let state = try XCTUnwrap(redirectComponents.queryItems?.first(where: { $0.name == "state" })?.value)
        XCTAssertEqual(state.count, 32)
        XCTAssertNil(redirectComponents.queryItems?.first(where: { $0.name == "platform" }))
        XCTAssertEqual(redirectComponents.queryItems?.first(where: { $0.name == "purpose" })?.value, "recovery")

        let recoverBody = try jsonObject(from: recoverRequest)
        let challenge = try XCTUnwrap(recoverBody["code_challenge"] as? String)
        XCTAssertEqual(recoverBody["email"] as? String, "ed@example.com")
        XCTAssertEqual(recoverBody["code_challenge_method"] as? String, "s256")

        let callback = try XCTUnwrap(
            URL(
                string: "https://gymapptracker.com/auth/ios-callback.html?state=\(state)&purpose=recovery&code=test-auth-code"
            )
        )
        await auth.handleOpenURL(callback)

        XCTAssertTrue(auth.needsPasswordUpdate)
        XCTAssertEqual(auth.session?.cloud?.email, "ed@example.com")
        let tokenRequest = try XCTUnwrap(recorder.requests.first(where: {
            $0.url?.path == "/auth/v1/token" && $0.url?.query?.contains("grant_type=pkce") == true
        }))
        let tokenBody = try jsonObject(from: tokenRequest)
        let verifier = try XCTUnwrap(tokenBody["code_verifier"] as? String)
        XCTAssertEqual(tokenBody["auth_code"] as? String, "test-auth-code")
        XCTAssertEqual(pkceChallenge(for: verifier), challenge)

        let relaunched = AuthService(
            keychain: keychain,
            urlSession: session,
            defaults: defaults
        )
        XCTAssertTrue(relaunched.needsPasswordUpdate)
        XCTAssertEqual(relaunched.session?.cloud?.userID, "00000000-0000-0000-0000-000000000001")

        _ = try await relaunched.validCloudSession()
        let afterRefreshRelaunch = AuthService(
            keychain: keychain,
            urlSession: session,
            defaults: defaults
        )
        XCTAssertTrue(afterRefreshRelaunch.needsPasswordUpdate)
        XCTAssertEqual(afterRefreshRelaunch.session?.cloud?.accessToken, "refreshed-access")

        await afterRefreshRelaunch.updatePassword("UpdatedPass9!")

        XCTAssertFalse(afterRefreshRelaunch.needsPasswordUpdate)
        XCTAssertEqual(afterRefreshRelaunch.message, "Password updated.")
        let completedRelaunch = AuthService(
            keychain: keychain,
            urlSession: session,
            defaults: defaults
        )
        XCTAssertFalse(completedRelaunch.needsPasswordUpdate)
        XCTAssertEqual(completedRelaunch.session?.cloud?.userID, "00000000-0000-0000-0000-000000000001")
        let updateRequest = try XCTUnwrap(recorder.requests.first(where: { $0.url?.path == "/auth/v1/user" }))
        XCTAssertEqual(updateRequest.httpMethod, "PUT")
        XCTAssertEqual(updateRequest.value(forHTTPHeaderField: "Authorization"), "Bearer refreshed-access")
        let updateBody = try jsonObject(from: updateRequest)
        XCTAssertEqual(updateBody["password"] as? String, "UpdatedPass9!")
        XCTAssertNil(updateBody["current_password"])
    }

    func testSignedInPasswordChangeSendsCurrentPasswordAndKeepsSession() async throws {
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: temporaryDefaults(named: "signed-in-password-change")
        )
        let cloud = cloudSession(userID: "password-change-user")
        try auth.installSessionForTesting(.cloud(cloud))
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            return try AuthURLProtocolStub.response(
                for: request,
                json: #"{"id":"password-change-user"}"#
            )
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        let updated = await auth.updatePassword(
            "UpdatedSecurePass9!",
            currentPassword: "CurrentSecurePass8!"
        )

        XCTAssertTrue(updated)
        XCTAssertEqual(auth.session?.cloud?.userID, cloud.userID)
        XCTAssertEqual(auth.message, "Password updated.")
        let request = try XCTUnwrap(recorder.requests.first)
        XCTAssertEqual(request.url?.path, "/auth/v1/user")
        XCTAssertEqual(request.httpMethod, "PUT")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer \(cloud.accessToken)")
        let body = try jsonObject(from: request)
        XCTAssertEqual(body["password"] as? String, "UpdatedSecurePass9!")
        XCTAssertEqual(body["current_password"] as? String, "CurrentSecurePass8!")
    }

    func testSignedInPasswordChangeRequestsEmailNonceAndRetriesExactPayload() async throws {
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: temporaryDefaults(named: "signed-in-password-reauthentication")
        )
        let cloud = cloudSession(userID: "password-reauthentication-user")
        try auth.installSessionForTesting(.cloud(cloud))
        var updateCount = 0
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            switch request.url?.path {
            case "/auth/v1/user":
                updateCount += 1
                if updateCount == 1 {
                    return try AuthURLProtocolStub.response(
                        for: request,
                        statusCode: 422,
                        json: #"{"code":"reauthentication_needed"}"#
                    )
                }
                return try AuthURLProtocolStub.response(
                    for: request,
                    json: #"{"id":"password-reauthentication-user"}"#
                )
            case "/auth/v1/reauthenticate":
                return try AuthURLProtocolStub.response(for: request, json: "{}")
            default:
                XCTFail("Unexpected password reauthentication request: \(request.url?.absoluteString ?? "nil")")
                return try AuthURLProtocolStub.response(
                    for: request,
                    statusCode: 404,
                    json: "{}"
                )
            }
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        let firstAttempt = await auth.updatePassword(
            "NewPassword123!",
            currentPassword: "OldPassword123!"
        )

        XCTAssertFalse(firstAttempt)
        XCTAssertTrue(auth.passwordChangeRequiresNonce)
        XCTAssertFalse(auth.messageIsError)
        XCTAssertEqual(
            auth.message,
            "Verification code sent. Re-enter the new password with the code."
        )
        XCTAssertEqual(
            recorder.requests.map(\.url?.path),
            ["/auth/v1/user", "/auth/v1/reauthenticate"]
        )
        let firstBody = try jsonObject(from: recorder.requests[0])
        XCTAssertEqual(Set(firstBody.keys), ["password", "current_password"])
        XCTAssertEqual(firstBody["password"] as? String, "NewPassword123!")
        XCTAssertEqual(firstBody["current_password"] as? String, "OldPassword123!")
        let reauthenticateRequest = recorder.requests[1]
        XCTAssertEqual(reauthenticateRequest.httpMethod, "GET")
        XCTAssertNil(reauthenticateRequest.httpBody)
        XCTAssertEqual(
            reauthenticateRequest.value(forHTTPHeaderField: "Authorization"),
            "Bearer \(cloud.accessToken)"
        )

        let secondAttempt = await auth.updatePassword(
            "NewPassword123!",
            currentPassword: "OldPassword123!",
            nonce: " 123456 "
        )

        XCTAssertTrue(secondAttempt)
        XCTAssertFalse(auth.passwordChangeRequiresNonce)
        XCTAssertEqual(auth.message, "Password updated.")
        XCTAssertEqual(
            recorder.requests.map(\.url?.path),
            ["/auth/v1/user", "/auth/v1/reauthenticate", "/auth/v1/user"]
        )
        let retryBody = try jsonObject(from: recorder.requests[2])
        XCTAssertEqual(Set(retryBody.keys), ["password", "current_password", "nonce"])
        XCTAssertEqual(retryBody["password"] as? String, "NewPassword123!")
        XCTAssertEqual(retryBody["current_password"] as? String, "OldPassword123!")
        XCTAssertEqual(retryBody["nonce"] as? String, "123456")
    }

    func testPasswordReauthenticationUsesRefreshedSessionAfterUnauthorizedUpdate() async throws {
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: temporaryDefaults(named: "password-reauthentication-after-refresh")
        )
        let cloud = cloudSession(userID: "password-reauthentication-refresh-user")
        try auth.installSessionForTesting(.cloud(cloud))
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            switch request.url?.path {
            case "/auth/v1/user":
                let bearer = request.value(forHTTPHeaderField: "Authorization")
                if bearer == "Bearer \(cloud.accessToken)" {
                    return try AuthURLProtocolStub.response(
                        for: request,
                        statusCode: 401,
                        json: #"{"message":"JWT expired"}"#
                    )
                }
                XCTAssertEqual(bearer, "Bearer refreshed-password-reauth-access")
                return try AuthURLProtocolStub.response(
                    for: request,
                    statusCode: 422,
                    json: #"{"code":"reauthentication_needed"}"#
                )
            case "/auth/v1/token":
                XCTAssertTrue(request.url?.query?.contains("grant_type=refresh_token") == true)
                return try AuthURLProtocolStub.response(
                    for: request,
                    json: #"{"access_token":"refreshed-password-reauth-access","refresh_token":"refreshed-password-reauth-refresh","expires_in":3600,"user":{"id":"password-reauthentication-refresh-user","email":"password-reauthentication-refresh-user@example.com","user_metadata":{"display_name":"Password Reauthentication"}}}"#
                )
            case "/auth/v1/reauthenticate":
                XCTAssertEqual(
                    request.value(forHTTPHeaderField: "Authorization"),
                    "Bearer refreshed-password-reauth-access"
                )
                return try AuthURLProtocolStub.response(for: request, json: "{}")
            default:
                XCTFail("Unexpected refreshed password reauthentication request: \(request.url?.absoluteString ?? "nil")")
                return try AuthURLProtocolStub.response(
                    for: request,
                    statusCode: 404,
                    json: "{}"
                )
            }
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        let updated = await auth.updatePassword(
            "NewPassword123!",
            currentPassword: "OldPassword123!"
        )

        XCTAssertFalse(updated)
        XCTAssertTrue(auth.passwordChangeRequiresNonce)
        XCTAssertFalse(auth.messageIsError)
        XCTAssertEqual(auth.session?.cloud?.accessToken, "refreshed-password-reauth-access")
        XCTAssertEqual(
            recorder.requests.map(\.url?.path),
            ["/auth/v1/user", "/auth/v1/token", "/auth/v1/user", "/auth/v1/reauthenticate"]
        )
    }

    func testPasswordChangeRejectsMalformedNonceWithoutAnotherRequest() async throws {
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: temporaryDefaults(named: "malformed-password-nonce")
        )
        try auth.installSessionForTesting(
            .cloud(cloudSession(userID: "malformed-password-nonce-user"))
        )
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            if request.url?.path == "/auth/v1/user" {
                return try AuthURLProtocolStub.response(
                    for: request,
                    statusCode: 422,
                    json: #"{"error_code":"reauthentication_needed"}"#
                )
            }
            XCTAssertEqual(request.url?.path, "/auth/v1/reauthenticate")
            return try AuthURLProtocolStub.response(for: request, json: "{}")
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        _ = await auth.updatePassword(
            "NewPassword123!",
            currentPassword: "OldPassword123!"
        )
        XCTAssertTrue(auth.passwordChangeRequiresNonce)
        XCTAssertEqual(recorder.requests.count, 2)

        for malformed in ["", "12345", "123456789", "12345a", "１２３４５６", "123\n456"] {
            let updated = await auth.updatePassword(
                "NewPassword123!",
                currentPassword: "OldPassword123!",
                nonce: malformed
            )
            XCTAssertFalse(updated, "Malformed nonce should be rejected: \(malformed.debugDescription)")
            XCTAssertTrue(auth.passwordChangeRequiresNonce)
            XCTAssertEqual(auth.message, PasswordReauthenticationNoncePolicy.errorMessage)
            XCTAssertTrue(auth.messageIsError)
            XCTAssertEqual(recorder.requests.count, 2)
        }

        XCTAssertEqual(PasswordReauthenticationNoncePolicy.normalized("123456"), "123456")
        XCTAssertEqual(PasswordReauthenticationNoncePolicy.normalized(" 12345678 "), "12345678")
    }

    func testRecoveryPasswordUpdateNeverStartsSignedInNonceFlow() async throws {
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: temporaryDefaults(named: "recovery-does-not-reauthenticate")
        )
        try auth.installSessionForTesting(
            .cloud(cloudSession(userID: "recovery-does-not-reauthenticate-user"))
        )
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            return try AuthURLProtocolStub.response(
                for: request,
                statusCode: 422,
                json: #"{"code":"reauthentication_needed"}"#
            )
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        let updated = await auth.updatePassword("RecoveredPassword123!")

        XCTAssertFalse(updated)
        XCTAssertFalse(auth.passwordChangeRequiresNonce)
        XCTAssertTrue(auth.messageIsError)
        XCTAssertEqual(
            auth.message,
            AuthServiceError.passwordReauthenticationRequired.errorDescription
        )
        XCTAssertEqual(recorder.requests.map(\.url?.path), ["/auth/v1/user"])
    }

    func testRecoveryPasswordUpdateMapsServerWeakPasswordToLocalizedMessage() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: temporaryDefaults(named: "recovery-weak-password")
        )
        try auth.installSessionForTesting(
            .cloud(cloudSession(userID: "recovery-weak-password-user"))
        )
        AuthURLProtocolStub.handler = { request in
            try AuthURLProtocolStub.response(
                for: request,
                statusCode: 422,
                json: #"{"code":422,"error_code":"weak_password","msg":"Password is known to be weak and easy to guess, please choose a different one."}"#
            )
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        let updated = await auth.updatePassword("abcdef")

        XCTAssertFalse(updated)
        XCTAssertTrue(auth.messageIsError)
        XCTAssertEqual(auth.message, GymAuthServerMessages.weakPassword)
    }

    func testSupabaseRateLimit429MapsToTooManyEmailsMessage() async throws {
        let bodies = [
            // Real Supabase 429: only `error_code` carries the machine-readable reason.
            #"{"code":429,"error_code":"over_email_send_rate_limit","msg":"For security purposes, you can only request this after 47 seconds."}"#,
            // Same status without a recognised code still maps (Android: responseCode == 429).
            #"{"msg":"For security purposes, you can only request this after 12 seconds."}"#
        ]
        for body in bodies {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [AuthURLProtocolStub.self]
            let urlSession = URLSession(configuration: configuration)
            let auth = AuthService(
                keychain: InMemoryKeychainStore(),
                urlSession: urlSession,
                defaults: temporaryDefaults(named: "rate-limit-429-\(UUID().uuidString)")
            )
            AuthURLProtocolStub.handler = { request in
                try AuthURLProtocolStub.response(for: request, statusCode: 429, json: body)
            }
            defer {
                AuthURLProtocolStub.handler = nil
                urlSession.invalidateAndCancel()
            }

            await auth.requestPasswordReset(email: "rate-limit@example.com")

            XCTAssertTrue(auth.messageIsError)
            XCTAssertEqual(auth.message, GymAuthServerMessages.tooManyEmails)
        }
    }

    func testPasswordSignInRateLimitMapsToSignInMessageNotEmailMessage() async throws {
        let bodies = [
            #"{"code":429,"error_code":"over_request_rate_limit","msg":"Request rate limit reached"}"#,
            #"{"msg":"For security purposes, you can only request this after 12 seconds."}"#
        ]
        for body in bodies {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [AuthURLProtocolStub.self]
            let urlSession = URLSession(configuration: configuration)
            let auth = AuthService(
                keychain: InMemoryKeychainStore(),
                urlSession: urlSession,
                defaults: temporaryDefaults(named: "sign-in-429-\(UUID().uuidString)")
            )
            AuthURLProtocolStub.handler = { request in
                try AuthURLProtocolStub.response(for: request, statusCode: 429, json: body)
            }
            defer {
                AuthURLProtocolStub.handler = nil
                urlSession.invalidateAndCancel()
            }

            await auth.signIn(email: "rate-limit@example.com", password: "correct-horse")

            XCTAssertTrue(auth.messageIsError)
            XCTAssertEqual(auth.message, GymAuthServerMessages.signInRateLimited)
            XCTAssertNotEqual(auth.message, GymAuthServerMessages.tooManyEmails)
        }
    }

    func testLatePasswordReauthenticationCannotFollowReplacementAccount() async throws {
        let recorder = AuthRequestRecorder()
        let reauthenticationStarted = expectation(description: "password reauthentication started")
        let releaseReauthentication = DispatchSemaphore(value: 0)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: temporaryDefaults(named: "late-password-reauthentication")
        )
        let original = cloudSession(userID: "original-password-user")
        let replacement = cloudSession(userID: "replacement-password-user")
        try auth.installSessionForTesting(.cloud(original))
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            if request.url?.path == "/auth/v1/user" {
                return try AuthURLProtocolStub.response(
                    for: request,
                    statusCode: 422,
                    json: #"{"code":"reauthentication_needed"}"#
                )
            }
            XCTAssertEqual(request.url?.path, "/auth/v1/reauthenticate")
            reauthenticationStarted.fulfill()
            _ = releaseReauthentication.wait(timeout: .now() + 5)
            return try AuthURLProtocolStub.response(for: request, json: "{}")
        }
        defer {
            releaseReauthentication.signal()
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        let pendingUpdate = Task {
            await auth.updatePassword(
                "NewPassword123!",
                currentPassword: "OldPassword123!"
            )
        }
        await fulfillment(of: [reauthenticationStarted], timeout: 2)
        try auth.installSessionForTesting(.cloud(replacement))
        releaseReauthentication.signal()

        let pendingResult = await pendingUpdate.value
        XCTAssertFalse(pendingResult)
        XCTAssertEqual(auth.session?.cloud, replacement)
        XCTAssertFalse(auth.passwordChangeRequiresNonce)
        XCTAssertTrue(auth.messageIsError)
        XCTAssertEqual(auth.message, AuthServiceError.sessionChanged.errorDescription)
        XCTAssertEqual(
            recorder.requests.map(\.url?.path),
            ["/auth/v1/user", "/auth/v1/reauthenticate"]
        )
    }

    func testPasswordChangeForcesOneRefreshAfterDirectUnauthorized() async throws {
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: temporaryDefaults(named: "password-forced-refresh")
        )
        let cloud = cloudSession(userID: "password-forced-refresh-user")
        try auth.installSessionForTesting(.cloud(cloud))
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            switch request.url?.path {
            case "/auth/v1/user":
                let bearer = request.value(forHTTPHeaderField: "Authorization")
                if bearer == "Bearer \(cloud.accessToken)" {
                    return try AuthURLProtocolStub.response(
                        for: request,
                        statusCode: 401,
                        json: #"{"message":"JWT expired"}"#
                    )
                }
                XCTAssertEqual(bearer, "Bearer refreshed-password-access")
                return try AuthURLProtocolStub.response(
                    for: request,
                    json: #"{"id":"password-forced-refresh-user"}"#
                )
            case "/auth/v1/token":
                XCTAssertTrue(request.url?.query?.contains("grant_type=refresh_token") == true)
                return try AuthURLProtocolStub.response(
                    for: request,
                    json: #"{"access_token":"refreshed-password-access","refresh_token":"refreshed-password-refresh","expires_in":3600,"user":{"id":"password-forced-refresh-user","email":"password-forced-refresh-user@example.com","user_metadata":{"display_name":"Password"}}}"#
                )
            default:
                XCTFail("Unexpected forced-refresh request: \(request.url?.absoluteString ?? "nil")")
                return try AuthURLProtocolStub.response(for: request, statusCode: 404, json: "{}")
            }
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        let updated = await auth.updatePassword(
            "UpdatedSecurePass9!",
            currentPassword: "CurrentSecurePass8!"
        )

        XCTAssertTrue(updated)
        XCTAssertEqual(
            recorder.requests.map(\.url?.path),
            ["/auth/v1/user", "/auth/v1/token", "/auth/v1/user"]
        )
        XCTAssertEqual(auth.session?.cloud?.accessToken, "refreshed-password-access")
    }

    func testSignOutRevokesOnlyCurrentSupabaseSession() async throws {
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: temporaryDefaults(named: "local-scope-sign-out")
        )
        let cloud = cloudSession(userID: "local-sign-out-user")
        try auth.installSessionForTesting(.cloud(cloud))
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            return try AuthURLProtocolStub.response(for: request, json: "{}")
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        await auth.signOut()

        XCTAssertNil(auth.session)
        let request = try XCTUnwrap(recorder.requests.first)
        XCTAssertEqual(request.url?.path, "/auth/v1/logout")
        XCTAssertEqual(
            URLComponents(url: try XCTUnwrap(request.url), resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "scope" })?.value,
            "local"
        )
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer \(cloud.accessToken)")
    }

    func testAndroidBackupRoundTripAndDuplicateProtection() throws {
        let sourceDirectory = try temporaryDirectory(named: "source")
        let targetDirectory = try temporaryDirectory(named: "target")
        let source = try WorkoutStore(accountStorageKey: "local_test", directoryURL: sourceDirectory)
        let bench = try source.addExercise(name: "Bench Press")
        _ = try source.createWorkout(
            date: Date(timeIntervalSince1970: 1_750_000_000),
            note: "Push day",
            exercises: [
                WorkoutExerciseDraft(
                    exerciseID: bench.id,
                    sets: [
                        WorkoutSetDraft(weight: 80, reps: 8),
                        WorkoutSetDraft(weight: 82.5, reps: 6)
                    ]
                )
            ]
        )

        let owner = BackupOwner(accountID: "local_test", remote: false)
        let data = try source.exportBackupData(owner: owner)
        let target = try WorkoutStore(accountStorageKey: "local_test", directoryURL: targetDirectory)
        let first = try target.importBackup(data: data, activeOwner: owner)
        let second = try target.importBackup(data: data, activeOwner: owner)

        XCTAssertEqual(first.importedSessions, 1)
        XCTAssertEqual(first.addedExercises, 1)
        XCTAssertEqual(second.importedSessions, 0)
        XCTAssertEqual(second.skippedDuplicateSessions, 1)
        XCTAssertEqual(target.workouts.first?.exercises.first?.sets.count, 2)
    }

    func testManualBackupImportAppliesAndroidFavoriteFlagsAndExportCarriesThem() throws {
        func backupJSON(benchFavorite: String, squatFavorite: String) -> String {
            """
            {"schemaVersion":2,"exportedAt":1750000000000,"app":"GymApp","diagnostics":false,
             "owner":{"accountId":"local_test","userId":null,"email":null,"remote":false},
             "catalogSeedVersion":3,
             "exercises":[
               {"name":"Bench Press","catalogKey":"bench_press","favorite":\(benchFavorite)},
               {"name":"Back Squat","favorite":\(squatFavorite)},
               {"name":"Plain Row"}
             ],
             "sessions":[{"date":1750000000000,"note":"Push","exercises":[
               {"name":"Bench Press","catalogKey":"bench_press","sets":[{"weight":80,"reps":8}]}
             ]}]}
            """
        }
        let owner = BackupOwner(accountID: "local_test", remote: false)

        // New exercises: explicit true is applied, false and absent stay off.
        let target = try WorkoutStore(
            accountStorageKey: "local_test",
            directoryURL: try temporaryDirectory(named: "favorite-import-target")
        )
        let first = try target.importBackup(
            json: backupJSON(benchFavorite: "true", squatFavorite: "false"),
            activeOwner: owner
        )
        XCTAssertEqual(first.addedExercises, 3)
        XCTAssertEqual(target.exercise(named: "Bench Press")?.isFavorite, true)
        XCTAssertEqual(target.exercise(named: "Back Squat")?.isFavorite, false)
        XCTAssertEqual(target.exercise(named: "Plain Row")?.isFavorite, false)

        // Existing exercises: an explicit flag overrides, true or false; absent keeps the local value.
        XCTAssertTrue(try target.toggleExerciseFavorite(id: try XCTUnwrap(target.exercise(named: "Plain Row")?.id)))
        _ = try target.importBackup(
            json: backupJSON(benchFavorite: "false", squatFavorite: "true"),
            activeOwner: owner
        )
        XCTAssertEqual(target.exercise(named: "Bench Press")?.isFavorite, false)
        XCTAssertEqual(target.exercise(named: "Back Squat")?.isFavorite, true)
        XCTAssertEqual(target.exercise(named: "Plain Row")?.isFavorite, true)

        // A non-boolean flag is malformed, like Android.
        XCTAssertThrowsError(
            try target.importBackup(
                json: backupJSON(benchFavorite: "\"yes\"", squatFavorite: "false"),
                activeOwner: owner
            )
        )

        // Manual export writes the flag; the cloud shape stays without it.
        let exported = try XCTUnwrap(
            JSONSerialization.jsonObject(with: try target.exportManualBackupData(owner: owner)) as? [String: Any]
        )
        let exportedExercises = try XCTUnwrap(exported["exercises"] as? [[String: Any]])
        let flags = Dictionary(uniqueKeysWithValues: exportedExercises.compactMap { row in
            (row["name"] as? String).flatMap { name in (row["favorite"] as? Bool).map { (name, $0) } }
        })
        XCTAssertEqual(flags, ["Bench Press": false, "Back Squat": true, "Plain Row": true])
        let plain = try XCTUnwrap(
            JSONSerialization.jsonObject(with: try target.exportBackupData(owner: owner)) as? [String: Any]
        )
        XCTAssertFalse(
            try XCTUnwrap(plain["exercises"] as? [[String: Any]]).contains { $0["favorite"] != nil }
        )
        let cloud = try XCTUnwrap(
            JSONSerialization.jsonObject(
                with: try target.exportCloudBackupData(owner: BackupOwner(accountID: "local_test", remote: false))
            ) as? [String: Any]
        )
        let cloudExercises = try XCTUnwrap(cloud["exercises"] as? [[String: Any]])
        XCTAssertFalse(cloudExercises.contains { $0["favorite"] != nil })

        // Round trip into a fresh store keeps the flags.
        let fresh = try WorkoutStore(
            accountStorageKey: "local_test",
            directoryURL: try temporaryDirectory(named: "favorite-import-fresh")
        )
        _ = try fresh.importBackup(data: try target.exportManualBackupData(owner: owner), activeOwner: owner)
        XCTAssertEqual(fresh.exercise(named: "Back Squat")?.isFavorite, true)
        XCTAssertEqual(fresh.exercise(named: "Bench Press")?.isFavorite, false)
    }

    func testActivityOnlyWorkoutPersistsAndRoundTripsWithoutFabricatedSets() throws {
        let sourceDirectory = try temporaryDirectory(named: "activity-only-source")
        let targetDirectory = try temporaryDirectory(named: "activity-only-target")
        let source = try WorkoutStore(
            accountStorageKey: "activity-only",
            directoryURL: sourceDirectory
        )
        let workout = try source.createActivityWorkout(
            date: Date(timeIntervalSince1970: 1_750_000_000),
            note: "Garmin · Free workout · Duration 20:34 · Gym kcal 87",
            durationSeconds: 1_234
        )

        XCTAssertTrue(workout.exercises.isEmpty)
        XCTAssertEqual(workout.setCount, 0)
        XCTAssertEqual(source.workoutSummaries.count, 1)
        XCTAssertEqual(source.workoutSummaries.first?.durationSeconds, 1_234)

        let reopened = try WorkoutStore(
            accountStorageKey: "activity-only",
            directoryURL: sourceDirectory
        )
        XCTAssertEqual(reopened.workouts.count, 1)
        XCTAssertTrue(try XCTUnwrap(reopened.workouts.first).exercises.isEmpty)

        let owner = BackupOwner(accountID: "activity-only", remote: false)
        let data = try reopened.exportBackupData(owner: owner)
        let target = try WorkoutStore(
            accountStorageKey: "activity-only",
            directoryURL: targetDirectory
        )
        let first = try target.importBackup(data: data, activeOwner: owner)
        let second = try target.importBackup(data: data, activeOwner: owner)

        XCTAssertEqual(first.importedSessions, 1)
        XCTAssertEqual(second.skippedDuplicateSessions, 1)
        XCTAssertEqual(target.workouts.count, 1)
        XCTAssertTrue(try XCTUnwrap(target.workouts.first).exercises.isEmpty)
        XCTAssertEqual(target.workouts.first?.durationSeconds, 1_234)
        XCTAssertThrowsError(
            try target.createActivityWorkout(
                date: Date(timeIntervalSince1970: 1_750_000_100),
                durationSeconds: 0
            )
        )
    }

    func testBuiltInExerciseCatalogUsesStableKeysAndExactAliases() throws {
        XCTAssertEqual(BuiltInExerciseCatalog.definitions.count, 53)
        XCTAssertEqual(Set(BuiltInExerciseCatalog.definitions.map(\.key)).count, 53)
        XCTAssertEqual(BuiltInExerciseCatalog.canonicalKey(forName: "Bench Press"), "bench_press")
        XCTAssertEqual(BuiltInExerciseCatalog.canonicalKey(forName: "Жим штанги лежачи"), "bench_press")
        XCTAssertEqual(BuiltInExerciseCatalog.canonicalKey(forName: "Barbell Squat"), "squat")
        XCTAssertEqual(BuiltInExerciseCatalog.canonicalKey(forName: "Присід зі штангою"), "squat")
        XCTAssertEqual(BuiltInExerciseCatalog.canonicalKey(forName: "жим лежачи"), "bench_press")
        XCTAssertEqual(BuiltInExerciseCatalog.canonicalKey(forName: "Жим сидячи над головою"), "shoulder_press")
        XCTAssertEqual(BuiltInExerciseCatalog.canonicalKey(forName: "разведение ног"), "hip_abduction")
        XCTAssertEqual(BuiltInExerciseCatalog.canonicalKey(forName: "Разведение ног в тренажере"), "hip_abduction")
        for alias in [
            "підтягування з брусьями",
            "підтягування з брусами",
            "підтягування с брусьями",
            "підтягування с брусами",
            "подтягивания с брусьями",
            "подтягивание с брусьями"
        ] {
            XCTAssertEqual(BuiltInExerciseCatalog.canonicalKey(forName: alias), "assisted_dip")
        }
        XCTAssertEqual(BuiltInExerciseCatalog.canonicalKey(forName: "брусья"), "dips")
        XCTAssertEqual(BuiltInExerciseCatalog.canonicalKey(forName: "Журавель"), "straight_arm_pulldown")
        let crane = Exercise(name: "Straight Arm Pulldown")
        XCTAssertEqual(gymExerciseName(crane, languageCode: "uk"), "Журавель — тяга прямими руками")
        XCTAssertEqual(gymExerciseName(crane, languageCode: "ru"), "Журавель — тяга прямыми руками")
        let legacyAssistedDip = Exercise(name: "підтягування с брусьями")
        XCTAssertEqual(legacyAssistedDip.catalogKey, "assisted_dip")
        XCTAssertEqual(gymExerciseName(legacyAssistedDip, languageCode: "en"), "Assisted Dip")
        XCTAssertEqual(
            gymExerciseName(legacyAssistedDip, languageCode: "uk"),
            "Віджимання на брусах у гравітроні"
        )
        XCTAssertEqual(
            gymExerciseName(legacyAssistedDip, languageCode: "ru"),
            "Отжимания на брусьях в гравитроне"
        )
        let assistedMuscles = Set(
            MuscleMappingEngine.defaultContributions(for: legacyAssistedDip.name).map(\.muscleID)
        )
        XCTAssertTrue(assistedMuscles.contains("triceps"))
        XCTAssertFalse(assistedMuscles.contains("lats"))
        XCTAssertNil(BuiltInExerciseCatalog.canonicalKey(forName: "My Bench Press Variation"))

        let legacy = Exercise(name: "Barbell Squat")
        XCTAssertEqual(legacy.name, "Barbell Squat")
        XCTAssertEqual(legacy.catalogKey, "squat")
        XCTAssertEqual(gymExerciseName(legacy, languageCode: "en"), "Squat")
        XCTAssertEqual(gymExerciseName(legacy, languageCode: "uk"), "Присідання зі штангою")

        let custom = Exercise(name: "Eduard Special Press")
        XCTAssertNil(custom.catalogKey)
        XCTAssertEqual(gymExerciseName(custom, languageCode: "uk"), custom.name)

    }

    func testMachineLoadProfileUsesBoundedCrossClientJSONAndLegacyExerciseStillDecodes() throws {
        let profile = try MachineLoadProfile(
            direction: .higherIsHarder,
            allowedWeightsKg: [45, 47.5, 50, 55]
        )
        let exercise = Exercise(name: "Lat Pulldown", machineLoadProfile: profile)
        let encoded = try JSONEncoder().encode(exercise)
        let object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: encoded) as? [String: Any]
        )
        XCTAssertNotNil(object["loadProfile"])
        XCTAssertNil(object["machineLoadProfile"])
        XCTAssertEqual(try JSONDecoder().decode(Exercise.self, from: encoded), exercise)

        let legacy = #"{"id":"00000000-0000-4000-8000-000000000001","name":"Lat Pulldown"}"#
        XCTAssertNil(
            try JSONDecoder().decode(Exercise.self, from: Data(legacy.utf8)).machineLoadProfile
        )

        XCTAssertThrowsError(try MachineLoadProfile(
            direction: .higherIsHarder,
            allowedWeightsKg: [50, 45]
        ))
        XCTAssertThrowsError(try MachineLoadProfile(
            direction: .higherIsHarder,
            allowedWeightsKg: [45, 45]
        ))
        XCTAssertThrowsError(try MachineLoadProfile(
            direction: .higherIsHarder,
            allowedWeightsKg: Array(repeating: 1, count: 129)
        ))

        let malformed = #"{"id":"00000000-0000-4000-8000-000000000001","name":"Lat Pulldown","loadProfile":{"direction":"higherIsHarder","allowedWeightsKg":[50,45]}}"#
        XCTAssertThrowsError(try JSONDecoder().decode(Exercise.self, from: Data(malformed.utf8)))
    }

    func testMachineLoadProfileUpdateAndBackupPreserveExerciseIdentityAndHistory() throws {
        let directory = try temporaryDirectory(named: "machine-profile-source")
        let source = try WorkoutStore(accountStorageKey: "machine-profile", directoryURL: directory)
        let initial = try MachineLoadProfile(
            direction: .higherIsHarder,
            allowedWeightsKg: [45, 50, 55]
        )
        let exercise = try source.addExercise(name: "Custom Pulldown", machineLoadProfile: initial)
        try source.saveExerciseMuscleMapping(exerciseName: exercise.name, muscleIDs: ["lats"])
        _ = try source.createWorkout(
            date: Date(timeIntervalSince1970: 1_780_000_000),
            exercises: [
                WorkoutExerciseDraft(
                    exerciseID: exercise.id,
                    sets: [.init(weight: 50, reps: 8)]
                )
            ]
        )
        let updated = try MachineLoadProfile(
            direction: .higherIsHarder,
            allowedWeightsKg: [40, 45, 50, 55, 60]
        )

        try source.updateExerciseMachineLoadProfile(
            id: exercise.id,
            machineLoadProfile: updated
        )

        XCTAssertEqual(source.exercises.first?.id, exercise.id)
        XCTAssertEqual(source.exercises.first?.machineLoadProfile, updated)
        XCTAssertEqual(source.workouts.first?.exercises.first?.exerciseID, exercise.id)
        XCTAssertEqual(source.muscleMappings.map(\.muscleID), ["lats"])

        let owner = BackupOwner(accountID: "machine-profile", remote: false)
        let backupData = try source.exportBackupData(owner: owner)
        let backupString = try XCTUnwrap(String(data: backupData, encoding: .utf8))
        XCTAssertTrue(backupString.contains("\"loadProfile\""))
        XCTAssertFalse(backupString.contains("machineLoadProfile"))
        let backupObject = try XCTUnwrap(
            JSONSerialization.jsonObject(with: backupData) as? [String: Any]
        )
        let catalogExercise = try XCTUnwrap(
            (backupObject["exercises"] as? [[String: Any]])?.first
        )
        let workoutExercise = try XCTUnwrap(
            ((backupObject["sessions"] as? [[String: Any]])?.first?["exercises"]
                as? [[String: Any]])?.first
        )
        XCTAssertNotNil(catalogExercise["loadProfile"])
        XCTAssertNil(workoutExercise["loadProfile"])

        let restored = try WorkoutStore(
            accountStorageKey: "machine-profile",
            directoryURL: try temporaryDirectory(named: "machine-profile-target")
        )
        _ = try restored.restoreBackup(data: backupData, activeOwner: owner)
        XCTAssertEqual(restored.exercises.first?.machineLoadProfile, updated)
        XCTAssertEqual(restored.workouts.first?.exercises.first?.sets.first?.weight, 50)
    }

    func testMuscleDefinitionsCarryExplicitRussianTitles() {
        let expected: [(String, String)] = [
            ("chest", "Грудь"),
            ("shoulders", "Плечи"),
            ("biceps", "Бицепс"),
            ("triceps", "Трицепс"),
            ("forearms", "Предплечья"),
            ("abs", "Пресс"),
            ("obliques", "Косые мышцы"),
            ("lats", "Широчайшие"),
            ("upperBack", "Верх спины"),
            ("lowerBack", "Поясница"),
            ("glutes", "Ягодицы"),
            ("quads", "Квадрицепсы"),
            ("hamstrings", "Бицепс бедра"),
            ("adductors", "Приводящие мышцы"),
            ("calves", "Икры")
        ]
        XCTAssertEqual(MuscleMappingEngine.muscleDefinitions.map(\.id), expected.map { $0.0 })
        for (definition, (id, russian)) in zip(MuscleMappingEngine.muscleDefinitions, expected) {
            XCTAssertEqual(definition.titleRu, russian, id)
        }
    }

    func testBuiltInExerciseRussianNamesAreExplicit() {
        let ukrainianOnlyLetters = CharacterSet(charactersIn: "іїєґІЇЄҐ")
        for definition in BuiltInExerciseCatalog.definitions {
            XCTAssertFalse(definition.russianName.trimmingCharacters(in: .whitespaces).isEmpty, definition.key)
            XCTAssertNil(definition.russianName.rangeOfCharacter(from: ukrainianOnlyLetters), definition.key)
            XCTAssertEqual(
                BuiltInExerciseCatalog.displayName(
                    catalogKey: definition.key,
                    rawName: definition.englishName,
                    languageCode: "ru"
                ),
                definition.key == "straight_arm_pulldown"
                    ? "Журавель — тяга прямыми руками"
                    : definition.russianName,
                definition.key
            )
        }
        XCTAssertEqual(BuiltInExerciseCatalog.definition(forKey: "bench_press")?.russianName, "Жим штанги лежа")
        XCTAssertEqual(BuiltInExerciseCatalog.definition(forKey: "side_hyperextension")?.russianName, "Боковая гиперэкстензия")
    }

    func testNumbersFollowTheInAppLanguageLocale() {
        XCTAssertEqual(gymAppLocale(languageCode: "ru").identifier, "ru")
        XCTAssertEqual(gymAppLocale(languageCode: "uk").identifier, "uk")
        XCTAssertEqual(gymAppLocale(languageCode: "xx").identifier, "en")
        let value: Double = 1250.5
        let englishStyle = FloatingPointFormatStyle<Double>.number
            .locale(gymAppLocale(languageCode: "en"))
            .precision(.fractionLength(0 ... 1))
        let russianStyle = FloatingPointFormatStyle<Double>.number
            .locale(gymAppLocale(languageCode: "ru"))
            .precision(.fractionLength(0 ... 1))
        let englishText: String = value.formatted(englishStyle)
        let russianText: String = value.formatted(russianStyle)
        XCTAssertEqual(englishText, "1,250.5")
        XCTAssertTrue(russianText.hasSuffix("250,5"))
        XCTAssertEqual(gymWeightText(82.5, languageCode: "en"), "82.5 kg")
        XCTAssertEqual(gymWeightText(82.5, languageCode: "ru"), "82,5 кг")
        XCTAssertEqual(gymWeightText(80, languageCode: "uk"), "80 кг")
        XCTAssertEqual(gymWeightRepsText(weight: 62.5, reps: 8, languageCode: "uk"), "62,5 кг × 8")
    }

    func testMachineWeightEditTextUsesLanguageSeparatorWithoutFloatNoise() {
        XCTAssertEqual(gymMachineWeightEditText(0.1 * 3, languageCode: "uk"), "0,3")
        XCTAssertEqual(gymMachineWeightEditText(82.5, languageCode: "ru"), "82,5")
        XCTAssertEqual(gymMachineWeightEditText(82.5, languageCode: "en"), "82.5")
        XCTAssertEqual(gymMachineWeightEditText(80, languageCode: "uk"), "80")
        XCTAssertEqual(gymMachineWeightEditText(1250, languageCode: "ru"), "1250")
    }

    func testPluralRulesFollowUkrainianAndRussianGrammar() {
        let oneCounts: [Int] = [1, 21, 101, -1]
        let fewCounts: [Int] = [2, 4, 22, -3]
        let manyCounts: [Int] = [0, 5, 11, 12, 14, 25, 111, 112]
        for count in oneCounts {
            XCTAssertEqual(gymPluralCategory(count, languageCode: "ru"), GymPluralCategory.one, "ru \(count)")
            XCTAssertEqual(gymPluralCategory(count, languageCode: "uk"), GymPluralCategory.one, "uk \(count)")
        }
        for count in fewCounts {
            XCTAssertEqual(gymPluralCategory(count, languageCode: "ru"), GymPluralCategory.few, "ru \(count)")
            XCTAssertEqual(gymPluralCategory(count, languageCode: "uk"), GymPluralCategory.few, "uk \(count)")
        }
        for count in manyCounts {
            XCTAssertEqual(gymPluralCategory(count, languageCode: "ru"), GymPluralCategory.many, "ru \(count)")
            XCTAssertEqual(gymPluralCategory(count, languageCode: "uk"), GymPluralCategory.many, "uk \(count)")
        }
        XCTAssertEqual(gymPluralCategory(Int.min, languageCode: "ru"), .many)
        XCTAssertEqual(gymPluralCategory(1, languageCode: "en"), .one)
        XCTAssertEqual(gymPluralCategory(2, languageCode: "en"), .many)
        XCTAssertEqual(gymPluralCategory(21, languageCode: "en"), .many)
        XCTAssertEqual(gymPlural(2, one: "подход", few: "подхода", many: "подходов", languageCode: "ru"), "подхода")
        XCTAssertEqual(gymPlural(5, one: "підхід", few: "підходи", many: "підходів", languageCode: "uk"), "підходів")

        func sets(_ count: Int, _ languageCode: String) -> String {
            gymCount(
                count,
                englishOne: "set",
                englishMany: "sets",
                ukrainianOne: "підхід",
                ukrainianFew: "підходи",
                ukrainianMany: "підходів",
                languageCode: languageCode
            )
        }
        XCTAssertEqual(sets(2, "ru"), "2 подхода")
        XCTAssertEqual(sets(11, "ru"), "11 подходов")
        XCTAssertEqual(sets(21, "uk"), "21 підхід")
        XCTAssertEqual(sets(1, "en"), "1 set")
        XCTAssertEqual(sets(3, "en"), "3 sets")

        func weeks(_ count: Int, _ languageCode: String) -> String {
            gymPlural(
                count,
                en: ("week", "weeks"),
                uk: ("тиждень", "тижні", "тижнів"),
                ru: ("неделя", "недели", "недель"),
                languageCode: languageCode
            )
        }
        XCTAssertEqual(weeks(1, "en"), "week")
        XCTAssertEqual(weeks(4, "en"), "weeks")
        XCTAssertEqual(weeks(3, "uk"), "тижні")
        XCTAssertEqual(weeks(21, "ru"), "неделя")
        XCTAssertEqual(weeks(12, "ru"), "недель")
    }

    func testFinalCatalogQACopyIsExactInRussianAndUkrainian() {
        let russian: [String: String] = [
            "Shows exercise contributions for this muscle": "Показывает вклад упражнений в нагрузку на эту мышцу",
            "This removes the workout and every set. This action cannot be undone.": "Тренировка и все её подходы будут удалены. Это действие нельзя отменить.",
            "Build smart workout": "Создать умную тренировку",
            "+2.5": "+2,5",
            "Email": "Электронная почта",
            "Momentum": "Темп",
            "Achievements": "Достижения",
            "Resend confirmation email": "Повторно отправить письмо с подтверждением",
            "Your training history and next best move.": "История тренировок и следующий лучший шаг.",
            "Import backup": "Импорт резервной копии",
            "Balanced": "Баланс",
            "Sign in to keep workouts synchronized across your devices.": "Войдите, чтобы синхронизировать тренировки между устройствами.",
            "Avg volume": "Сред. объём",
            "Recent unlocks and the next solo milestones.": "Последние достижения и ближайшие личные цели.",
            "Total Reps": "Всего повторений",
            "Last": "Последний вес",
            "Previous": "Предыдущий подход"
        ]
        for (english, expected) in russian {
            XCTAssertEqual(gymLocalized(english, languageCode: "ru"), expected, english)
        }

        let ukrainian: [String: String] = [
            "Previous workout copied. Adjust any set before saving.": "Попереднє тренування скопійовано. За потреби змініть підходи перед збереженням.",
            "Email": "Електронна пошта",
            "Last": "Остання вага",
            "Previous": "Попередній підхід"
        ]
        for (english, expected) in ukrainian {
            XCTAssertEqual(gymLocalized(english, languageCode: "uk"), expected, english)
        }
    }

    func testUnknownAndRawErrorsUseLocalizedGenericCopyWithoutLeakingDetails() {
        let marker = "provider-private-marker-do-not-display"
        let rawErrors: [Error] = [
            NSError(
                domain: "GymAppTests.RawProvider",
                code: 418,
                userInfo: [NSLocalizedDescriptionKey: marker]
            ),
            AuthServiceError.server(marker),
            CloudSyncError.requestFailed(marker),
            GarminCloudError.requestFailed(statusCode: 502, message: marker),
            KeychainStoreError.unexpectedStatus(-25_300),
            WorkoutStoreError.corruptStore(marker),
            WorkoutStoreError.invalidWorkout(marker),
            WorkoutStoreError.unsupportedBackupSchema(999),
            WorkoutStoreError.malformedBackup(marker),
            WorkoutStoreError.importLimitExceeded(marker),
            WorkoutStoreError.persistenceFailure(marker)
        ]
        let expected = [
            "en": "Something went wrong. Try again.",
            "uk": "Щось пішло не так. Спробуйте ще раз.",
            "ru": "Что-то пошло не так. Попробуйте ещё раз."
        ]

        for error in rawErrors {
            for (languageCode, message) in expected {
                let rendered = gymErrorMessage(error, languageCode: languageCode)
                XCTAssertEqual(rendered, message)
                XCTAssertFalse(rendered.contains(marker))
                XCTAssertFalse(rendered.contains("502"))
                XCTAssertFalse(rendered.contains("999"))
                XCTAssertFalse(rendered.contains("25300"))
            }
        }

        let rawDynamicMessages = [
            "The local workout store is invalid: \(marker)",
            "The workout is invalid: \(marker)",
            "The backup is invalid: \(marker)",
            "Workout data could not be saved: \(marker)",
            "Unsupported local schema 999.",
            "Backup schema version 999 is not supported.",
            "The backup exceeds the allowed \(marker) limit.",
            "The secure session could not be accessed (-25300).",
            "Cloud sync failed (HTTP 502).",
            "Garmin cloud sync failed (HTTP 502)."
        ]
        for rawMessage in rawDynamicMessages {
            for (languageCode, message) in expected {
                let rendered = gymLocalized(rawMessage, languageCode: languageCode)
                XCTAssertEqual(rendered, message)
                XCTAssertFalse(rendered.contains(marker))
                XCTAssertFalse(rendered.contains("502"))
                XCTAssertFalse(rendered.contains("999"))
                XCTAssertFalse(rendered.contains("25300"))
            }
        }
    }

    func testSafeTypedAndRecognizedAuthErrorsRemainLocalized() {
        for languageCode in ["en", "uk", "ru"] {
            XCTAssertEqual(
                gymErrorMessage(AuthServiceError.invalidEmail, languageCode: languageCode),
                gymLocalized("Enter a valid email address.", languageCode: languageCode)
            )
            XCTAssertEqual(
                gymErrorMessage(
                    AuthServiceError.server("Invalid login credentials: provider detail"),
                    languageCode: languageCode
                ),
                gymLocalized("Email or password is incorrect.", languageCode: languageCode)
            )
        }
    }

    func testGarminDeviceCreationRecoveryErrorIsLocalizedInRussianAndUkrainian() {
        let error = GarminCloudError.deviceCreationRecoveryRequired
        XCTAssertEqual(
            gymErrorMessage(error, languageCode: "ru"),
            "Часы Garmin, возможно, уже были созданы на старом сервере, но ответ с их одноразовым токеном был потерян. Обновите список, выберите эти часы и смените их токен вместо создания новых."
        )
        XCTAssertEqual(
            gymErrorMessage(error, languageCode: "uk"),
            "Годинник Garmin, можливо, уже було створено на старішому сервері, але відповідь із його одноразовим токеном було втрачено. Оновіть список, виберіть цей годинник і змініть його токен замість створення нового."
        )
    }

    func testPushRevocationPendingStatusDefersLocalizationToSelectedAppLanguage() throws {
        let source = try iosSource("GymApp/UI/Screens/AccountSettingsView.swift")
        let rawStatusCase = "case .revocationPending: \"Off — server cleanup will retry\""

        XCTAssertTrue(source.contains(rawStatusCase))
        XCTAssertFalse(
            source.contains(
                "case .revocationPending: String(localized: \"Off — server cleanup will retry\")"
            )
        )
        XCTAssertTrue(source.contains("Text(gymLocalized(value))"))
        XCTAssertEqual(
            gymLocalized("Off — server cleanup will retry", languageCode: "ru"),
            "Выключено — очистка на сервере будет повторена"
        )
        XCTAssertEqual(
            gymLocalized("Off — server cleanup will retry", languageCode: "uk"),
            "Вимкнено — очищення на сервері буде повторено"
        )
    }

    func testAuthProviderFailureDoesNotReachPublishedMessage() async {
        let marker = "provider-private-marker-do-not-display"
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let session = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: session,
            defaults: temporaryDefaults(named: "safe-auth-provider-error")
        )
        AuthURLProtocolStub.handler = { request in
            try AuthURLProtocolStub.response(
                for: request,
                statusCode: 400,
                json: #"{"message":"provider-private-marker-do-not-display"}"#
            )
        }
        defer {
            AuthURLProtocolStub.handler = nil
            session.invalidateAndCancel()
        }

        await auth.signIn(email: "athlete@example.com", password: "Password9")

        XCTAssertTrue(auth.messageIsError)
        XCTAssertEqual(auth.message, "Something went wrong. Try again.")
        XCTAssertFalse(auth.message?.contains(marker) == true)
    }

    func testNewPasswordPolicyRequiresSixScalarsAndAtMost72UTF8Bytes() {
        XCTAssertTrue(GymPasswordPolicy.accepts("abcdef"))
        XCTAssertTrue(GymPasswordPolicy.accepts("lowercaseonly"))
        XCTAssertTrue(GymPasswordPolicy.accepts("123456"))
        XCTAssertFalse(GymPasswordPolicy.accepts("abcde"))
        XCTAssertFalse(GymPasswordPolicy.accepts(""))
        XCTAssertTrue(GymPasswordPolicy.accepts(String(repeating: "x", count: 72)))
        XCTAssertFalse(GymPasswordPolicy.accepts(String(repeating: "x", count: 73)))

        // Multibyte input: the minimum counts unicode scalars, the maximum counts UTF-8 bytes.
        XCTAssertTrue(GymPasswordPolicy.accepts(String(repeating: "🙂", count: 6)))
        XCTAssertFalse(GymPasswordPolicy.accepts(String(repeating: "🙂", count: 5)))
        XCTAssertTrue(GymPasswordPolicy.accepts(String(repeating: "🙂", count: 18)))
        XCTAssertFalse(GymPasswordPolicy.accepts(String(repeating: "🙂", count: 19)))
        XCTAssertTrue(GymPasswordPolicy.accepts(String(repeating: "x", count: 8) + String(repeating: "🙂", count: 16)))
        XCTAssertFalse(GymPasswordPolicy.accepts(String(repeating: "x", count: 9) + String(repeating: "🙂", count: 16)))
    }

    func testNewPasswordPolicyCopyAndServerWeakPasswordMappingAreLocalized() {
        XCTAssertEqual(
            GymPasswordPolicy.errorMessage,
            "Password must contain at least 6 characters and fit within 72 UTF-8 bytes."
        )
        XCTAssertEqual(
            gymLocalized(GymPasswordPolicy.errorMessage, languageCode: "uk"),
            "Пароль має містити щонайменше 6 символів і займати не більше 72 байтів у UTF-8."
        )
        XCTAssertEqual(
            gymLocalized(GymPasswordPolicy.errorMessage, languageCode: "ru"),
            "Пароль должен содержать не менее 6 символов и занимать не более 72 байт в UTF-8."
        )
        let hint = "Use at least 6 characters (up to 72 UTF-8 bytes)."
        XCTAssertEqual(
            gymLocalized(hint, languageCode: "uk"),
            "Використайте щонайменше 6 символів (до 72 байтів UTF-8)."
        )
        XCTAssertEqual(
            gymLocalized(hint, languageCode: "ru"),
            "Используйте не менее 6 символов (до 72 байт UTF-8)."
        )

        let weak = GymAuthServerMessages.weakPassword
        XCTAssertEqual(weak, "The new password does not meet the server password policy.")
        XCTAssertEqual(
            gymLocalized(weak, languageCode: "uk"),
            "Новий пароль не відповідає серверним вимогам."
        )
        XCTAssertEqual(
            gymLocalized(weak, languageCode: "ru"),
            "Новый пароль не соответствует требованиям сервера."
        )
        XCTAssertEqual(
            gymSafeEnglishErrorMessage(AuthServiceError.requestFailed(
                status: 422,
                message: "Password is known to be weak and easy to guess. Weak password."
            )),
            weak
        )
        XCTAssertEqual(
            gymSafeEnglishErrorMessage(AuthServiceError.server(weak)),
            weak
        )
    }

    func testLoginPasswordPolicyUsesExactUTF8ByteBoundaryAndLocalizedError() {
        let exactASCII = String(
            repeating: "a",
            count: GymLoginPasswordPolicy.maximumUTF8Bytes
        )
        let oversizedASCII = exactASCII + "a"
        let exactEmoji = String(repeating: "🙂", count: 256)
        let oversizedEmoji = exactEmoji + "a"

        XCTAssertEqual(exactASCII.utf8.count, 1_024)
        XCTAssertEqual(exactEmoji.utf8.count, 1_024)
        XCTAssertTrue(GymLoginPasswordPolicy.accepts(exactASCII))
        XCTAssertTrue(GymLoginPasswordPolicy.accepts(exactEmoji))
        XCTAssertFalse(GymLoginPasswordPolicy.accepts(oversizedASCII))
        XCTAssertFalse(GymLoginPasswordPolicy.accepts(oversizedEmoji))
        XCTAssertEqual(GymLoginPasswordPolicy.boundedDraft(oversizedASCII), exactASCII)
        XCTAssertEqual(GymLoginPasswordPolicy.boundedDraft(oversizedEmoji), exactEmoji)

        let cannotSplitFinalCharacter = String(repeating: "a", count: 1_023) + "🙂"
        let bounded = GymLoginPasswordPolicy.boundedDraft(cannotSplitFinalCharacter)
        XCTAssertEqual(bounded, String(repeating: "a", count: 1_023))
        XCTAssertLessThanOrEqual(
            bounded.utf8.count,
            GymLoginPasswordPolicy.maximumUTF8Bytes
        )

        XCTAssertEqual(
            gymErrorMessage(AuthServiceError.loginPasswordTooLong, languageCode: "en"),
            "Password is too long."
        )
        XCTAssertEqual(
            gymErrorMessage(AuthServiceError.loginPasswordTooLong, languageCode: "uk"),
            "Пароль задовгий."
        )
        XCTAssertEqual(
            gymErrorMessage(AuthServiceError.loginPasswordTooLong, languageCode: "ru"),
            "Пароль слишком длинный."
        )
    }

    func testSignInRejectsOversizedUTF8PasswordBeforeNetworkRequest() async {
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let session = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: session,
            defaults: temporaryDefaults(named: "oversized-login-password")
        )
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            return try AuthURLProtocolStub.response(
                for: request,
                statusCode: 500,
                json: #"{"message":"must not be reached"}"#
            )
        }
        defer {
            AuthURLProtocolStub.handler = nil
            session.invalidateAndCancel()
        }

        await auth.signIn(
            email: "athlete@example.com",
            password: String(repeating: "🙂", count: 257)
        )

        XCTAssertTrue(recorder.requests.isEmpty)
        XCTAssertNil(auth.session)
        XCTAssertTrue(auth.messageIsError)
        XCTAssertEqual(auth.message, GymLoginPasswordPolicy.errorMessage)
    }

    func testSignUpDisplayNameDraftMatchesSharedRule() {
        XCTAssertEqual(AuthDisplayNameRule.sanitizedDraft(String(repeating: "A", count: 40)),
                       String(repeating: "A", count: 32))
        XCTAssertEqual(AuthDisplayNameRule.sanitizedDraft(String(repeating: "Я", count: 33)),
                       String(repeating: "Я", count: 32))
        let math = "\u{1D400}"
        let clamped = AuthDisplayNameRule.sanitizedDraft(String(repeating: math, count: 40))
        XCTAssertEqual(AuthDisplayNameRule.scalarCount(clamped), 32)
        XCTAssertEqual(clamped, String(repeating: math, count: 32))
        XCTAssertEqual(AuthDisplayNameRule.sanitizedDraft("Ed.Fit-1_x"), "Ed.Fit-1_x")
        XCTAssertEqual(AuthDisplayNameRule.sanitizedDraft("Ed !@#/\\<>Fit"), "Ed Fit")
        XCTAssertEqual(AuthDisplayNameRule.sanitizedDraft("a  \t \n b   c"), "a b c")
        XCTAssertEqual(AuthDisplayNameRule.sanitizedDraft("!@#$%"), "")
        XCTAssertEqual(AuthDisplayNameRule.sanitizedDraft("E"), "E")
        XCTAssertEqual(AuthDisplayNameRule.scalarCount(AuthDisplayNameRule.sanitizedDraft("E")), 1)
    }

    func testAuthViewClearsOnlySensitiveDraftsAtCredentialLifecycleBoundaries() throws {
        var drafts = AuthCredentialDrafts(
            email: "athlete@example.com",
            repeatedEmail: "athlete@example.com",
            password: "login-secret",
            repeatedPassword: "signup-secret",
            displayName: "Athlete"
        )

        drafts.clearSensitiveFields()

        XCTAssertEqual(drafts.email, "athlete@example.com")
        XCTAssertEqual(drafts.repeatedEmail, "athlete@example.com")
        XCTAssertEqual(drafts.displayName, "Athlete")
        XCTAssertEqual(drafts.password, "")
        XCTAssertEqual(drafts.repeatedPassword, "")

        let source = try iosSource("GymApp/UI/Screens/AuthView.swift")
        XCTAssertTrue(source.contains(
            ".onChange(of: mode) { _, _ in\n            clearSensitiveDrafts()"
        ))
        XCTAssertTrue(source.contains(
            ".onChange(of: authService.pendingConfirmationEmail) { _, pendingEmail in"
        ))
        XCTAssertTrue(source.contains(
            "if pendingEmail != nil {\n                clearSensitiveDrafts()"
        ))
        XCTAssertTrue(source.contains(".onDisappear(perform: clearSensitiveDrafts)"))
        XCTAssertTrue(source.contains(
            "offlineMessage = nil\n                    clearSensitiveDrafts()\n                    showOfflineSheet = true"
        ))
        XCTAssertTrue(source.contains(
            "set: { text.wrappedValue = GymLoginPasswordPolicy.boundedDraft($0) }"
        ))
        XCTAssertTrue(source.contains(
            "!GymLoginPasswordPolicy.accepts(drafts.password)"
        ))
    }

    func testCurrentPasswordTooLongErrorIsLocalizedInEverySupportedLanguage() {
        XCTAssertEqual(
            gymErrorMessage(AuthServiceError.currentPasswordTooLong, languageCode: "en"),
            "Current password is too long."
        )
        XCTAssertEqual(
            gymErrorMessage(AuthServiceError.currentPasswordTooLong, languageCode: "uk"),
            "Поточний пароль задовгий."
        )
        XCTAssertEqual(
            gymErrorMessage(AuthServiceError.currentPasswordTooLong, languageCode: "ru"),
            "Текущий пароль слишком длинный."
        )
    }

    func testOversizedCurrentPasswordIsRejectedBeforeUpdateOrDeletionRequests() async throws {
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let session = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: session,
            defaults: temporaryDefaults(named: "oversized-current-password")
        )
        let cloud = cloudSession(userID: "oversized-current-password-user")
        try auth.installSessionForTesting(.cloud(cloud))
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            return try AuthURLProtocolStub.response(
                for: request,
                statusCode: 500,
                json: #"{"message":"must not be reached"}"#
            )
        }
        defer {
            AuthURLProtocolStub.handler = nil
            session.invalidateAndCancel()
        }
        let oversized = String(repeating: "🙂", count: 257)

        let updated = await auth.updatePassword(
            "UpdatedSecurePass9!",
            currentPassword: oversized
        )

        XCTAssertFalse(updated)
        XCTAssertEqual(auth.message, GymLoginPasswordPolicy.currentPasswordErrorMessage)
        XCTAssertTrue(auth.messageIsError)
        XCTAssertTrue(recorder.requests.isEmpty)

        do {
            try await auth.deleteCloudAccountOnServer(
                expectedUserID: cloud.userID,
                currentPassword: oversized
            )
            XCTFail("Oversized current password must stop account deletion before network I/O.")
        } catch AuthServiceError.currentPasswordTooLong {
            // Expected.
        } catch {
            XCTFail("Unexpected oversized current-password error: \(error)")
        }
        XCTAssertTrue(recorder.requests.isEmpty)
    }

    func testPasswordUpdateAndDeletionClearSensitiveDraftLifecycle() throws {
        var drafts = PasswordUpdateCredentialDrafts(
            currentPassword: "current-secret",
            verificationCode: "123456",
            password: "new-secret",
            repeatedPassword: "new-secret"
        )

        drafts.clearSensitiveFields()

        XCTAssertEqual(drafts.currentPassword, "")
        XCTAssertEqual(drafts.verificationCode, "")
        XCTAssertEqual(drafts.password, "")
        XCTAssertEqual(drafts.repeatedPassword, "")

        let updateView = try iosSource("GymApp/UI/Screens/PasswordUpdateView.swift")
        XCTAssertTrue(updateView.contains(
            "set: { source.wrappedValue = GymLoginPasswordPolicy.boundedDraft($0) }"
        ))
        XCTAssertTrue(updateView.contains(
            "!GymLoginPasswordPolicy.accepts(drafts.currentPassword)"
        ))
        XCTAssertTrue(updateView.contains(".onDisappear(perform: clearSensitiveDrafts)"))
        XCTAssertTrue(updateView.contains(
            "if updated {\n                clearSensitiveDrafts()\n                onDone()"
        ))

        let accountSettings = try iosSource("GymApp/UI/Screens/AccountSettingsView.swift")
        XCTAssertTrue(accountSettings.contains(
            "SecureField(\"Current password\", text: boundedCurrentPassword)"
        ))
        XCTAssertTrue(accountSettings.contains(
            "set: { currentPassword = GymLoginPasswordPolicy.boundedDraft($0) }"
        ))
        XCTAssertTrue(accountSettings.contains(
            "!currentPassword.isEmpty && GymLoginPasswordPolicy.accepts(currentPassword)"
        ))
        XCTAssertTrue(accountSettings.contains(".onDisappear { currentPassword = \"\" }"))
        XCTAssertTrue(accountSettings.contains(
            "currentPassword = \"\"\n                onDeleted()"
        ))
    }

    func testSignInAllowsLegacyPasswordWithoutApplyingNewPasswordPolicy() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let session = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: session,
            defaults: temporaryDefaults(named: "legacy-password-sign-in")
        )
        AuthURLProtocolStub.handler = { request in
            let bodyData = try XCTUnwrap(request.httpBody)
            let body = try XCTUnwrap(JSONSerialization.jsonObject(with: bodyData) as? [String: Any])
            XCTAssertEqual(body["password"] as? String, "legacy1")
            return try AuthURLProtocolStub.response(
                for: request,
                json: #"{"access_token":"legacy-access","refresh_token":"legacy-refresh","expires_in":3600,"user":{"id":"00000000-0000-0000-0000-000000000001","email":"athlete@example.com","user_metadata":{"display_name":"Athlete"}}}"#
            )
        }
        defer {
            AuthURLProtocolStub.handler = nil
            session.invalidateAndCancel()
        }

        await auth.signIn(email: "athlete@example.com", password: "legacy1")

        XCTAssertEqual(auth.session?.cloud?.email, "athlete@example.com")
        XCTAssertNil(auth.message)
    }

    func testSignUpShowsPersistentEmailConfirmationStateAndResendKeepsPKCE() async throws {
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let session = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: session,
            defaults: temporaryDefaults(named: "pending-email-confirmation")
        )
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            switch request.url?.path {
            case "/auth/v1/signup":
                return try AuthURLProtocolStub.response(
                    for: request,
                    json: #"{"id":"00000000-0000-0000-0000-000000000001","email":"athlete@example.com"}"#
                )
            case "/auth/v1/token":
                return try AuthURLProtocolStub.response(
                    for: request,
                    statusCode: 400,
                    json: #"{"message":"Email not confirmed"}"#
                )
            case "/auth/v1/resend":
                return try AuthURLProtocolStub.response(for: request, json: "{}")
            default:
                XCTFail("Unexpected auth request: \(request.url?.absoluteString ?? "nil")")
                return try AuthURLProtocolStub.response(for: request, statusCode: 404, json: "{}")
            }
        }
        defer {
            AuthURLProtocolStub.handler = nil
            session.invalidateAndCancel()
        }

        let signedIn = await auth.signUp(
            email: " Athlete@Example.com ",
            password: "SecurePass9!",
            displayName: "Athlete"
        )

        XCTAssertFalse(signedIn)
        XCTAssertNil(auth.session)
        XCTAssertEqual(auth.message, "Account created. Check your email, then return to GymApp.")
        XCTAssertFalse(auth.messageIsError)
        XCTAssertEqual(auth.pendingConfirmationEmail, "athlete@example.com")
        XCTAssertTrue(auth.pendingConfirmationEmailWasSent)

        let signupRequest = try XCTUnwrap(
            recorder.requests.first(where: { $0.url?.path == "/auth/v1/signup" })
        )
        let signupBody = try jsonObject(from: signupRequest)
        let signupChallenge = try XCTUnwrap(signupBody["code_challenge"] as? String)
        XCTAssertEqual(signupBody["code_challenge_method"] as? String, "s256")

        await auth.signIn(email: "athlete@example.com", password: "SecurePass9!")

        XCTAssertEqual(
            recorder.requests.filter { $0.url?.path == "/auth/v1/resend" }.count,
            0,
            "An unconfirmed sign-in must not silently consume the email-send rate limit."
        )
        XCTAssertEqual(auth.pendingConfirmationEmail, "athlete@example.com")
        XCTAssertTrue(auth.pendingConfirmationEmailWasSent)
        XCTAssertNil(auth.message)

        await auth.resendConfirmation(email: "athlete@example.com")

        let resendRequest = try XCTUnwrap(
            recorder.requests.first(where: { $0.url?.path == "/auth/v1/resend" })
        )
        let resendBody = try jsonObject(from: resendRequest)
        XCTAssertEqual(resendBody["type"] as? String, "signup")
        XCTAssertEqual(resendBody["email"] as? String, "athlete@example.com")
        XCTAssertEqual(resendBody["code_challenge"] as? String, signupChallenge)
        XCTAssertEqual(resendBody["code_challenge_method"] as? String, "s256")
        XCTAssertFalse(auth.messageIsError)

        auth.dismissEmailConfirmation(clearPendingRequest: false)
        XCTAssertNil(auth.pendingConfirmationEmail)
    }

    func testUnconfirmedSignInPersistsExplicitResendStateAndCompletesPKCE() async throws {
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let session = URLSession(configuration: configuration)
        let keychain = InMemoryKeychainStore()
        let defaults = temporaryDefaults(named: "unconfirmed-sign-in")
        let auth = AuthService(
            keychain: keychain,
            urlSession: session,
            defaults: defaults
        )
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            switch request.url?.path {
            case "/auth/v1/token" where request.url?.query?.contains("grant_type=password") == true:
                return try AuthURLProtocolStub.response(
                    for: request,
                    statusCode: 400,
                    json: #"{"message":"Email not confirmed"}"#
                )
            case "/auth/v1/resend":
                return try AuthURLProtocolStub.response(for: request, json: "{}")
            case "/auth/v1/token" where request.url?.query?.contains("grant_type=pkce") == true:
                return try AuthURLProtocolStub.response(
                    for: request,
                    json: #"{"access_token":"confirmed-access","refresh_token":"confirmed-refresh","expires_in":3600,"user":{"id":"00000000-0000-0000-0000-000000000001","email":"athlete@example.com","user_metadata":{"display_name":"Athlete"}}}"#
                )
            default:
                XCTFail("Unexpected auth request: \(request.url?.absoluteString ?? "nil")")
                return try AuthURLProtocolStub.response(for: request, statusCode: 404, json: "{}")
            }
        }
        defer {
            AuthURLProtocolStub.handler = nil
            session.invalidateAndCancel()
        }

        await auth.signIn(email: "athlete@example.com", password: "Password9")

        XCTAssertNil(auth.session)
        XCTAssertNil(auth.message)
        XCTAssertFalse(auth.messageIsError)
        XCTAssertEqual(auth.pendingConfirmationEmail, "athlete@example.com")
        XCTAssertFalse(auth.pendingConfirmationEmailWasSent)
        XCTAssertEqual(recorder.requests.count, 1)
        XCTAssertEqual(
            recorder.requests.filter { $0.url?.path == "/auth/v1/resend" }.count,
            0,
            "Sign-in must expose an explicit resend action instead of sending duplicate email."
        )

        let relaunched = AuthService(keychain: keychain, urlSession: session, defaults: defaults)
        XCTAssertEqual(relaunched.pendingConfirmationEmail, "athlete@example.com")
        XCTAssertFalse(relaunched.pendingConfirmationEmailWasSent)

        await relaunched.resendConfirmation(email: "athlete@example.com")

        let resendRequest = try XCTUnwrap(
            recorder.requests.first(where: { $0.url?.path == "/auth/v1/resend" })
        )
        let resendBody = try jsonObject(from: resendRequest)
        let challenge = try XCTUnwrap(resendBody["code_challenge"] as? String)
        XCTAssertEqual(challenge.count, 43)
        XCTAssertEqual(resendBody["code_challenge_method"] as? String, "s256")
        XCTAssertEqual(resendBody["email"] as? String, "athlete@example.com")
        XCTAssertEqual(resendBody["type"] as? String, "signup")
        XCTAssertTrue(relaunched.pendingConfirmationEmailWasSent)
        XCTAssertEqual(relaunched.message, "Confirmation email sent. Check inbox and spam.")

        let afterResendRelaunch = AuthService(
            keychain: keychain,
            urlSession: session,
            defaults: defaults
        )
        XCTAssertEqual(afterResendRelaunch.pendingConfirmationEmail, "athlete@example.com")
        XCTAssertTrue(afterResendRelaunch.pendingConfirmationEmailWasSent)

        let resendURL = try XCTUnwrap(resendRequest.url)
        let resendQuery = try XCTUnwrap(URLComponents(url: resendURL, resolvingAgainstBaseURL: false))
        let redirect = try XCTUnwrap(
            resendQuery.queryItems?.first(where: { $0.name == "redirect_to" })?.value
        )
        let redirectComponents = try XCTUnwrap(URLComponents(string: redirect))
        let state = try XCTUnwrap(
            redirectComponents.queryItems?.first(where: { $0.name == "state" })?.value
        )
        let callback = try XCTUnwrap(
            URL(
                string: "https://gymapptracker.com/auth/ios-callback.html?state=\(state)&purpose=signup&code=confirmation-code"
            )
        )

        await afterResendRelaunch.handleOpenURL(callback)

        let tokenRequest = try XCTUnwrap(recorder.requests.first(where: {
            $0.url?.path == "/auth/v1/token"
                && $0.url?.query?.contains("grant_type=pkce") == true
        }))
        let tokenBody = try jsonObject(from: tokenRequest)
        let verifier = try XCTUnwrap(tokenBody["code_verifier"] as? String)
        XCTAssertEqual(tokenBody["auth_code"] as? String, "confirmation-code")
        XCTAssertEqual(pkceChallenge(for: verifier), challenge)
        XCTAssertEqual(afterResendRelaunch.session?.cloud?.email, "athlete@example.com")
        XCTAssertNil(afterResendRelaunch.pendingConfirmationEmail)
    }

    func testLostSignupResponsePreservesPKCETransactionForExplicitResend() async throws {
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let keychain = InMemoryKeychainStore()
        let defaults = temporaryDefaults(named: "signup-outcome-unknown")
        let auth = AuthService(keychain: keychain, urlSession: urlSession, defaults: defaults)
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            switch request.url?.path {
            case "/auth/v1/signup":
                throw URLError(.networkConnectionLost)
            case "/auth/v1/resend":
                return try AuthURLProtocolStub.response(for: request, json: "{}")
            default:
                XCTFail("Unexpected signup recovery request: \(request.url?.absoluteString ?? "nil")")
                return try AuthURLProtocolStub.response(for: request, statusCode: 404, json: "{}")
            }
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        let signedIn = await auth.signUp(
            email: "athlete@example.com",
            password: "SecurePass9!",
            displayName: "Athlete"
        )

        XCTAssertFalse(signedIn)
        XCTAssertEqual(auth.pendingConfirmationEmail, "athlete@example.com")
        XCTAssertFalse(auth.pendingConfirmationEmailWasSent)
        let signupRequest = try XCTUnwrap(
            recorder.requests.first(where: { $0.url?.path == "/auth/v1/signup" })
        )
        let signupChallenge = try XCTUnwrap(
            try jsonObject(from: signupRequest)["code_challenge"] as? String
        )

        let relaunched = AuthService(
            keychain: keychain,
            urlSession: urlSession,
            defaults: defaults
        )
        XCTAssertEqual(relaunched.pendingConfirmationEmail, "athlete@example.com")
        await relaunched.resendConfirmation(email: "athlete@example.com")

        let resendRequest = try XCTUnwrap(
            recorder.requests.first(where: { $0.url?.path == "/auth/v1/resend" })
        )
        let resendBody = try jsonObject(from: resendRequest)
        XCTAssertEqual(resendBody["code_challenge"] as? String, signupChallenge)
        XCTAssertEqual(resendBody["code_challenge_method"] as? String, "s256")
        XCTAssertTrue(relaunched.pendingConfirmationEmailWasSent)
    }

    func testLostRecoveryResponseReusesSamePKCETransactionOnRetry() async throws {
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: temporaryDefaults(named: "recovery-outcome-unknown")
        )
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            let recoveryRequests = recorder.requests.filter { $0.url?.path == "/auth/v1/recover" }
            if recoveryRequests.count == 1 {
                throw URLError(.networkConnectionLost)
            }
            return try AuthURLProtocolStub.response(for: request, json: "{}")
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        await auth.requestPasswordReset(email: "athlete@example.com")
        XCTAssertTrue(auth.messageIsError)
        await auth.requestPasswordReset(email: "athlete@example.com")

        let requests = recorder.requests.filter { $0.url?.path == "/auth/v1/recover" }
        XCTAssertEqual(requests.count, 2)
        let first = try jsonObject(from: try XCTUnwrap(requests.first))
        let second = try jsonObject(from: try XCTUnwrap(requests.last))
        XCTAssertEqual(first["code_challenge"] as? String, second["code_challenge"] as? String)
        XCTAssertEqual(first["code_challenge_method"] as? String, "s256")
        XCTAssertFalse(auth.messageIsError)
        XCTAssertTrue(auth.message?.contains("Password reset email sent") == true)
    }

    func testCloudSyncIndicatorPublishesSafeMessageAndRethrowsOriginalError() async {
        let marker = "provider-private-marker-do-not-display"
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            defaults: temporaryDefaults(named: "safe-cloud-indicator-error")
        )
        let cloud = CloudSyncService(auth: auth)

        do {
            let _: Void = try await cloud.withSyncIndicator {
                throw CloudSyncError.requestFailed(marker)
            }
            XCTFail("The original cloud error must be rethrown.")
        } catch CloudSyncError.requestFailed(let detail) {
            XCTAssertEqual(detail, marker)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        XCTAssertFalse(cloud.isSyncing)
        XCTAssertEqual(cloud.lastError, "Something went wrong. Try again.")
        XCTAssertFalse(cloud.lastError?.contains(marker) == true)
    }

    func testCloudSaveForcesOneRefreshAndReusesNewBearer() async throws {
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: temporaryDefaults(named: "cloud-forced-refresh")
        )
        let account = cloudSession(userID: "cloud-forced-refresh-user")
        try auth.installSessionForTesting(.cloud(account))
        let cloud = CloudSyncService(auth: auth, urlSession: urlSession)
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            let bearer = request.value(forHTTPHeaderField: "Authorization")
            switch (request.url?.path, request.httpMethod) {
            case ("/rest/v1/user_states", "GET"):
                XCTAssertEqual(bearer, "Bearer \(account.accessToken)")
                return try AuthURLProtocolStub.response(for: request, json: "[]")
            case ("/rest/v1/user_states", "POST") where bearer == "Bearer \(account.accessToken)":
                return try AuthURLProtocolStub.response(
                    for: request,
                    statusCode: 401,
                    json: #"{"message":"JWT expired"}"#
                )
            case ("/auth/v1/token", "POST"):
                return try AuthURLProtocolStub.response(
                    for: request,
                    json: #"{"access_token":"refreshed-cloud-access","refresh_token":"refreshed-cloud-refresh","expires_in":3600,"user":{"id":"cloud-forced-refresh-user","email":"cloud-forced-refresh-user@example.com","user_metadata":{"display_name":"Cloud"}}}"#
                )
            case ("/rest/v1/user_states", "POST"):
                XCTAssertEqual(bearer, "Bearer refreshed-cloud-access")
                return try AuthURLProtocolStub.response(
                    for: request,
                    json: #"[{"updated_at":"2026-07-22T12:00:00.000000Z"}]"#
                )
            case ("/rest/v1/profiles", "POST"):
                XCTAssertEqual(bearer, "Bearer refreshed-cloud-access")
                return try AuthURLProtocolStub.response(for: request, json: "{}")
            case ("/rest/v1/rpc/social_sync_workout_durations", "POST"):
                XCTAssertEqual(bearer, "Bearer refreshed-cloud-access")
                return try workoutDurationSyncResponse(for: request)
            default:
                XCTFail("Unexpected cloud forced-refresh request: \(request.url?.absoluteString ?? "nil")")
                return try AuthURLProtocolStub.response(for: request, statusCode: 404, json: "{}")
            }
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        let initialState = try await cloud.loadRemoteState(expectedUserID: account.userID)
        XCTAssertNil(initialState)
        try await cloud.saveRemoteState(
            backupData: Data("{}".utf8),
            xp: 10,
            level: 2,
            workouts: 1,
            expectedUserID: account.userID
        )

        XCTAssertEqual(
            recorder.requests.filter {
                $0.url?.path == "/auth/v1/token"
                    && $0.url?.query?.contains("grant_type=refresh_token") == true
            }.count,
            1
        )
        XCTAssertEqual(auth.session?.cloud?.accessToken, "refreshed-cloud-access")
        XCTAssertEqual(
            recorder.requests.last?.value(forHTTPHeaderField: "Authorization"),
            "Bearer refreshed-cloud-access"
        )
    }

    func testCloudRepeatedForbiddenRefreshesOnceAndKeepsSession() async throws {
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: temporaryDefaults(named: "cloud-repeated-forbidden")
        )
        let account = cloudSession(userID: "cloud-repeated-forbidden-user")
        try auth.installSessionForTesting(.cloud(account))
        let cloud = CloudSyncService(auth: auth, urlSession: urlSession)
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            if request.url?.path == "/auth/v1/token" {
                return try AuthURLProtocolStub.response(
                    for: request,
                    json: #"{"access_token":"forbidden-refreshed-access","refresh_token":"forbidden-refreshed-refresh","expires_in":3600,"user":{"id":"cloud-repeated-forbidden-user","email":"cloud-repeated-forbidden-user@example.com","user_metadata":{"display_name":"Cloud"}}}"#
                )
            }
            XCTAssertEqual(request.url?.path, "/rest/v1/user_states")
            return try AuthURLProtocolStub.response(
                for: request,
                statusCode: 403,
                json: #"{"message":"policy denied"}"#
            )
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        do {
            _ = try await cloud.loadRemoteState(expectedUserID: account.userID)
            XCTFail("A repeated 403 must surface after one refresh and one retry.")
        } catch CloudSyncError.requestFailed(let message) {
            XCTAssertEqual(message, "policy denied")
        } catch {
            XCTFail("Unexpected repeated-forbidden error: \(error)")
        }

        XCTAssertEqual(
            recorder.requests.filter { $0.url?.path == "/rest/v1/user_states" }.count,
            2
        )
        XCTAssertEqual(
            recorder.requests.filter { $0.url?.path == "/auth/v1/token" }.count,
            1
        )
        XCTAssertEqual(auth.session?.cloud?.accessToken, "forbidden-refreshed-access")
    }

    func testCatalogSeedMarkerPreservesDeletedBuiltInExercise() throws {
        let directory = try temporaryDirectory(named: "catalog-seed-once")
        let store = try WorkoutStore(
            accountStorageKey: "catalog-seed-once",
            directoryURL: directory
        )

        XCTAssertEqual(try store.seedBuiltInExercises(), 53)
        XCTAssertEqual(store.catalogSeedVersion, BuiltInExerciseCatalog.seedVersion)
        let bench = try XCTUnwrap(store.exercises.first { $0.catalogKey == "bench_press" })
        try store.deleteExercise(id: bench.id)

        XCTAssertEqual(try store.seedBuiltInExercises(), 0)
        XCTAssertFalse(store.exercises.contains { $0.catalogKey == "bench_press" })

        let reopened = try WorkoutStore(
            accountStorageKey: "catalog-seed-once",
            directoryURL: directory
        )
        XCTAssertEqual(reopened.catalogSeedVersion, BuiltInExerciseCatalog.seedVersion)
        XCTAssertEqual(try reopened.seedBuiltInExercises(), 0)
        XCTAssertFalse(reopened.exercises.contains { $0.catalogKey == "bench_press" })
        XCTAssertEqual(try reopened.makeBackup().catalogSeedVersion, BuiltInExerciseCatalog.seedVersion)
    }

    func testCompletedBuiltInSeedsDoNotRewriteAccountEnvelope() throws {
        let store = try WorkoutStore(
            accountStorageKey: "seed-no-op",
            directoryURL: try temporaryDirectory(named: "seed-no-op")
        )
        XCTAssertGreaterThan(try store.seedBuiltInExercises(), 0)
        XCTAssertGreaterThan(try store.seedDefaultMuscleMappings(), 0)
        let persistedBefore = try Data(contentsOf: store.storageURL)

        Thread.sleep(forTimeInterval: 0.02)
        XCTAssertEqual(try store.seedBuiltInExercises(), 0)
        XCTAssertEqual(try store.seedDefaultMuscleMappings(), 0)

        XCTAssertEqual(try Data(contentsOf: store.storageURL), persistedBefore)
    }

    func testDerivedWorkoutCachesInvalidateOnMutationAndAccountSwitch() throws {
        let store = try WorkoutStore(
            accountStorageKey: "derived-cache-a",
            directoryURL: try temporaryDirectory(named: "derived-cache")
        )
        let exercise = try store.addExercise(name: "Derived cache press")

        XCTAssertTrue(store.workoutSummaries.isEmpty)
        XCTAssertTrue(store.allExerciseHistory().isEmpty)
        XCTAssertEqual(store.progressStats(exerciseID: exercise.id).setCount, 0)

        _ = try store.createWorkout(
            date: Date(timeIntervalSince1970: 1_780_000_000),
            exercises: [
                WorkoutExerciseDraft(
                    exerciseID: exercise.id,
                    sets: [
                        .init(weight: 80, reps: 8),
                        .init(weight: 85, reps: 6)
                    ]
                )
            ]
        )
        XCTAssertEqual(store.workoutSummaries.count, 1)
        XCTAssertEqual(store.allExerciseHistory().map(\.weight), [80, 85])
        XCTAssertEqual(store.progressStats(exerciseID: exercise.id).setCount, 2)
        XCTAssertEqual(store.progressStats(exerciseID: exercise.id).maxWeight, 85)

        try store.switchAccount(to: "derived-cache-b")
        XCTAssertTrue(store.workoutSummaries.isEmpty)
        XCTAssertTrue(store.allExerciseHistory().isEmpty)
        XCTAssertEqual(store.progressStats(exerciseID: exercise.id).setCount, 0)

        try store.switchAccount(to: "derived-cache-a")
        XCTAssertEqual(store.workoutSummaries.count, 1)
        XCTAssertEqual(store.allExerciseHistory().map(\.exerciseID), [exercise.id, exercise.id])
        XCTAssertEqual(store.progressStats(exerciseID: exercise.id).setCount, 2)
    }

    func testAssistedDipLegacyAliasMigratesInPlaceWithoutMergingStandardDips() throws {
        let store = try WorkoutStore(
            accountStorageKey: "assisted-dip-alias",
            directoryURL: try temporaryDirectory(named: "assisted-dip-alias")
        )
        let legacy = try store.addExercise(name: "підтягування с брусьями")
        _ = try store.createWorkout(
            date: Date(timeIntervalSince1970: 1_780_000_000),
            exercises: [
                WorkoutExerciseDraft(
                    exerciseID: legacy.id,
                    sets: [.init(weight: 45, reps: 8)]
                )
            ]
        )

        XCTAssertEqual(try store.seedBuiltInExercises(), 52)

        let migrated = try XCTUnwrap(store.exercises.first { $0.catalogKey == "assisted_dip" })
        XCTAssertEqual(migrated.id, legacy.id)
        XCTAssertEqual(migrated.name, "підтягування с брусьями")
        XCTAssertEqual(store.workouts.first?.exercises.first?.exerciseID, legacy.id)
        XCTAssertEqual(store.exercises.filter { $0.catalogKey == "assisted_dip" }.count, 1)
        XCTAssertEqual(store.exercises.filter { $0.catalogKey == "dips" }.count, 1)
    }

    func testLegacyExerciseJSONInfersCatalogKeyWithoutChangingRawName() throws {
        let id = UUID()
        let legacyJSON = #"{"id":"\#(id.uuidString)","name":"Станова тяга"}"#.data(using: .utf8)!

        let exercise = try JSONDecoder().decode(Exercise.self, from: legacyJSON)

        XCTAssertEqual(exercise.id, id)
        XCTAssertEqual(exercise.name, "Станова тяга")
        XCTAssertEqual(exercise.catalogKey, "deadlift")
        let encoded = try JSONSerialization.jsonObject(with: JSONEncoder().encode(exercise)) as? [String: Any]
        XCTAssertEqual(encoded?["catalogKey"] as? String, "deadlift")
    }

    func testBackupCarriesCatalogKeyAndLegacyBackupInfersIt() throws {
        let source = try WorkoutStore(
            accountStorageKey: "catalog-source",
            directoryURL: try temporaryDirectory(named: "catalog-source")
        )
        let squat = try source.addExercise(name: "Присідання зі штангою")
        _ = try source.createWorkout(
            date: Date(timeIntervalSince1970: 1_750_000_000),
            exercises: [
                WorkoutExerciseDraft(
                    exerciseID: squat.id,
                    sets: [.init(weight: 80, reps: 8)]
                )
            ]
        )
        let owner = BackupOwner(accountID: "catalog-source", remote: false)
        let data = try source.exportBackupData(owner: owner)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let exercises = try XCTUnwrap(object["exercises"] as? [[String: Any]])
        XCTAssertEqual(exercises.first?["catalogKey"] as? String, "squat")
        let sessions = try XCTUnwrap(object["sessions"] as? [[String: Any]])
        let workoutExercises = try XCTUnwrap(sessions.first?["exercises"] as? [[String: Any]])
        XCTAssertEqual(workoutExercises.first?["catalogKey"] as? String, "squat")

        object["exercises"] = exercises.map { item in
            var legacy = item
            legacy.removeValue(forKey: "catalogKey")
            return legacy
        }
        object["sessions"] = sessions.map { session in
            var legacySession = session
            if let blocks = session["exercises"] as? [[String: Any]] {
                legacySession["exercises"] = blocks.map { block in
                    var legacyBlock = block
                    legacyBlock.removeValue(forKey: "catalogKey")
                    return legacyBlock
                }
            }
            return legacySession
        }
        let legacyData = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
        let target = try WorkoutStore(
            accountStorageKey: "catalog-target",
            directoryURL: try temporaryDirectory(named: "catalog-target")
        )
        let result = try target.importBackup(
            data: legacyData,
            activeOwner: BackupOwner(accountID: "catalog-target", remote: false)
        )

        XCTAssertEqual(result.addedExercises, 1)
        XCTAssertEqual(target.exercises.first?.name, "Присідання зі штангою")
        XCTAssertEqual(target.exercises.first?.catalogKey, "squat")
        XCTAssertEqual(target.exercises.first.map { gymExerciseName($0, languageCode: "en") }, "Squat")
    }

    func testImportReusesExistingBuiltInAcrossLanguages() throws {
        let target = try WorkoutStore(
            accountStorageKey: "catalog-bilingual-target",
            directoryURL: try temporaryDirectory(named: "catalog-bilingual-target")
        )
        let existing = try target.addExercise(name: "Присідання зі штангою")
        let owner = BackupOwner(accountID: "catalog-bilingual-target", remote: false)
        let backup = GymBackup(
            exportedAt: 1_750_000_000_000,
            diagnostics: false,
            owner: owner,
            exercises: [BackupExercise(name: "Squat", catalogKey: "squat")],
            sessions: [
                BackupSession(
                    date: 1_750_000_000_000,
                    exercises: [
                        BackupWorkoutExercise(
                            name: "Squat",
                            catalogKey: "squat",
                            sets: [BackupSet(weight: 80, reps: 8)]
                        )
                    ]
                )
            ],
            summary: nil
        )

        let result = try target.importBackup(
            data: JSONEncoder().encode(backup),
            activeOwner: owner
        )

        XCTAssertEqual(result.addedExercises, 0)
        XCTAssertEqual(target.exercises.count, 1)
        XCTAssertEqual(target.exercises.first?.id, existing.id)
        XCTAssertEqual(target.exercises.first?.name, "Присідання зі штангою")
        XCTAssertEqual(target.workouts.first?.exercises.first?.exerciseID, existing.id)
    }

    func testExerciseCrudRejectsBuiltInAliasesAsDuplicates() throws {
        let store = try WorkoutStore(
            accountStorageKey: "catalog-duplicate-target",
            directoryURL: try temporaryDirectory(named: "catalog-duplicate-target")
        )
        let squat = try store.addExercise(name: "Присідання зі штангою")

        XCTAssertThrowsError(try store.addExercise(name: "Squat")) { error in
            XCTAssertEqual(error as? WorkoutStoreError, .duplicateExerciseName)
        }
        let custom = try store.addExercise(name: "My custom movement")
        XCTAssertThrowsError(try store.renameExercise(id: custom.id, to: "Barbell Squat")) { error in
            XCTAssertEqual(error as? WorkoutStoreError, .duplicateExerciseName)
        }
        XCTAssertEqual(store.exercises.map(\.id).sorted { $0.uuidString < $1.uuidString }, [squat.id, custom.id].sorted { $0.uuidString < $1.uuidString })
    }

    func testImportDoesNotRedirectRecognizedNamesWithHostileCatalogKeys() throws {
        let target = try WorkoutStore(
            accountStorageKey: "catalog-conflict-target",
            directoryURL: try temporaryDirectory(named: "catalog-conflict-target")
        )
        let bench = try target.addExercise(name: "Bench Press")
        let squat = try target.addExercise(name: "Присідання зі штангою")
        let owner = BackupOwner(accountID: "catalog-conflict-target", remote: false)
        let hostileBackup: [String: Any] = [
            "schemaVersion": GymBackup.currentSchemaVersion,
            "exportedAt": 1_750_000_000_000 as Int64,
            "app": "GymApp",
            "diagnostics": false,
            "owner": [
                "accountId": "catalog-conflict-target",
                "remote": false
            ],
            "exercises": [],
            "sessions": [[
                "date": 1_750_000_000_000 as Int64,
                "exercises": [
                    [
                        "name": "Squat",
                        "catalogKey": "bench_press",
                        "sets": [["weight": 80.0, "reps": 8]]
                    ],
                    [
                        "name": "Barbell Squat",
                        "catalogKey": "not-a-real-catalog-key",
                        "sets": [["weight": 82.5, "reps": 6]]
                    ]
                ]
            ]]
        ]
        let data = try JSONSerialization.data(withJSONObject: hostileBackup, options: [.sortedKeys])

        let result = try target.importBackup(data: data, activeOwner: owner)

        XCTAssertEqual(result.addedExercises, 0)
        XCTAssertEqual(result.importedSessions, 1)
        XCTAssertEqual(target.exercises.count, 2)
        let importedWorkout = try XCTUnwrap(target.workouts.first)
        XCTAssertEqual(importedWorkout.exercises.count, 2)
        XCTAssertEqual(importedWorkout.exercises.map(\.exerciseID), [squat.id, squat.id])
        XCTAssertEqual(importedWorkout.exercises.map { $0.sets.count }, [1, 1])
        XCTAssertEqual(
            importedWorkout.exercises.compactMap { $0.sets.first?.weight },
            [80.0, 82.5]
        )
        XCTAssertFalse(importedWorkout.exercises.contains { $0.exerciseID == bench.id })
    }

    func testImportKeepsUnknownNonblankNameCustomDespiteHostileCatalogKey() throws {
        XCTAssertNil(
            BuiltInExerciseCatalog.resolvedKey(
                catalogKey: "bench_press",
                name: "Imported custom label"
            )
        )
        XCTAssertEqual(
            BuiltInExerciseCatalog.resolvedKey(catalogKey: "bench_press", name: "   "),
            "bench_press"
        )

        let target = try WorkoutStore(
            accountStorageKey: "catalog-custom-hostile-key-target",
            directoryURL: try temporaryDirectory(named: "catalog-custom-hostile-key-target")
        )
        let bench = try target.addExercise(name: "Bench Press")
        let owner = BackupOwner(accountID: "catalog-custom-hostile-key-target", remote: false)
        let hostileBackup: [String: Any] = [
            "schemaVersion": GymBackup.currentSchemaVersion,
            "exportedAt": 1_750_000_000_000 as Int64,
            "app": "GymApp",
            "diagnostics": false,
            "owner": [
                "accountId": "catalog-custom-hostile-key-target",
                "remote": false
            ],
            "exercises": [],
            "sessions": [[
                "date": 1_750_000_000_000 as Int64,
                "exercises": [[
                    "name": "Imported custom label",
                    "catalogKey": "bench_press",
                    "sets": [["weight": 42.5, "reps": 9]]
                ]]
            ]]
        ]
        let data = try JSONSerialization.data(withJSONObject: hostileBackup, options: [.sortedKeys])

        let result = try target.importBackup(data: data, activeOwner: owner)

        XCTAssertEqual(result.addedExercises, 1)
        XCTAssertEqual(result.importedSessions, 1)
        let custom = try XCTUnwrap(target.exercises.first { $0.name == "Imported custom label" })
        XCTAssertNil(custom.catalogKey)
        XCTAssertNotEqual(custom.id, bench.id)
        let importedExercise = try XCTUnwrap(target.workouts.first?.exercises.first)
        XCTAssertEqual(importedExercise.exerciseID, custom.id)
        XCTAssertEqual(importedExercise.sets.count, 1)
        XCTAssertEqual(importedExercise.sets.first?.weight, 42.5)
        XCTAssertEqual(importedExercise.sets.first?.reps, 9)
    }

    func testRemoteBackupCannotCrossAccounts() throws {
        let source = try WorkoutStore(accountStorageKey: "cloud_a", directoryURL: try temporaryDirectory(named: "cloud-a"))
        let exercise = try source.addExercise(name: "Squat")
        _ = try source.createWorkout(
            date: Date(),
            exercises: [WorkoutExerciseDraft(exerciseID: exercise.id, sets: [.init(weight: 100, reps: 5)])]
        )
        let data = try source.exportBackupData(
            owner: BackupOwner(accountID: "cloud_a", userID: "user-a", email: "a@example.com", remote: true)
        )
        let target = try WorkoutStore(accountStorageKey: "cloud_b", directoryURL: try temporaryDirectory(named: "cloud-b"))

        XCTAssertThrowsError(
            try target.importBackup(
                data: data,
                activeOwner: BackupOwner(accountID: "cloud_b", userID: "user-b", email: "b@example.com", remote: true)
            )
        ) { error in
            XCTAssertEqual(error as? WorkoutStoreError, .backupOwnerMismatch)
        }
        XCTAssertThrowsError(
            try target.restoreBackup(
                data: data,
                activeOwner: BackupOwner(accountID: "cloud_b", userID: "user-b", email: "b@example.com", remote: true)
            )
        ) { error in
            XCTAssertEqual(error as? WorkoutStoreError, .backupOwnerMismatch)
        }

        let matchingOwner = BackupOwner(
            accountID: "cloud_a",
            userID: "user-a",
            email: "a@example.com",
            remote: true
        )
        let matchingTarget = try WorkoutStore(
            accountStorageKey: "cloud_a",
            directoryURL: try temporaryDirectory(named: "cloud-owner-required")
        )
        var ownerlessObject = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )
        ownerlessObject.removeValue(forKey: "owner")
        let ownerlessData = try JSONSerialization.data(withJSONObject: ownerlessObject)
        XCTAssertThrowsError(
            try matchingTarget.importBackup(data: ownerlessData, activeOwner: matchingOwner)
        ) { error in
            XCTAssertEqual(error as? WorkoutStoreError, .backupOwnerMismatch)
        }

        var falselyLocalObject = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )
        var falselyLocalOwner = try XCTUnwrap(falselyLocalObject["owner"] as? [String: Any])
        falselyLocalOwner["remote"] = false
        falselyLocalObject["owner"] = falselyLocalOwner
        let falselyLocalData = try JSONSerialization.data(withJSONObject: falselyLocalObject)
        XCTAssertThrowsError(
            try matchingTarget.importBackup(data: falselyLocalData, activeOwner: matchingOwner)
        ) { error in
            XCTAssertEqual(error as? WorkoutStoreError, .backupOwnerMismatch)
        }
        XCTAssertEqual(matchingTarget.snapshot, WorkoutDataSnapshot())
    }

    func testAuthenticatedPWACloudBackupsMigrateToWritableSharedEnvelope() throws {
        let owner = BackupOwner(
            accountID: "cloud_pwa-user",
            userID: "pwa-user",
            email: "pwa-user@example.com",
            remote: true
        )

        let flat = try pwaFlatCloudData(exerciseName: "PWA Bench")
        let preparedFlat = try WorkoutStore.prepareCloudBackup(flat, activeOwner: owner)
        XCTAssertTrue(preparedFlat.roundTripSafe)
        XCTAssertTrue(preparedFlat.requiresCanonicalUpload)
        let flatRoot = try XCTUnwrap(
            JSONSerialization.jsonObject(with: preparedFlat.data) as? [String: Any]
        )
        let flatExtensions = try XCTUnwrap(flatRoot["extensions"] as? [String: Any])
        let flatPWA = try XCTUnwrap(flatExtensions["pwa"] as? [String: Any])
        XCTAssertEqual(flatPWA["language"] as? String, "uk")
        XCTAssertNil(flatRoot["language"])
        XCTAssertNotNil(flatRoot["summary"])

        var ambiguousOwnerless = try XCTUnwrap(
            JSONSerialization.jsonObject(with: flat) as? [String: Any]
        )
        ambiguousOwnerless["source"] = "unknown-ownerless-client"
        XCTAssertThrowsError(
            try WorkoutStore.prepareCloudBackup(
                JSONSerialization.data(
                    withJSONObject: ambiguousOwnerless,
                    options: [.sortedKeys]
                ),
                activeOwner: owner
            )
        )

        let flatTarget = try WorkoutStore(
            accountStorageKey: owner.accountID!,
            directoryURL: try temporaryDirectory(named: "pwa-flat-target")
        )
        let flatResult = try flatTarget.restoreBackup(
            data: preparedFlat.data,
            activeOwner: owner
        )
        XCTAssertEqual(flatResult.importedSessions, 1)
        XCTAssertEqual(flatTarget.exercises.map(\.name), ["PWA Bench"])

        let schemaBackup = try pwaSchemaCloudData(
            exerciseName: "PWA Squat",
            userID: "pwa-user"
        )
        let preparedSchema = try WorkoutStore.prepareCloudBackup(
            schemaBackup,
            activeOwner: owner
        )
        XCTAssertTrue(preparedSchema.roundTripSafe)
        XCTAssertTrue(preparedSchema.requiresCanonicalUpload)
        let schemaTarget = try WorkoutStore(
            accountStorageKey: owner.accountID!,
            directoryURL: try temporaryDirectory(named: "pwa-schema-target")
        )
        _ = try schemaTarget.restoreBackup(data: preparedSchema.data, activeOwner: owner)
        XCTAssertEqual(schemaTarget.exercises.map(\.name), ["PWA Squat"])

        let native = try remoteBackupData(exerciseName: "Native Deadlift", owner: owner)
        XCTAssertTrue(
            try WorkoutStore.prepareCloudBackup(native, activeOwner: owner).roundTripSafe
        )
        var ownerlessNativeRoot = try XCTUnwrap(
            JSONSerialization.jsonObject(with: native) as? [String: Any]
        )
        ownerlessNativeRoot.removeValue(forKey: "owner")
        XCTAssertThrowsError(
            try WorkoutStore.prepareCloudBackup(
                JSONSerialization.data(
                    withJSONObject: ownerlessNativeRoot,
                    options: [.sortedKeys]
                ),
                activeOwner: owner
            )
        ) { error in
            XCTAssertEqual(error as? WorkoutStoreError, .backupOwnerMismatch)
        }
        var nativeFlatRoot = try XCTUnwrap(
            JSONSerialization.jsonObject(with: native) as? [String: Any]
        )
        var nativeFlatSessions = try XCTUnwrap(nativeFlatRoot["sessions"] as? [[String: Any]])
        var nativeFlatSession = try XCTUnwrap(nativeFlatSessions.first)
        let nativeBlocks = try XCTUnwrap(nativeFlatSession["exercises"] as? [[String: Any]])
        let nativeBlock = try XCTUnwrap(nativeBlocks.first)
        let nativeName = try XCTUnwrap(nativeBlock["name"] as? String)
        let nativeSets = try XCTUnwrap(nativeBlock["sets"] as? [[String: Any]])
        nativeFlatSession.removeValue(forKey: "exercises")
        nativeFlatSession["sets"] = nativeSets.map { set in
            var flatSet = set
            flatSet["exerciseName"] = nativeName
            return flatSet
        }
        nativeFlatSessions[0] = nativeFlatSession
        nativeFlatRoot["sessions"] = nativeFlatSessions
        let nativeFlat = try JSONSerialization.data(
            withJSONObject: nativeFlatRoot,
            options: [.sortedKeys]
        )
        XCTAssertFalse(
            try WorkoutStore.prepareCloudBackup(nativeFlat, activeOwner: owner).roundTripSafe
        )

        let foreign = try pwaSchemaCloudData(
            exerciseName: "Foreign Secret",
            userID: "other-user"
        )
        XCTAssertThrowsError(
            try WorkoutStore.prepareCloudBackup(foreign, activeOwner: owner)
        ) { error in
            XCTAssertEqual(error as? WorkoutStoreError, .backupOwnerMismatch)
        }
    }

    func testFreshDeviceCloudRestoreTreatsMissingCatalogSeedMarkerAsCurrent() throws {
        let userID = "00000000-0000-4000-8000-000000000107"
        let owner = BackupOwner(
            accountID: userID,
            userID: userID,
            email: "fresh-cloud-seed@example.com",
            remote: true
        )
        let native = try remoteBackupData(
            exerciseName: "Cloud Custom Move",
            owner: owner
        )
        var nativeRoot = try XCTUnwrap(
            JSONSerialization.jsonObject(with: native) as? [String: Any]
        )
        nativeRoot.removeValue(forKey: "catalogSeedVersion")
        let nativeWithoutMarker = try JSONSerialization.data(
            withJSONObject: nativeRoot,
            options: [.sortedKeys]
        )

        let preparedNative = try WorkoutStore.prepareCloudBackup(
            nativeWithoutMarker,
            activeOwner: owner,
            localCatalogSeedVersion: 0
        )
        let decodedNative = try JSONDecoder().decode(
            GymBackup.self,
            from: preparedNative.data
        )
        XCTAssertEqual(
            decodedNative.catalogSeedVersion,
            BuiltInExerciseCatalog.seedVersion
        )
        let nativeTarget = try WorkoutStore(
            accountStorageKey: userID,
            directoryURL: try temporaryDirectory(named: "fresh-native-cloud-seed")
        )
        _ = try nativeTarget.restoreBackup(data: preparedNative.data, activeOwner: owner)
        XCTAssertEqual(try nativeTarget.seedBuiltInExercises(), 0)
        XCTAssertEqual(nativeTarget.exercises.map(\.name), ["Cloud Custom Move"])

        let legacy = try pwaFlatCloudData(exerciseName: "Legacy Cloud Custom Move")
        let preparedLegacy = try WorkoutStore.prepareCloudBackup(
            legacy,
            activeOwner: owner,
            localCatalogSeedVersion: 0
        )
        let decodedLegacy = try JSONDecoder().decode(
            GymBackup.self,
            from: preparedLegacy.data
        )
        XCTAssertEqual(
            decodedLegacy.catalogSeedVersion,
            BuiltInExerciseCatalog.seedVersion
        )
        let legacyTarget = try WorkoutStore(
            accountStorageKey: userID,
            directoryURL: try temporaryDirectory(named: "fresh-legacy-cloud-seed")
        )
        _ = try legacyTarget.restoreBackup(data: preparedLegacy.data, activeOwner: owner)
        XCTAssertEqual(try legacyTarget.seedBuiltInExercises(), 0)
        XCTAssertEqual(legacyTarget.exercises.map(\.name), ["Legacy Cloud Custom Move"])
    }

    func testRepresentativePWAWriterEnvelopeRoundTripsThroughIOSWithAndroidExtension() throws {
        let userID = "00000000-0000-4000-8000-000000000106"
        let storageKey = "cloud_\(userID)"
        let owner = BackupOwner(
            accountID: storageKey,
            userID: userID,
            email: "extension-roundtrip@example.com",
            remote: true
        )
        let directory = try temporaryDirectory(named: storageKey)
        let source = try remoteBackupData(exerciseName: "Shared Extension Press", owner: owner)
        var root = try XCTUnwrap(
            JSONSerialization.jsonObject(with: source) as? [String: Any]
        )
        // Match the exact canonical root written by the browser client: portable UUID owner,
        // no native-local catalog marker, and namespaced client extension state.
        root.removeValue(forKey: "catalogSeedVersion")
        root["owner"] = [
            "accountId": userID,
            "userId": userID,
            "remote": true
        ]
        let extensions: [String: Any] = [
            "pwa": [
                "version": 1,
                "language": "ru",
                "mappings": ["shared extension press": ["chest", "triceps"]],
                "profile": [
                    "split": "Upper / Lower",
                    "days": 4,
                    "goal": "Strength",
                    "calories": "Maintenance"
                ]
            ],
            "android": [
                "version": 7,
                "payload": ["nested": [1, true, NSNull(), "kept"]]
            ]
        ]
        root["extensions"] = extensions
        let sharedData = try JSONSerialization.data(
            withJSONObject: root,
            options: [.sortedKeys]
        )
        let prepared = try WorkoutStore.prepareCloudBackup(
            sharedData,
            activeOwner: owner
        )
        XCTAssertTrue(prepared.roundTripSafe)
        XCTAssertFalse(prepared.requiresCanonicalUpload)

        let store = try WorkoutStore(
            accountStorageKey: storageKey,
            directoryURL: directory
        )
        _ = try store.restoreBackup(data: prepared.data, activeOwner: owner)
        try store.setCloudExtensionsData(prepared.extensionsData)
        let exercise = try store.addExercise(name: "iOS Addition")
        _ = try store.createWorkout(
            date: Date(timeIntervalSince1970: 1_760_000_000),
            exercises: [
                WorkoutExerciseDraft(
                    exerciseID: exercise.id,
                    sets: [.init(weight: 22.5, reps: 9)]
                )
            ]
        )

        let reopened = try WorkoutStore(
            accountStorageKey: storageKey,
            directoryURL: directory
        )
        let written = try reopened.exportCloudBackupData(
            owner: owner,
            extensionsData: reopened.cloudExtensionsData
        )
        let writtenRoot = try XCTUnwrap(
            JSONSerialization.jsonObject(with: written) as? [String: Any]
        )
        XCTAssertEqual(
            Set(writtenRoot.keys),
            Set([
                "schemaVersion", "exportedAt", "app", "diagnostics", "owner",
                "exercises", "sessions", "summary"
            ])
        )
        XCTAssertNil(writtenRoot["extensions"])
        let localExtensions = try XCTUnwrap(
            JSONSerialization.jsonObject(
                with: try XCTUnwrap(reopened.cloudExtensionsData)
            ) as? NSDictionary
        )
        XCTAssertEqual(localExtensions, extensions as NSDictionary)
        XCTAssertTrue(
            try WorkoutStore.prepareCloudBackup(written, activeOwner: owner).roundTripSafe
        )
    }

    func testNativeCloudNormalizesMissingBuiltInCatalogKeysAndKeepsMismatchGate() throws {
        let userID = "00000000-0000-4000-8000-000000000109"
        let owner = BackupOwner(
            accountID: "cloud_\(userID)",
            userID: userID,
            email: "catalog-compatibility@example.com",
            remote: true
        )
        let canonicalData = try remoteBackupData(
            exerciseName: "Lat Pulldown",
            owner: owner
        )
        let canonicalRoot = try XCTUnwrap(
            JSONSerialization.jsonObject(with: canonicalData) as? [String: Any]
        )

        func encoded(_ root: [String: Any]) throws -> Data {
            try JSONSerialization.data(withJSONObject: root, options: [.sortedKeys])
        }

        func root(withCatalogKey value: Any?) throws -> [String: Any] {
            var root = canonicalRoot
            var exercises = try XCTUnwrap(root["exercises"] as? [[String: Any]])
            if let value {
                exercises[0]["catalogKey"] = value
            } else {
                exercises[0].removeValue(forKey: "catalogKey")
            }
            root["exercises"] = exercises

            var sessions = try XCTUnwrap(root["sessions"] as? [[String: Any]])
            var blocks = try XCTUnwrap(sessions[0]["exercises"] as? [[String: Any]])
            if let value {
                blocks[0]["catalogKey"] = value
            } else {
                blocks[0].removeValue(forKey: "catalogKey")
            }
            sessions[0]["exercises"] = blocks
            root["sessions"] = sessions
            return root
        }

        let compatibleRoots = [
            try root(withCatalogKey: nil),
            try root(withCatalogKey: NSNull())
        ]
        for (index, compatibleRoot) in compatibleRoots.enumerated() {
            let prepared = try WorkoutStore.prepareCloudBackup(
                encoded(compatibleRoot),
                activeOwner: owner
            )
            XCTAssertTrue(prepared.roundTripSafe)
            XCTAssertFalse(prepared.requiresCanonicalUpload)

            let store = try WorkoutStore(
                accountStorageKey: owner.accountID!,
                directoryURL: try temporaryDirectory(
                    named: "native-catalog-key-compatibility-\(index)"
                )
            )
            _ = try store.restoreBackup(data: prepared.data, activeOwner: owner)
            XCTAssertEqual(store.exercises.first?.catalogKey, "lat_pulldown")

            let written = try store.exportCloudBackupData(owner: owner)
            let writtenRoot = try XCTUnwrap(
                JSONSerialization.jsonObject(with: written) as? [String: Any]
            )
            let writtenExercises = try XCTUnwrap(
                writtenRoot["exercises"] as? [[String: Any]]
            )
            XCTAssertEqual(writtenExercises.first?["catalogKey"] as? String, "lat_pulldown")
            let writtenSessions = try XCTUnwrap(
                writtenRoot["sessions"] as? [[String: Any]]
            )
            let writtenBlocks = try XCTUnwrap(
                writtenSessions.first?["exercises"] as? [[String: Any]]
            )
            XCTAssertEqual(writtenBlocks.first?["catalogKey"] as? String, "lat_pulldown")
            XCTAssertTrue(
                try WorkoutStore.prepareCloudBackup(
                    written,
                    activeOwner: owner
                ).roundTripSafe
            )
        }

        func assertMismatchRejected(
            _ root: [String: Any],
            file: StaticString = #filePath,
            line: UInt = #line
        ) throws {
            XCTAssertFalse(
                try WorkoutStore.prepareCloudBackup(
                    encoded(root),
                    activeOwner: owner
                ).roundTripSafe,
                file: file,
                line: line
            )
        }

        var mismatchedCatalog = canonicalRoot
        var mismatchedExercises = try XCTUnwrap(
            mismatchedCatalog["exercises"] as? [[String: Any]]
        )
        mismatchedExercises[0]["catalogKey"] = "bench_press"
        mismatchedCatalog["exercises"] = mismatchedExercises
        try assertMismatchRejected(mismatchedCatalog)

        var mismatchedBlock = canonicalRoot
        var mismatchedSessions = try XCTUnwrap(
            mismatchedBlock["sessions"] as? [[String: Any]]
        )
        var mismatchedBlocks = try XCTUnwrap(
            mismatchedSessions[0]["exercises"] as? [[String: Any]]
        )
        mismatchedBlocks[0]["catalogKey"] = "bench_press"
        mismatchedSessions[0]["exercises"] = mismatchedBlocks
        mismatchedBlock["sessions"] = mismatchedSessions
        try assertMismatchRejected(mismatchedBlock)

        var customWithCatalogKey = canonicalRoot
        var customExercises = try XCTUnwrap(
            customWithCatalogKey["exercises"] as? [[String: Any]]
        )
        customExercises[0]["name"] = "Reviewer Custom Carry"
        customExercises[0]["catalogKey"] = "bench_press"
        customWithCatalogKey["exercises"] = customExercises
        try assertMismatchRejected(customWithCatalogKey)
    }

    func testSharedCloudExtensionsRejectMalformedKnownAndForbiddenPayloads() throws {
        let owner = BackupOwner(
            accountID: "cloud_extension-validation",
            userID: "extension-validation",
            email: "extension-validation@example.com",
            remote: true
        )
        let native = try remoteBackupData(exerciseName: "Extension Validation", owner: owner)
        let nativeRoot = try XCTUnwrap(
            JSONSerialization.jsonObject(with: native) as? [String: Any]
        )

        func encoded(_ root: [String: Any]) throws -> Data {
            try JSONSerialization.data(withJSONObject: root, options: [.sortedKeys])
        }

        var nonObject = nativeRoot
        nonObject["extensions"] = ["not", "an", "object"]
        XCTAssertThrowsError(
            try WorkoutStore.prepareCloudBackup(encoded(nonObject), activeOwner: owner)
        )

        var invalidPWA = nativeRoot
        invalidPWA["extensions"] = [
            "pwa": [
                "version": 1,
                "language": "en",
                "mappings": [:],
                "profile": [
                    "split": "Upper / Lower",
                    "days": 99,
                    "goal": "Strength",
                    "calories": "Maintenance"
                ]
            ]
        ]
        XCTAssertThrowsError(
            try WorkoutStore.prepareCloudBackup(encoded(invalidPWA), activeOwner: owner)
        )

        var validUnicodePWA = nativeRoot
        validUnicodePWA["extensions"] = [
            "pwa": [
                "version": 1,
                "language": "en",
                "mappings": ["Custom carry": [String(repeating: "💪", count: 32)]],
                "profile": [
                    "split": "Upper / Lower",
                    "days": 4,
                    "goal": "Strength",
                    "calories": "Maintenance"
                ]
            ]
        ]
        XCTAssertTrue(
            try WorkoutStore.prepareCloudBackup(
                encoded(validUnicodePWA),
                activeOwner: owner
            ).roundTripSafe
        )

        var oversizedUnicodePWA = validUnicodePWA
        oversizedUnicodePWA["extensions"] = [
            "pwa": [
                "version": 1,
                "language": "en",
                "mappings": ["Custom carry": [String(repeating: "💪", count: 33)]],
                "profile": [
                    "split": "Upper / Lower",
                    "days": 4,
                    "goal": "Strength",
                    "calories": "Maintenance"
                ]
            ]
        ]
        XCTAssertThrowsError(
            try WorkoutStore.prepareCloudBackup(encoded(oversizedUnicodePWA), activeOwner: owner)
        )

        var forbidden = nativeRoot
        forbidden["extensions"] = [
            "future-client": ["nested": ["__proto__": ["polluted": true]]]
        ]
        XCTAssertThrowsError(
            try WorkoutStore.prepareCloudBackup(encoded(forbidden), activeOwner: owner)
        )

        var invalidNamespace = nativeRoot
        invalidNamespace["extensions"] = ["FutureClient": ["version": 1]]
        XCTAssertThrowsError(
            try WorkoutStore.prepareCloudBackup(encoded(invalidNamespace), activeOwner: owner)
        )

        var tooManyNamespaces = nativeRoot
        tooManyNamespaces["extensions"] = Dictionary(
            uniqueKeysWithValues: (0 ..< 33).map { ("client-\($0)", ["version": 1]) }
        )
        XCTAssertThrowsError(
            try WorkoutStore.prepareCloudBackup(encoded(tooManyNamespaces), activeOwner: owner)
        )
    }

    func testNativeCloudWriteGateRejectsLossyNestedShapesWithoutReencoding() throws {
        let owner = BackupOwner(
            accountID: "cloud_native-shape",
            userID: "native-shape",
            email: "native-shape@example.com",
            remote: true
        )
        let native = try remoteBackupData(exerciseName: "Native Shape Custom", owner: owner)
        let nativeRoot = try XCTUnwrap(
            JSONSerialization.jsonObject(with: native) as? [String: Any]
        )

        func encoded(_ root: [String: Any]) throws -> Data {
            try JSONSerialization.data(withJSONObject: root, options: [.sortedKeys])
        }

        func assertReadOnly(
            _ root: [String: Any],
            file: StaticString = #filePath,
            line: UInt = #line
        ) throws {
            let data = try encoded(root)
            let prepared = try WorkoutStore.prepareCloudBackup(data, activeOwner: owner)
            XCTAssertFalse(prepared.roundTripSafe, file: file, line: line)
            XCTAssertEqual(prepared.data, data, file: file, line: line)
        }

        XCTAssertTrue(
            try WorkoutStore.prepareCloudBackup(native, activeOwner: owner).roundTripSafe
        )

        var nativeWithProfile = nativeRoot
        var profileExercises = try XCTUnwrap(nativeWithProfile["exercises"] as? [[String: Any]])
        profileExercises[0]["loadProfile"] = [
            "direction": "higherIsHarder",
            "allowedWeightsKg": [50.0, 75.0, 100.0]
        ]
        nativeWithProfile["exercises"] = profileExercises
        XCTAssertTrue(
            try WorkoutStore.prepareCloudBackup(
                encoded(nativeWithProfile),
                activeOwner: owner
            ).roundTripSafe
        )

        var bothShapes = nativeRoot
        var bothShapeSessions = try XCTUnwrap(bothShapes["sessions"] as? [[String: Any]])
        bothShapeSessions[0]["sets"] = [[
            "exerciseName": "Native Shape Custom",
            "weight": 100.0,
            "reps": 8
        ]]
        bothShapes["sessions"] = bothShapeSessions
        try assertReadOnly(bothShapes)

        var startedAtOnly = nativeRoot
        var startedAtOnlySessions = try XCTUnwrap(startedAtOnly["sessions"] as? [[String: Any]])
        let timestamp = startedAtOnlySessions[0].removeValue(forKey: "date")
        startedAtOnlySessions[0]["startedAt"] = timestamp
        startedAtOnly["sessions"] = startedAtOnlySessions
        try assertReadOnly(startedAtOnly)

        var bothTimestamps = nativeRoot
        var bothTimestampSessions = try XCTUnwrap(bothTimestamps["sessions"] as? [[String: Any]])
        bothTimestampSessions[0]["startedAt"] = bothTimestampSessions[0]["date"]
        bothTimestamps["sessions"] = bothTimestampSessions
        try assertReadOnly(bothTimestamps)

        var missingTimestamp = nativeRoot
        var missingTimestampSessions = try XCTUnwrap(
            missingTimestamp["sessions"] as? [[String: Any]]
        )
        missingTimestampSessions[0].removeValue(forKey: "date")
        missingTimestamp["sessions"] = missingTimestampSessions
        try assertReadOnly(missingTimestamp)

        var negativeWeight = nativeRoot
        var negativeWeightSessions = try XCTUnwrap(
            negativeWeight["sessions"] as? [[String: Any]]
        )
        var negativeWeightBlocks = try XCTUnwrap(
            negativeWeightSessions[0]["exercises"] as? [[String: Any]]
        )
        var negativeWeightSets = try XCTUnwrap(
            negativeWeightBlocks[0]["sets"] as? [[String: Any]]
        )
        negativeWeightSets[0]["weight"] = -1.0
        negativeWeightBlocks[0]["sets"] = negativeWeightSets
        negativeWeightSessions[0]["exercises"] = negativeWeightBlocks
        negativeWeight["sessions"] = negativeWeightSessions
        try assertReadOnly(negativeWeight)

        var invalidReps = nativeRoot
        var invalidRepsSessions = try XCTUnwrap(invalidReps["sessions"] as? [[String: Any]])
        var invalidRepsBlocks = try XCTUnwrap(
            invalidRepsSessions[0]["exercises"] as? [[String: Any]]
        )
        var invalidRepsSets = try XCTUnwrap(invalidRepsBlocks[0]["sets"] as? [[String: Any]])
        invalidRepsSets[0]["reps"] = 0
        invalidRepsBlocks[0]["sets"] = invalidRepsSets
        invalidRepsSessions[0]["exercises"] = invalidRepsBlocks
        invalidReps["sessions"] = invalidRepsSessions
        try assertReadOnly(invalidReps)

        var emptyBlock = nativeRoot
        var emptyBlockSessions = try XCTUnwrap(emptyBlock["sessions"] as? [[String: Any]])
        var emptyBlocks = try XCTUnwrap(
            emptyBlockSessions[0]["exercises"] as? [[String: Any]]
        )
        emptyBlocks[0]["sets"] = []
        emptyBlockSessions[0]["exercises"] = emptyBlocks
        emptyBlock["sessions"] = emptyBlockSessions
        try assertReadOnly(emptyBlock)

        var emptySession = nativeRoot
        var emptySessionSessions = try XCTUnwrap(emptySession["sessions"] as? [[String: Any]])
        emptySessionSessions[0]["exercises"] = []
        emptySession["sessions"] = emptySessionSessions
        try assertReadOnly(emptySession)

        var unknownOwnerField = nativeRoot
        var unknownOwner = try XCTUnwrap(unknownOwnerField["owner"] as? [String: Any])
        unknownOwner["futureOwnerField"] = true
        unknownOwnerField["owner"] = unknownOwner
        try assertReadOnly(unknownOwnerField)

        var unknownProfileField = nativeWithProfile
        var unknownProfileExercises = try XCTUnwrap(
            unknownProfileField["exercises"] as? [[String: Any]]
        )
        var unknownProfile = try XCTUnwrap(
            unknownProfileExercises[0]["loadProfile"] as? [String: Any]
        )
        unknownProfile["futureProfileField"] = 1
        unknownProfileExercises[0]["loadProfile"] = unknownProfile
        unknownProfileField["exercises"] = unknownProfileExercises
        try assertReadOnly(unknownProfileField)

        var unknownSessionField = nativeRoot
        var unknownSessionFields = try XCTUnwrap(
            unknownSessionField["sessions"] as? [[String: Any]]
        )
        unknownSessionFields[0]["futureSessionField"] = "kept remotely"
        unknownSessionField["sessions"] = unknownSessionFields
        try assertReadOnly(unknownSessionField)

        var unknownBlockField = nativeRoot
        var unknownBlockSessions = try XCTUnwrap(
            unknownBlockField["sessions"] as? [[String: Any]]
        )
        var unknownBlocks = try XCTUnwrap(
            unknownBlockSessions[0]["exercises"] as? [[String: Any]]
        )
        unknownBlocks[0]["futureBlockField"] = ["private": "extension"]
        unknownBlockSessions[0]["exercises"] = unknownBlocks
        unknownBlockField["sessions"] = unknownBlockSessions
        try assertReadOnly(unknownBlockField)

        var unknownSetField = nativeRoot
        var unknownSetSessions = try XCTUnwrap(
            unknownSetField["sessions"] as? [[String: Any]]
        )
        var unknownSetBlocks = try XCTUnwrap(
            unknownSetSessions[0]["exercises"] as? [[String: Any]]
        )
        var unknownSets = try XCTUnwrap(
            unknownSetBlocks[0]["sets"] as? [[String: Any]]
        )
        unknownSets[0]["futureSetField"] = 99
        unknownSetBlocks[0]["sets"] = unknownSets
        unknownSetSessions[0]["exercises"] = unknownSetBlocks
        unknownSetField["sessions"] = unknownSetSessions
        try assertReadOnly(unknownSetField)

        var unknownSummaryField = nativeRoot
        var unknownSummary = try XCTUnwrap(
            unknownSummaryField["summary"] as? [String: Any]
        )
        unknownSummary["futureSummaryField"] = 1
        unknownSummaryField["summary"] = unknownSummary
        try assertReadOnly(unknownSummaryField)

        var builtInAliasMismatch = nativeRoot
        var builtInExercises = try XCTUnwrap(
            builtInAliasMismatch["exercises"] as? [[String: Any]]
        )
        builtInExercises[0]["name"] = "Squat"
        builtInExercises[0]["catalogKey"] = "squat"
        builtInAliasMismatch["exercises"] = builtInExercises
        var builtInSessions = try XCTUnwrap(
            builtInAliasMismatch["sessions"] as? [[String: Any]]
        )
        var builtInBlocks = try XCTUnwrap(
            builtInSessions[0]["exercises"] as? [[String: Any]]
        )
        builtInBlocks[0]["name"] = "Присідання зі штангою"
        builtInBlocks[0]["catalogKey"] = "squat"
        builtInSessions[0]["exercises"] = builtInBlocks
        builtInAliasMismatch["sessions"] = builtInSessions
        try assertReadOnly(builtInAliasMismatch)

        var decomposedCustomMismatch = nativeRoot
        var decomposedExercises = try XCTUnwrap(
            decomposedCustomMismatch["exercises"] as? [[String: Any]]
        )
        decomposedExercises[0]["name"] = "Café custom"
        decomposedCustomMismatch["exercises"] = decomposedExercises
        var decomposedSessions = try XCTUnwrap(
            decomposedCustomMismatch["sessions"] as? [[String: Any]]
        )
        var decomposedBlocks = try XCTUnwrap(
            decomposedSessions[0]["exercises"] as? [[String: Any]]
        )
        decomposedBlocks[0]["name"] = "Cafe\u{301} custom"
        decomposedSessions[0]["exercises"] = decomposedBlocks
        decomposedCustomMismatch["sessions"] = decomposedSessions
        try assertReadOnly(decomposedCustomMismatch)

        var unicodeSpaceMismatch = nativeRoot
        var unicodeSpaceExercises = try XCTUnwrap(
            unicodeSpaceMismatch["exercises"] as? [[String: Any]]
        )
        unicodeSpaceExercises[0]["name"] = "Space Custom"
        unicodeSpaceMismatch["exercises"] = unicodeSpaceExercises
        var unicodeSpaceSessions = try XCTUnwrap(
            unicodeSpaceMismatch["sessions"] as? [[String: Any]]
        )
        var unicodeSpaceBlocks = try XCTUnwrap(
            unicodeSpaceSessions[0]["exercises"] as? [[String: Any]]
        )
        unicodeSpaceBlocks[0]["name"] = "Space\u{2007}Custom"
        unicodeSpaceSessions[0]["exercises"] = unicodeSpaceBlocks
        unicodeSpaceMismatch["sessions"] = unicodeSpaceSessions
        try assertReadOnly(unicodeSpaceMismatch)

        var orphanBlock = nativeRoot
        var orphanSessions = try XCTUnwrap(orphanBlock["sessions"] as? [[String: Any]])
        var orphanBlocks = try XCTUnwrap(
            orphanSessions[0]["exercises"] as? [[String: Any]]
        )
        orphanBlocks[0]["name"] = "Orphan Custom"
        orphanSessions[0]["exercises"] = orphanBlocks
        orphanBlock["sessions"] = orphanSessions
        try assertReadOnly(orphanBlock)

        var ascendingSessionsRoot = nativeRoot
        let originalSession = try XCTUnwrap(
            (ascendingSessionsRoot["sessions"] as? [[String: Any]])?.first
        )
        let originalDate = try XCTUnwrap(originalSession["date"] as? NSNumber).int64Value
        var laterSession = originalSession
        laterSession["date"] = originalDate + 1_000
        ascendingSessionsRoot["sessions"] = [originalSession, laterSession]
        var ascendingSummary = try XCTUnwrap(
            ascendingSessionsRoot["summary"] as? [String: Any]
        )
        ascendingSummary["sessionCount"] = 2
        ascendingSummary["setCount"] = 2
        ascendingSummary["totalVolume"] = 1_600.0
        ascendingSessionsRoot["summary"] = ascendingSummary
        XCTAssertTrue(
            try WorkoutStore.prepareCloudBackup(
                encoded(ascendingSessionsRoot),
                activeOwner: owner
            ).roundTripSafe
        )
        var reverseSessionsRoot = ascendingSessionsRoot
        reverseSessionsRoot["sessions"] = [laterSession, originalSession]
        try assertReadOnly(reverseSessionsRoot)
    }

    func testNativeCloudWriteGateAcceptsOwnFloatingPointSummaryOrder() throws {
        let storageKey = "cloud_floating-summary"
        let owner = BackupOwner(
            accountID: storageKey,
            userID: "floating-summary",
            email: "floating-summary@example.com",
            remote: true
        )
        let store = try WorkoutStore(
            accountStorageKey: storageKey,
            directoryURL: try temporaryDirectory(named: storageKey)
        )
        let exercise = try store.addExercise(name: "Floating Summary Custom")
        let weights = [
            923_202.8538155478,
            252_609.54225399136,
            327_300.04706001724
        ]
        for (offset, weight) in weights.enumerated() {
            _ = try store.createWorkout(
                date: Date(timeIntervalSince1970: 1_750_000_000 + Double(offset)),
                exercises: [
                    WorkoutExerciseDraft(
                        exerciseID: exercise.id,
                        sets: [.init(weight: weight, reps: 1)]
                    )
                ]
            )
        }

        let cloudData = try store.exportCloudBackupData(owner: owner)
        XCTAssertTrue(
            try WorkoutStore.prepareCloudBackup(
                cloudData,
                activeOwner: owner
            ).roundTripSafe
        )
    }

    func testAuthoritativeRestoreRejectsLossyMalformedSessionsWithoutMutation() throws {
        let storageKey = "strict-authoritative-restore"
        let owner = BackupOwner(
            accountID: storageKey,
            userID: "strict-authoritative",
            email: "strict-authoritative@example.com",
            remote: true
        )
        let store = try WorkoutStore(
            accountStorageKey: storageKey,
            directoryURL: try temporaryDirectory(named: storageKey)
        )
        let localExercise = try store.addExercise(name: "Preserved Local Custom")
        _ = try store.createWorkout(
            date: Date(timeIntervalSince1970: 1_740_000_000),
            exercises: [
                WorkoutExerciseDraft(
                    exerciseID: localExercise.id,
                    sets: [.init(weight: 75, reps: 8)]
                )
            ]
        )
        let originalSnapshot = store.snapshot
        let remote = try remoteBackupData(
            exerciseName: "Strict Remote Custom",
            owner: owner
        )
        let remoteRoot = try XCTUnwrap(
            JSONSerialization.jsonObject(with: remote) as? [String: Any]
        )

        func encoded(_ root: [String: Any]) throws -> Data {
            try JSONSerialization.data(withJSONObject: root, options: [.sortedKeys])
        }

        func assertRejected(
            _ root: [String: Any],
            file: StaticString = #filePath,
            line: UInt = #line
        ) throws {
            XCTAssertThrowsError(
                try store.restoreBackup(data: encoded(root), activeOwner: owner),
                file: file,
                line: line
            )
            XCTAssertEqual(store.snapshot, originalSnapshot, file: file, line: line)
        }

        func replacingFirstSet(
            in root: [String: Any],
            weight: Double? = nil,
            reps: Int? = nil
        ) throws -> [String: Any] {
            var result = root
            var sessions = try XCTUnwrap(result["sessions"] as? [[String: Any]])
            var blocks = try XCTUnwrap(sessions[0]["exercises"] as? [[String: Any]])
            var sets = try XCTUnwrap(blocks[0]["sets"] as? [[String: Any]])
            if let weight { sets[0]["weight"] = weight }
            if let reps { sets[0]["reps"] = reps }
            blocks[0]["sets"] = sets
            sessions[0]["exercises"] = blocks
            result["sessions"] = sessions
            return result
        }

        try assertRejected(replacingFirstSet(in: remoteRoot, weight: -1))
        try assertRejected(replacingFirstSet(in: remoteRoot, weight: 1_000_001))
        try assertRejected(replacingFirstSet(in: remoteRoot, reps: 0))
        try assertRejected(replacingFirstSet(in: remoteRoot, reps: 10_001))

        var emptySets = remoteRoot
        var emptySetSessions = try XCTUnwrap(emptySets["sessions"] as? [[String: Any]])
        var emptySetBlocks = try XCTUnwrap(
            emptySetSessions[0]["exercises"] as? [[String: Any]]
        )
        emptySetBlocks[0]["sets"] = []
        emptySetSessions[0]["exercises"] = emptySetBlocks
        emptySets["sessions"] = emptySetSessions
        try assertRejected(emptySets)

        var emptySession = remoteRoot
        var emptySessions = try XCTUnwrap(emptySession["sessions"] as? [[String: Any]])
        emptySessions[0]["exercises"] = []
        emptySession["sessions"] = emptySessions
        try assertRejected(emptySession)

        var missingTimestamp = remoteRoot
        var missingTimestampSessions = try XCTUnwrap(
            missingTimestamp["sessions"] as? [[String: Any]]
        )
        missingTimestampSessions[0].removeValue(forKey: "date")
        missingTimestamp["sessions"] = missingTimestampSessions
        try assertRejected(missingTimestamp)

        var conflictingTimestamps = remoteRoot
        var conflictingSessions = try XCTUnwrap(
            conflictingTimestamps["sessions"] as? [[String: Any]]
        )
        let date = try XCTUnwrap(conflictingSessions[0]["date"] as? NSNumber).int64Value
        conflictingSessions[0]["startedAt"] = date + 1
        conflictingTimestamps["sessions"] = conflictingSessions
        try assertRejected(conflictingTimestamps)

        var conflictingShapes = remoteRoot
        var conflictingShapeSessions = try XCTUnwrap(
            conflictingShapes["sessions"] as? [[String: Any]]
        )
        conflictingShapeSessions[0]["sets"] = [[
            "exerciseName": "Strict Remote Custom",
            "weight": 99.0,
            "reps": 3
        ]]
        conflictingShapes["sessions"] = conflictingShapeSessions
        try assertRejected(conflictingShapes)
    }

    func testAuthoritativeRestoreReplacesStaleLocalSnapshot() throws {
        let owner = BackupOwner(
            accountID: "cloud_user-a",
            userID: "user-a",
            email: "a@example.com",
            remote: true
        )
        let source = try WorkoutStore(
            accountStorageKey: "cloud_source",
            directoryURL: try temporaryDirectory(named: "restore-source")
        )
        let remoteExercise = try source.addExercise(name: "Remote Squat")
        _ = try source.createWorkout(
            date: Date(timeIntervalSince1970: 1_760_000_000),
            exercises: [
                WorkoutExerciseDraft(
                    exerciseID: remoteExercise.id,
                    sets: [.init(weight: 110, reps: 5)]
                )
            ]
        )
        let backup = try source.exportBackupData(owner: owner)

        let target = try WorkoutStore(
            accountStorageKey: "cloud_target",
            directoryURL: try temporaryDirectory(named: "restore-target")
        )
        let staleExercise = try target.addExercise(name: "Stale Bench")
        _ = try target.createWorkout(
            date: Date(timeIntervalSince1970: 1_750_000_000),
            exercises: [
                WorkoutExerciseDraft(
                    exerciseID: staleExercise.id,
                    sets: [.init(weight: 80, reps: 8)]
                )
            ]
        )
        try target.saveExerciseMuscleMapping(
            exerciseName: staleExercise.name,
            muscleIDs: ["chest"]
        )

        let result = try target.restoreBackup(data: backup, activeOwner: owner)

        XCTAssertEqual(result.importedSessions, 1)
        XCTAssertEqual(target.exercises.map(\.name), ["Remote Squat"])
        XCTAssertEqual(target.workouts.count, 1)
        XCTAssertFalse(target.workouts.contains { workout in
            workout.exercises.contains { $0.exerciseID == staleExercise.id }
        })
        XCTAssertTrue(target.muscleMappings.isEmpty)
    }

    func testFreshLocalProfileCanImportBackupFromDifferentLocalProfile() throws {
        let sourceOwner = BackupOwner(accountID: "local_source", remote: false)
        let source = try WorkoutStore(
            accountStorageKey: "local_source",
            directoryURL: try temporaryDirectory(named: "local-transfer-source")
        )
        let exercise = try source.addExercise(name: "Portable Deadlift")
        _ = try source.createWorkout(
            date: Date(timeIntervalSince1970: 1_755_000_000),
            exercises: [
                WorkoutExerciseDraft(
                    exerciseID: exercise.id,
                    sets: [.init(weight: 125, reps: 4)]
                )
            ]
        )
        let backup = try source.exportBackupData(owner: sourceOwner)

        let destinationOwner = BackupOwner(accountID: "local_destination", remote: false)
        let freshDestination = try WorkoutStore(
            accountStorageKey: "local_destination",
            directoryURL: try temporaryDirectory(named: "local-transfer-destination")
        )
        let result = try freshDestination.importBackup(
            data: backup,
            activeOwner: destinationOwner
        )

        XCTAssertEqual(result.importedSessions, 1)
        XCTAssertEqual(freshDestination.exercises.map(\.name), ["Portable Deadlift"])

        let occupiedDestination = try WorkoutStore(
            accountStorageKey: "local_occupied",
            directoryURL: try temporaryDirectory(named: "local-transfer-occupied")
        )
        _ = try occupiedDestination.addExercise(name: "Existing Exercise")
        XCTAssertThrowsError(
            try occupiedDestination.importBackup(
                data: backup,
                activeOwner: BackupOwner(accountID: "local_occupied", remote: false)
            )
        ) { error in
            XCTAssertEqual(error as? WorkoutStoreError, .backupOwnerMismatch)
        }
    }

    func testExerciseDeletionCascadesWorkoutData() throws {
        let store = try WorkoutStore(accountStorageKey: "cascade", directoryURL: try temporaryDirectory(named: "cascade"))
        let exercise = try store.addExercise(name: "Custom Deadlift Variation")
        _ = try store.createWorkout(
            date: Date(),
            exercises: [WorkoutExerciseDraft(exerciseID: exercise.id, sets: [.init(weight: 120, reps: 5)])]
        )

        try store.deleteExercise(id: exercise.id, cascadeFromWorkouts: true)

        XCTAssertTrue(store.exercises.isEmpty)
        XCTAssertTrue(store.workouts.isEmpty)
    }

    func testDestroyAccountDataRemovesPayloadAndBackingFile() throws {
        let store = try WorkoutStore(
            accountStorageKey: "delete-me",
            directoryURL: try temporaryDirectory(named: "destroy-account")
        )
        let exercise = try store.addExercise(name: "Private Exercise")
        let workout = try store.createWorkout(
            date: Date(),
            exercises: [WorkoutExerciseDraft(
                exerciseID: exercise.id,
                sets: [WorkoutSetDraft(weight: 50, reps: 8)]
            )]
        )
        try store.setWorkoutFeedback(.hard, for: workout.id)
        let storageURL = store.storageURL
        XCTAssertTrue(FileManager.default.fileExists(atPath: storageURL.path))

        try store.destroyAccountData()

        XCTAssertTrue(store.exercises.isEmpty)
        XCTAssertTrue(store.workouts.isEmpty)
        XCTAssertTrue(store.muscleMappings.isEmpty)
        XCTAssertTrue(store.workoutFeedbackByID.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: storageURL.path))
    }

    func testDestroyAccountDataLeavesOnlyEmptyEnvelopeWhenUnlinkFails() throws {
        let directory = try temporaryDirectory(named: "destroy-account-retry")
        let fileManager = RemovalFailingFileManager()
        let store = try WorkoutStore(
            accountStorageKey: "delete-me-retry",
            directoryURL: directory,
            fileManager: fileManager
        )
        _ = try store.addExercise(name: "Sensitive Exercise")
        let storageURL = store.storageURL

        XCTAssertThrowsError(try store.destroyAccountData())
        XCTAssertTrue(store.exercises.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: storageURL.path))

        let reloaded = try WorkoutStore(
            accountStorageKey: "delete-me-retry",
            directoryURL: directory
        )
        XCTAssertTrue(reloaded.exercises.isEmpty)
        XCTAssertTrue(reloaded.workouts.isEmpty)
        XCTAssertTrue(reloaded.muscleMappings.isEmpty)

        fileManager.failRemoval = false
        try store.destroyAccountData()
        XCTAssertFalse(FileManager.default.fileExists(atPath: storageURL.path))
    }

    func testCorruptStoreIsPreservedBeforeFreshStoreOpens() throws {
        let directory = try temporaryDirectory(named: "corrupt-store-recovery")
        let original = try WorkoutStore(
            accountStorageKey: "recover-me",
            directoryURL: directory
        )
        _ = try original.addExercise(name: "Preserve Me")
        let originalURL = original.storageURL
        let damagedPayload = Data("{damaged-json".utf8)
        try damagedPayload.write(to: originalURL, options: .atomic)

        let result = try WorkoutStore.openRecoveringCorruptStore(
            accountStorageKey: "recover-me",
            directoryURL: directory
        )

        let quarantineURL = try XCTUnwrap(result.quarantinedFileURL)
        XCTAssertEqual(try Data(contentsOf: quarantineURL), damagedPayload)
        XCTAssertTrue(result.store.exercises.isEmpty)
        XCTAssertTrue(result.store.workouts.isEmpty)

        _ = try result.store.addExercise(name: "Fresh Store")
        XCTAssertTrue(FileManager.default.fileExists(atPath: originalURL.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: quarantineURL.path))
    }

    func testMuscleMappingMatchesAndroidBenchPressWeights() {
        let map = Dictionary(uniqueKeysWithValues: MuscleMappingEngine.defaultContributions(for: "Bench Press").map { ($0.muscleID, $0.weight) })
        XCTAssertEqual(map["chest"], 0.85)
        XCTAssertEqual(map["triceps"], 0.55)
        XCTAssertEqual(map["shoulders"], 0.45)
    }

    func testHipAbductionMapsToGlutesWithoutShoulders() {
        for name in ["Hip Abduction", "Розведення ніг", "Разведение ног в тренажере"] {
            let muscleIDs = Set(MuscleMappingEngine.defaultContributions(for: name).map(\.muscleID))
            XCTAssertTrue(muscleIDs.contains("glutes"), "\(name) should map to glutes")
            XCTAssertFalse(muscleIDs.contains("shoulders"), "\(name) should not map to shoulders")
        }
    }

    private func storedMappings(
        _ name: String,
        _ rows: [(String, Double)]
    ) -> [ExerciseMuscleMapping] {
        rows.map {
            ExerciseMuscleMapping(
                exerciseNameKey: MuscleMappingEngine.normalizeExerciseName(name),
                exerciseName: name,
                muscleID: $0.0,
                weight: $0.1,
                updatedAt: Date(timeIntervalSince1970: 1)
            )
        }
    }

    private func legacyRows(_ name: String) -> [(String, Double)] {
        MuscleMappingEngine.legacyNameGuessContributions(for: name).map { ($0.muscleID, $0.weight) }
    }

    func testEveryBuiltInExerciseDefaultsToItsCatalogMuscles() {
        let known = Set(MuscleMappingEngine.muscleDefinitions.map(\.id))
        for definition in BuiltInExerciseCatalog.definitions {
            for name in [definition.englishName, definition.ukrainianName] {
                let ids = Set(MuscleMappingEngine.defaultContributions(for: name).map(\.muscleID))
                XCTAssertFalse(ids.isEmpty, "\(name) must have muscles")
                XCTAssertEqual(ids, Set(definition.muscleIDs.filter { known.contains($0) }), "\(name) must follow the catalog")
            }
        }
    }

    func testCatalogMuscleDefaultsMatchExpectedGroupsAndWeights() {
        func muscles(_ name: String) -> Set<String> {
            Set(MuscleMappingEngine.contributions(for: name).map(\.muscleID))
        }
        XCTAssertEqual(muscles("Rear Delt Fly"), ["shoulders", "upperBack"])
        XCTAssertFalse(muscles("Rear Delt Fly").contains("chest"))
        XCTAssertTrue(muscles("Push Up").contains("chest"))
        XCTAssertTrue(muscles("Dips").isSuperset(of: ["chest", "triceps"]))
        XCTAssertTrue(muscles("Hip Adduction").contains("adductors"))
        XCTAssertTrue(muscles("Upright Row").contains("shoulders"))
        XCTAssertFalse(muscles("Shoulder Press").contains("chest"))
        XCTAssertFalse(muscles("French Press").contains("chest"))
        XCTAssertTrue(muscles("Face Pull").contains("upperBack"))
        XCTAssertTrue(muscles("Squat").contains("adductors"))

        let squat = Dictionary(
            uniqueKeysWithValues: MuscleMappingEngine.defaultContributions(for: "Squat").map { ($0.muscleID, $0.weight) }
        )
        XCTAssertEqual(squat["quads"], 1)
        XCTAssertEqual(squat["glutes"], 0.7)
        XCTAssertEqual(squat["adductors"], MuscleMappingEngine.catalogSecondaryMuscleWeight)
        let rearDelt = Dictionary(
            uniqueKeysWithValues: MuscleMappingEngine.defaultContributions(for: "Rear Delt Fly").map { ($0.muscleID, $0.weight) }
        )
        XCTAssertEqual(rearDelt["shoulders"], MuscleMappingEngine.catalogPrimaryMuscleWeight)
        XCTAssertEqual(rearDelt["upperBack"], MuscleMappingEngine.catalogSecondaryMuscleWeight)

        // Custom exercises keep the name guess; an empty manual mapping falls back to the default.
        XCTAssertTrue(muscles("My Special Curl").contains("biceps"))
        XCTAssertTrue(
            MuscleMappingEngine.contributions(for: "Push Up", manualMappings: ["push up": []])
                .contains { $0.muscleID == "chest" }
        )
    }

    func testAutoSeededMappingRepairReplacesOnlyLegacySeeds() {
        // Old auto-seed for "Squat" (weighted name guess) misses adductors.
        let untouched = storedMappings("Squat", legacyRows("Squat"))
        let repairs = MuscleMappingEngine.planAutoSeededMappingRepairs(
            exerciseNames: ["Squat"],
            storedMappings: untouched
        )
        XCTAssertEqual(repairs.count, 1)
        XCTAssertTrue(repairs[0].contributions.map(\.muscleID).contains("adductors"))

        // Idempotent once repaired.
        let repaired = storedMappings("Squat", repairs[0].contributions.map { ($0.muscleID, $0.weight) })
        XCTAssertTrue(MuscleMappingEngine.planAutoSeededMappingRepairs(exerciseNames: ["Squat"], storedMappings: repaired).isEmpty)

        // Customised weights, and all-1.0 sets that differ from the old guess, are user choices.
        XCTAssertTrue(MuscleMappingEngine.planAutoSeededMappingRepairs(
            exerciseNames: ["Squat"],
            storedMappings: storedMappings("Squat", [("quads", 1), ("calves", 0.4)])
        ).isEmpty)
        XCTAssertTrue(MuscleMappingEngine.planAutoSeededMappingRepairs(
            exerciseNames: ["Squat"],
            storedMappings: storedMappings("Squat", [("quads", 1), ("glutes", 1)])
        ).isEmpty)

        // An all-1.0 set equal to the catalog muscle set is left alone.
        XCTAssertTrue(MuscleMappingEngine.planAutoSeededMappingRepairs(
            exerciseNames: ["Face Pull"],
            storedMappings: storedMappings("Face Pull", [("shoulders", 1), ("upperBack", 1)])
        ).isEmpty)

        // All-1.0 legacy seeds with an outdated muscle set are repaired, idempotently.
        for name in ["Face Pull", "Rear Delt Fly", "Plank"] {
            let legacy = legacyRows(name)
            XCTAssertTrue(legacy.allSatisfy { $0.1 == 1 }, "\(name) legacy guess must be all 1.0")
            let plan = MuscleMappingEngine.planAutoSeededMappingRepairs(
                exerciseNames: [name],
                storedMappings: storedMappings(name, legacy)
            )
            XCTAssertEqual(plan.count, 1, "\(name) must be repaired")
            let fixed = storedMappings(name, plan[0].contributions.map { ($0.muscleID, $0.weight) })
            XCTAssertTrue(MuscleMappingEngine.planAutoSeededMappingRepairs(exerciseNames: [name], storedMappings: fixed).isEmpty)
        }

        // Custom (non-catalog) exercises are never repaired.
        XCTAssertTrue(MuscleMappingEngine.planAutoSeededMappingRepairs(
            exerciseNames: ["My Special Curl"],
            storedMappings: storedMappings("My Special Curl", legacyRows("My Special Curl"))
        ).isEmpty)
    }

    func testAllOneWeightRepairAffectsOnlyKnownBuiltIns() {
        let affected = BuiltInExerciseCatalog.definitions
            .flatMap { [$0.englishName, $0.ukrainianName] }
            .filter { name in
                let legacy = MuscleMappingEngine.legacyNameGuessContributions(for: name)
                let seed = legacy.map { ($0.muscleID, 1.0) }
                return legacy.allSatisfy { $0.weight == 1 } &&
                    !MuscleMappingEngine.planAutoSeededMappingRepairs(
                        exerciseNames: [name],
                        storedMappings: storedMappings(name, seed)
                    ).isEmpty
            }
        XCTAssertEqual(
            Set(affected),
            [
                "Face Pull", "Rear Delt Fly", "Overhead Dumbbell Triceps Extension",
                "Plank", "Планка", "Weighted Crunch"
            ]
        )
    }

    func testSeedDefaultMuscleMappingsRepairsLegacySeedAtomicallyAndIdempotently() throws {
        let directory = try temporaryDirectory(named: "muscle-mapping-repair")
        let store = try WorkoutStore(accountStorageKey: "muscle-repair", directoryURL: directory)
        _ = try store.addExercise(name: "Face Pull")
        _ = try store.addExercise(name: "My Special Curl")
        // Legacy auto-seed (all 1.0, outdated muscle set) and a custom exercise's own seed.
        try store.saveExerciseMuscleMapping(exerciseName: "Face Pull", muscleIDs: ["shoulders"])
        try store.saveExerciseMuscleMapping(exerciseName: "My Special Curl", muscleIDs: ["biceps", "forearms"])

        XCTAssertGreaterThan(try store.seedDefaultMuscleMappings(), 0)
        func muscleIDs(_ key: String) -> Set<String> {
            Set(store.muscleMappings.filter { $0.exerciseNameKey == key }.map(\.muscleID))
        }
        XCTAssertEqual(muscleIDs("face pull"), ["shoulders", "upperBack"])
        XCTAssertEqual(muscleIDs("my special curl"), ["biceps", "forearms"])

        let persisted = try Data(contentsOf: store.storageURL)
        XCTAssertEqual(try store.seedDefaultMuscleMappings(), 0)
        XCTAssertEqual(try Data(contentsOf: store.storageURL), persisted)

        let reopened = try WorkoutStore(accountStorageKey: "muscle-repair", directoryURL: directory)
        XCTAssertEqual(
            Set(reopened.muscleMappings.filter { $0.exerciseNameKey == "face pull" }.map(\.muscleID)),
            ["shoulders", "upperBack"]
        )
    }

    func testActivityHeatmapShowsEveryDayOfCurrentFiveWeekMonth() throws {
        let calendar = utcCalendar()
        let month = try utcDate(year: 2026, month: 7, day: 15, calendar: calendar)
        let now = try utcDate(year: 2026, month: 7, day: 11, calendar: calendar)
        let firstSessionDate = try utcDate(year: 2026, month: 7, day: 1, calendar: calendar)
        let lastSessionDate = try utcDate(year: 2026, month: 7, day: 31, calendar: calendar)
        let sessions = [
            WorkoutSessionSummary(
                workoutID: UUID(),
                date: firstSessionDate,
                note: nil,
                exerciseCount: 1,
                setCount: 1,
                totalVolume: 100
            ),
            WorkoutSessionSummary(
                workoutID: UUID(),
                date: lastSessionDate,
                note: nil,
                exerciseCount: 1,
                setCount: 1,
                totalVolume: 500
            )
        ]

        let days = WorkoutActivityHeatmapLayout.days(
            month: month,
            sessions: sessions,
            now: now,
            calendar: calendar
        )
        let monthDays = days.filter(\.isInMonth)

        XCTAssertEqual(days.count, 35)
        XCTAssertEqual(monthDays.count, 31)
        XCTAssertEqual(calendar.component(.day, from: try XCTUnwrap(monthDays.first?.date)), 1)
        XCTAssertEqual(calendar.component(.day, from: try XCTUnwrap(monthDays.last?.date)), 31)
        XCTAssertEqual(days.firstIndex(where: { calendar.isDate($0.date, inSameDayAs: firstSessionDate) }), 2)
        XCTAssertEqual(monthDays.first(where: { calendar.isDate($0.date, inSameDayAs: firstSessionDate) })?.sessionCount, 1)
        XCTAssertEqual(monthDays.first(where: { calendar.isDate($0.date, inSameDayAs: lastSessionDate) })?.sessionCount, 1)
        XCTAssertEqual(days.filter(\.isToday).map { calendar.component(.day, from: $0.date) }, [11])
    }

    func testActivityHeatmapUsesSixRowsWhenMonthSpansSixWeeks() throws {
        let calendar = utcCalendar()
        let month = try utcDate(year: 2026, month: 8, day: 15, calendar: calendar)
        let now = try utcDate(year: 2026, month: 8, day: 17, calendar: calendar)

        let days = WorkoutActivityHeatmapLayout.days(
            month: month,
            sessions: [],
            now: now,
            calendar: calendar
        )
        let monthDays = days.filter(\.isInMonth)

        XCTAssertEqual(days.count, 42)
        XCTAssertEqual(monthDays.count, 31)
        XCTAssertEqual(calendar.component(.day, from: try XCTUnwrap(monthDays.first?.date)), 1)
        XCTAssertEqual(calendar.component(.day, from: try XCTUnwrap(monthDays.last?.date)), 31)
        XCTAssertEqual(days.filter(\.isToday).map { calendar.component(.day, from: $0.date) }, [17])
    }

    func testAnatomicalSourceGeometryParsesAndMapsCoreRegions() {
        XCTAssertEqual(OpenSourceMuscleRegions.front.count, 40)
        XCTAssertEqual(OpenSourceMuscleRegions.back.count, 49)

        for region in OpenSourceMuscleRegions.front + OpenSourceMuscleRegions.back {
            let path = SVGPathParser.path(from: region.pathData)
            XCTAssertFalse(path.isEmpty, "Expected a path for \(region.id)")
            XCTAssertGreaterThan(path.boundingRect.width, 0, "Expected width for \(region.id)")
            XCTAssertGreaterThan(path.boundingRect.height, 0, "Expected height for \(region.id)")
        }

        XCTAssertEqual(MuscleBodyRegionMapping.muscleID(for: "chest-upper-left"), "chest")
        XCTAssertEqual(MuscleBodyRegionMapping.muscleID(for: "traps-mid-right"), "upperBack")
        XCTAssertEqual(MuscleBodyRegionMapping.muscleID(for: "gluteus-maximus-left"), "glutes")
        XCTAssertEqual(MuscleBodyRegionMapping.muscleID(for: "tibialis-anterior-right"), "calves")
        XCTAssertNil(MuscleBodyRegionMapping.muscleID(for: "head"))
    }

    func testNewExerciseRecommendationUsesCutDeficitBudget() {
        let exercise = Exercise(name: "Cable Fly")
        let recommendation = RecommendationEngine.buildForExercise(exerciseID: exercise.id, history: [])
        XCTAssertEqual(recommendation.kind, .newExercise)
        XCTAssertEqual(recommendation.sets.count, 3)
        XCTAssertEqual(recommendation.sets.map(\.reps), [10, 10, 10])
        XCTAssertTrue(recommendation.sets.allSatisfy { $0.weight == nil })
    }

    func testStrengthFiveRepSetsHoldInsteadOfAutoDeloading() {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let exercise = Exercise(name: "Bench Press")
        let history = coachSession(
            exerciseID: exercise.id,
            exerciseName: exercise.name,
            date: now.addingTimeInterval(-86_400),
            weights: [100, 100, 100, 100, 100],
            reps: [5, 5, 5, 5, 5]
        )
        let profile = TrainingProfile(
            split: .upperLower,
            workoutsPerWeek: 4,
            goal: .strength,
            calorieMode: .maintenance
        )

        let recommendation = RecommendationEngine.buildForExercise(
            exerciseID: exercise.id,
            history: history,
            trainingProfile: profile,
            now: now,
            calendar: utcCalendar()
        )

        XCTAssertEqual(recommendation.kind, .holdAndBuild)
        XCTAssertEqual(recommendation.sets.compactMap(\.weight), [100, 100, 100, 100])
        XCTAssertEqual(recommendation.sets.map(\.reps), [6, 6, 6, 6])
    }

    func testBaselinePaddingRepeatsTheLastWeightedSet() {
        let exerciseID = UUID()
        let latest = coachSession(
            exerciseID: exerciseID,
            exerciseName: "Bench Press",
            date: Date(timeIntervalSince1970: 1_780_000_000),
            weights: [5, 5],
            reps: [10, 10]
        )

        let resized = RecommendationEngine.resizedBaselineSets(
            latest,
            targetCount: 3,
            fillsZeroWeights: true
        )

        XCTAssertEqual(resized.map(\.weight), [5, 5, 5])
    }

    func testZeroKilogramSetOfAWeightedExerciseTakesThePositiveSessionWeight() {
        let exerciseID = UUID()
        let latest = coachSession(
            exerciseID: exerciseID,
            exerciseName: "Bench Press",
            date: Date(timeIntervalSince1970: 1_780_000_000),
            weights: [0, 5, 0],
            reps: [12, 10, 10]
        )

        let resized = RecommendationEngine.resizedBaselineSets(
            latest,
            targetCount: 4,
            fillsZeroWeights: true
        )

        XCTAssertEqual(resized.map(\.weight), [5, 5, 5, 5])
        XCTAssertEqual(resized.map(\.reps), [12, 10, 10, 10])
    }

    func testZeroKilogramSessionFallsBackToTheNewestOlderPositiveWeight() {
        let exerciseID = UUID()
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let latest = coachSession(
            exerciseID: exerciseID,
            exerciseName: "Bench Press",
            date: now,
            weights: [0, 0],
            reps: [10, 10]
        )
        let newerOlder = coachSession(
            exerciseID: exerciseID,
            exerciseName: "Bench Press",
            date: now.addingTimeInterval(-2 * 86_400),
            weights: [55, 60],
            reps: [8, 8]
        )
        let oldest = coachSession(
            exerciseID: exerciseID,
            exerciseName: "Bench Press",
            date: now.addingTimeInterval(-5 * 86_400),
            weights: [40, 40],
            reps: [8, 8]
        )

        let resized = RecommendationEngine.resizedBaselineSets(
            latest,
            targetCount: 3,
            olderSessions: [newerOlder, oldest],
            fillsZeroWeights: true
        )

        XCTAssertEqual(resized.map(\.weight), [60, 60, 60])
    }

    func testZeroKilogramSetsStayZeroWithoutAnyPositiveWeightOrForBodyweight() {
        let exerciseID = UUID()
        let latest = coachSession(
            exerciseID: exerciseID,
            exerciseName: "Push Up",
            date: Date(timeIntervalSince1970: 1_780_000_000),
            weights: [0, 0],
            reps: [15, 15]
        )

        XCTAssertEqual(
            RecommendationEngine.resizedBaselineSets(latest, targetCount: 3, fillsZeroWeights: true).map(\.weight),
            [0, 0, 0]
        )
        XCTAssertEqual(
            RecommendationEngine.resizedBaselineSets(latest, targetCount: 3).map(\.weight),
            [0, 0, 0]
        )
        XCTAssertEqual(RecommendationEngine.resizedBaselineSets([], targetCount: 3, fillsZeroWeights: true), [])
    }

    func testWeightedPlanNeverTargetsZeroKilogramsAfterAZeroSet() {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let exercise = Exercise(name: "Bench Press")
        let profile = TrainingProfile(
            split: .upperLower,
            workoutsPerWeek: 4,
            goal: .aestheticFatLoss,
            calorieMode: .deficit
        )

        let recommendation = RecommendationEngine.buildForExercise(
            exerciseID: exercise.id,
            history: coachSession(
                exerciseID: exercise.id,
                exerciseName: exercise.name,
                date: now.addingTimeInterval(-86_400),
                weights: [40, 0],
                reps: [8, 8]
            ),
            trainingProfile: profile,
            now: now,
            calendar: utcCalendar()
        )

        XCTAssertFalse(recommendation.sets.isEmpty)
        XCTAssertTrue(recommendation.sets.allSatisfy { ($0.weight ?? 0) > 0 }, "\(recommendation.sets)")
    }

    func testBodyweightAndAssistedPlansKeepZeroKilogramSets() {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        for name in ["Push Up", "Assisted Pull Up"] {
            let exercise = Exercise(name: name)
            let recommendation = RecommendationEngine.buildForExercise(
                exerciseID: exercise.id,
                history: coachSession(
                    exerciseID: exercise.id,
                    exerciseName: exercise.name,
                    date: now.addingTimeInterval(-86_400),
                    weights: [0, 0],
                    reps: [8, 8]
                ),
                now: now,
                calendar: utcCalendar()
            )

            XCTAssertFalse(recommendation.sets.isEmpty, name)
            XCTAssertTrue(recommendation.sets.allSatisfy { ($0.weight ?? 0) == 0 }, name)
        }
    }

    func testCutDeficitCanEarnPerSetDoubleProgressionAtReducedVolume() {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let exercise = Exercise(name: "Bench Press")
        let history = coachSession(
            exerciseID: exercise.id,
            exerciseName: exercise.name,
            date: now.addingTimeInterval(-3 * 86_400),
            weights: [20, 40, 60],
            reps: [10, 10, 10]
        ) + coachSession(
            exerciseID: exercise.id,
            exerciseName: exercise.name,
            date: now.addingTimeInterval(-86_400),
            weights: [20, 40, 60],
            reps: [10, 10, 10]
        )
        let profile = TrainingProfile(
            split: .upperLower,
            workoutsPerWeek: 4,
            goal: .aestheticFatLoss,
            calorieMode: .deficit
        )

        let recommendation = RecommendationEngine.buildForExercise(
            exerciseID: exercise.id,
            history: history,
            trainingProfile: profile,
            now: now,
            calendar: utcCalendar()
        )

        XCTAssertEqual(recommendation.kind, .progressiveOverload)
        XCTAssertEqual(recommendation.sets.count, 3)
        XCTAssertEqual(recommendation.sets.compactMap(\.weight), [22.5, 42.5, 62.5])
        XCTAssertEqual(recommendation.sets.map(\.reps), [6, 6, 6])
    }

    func testMuscleGainDoubleProgressionHoldsAtMinimumAndLoadsAtMaximum() {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let exercise = Exercise(name: "Bench Press")
        let profile = TrainingProfile(
            workoutsPerWeek: 4,
            goal: .muscleGain,
            calorieMode: .maintenance
        )
        func recommendation(reps: Int) -> WorkoutRecommendation {
            RecommendationEngine.buildForExercise(
                exerciseID: exercise.id,
                history: coachSession(
                    exerciseID: exercise.id,
                    exerciseName: exercise.name,
                    date: now.addingTimeInterval(-86_400),
                    weights: [50, 50, 50],
                    reps: [reps, reps, reps]
                ),
                trainingProfile: profile,
                now: now,
                calendar: utcCalendar()
            )
        }

        let minimum = recommendation(reps: 6)
        XCTAssertEqual(minimum.kind, .holdAndBuild)
        XCTAssertEqual(minimum.sets.compactMap(\.weight), [50, 50, 50, 50])
        XCTAssertEqual(minimum.sets.map(\.reps), [7, 7, 7, 7])

        let maximumHistory = coachSession(
            exerciseID: exercise.id,
            exerciseName: exercise.name,
            date: now.addingTimeInterval(-3 * 86_400),
            weights: [50, 50, 50, 50],
            reps: [10, 10, 10, 10]
        ) + coachSession(
            exerciseID: exercise.id,
            exerciseName: exercise.name,
            date: now.addingTimeInterval(-86_400),
            weights: [50, 50, 50, 50],
            reps: [10, 10, 10, 10]
        )
        let maximum = RecommendationEngine.buildForExercise(
            exerciseID: exercise.id,
            history: maximumHistory,
            trainingProfile: profile,
            now: now,
            calendar: utcCalendar()
        )
        XCTAssertEqual(maximum.kind, .progressiveOverload)
        XCTAssertEqual(maximum.sets.compactMap(\.weight), [52.5, 52.5, 52.5, 52.5])
        XCTAssertEqual(maximum.sets.map(\.reps), [6, 6, 6, 6])
    }

    func testCoachSetBudgetRespondsToGoalCaloriesAndWeeklyFrequency() {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let exercise = Exercise(name: "Bench Press")
        let history = coachSession(
            exerciseID: exercise.id,
            exerciseName: exercise.name,
            date: now.addingTimeInterval(-86_400),
            weights: [20, 20, 20],
            reps: [9, 9, 9]
        )
        func recommendation(_ profile: TrainingProfile) -> WorkoutRecommendation {
            RecommendationEngine.buildForExercise(
                exerciseID: exercise.id,
                history: history,
                trainingProfile: profile,
                now: now,
                calendar: utcCalendar()
            )
        }

        let muscleSurplus = recommendation(TrainingProfile(
            workoutsPerWeek: 4,
            goal: .muscleGain,
            calorieMode: .surplus
        ))
        let balancedTwoDays = recommendation(TrainingProfile(
            workoutsPerWeek: 2,
            goal: .balanced,
            calorieMode: .maintenance
        ))
        let balancedSixDays = recommendation(TrainingProfile(
            workoutsPerWeek: 6,
            goal: .balanced,
            calorieMode: .maintenance
        ))

        XCTAssertEqual(muscleSurplus.sets.count, 4)
        XCTAssertEqual(balancedTwoDays.sets.count, 4)
        XCTAssertEqual(balancedSixDays.sets.count, 3)
    }

    func testBuiltInProgrammingMetadataCoversEveryCanonicalExercise() throws {
        let metadata = RecommendationEngine.builtInProgramming
        XCTAssertEqual(metadata.count, 53)
        XCTAssertEqual(Set(metadata.keys), Set(BuiltInExerciseCatalog.definitions.map(\.key)))
        XCTAssertEqual(Set(metadata.filter { $0.value.role == .primary }.map { $0.key }), [
            "bench_press", "barbell_row", "squat", "romanian_deadlift", "deadlift", "shoulder_press"
        ])
        XCTAssertEqual(metadata.values.filter { $0.role == .secondary }.count, 16)
        XCTAssertEqual(metadata.values.filter { $0.role == .isolation }.count, 24)
        XCTAssertEqual(metadata.values.filter { $0.role == .core }.count, 6)
        XCTAssertEqual(metadata.values.filter { $0.role == .warmup }.count, 1)
        XCTAssertEqual(metadata.values.filter { $0.loadMode == .bodyweight }.count, 6)
        XCTAssertEqual(metadata.values.filter { $0.loadMode == .assistance }.count, 2)
        XCTAssertEqual(metadata.values.filter { $0.loadMode == .none }.count, 1)
        XCTAssertEqual(metadata.values.filter { $0.category == .push }.count, 15)
        XCTAssertEqual(metadata.values.filter { $0.category == .pull }.count, 17)
        XCTAssertEqual(metadata.values.filter { $0.category == .legs }.count, 14)
        XCTAssertEqual(metadata.values.filter { $0.category == .fullBody }.count, 7)

        XCTAssertEqual(try XCTUnwrap(metadata["incline_dumbbell_press"]).patterns, [.horizontalPress])
        XCTAssertEqual(try XCTUnwrap(metadata["push_up"]).patterns, [.horizontalPress])
        XCTAssertEqual(try XCTUnwrap(metadata["face_pull"]).category, .pull)
        XCTAssertEqual(try XCTUnwrap(metadata["lateral_raise"]).patterns, [.accessory])
        XCTAssertEqual(try XCTUnwrap(metadata["machine_lateral_raise"]).role, .isolation)
        XCTAssertEqual(try XCTUnwrap(metadata["rear_delt_fly"]).category, .pull)
        XCTAssertEqual(try XCTUnwrap(metadata["french_press"]).patterns, [.accessory])
        XCTAssertEqual(try XCTUnwrap(metadata["hyperextension"]).role, .isolation)
        XCTAssertEqual(try XCTUnwrap(metadata["side_hyperextension"]).category, .fullBody)
    }

    func testPrimarySecondaryAndIsolationRolesDriveSetsAndRepRanges() {
        let profile = TrainingProfile(
            split: .fullBody,
            workoutsPerWeek: 3,
            goal: .balanced,
            calorieMode: .maintenance
        )
        func recommendation(_ name: String) -> WorkoutRecommendation {
            let exercise = Exercise(name: name)
            return RecommendationEngine.buildForExercise(
                exerciseID: exercise.id,
                history: [],
                exerciseCatalogKey: exercise.catalogKey,
                exerciseName: exercise.name,
                trainingProfile: profile
            )
        }

        XCTAssertEqual(recommendation("Bench Press").sets.map(\.reps), [7, 7, 7, 7])
        XCTAssertEqual(recommendation("Incline Dumbbell Press").sets.map(\.reps), [8, 8, 8])
        XCTAssertEqual(recommendation("Lateral Raise").sets.map(\.reps), [10, 10, 10])
        XCTAssertEqual(recommendation("French Press").sets.map(\.reps), [10, 10, 10])
        XCTAssertEqual(recommendation("Hyperextension").sets.map(\.reps), [10, 10, 10])
    }

    func testBodyweightUsesRepRegressionWithoutFakeLoadProgression() {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let exercise = Exercise(name: "Pull Up")
        let profile = TrainingProfile(
            split: .fullBody,
            workoutsPerWeek: 3,
            goal: .balanced,
            calorieMode: .maintenance
        )
        let ceilingHistory = coachSession(
            exerciseID: exercise.id,
            exerciseName: exercise.name,
            date: now.addingTimeInterval(-3 * 86_400),
            weights: [0, 0, 0],
            reps: [10, 10, 10]
        ) + coachSession(
            exerciseID: exercise.id,
            exerciseName: exercise.name,
            date: now.addingTimeInterval(-86_400),
            weights: [0, 0, 0],
            reps: [10, 10, 10]
        )
        let ceiling = RecommendationEngine.buildForExercise(
            exerciseID: exercise.id,
            history: ceilingHistory,
            exerciseCatalogKey: exercise.catalogKey,
            exerciseName: exercise.name,
            trainingProfile: profile,
            now: now,
            calendar: utcCalendar()
        )
        XCTAssertEqual(ceiling.kind, .holdAndBuild)
        XCTAssertEqual(ceiling.sets.compactMap(\.weight), [0, 0, 0])
        XCTAssertEqual(ceiling.sets.map(\.reps), [10, 10, 10])

        let regressionHistory = [
            (days: 5, reps: 10),
            (days: 3, reps: 8),
            (days: 1, reps: 6)
        ].flatMap { item in
            coachSession(
                exerciseID: exercise.id,
                exerciseName: exercise.name,
                date: now.addingTimeInterval(-Double(item.days) * 86_400),
                weights: [0, 0, 0],
                reps: [item.reps, item.reps, item.reps]
            )
        }
        let regression = RecommendationEngine.buildForExercise(
            exerciseID: exercise.id,
            history: regressionHistory,
            exerciseCatalogKey: exercise.catalogKey,
            exerciseName: exercise.name,
            trainingProfile: profile,
            now: now,
            calendar: utcCalendar()
        )
        XCTAssertEqual(regression.kind, .deload)
        XCTAssertEqual(regression.sets.compactMap(\.weight), [0, 0, 0])
    }

    func testAssistanceProgressionAndComebackMoveDifficultyInTheRightDirection() {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let exercise = Exercise(name: "Assisted Pull Up")
        let profile = TrainingProfile(
            split: .fullBody,
            workoutsPerWeek: 3,
            goal: .balanced,
            calorieMode: .maintenance
        )
        let progressionHistory = coachSession(
            exerciseID: exercise.id,
            exerciseName: exercise.name,
            date: now.addingTimeInterval(-3 * 86_400),
            weights: [50, 50, 50],
            reps: [10, 10, 10]
        ) + coachSession(
            exerciseID: exercise.id,
            exerciseName: exercise.name,
            date: now.addingTimeInterval(-86_400),
            weights: [45, 45, 45],
            reps: [10, 10, 10]
        )
        let progression = RecommendationEngine.buildForExercise(
            exerciseID: exercise.id,
            history: progressionHistory,
            exerciseCatalogKey: exercise.catalogKey,
            exerciseName: exercise.name,
            trainingProfile: profile,
            now: now,
            calendar: utcCalendar()
        )
        XCTAssertEqual(progression.kind, .progressiveOverload)
        XCTAssertEqual(progression.sets.compactMap(\.weight), [42.5, 42.5, 42.5])

        let comeback = RecommendationEngine.buildForExercise(
            exerciseID: exercise.id,
            history: coachSession(
                exerciseID: exercise.id,
                exerciseName: exercise.name,
                date: now.addingTimeInterval(-30 * 86_400),
                weights: [45, 45, 45],
                reps: [6, 6, 6]
            ),
            exerciseCatalogKey: exercise.catalogKey,
            exerciseName: exercise.name,
            trainingProfile: profile,
            now: now,
            calendar: utcCalendar()
        )
        XCTAssertEqual(comeback.kind, .comeback)
        XCTAssertEqual(comeback.sets.compactMap(\.weight), [52.5, 52.5, 52.5])
    }

    func testExactMachineWeightsSnapDirectionallyAndHoldAtStackBoundaries() throws {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let standard = Exercise(name: "Lat Pulldown")
        let standardProfile = try MachineLoadProfile(
            direction: .higherIsHarder,
            allowedWeightsKg: [45, 50, 55]
        )
        let standardHistory = coachSession(
            exerciseID: standard.id,
            exerciseName: standard.name,
            date: now.addingTimeInterval(-3 * 86_400),
            weights: [50, 50, 50],
            reps: [10, 10, 10]
        ) + coachSession(
            exerciseID: standard.id,
            exerciseName: standard.name,
            date: now.addingTimeInterval(-86_400),
            weights: [51, 51, 51],
            reps: [10, 10, 10]
        )
        let standardProgression = RecommendationEngine.buildForExercise(
            exerciseID: standard.id,
            history: standardHistory,
            exerciseCatalogKey: standard.catalogKey,
            exerciseName: standard.name,
            machineLoadProfile: standardProfile,
            trainingProfile: TrainingProfile(goal: .muscleGain, calorieMode: .maintenance),
            now: now,
            calendar: utcCalendar()
        )
        XCTAssertEqual(standardProgression.kind, .progressiveOverload)
        XCTAssertEqual(standardProgression.sets.compactMap(\.weight), [55, 55, 55])

        let boundaryHistory = coachSession(
            exerciseID: standard.id,
            exerciseName: standard.name,
            date: now.addingTimeInterval(-3 * 86_400),
            weights: [55, 55, 55],
            reps: [10, 10, 10]
        ) + coachSession(
            exerciseID: standard.id,
            exerciseName: standard.name,
            date: now.addingTimeInterval(-86_400),
            weights: [55, 55, 55],
            reps: [10, 10, 10]
        )
        let boundary = RecommendationEngine.buildForExercise(
            exerciseID: standard.id,
            history: boundaryHistory,
            exerciseCatalogKey: standard.catalogKey,
            exerciseName: standard.name,
            machineLoadProfile: standardProfile,
            trainingProfile: TrainingProfile(goal: .muscleGain, calorieMode: .maintenance),
            now: now,
            calendar: utcCalendar()
        )
        XCTAssertEqual(boundary.kind, .holdAndBuild)
        XCTAssertEqual(boundary.sets.compactMap(\.weight), [55, 55, 55])

        let assisted = Exercise(name: "Assisted Dip")
        let assistanceProfile = try MachineLoadProfile(
            direction: .lowerIsHarder,
            allowedWeightsKg: [40, 45, 50]
        )
        let assistanceHistory = coachSession(
            exerciseID: assisted.id,
            exerciseName: assisted.name,
            exerciseCatalogKey: assisted.catalogKey,
            date: now.addingTimeInterval(-3 * 86_400),
            weights: [50, 50, 50],
            reps: [10, 10, 10]
        ) + coachSession(
            exerciseID: assisted.id,
            exerciseName: assisted.name,
            exerciseCatalogKey: assisted.catalogKey,
            date: now.addingTimeInterval(-86_400),
            weights: [45, 45, 45],
            reps: [10, 10, 10]
        )
        let assistanceProgression = RecommendationEngine.buildForExercise(
            exerciseID: assisted.id,
            history: assistanceHistory,
            exerciseCatalogKey: assisted.catalogKey,
            exerciseName: assisted.name,
            machineLoadProfile: assistanceProfile,
            trainingProfile: TrainingProfile(goal: .muscleGain, calorieMode: .maintenance),
            now: now,
            calendar: utcCalendar()
        )
        XCTAssertEqual(assistanceProgression.kind, .progressiveOverload)
        XCTAssertEqual(assistanceProgression.sets.compactMap(\.weight), [40, 40, 40])

        let comeback = RecommendationEngine.buildForExercise(
            exerciseID: assisted.id,
            history: coachSession(
                exerciseID: assisted.id,
                exerciseName: assisted.name,
                exerciseCatalogKey: assisted.catalogKey,
                date: now.addingTimeInterval(-30 * 86_400),
                weights: [40, 40, 40],
                reps: [6, 6, 6]
            ),
            exerciseCatalogKey: assisted.catalogKey,
            exerciseName: assisted.name,
            machineLoadProfile: assistanceProfile,
            trainingProfile: TrainingProfile(goal: .balanced, calorieMode: .maintenance),
            now: now,
            calendar: utcCalendar()
        )
        XCTAssertEqual(comeback.sets.compactMap(\.weight), [50, 50, 50])
    }

    func testMachineProfileEasingNeverAddsLoadWhenNoEasierStopExists() throws {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let exercise = Exercise(name: "Leg Press Machine")

        func comebackWeights(
            direction: MachineLoadDirection,
            allowed: [Double],
            baseline: Double
        ) throws -> [Double] {
            let profile = try MachineLoadProfile(direction: direction, allowedWeightsKg: allowed)
            let recommendation = RecommendationEngine.buildForExercise(
                exerciseID: exercise.id,
                history: coachSession(
                    exerciseID: exercise.id,
                    exerciseName: exercise.name,
                    date: now.addingTimeInterval(-30 * 86_400),
                    weights: [baseline, baseline, baseline],
                    reps: [6, 6, 6]
                ),
                exerciseName: exercise.name,
                machineLoadProfile: profile,
                trainingProfile: TrainingProfile(goal: .balanced, calorieMode: .maintenance),
                now: now,
                calendar: utcCalendar()
            )
            return recommendation.sets.compactMap(\.weight)
        }

        // Baseline below the lowest stop: easing must not jump up to 20 kg.
        XCTAssertEqual(
            try comebackWeights(direction: .higherIsHarder, allowed: [20, 30, 40], baseline: 10),
            [10, 10, 10]
        )
        // Assisted machine, baseline above the top stop: easing must not drop to the top stop.
        XCTAssertEqual(
            try comebackWeights(direction: .lowerIsHarder, allowed: [20, 30, 40], baseline: 60),
            [60, 60, 60]
        )
        // Normal case (Android parity): 35 * 0.86 = 30.1 -> nearest easier stop at or below it.
        XCTAssertEqual(
            try comebackWeights(direction: .higherIsHarder, allowed: [20, 30, 40], baseline: 35),
            [30, 30, 30]
        )
    }

    func testFallbackProgressionSnapsOffGridHistoryToTwoPointFiveKilograms() {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let exercise = Exercise(name: "Lat Pulldown")
        let history = coachSession(
            exerciseID: exercise.id,
            exerciseName: exercise.name,
            date: now.addingTimeInterval(-3 * 86_400),
            weights: [48.5, 48.5, 48.5],
            reps: [10, 10, 10]
        ) + coachSession(
            exerciseID: exercise.id,
            exerciseName: exercise.name,
            date: now.addingTimeInterval(-86_400),
            weights: [48.5, 48.5, 48.5],
            reps: [10, 10, 10]
        )

        let recommendation = RecommendationEngine.buildForExercise(
            exerciseID: exercise.id,
            history: history,
            exerciseCatalogKey: exercise.catalogKey,
            exerciseName: exercise.name,
            trainingProfile: TrainingProfile(
                workoutsPerWeek: 4,
                goal: .aestheticFatLoss,
                calorieMode: .deficit
            ),
            now: now,
            calendar: utcCalendar()
        )

        XCTAssertEqual(recommendation.kind, .progressiveOverload)
        XCTAssertEqual(recommendation.sets.compactMap(\.weight), [50, 50, 50])
    }

    func testAssistanceRegressionUsesDirectionSpecificRecoveryWithoutVolumeSignals() throws {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let exercise = Exercise(name: "Assisted Dip")
        let profile = try MachineLoadProfile(
            direction: .lowerIsHarder,
            allowedWeightsKg: [40, 45, 50, 55, 60, 70]
        )
        func history(_ weights: [Double]) -> [ExerciseHistoryEntry] {
            weights.enumerated().flatMap { index, weight in
                coachSession(
                    exerciseID: exercise.id,
                    exerciseName: exercise.name,
                    exerciseCatalogKey: exercise.catalogKey,
                    date: now.addingTimeInterval(-Double(5 - index * 2) * 86_400),
                    weights: [weight, weight, weight],
                    reps: [10, 10, 10]
                )
            }
        }

        let regression = RecommendationEngine.buildForExercise(
            exerciseID: exercise.id,
            history: history([40, 45, 50]),
            exerciseCatalogKey: exercise.catalogKey,
            exerciseName: exercise.name,
            machineLoadProfile: profile,
            trainingProfile: TrainingProfile(goal: .balanced, calorieMode: .maintenance),
            now: now,
            calendar: utcCalendar()
        )
        XCTAssertEqual(regression.kind, .deload)
        XCTAssertEqual(regression.sets.compactMap(\.weight), [55, 55, 55])
        XCTAssertFalse(regression.reasons.contains(.volumeDropped))
        XCTAssertFalse(regression.reasons.contains(.nearPersonalBest))

        let improvement = RecommendationEngine.buildForExercise(
            exerciseID: exercise.id,
            history: history([70, 60, 50]),
            exerciseCatalogKey: exercise.catalogKey,
            exerciseName: exercise.name,
            machineLoadProfile: profile,
            trainingProfile: TrainingProfile(goal: .balanced, calorieMode: .maintenance),
            now: now,
            calendar: utcCalendar()
        )
        XCTAssertNotEqual(improvement.kind, .deload)
        XCTAssertEqual(improvement.kind, .progressiveOverload)
        XCTAssertEqual(improvement.sets.compactMap(\.weight), [45, 45, 45])
    }

    func testProgressionRequiresTwoCompleteTargetSetSessionsWithoutLoadDrop() {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let exercise = Exercise(name: "Bench Press")
        let profile = TrainingProfile(
            split: .upperLower,
            workoutsPerWeek: 4,
            goal: .balanced,
            calorieMode: .maintenance
        )
        func recommendation(weights: [[Double]]) -> WorkoutRecommendation {
            let history = weights.enumerated().flatMap { index, sessionWeights in
                coachSession(
                    exerciseID: exercise.id,
                    exerciseName: exercise.name,
                    date: now.addingTimeInterval(-Double(3 - index * 2) * 86_400),
                    weights: sessionWeights,
                    reps: Array(repeating: 8, count: sessionWeights.count)
                )
            }
            return RecommendationEngine.buildForExercise(
                exerciseID: exercise.id,
                history: history,
                exerciseCatalogKey: exercise.catalogKey,
                exerciseName: exercise.name,
                trainingProfile: profile,
                now: now,
                calendar: utcCalendar()
            )
        }

        XCTAssertEqual(recommendation(weights: [[60, 60, 60], [60, 60, 60]]).kind, .holdAndBuild)
        XCTAssertEqual(recommendation(weights: [[60, 60, 60, 60], [50, 50, 50, 50]]).kind, .holdAndBuild)
        XCTAssertEqual(recommendation(weights: [[60, 60, 60, 60], [60, 60, 60, 60]]).kind, .progressiveOverload)
    }

    func testFullBodyExerciseBudgetRespondsToWeeklyFrequency() {
        let exercises = [
            Exercise(name: "Bench Press"),
            Exercise(name: "Shoulder Press"),
            Exercise(name: "Barbell Row"),
            Exercise(name: "Pull Up"),
            Exercise(name: "Squat"),
            Exercise(name: "Romanian Deadlift"),
            Exercise(name: "Leg Press"),
            Exercise(name: "Lateral Raise"),
            Exercise(name: "Biceps Curl"),
            Exercise(name: "Plank"),
            Exercise(name: "Hyperextension")
        ]
        let twoDays = RecommendationEngine.buildWorkoutPlan(
            exercises: exercises,
            history: [],
            trainingProfile: TrainingProfile(
                split: .fullBody,
                workoutsPerWeek: 2,
                goal: .balanced,
                calorieMode: .maintenance
            )
        )
        let sixDays = RecommendationEngine.buildWorkoutPlan(
            exercises: exercises,
            history: [],
            trainingProfile: TrainingProfile(
                split: .fullBody,
                workoutsPerWeek: 6,
                goal: .balanced,
                calorieMode: .maintenance
            )
        )

        XCTAssertTrue(
            (4 ... 8).contains(twoDays.exercises.count),
            "two-day count: \(twoDays.exercises.count)"
        )
        XCTAssertTrue(
            (4 ... 8).contains(sixDays.exercises.count),
            "six-day count: \(sixDays.exercises.count)"
        )
        XCTAssertGreaterThan(twoDays.exercises.count, sixDays.exercises.count)
        func exerciseCount(
            days: Int,
            goal: TrainingGoal = .balanced,
            calories: CalorieMode = .maintenance
        ) -> Int {
            RecommendationEngine.buildWorkoutPlan(
                exercises: exercises,
                history: [],
                trainingProfile: TrainingProfile(
                    split: .fullBody,
                    workoutsPerWeek: days,
                    goal: goal,
                    calorieMode: calories
                )
            ).exercises.count
        }
        let frequencyCounts = (2 ... 6).map { exerciseCount(days: $0) }
        XCTAssertTrue(
            zip(frequencyCounts, frequencyCounts.dropFirst()).allSatisfy { pair in
                pair.0 >= pair.1
            },
            "frequency counts: \(frequencyCounts)"
        )
        XCTAssertGreaterThan(try! XCTUnwrap(frequencyCounts.first), try! XCTUnwrap(frequencyCounts.last))
        XCTAssertLessThanOrEqual(
            exerciseCount(days: 3, calories: .deficit),
            exerciseCount(days: 3)
        )
        XCTAssertLessThanOrEqual(
            exerciseCount(days: 3, goal: .strength, calories: .deficit),
            exerciseCount(days: 3, goal: .strength)
        )

        let duplicateID = UUID()
        let duplicatePlan = RecommendationEngine.buildWorkoutPlan(
            exercises: [
                Exercise(id: duplicateID, name: "Unmapped first entry"),
                Exercise(id: duplicateID, name: "Bench Press")
            ],
            history: [],
            trainingProfile: TrainingProfile(
                split: .fullBody,
                workoutsPerWeek: 3,
                goal: .balanced,
                calorieMode: .maintenance
            )
        )
        XCTAssertEqual(duplicatePlan.exercises.map { $0.exercise.name }, ["Unmapped first entry"])

        let repeatedID = UUID()
        var oversizedCatalog = (0 ..< 2_000).map { index in
            Exercise(id: repeatedID, name: "Unmapped catalog entry \(index)")
        }
        oversizedCatalog.append(Exercise(name: "Bench Press"))
        let cappedPlan = RecommendationEngine.buildWorkoutPlan(
            exercises: oversizedCatalog,
            history: [],
            trainingProfile: TrainingProfile(
                split: .fullBody,
                workoutsPerWeek: 3,
                goal: .balanced,
                calorieMode: .maintenance
            )
        )
        XCTAssertEqual(cappedPlan.exercises.map { $0.exercise.name }, ["Unmapped catalog entry 0"])
    }

    func testWeeklyEffectiveSetsUseExactRollingWindowAndBoundedManualFractions() {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let exerciseID = UUID()
        let datedSets: [(TimeInterval, Int)] = [
            (-7 * 24 * 60 * 60.0, 0),
            (-3 * 24 * 60 * 60.0, 1),
            (0.0, 2),
            (-7 * 24 * 60 * 60.0 - 0.001, 3),
            (0.001, 4)
        ]
        var history: [ExerciseHistoryEntry] = []
        for (offset, index) in datedSets {
            let source = coachSession(
                exerciseID: exerciseID,
                exerciseName: "My cable move",
                workoutID: UUID(),
                date: now.addingTimeInterval(offset),
                weights: [20],
                reps: [8]
            )[0]
            history.append(ExerciseHistoryEntry(
                setID: source.setID,
                workoutID: source.workoutID,
                sessionDate: source.sessionDate,
                exerciseID: source.exerciseID,
                exerciseName: source.exerciseName,
                weight: source.weight,
                reps: source.reps,
                setOrderIndex: index
            ))
        }
        let mappings = [
            ExerciseMuscleMapping(
                exerciseNameKey: MuscleMappingEngine.normalizeExerciseName("My cable move"),
                exerciseName: "My cable move",
                muscleID: "biceps",
                weight: 0.4
            ),
            ExerciseMuscleMapping(
                exerciseNameKey: MuscleMappingEngine.normalizeExerciseName("My cable move"),
                exerciseName: "My cable move",
                muscleID: "not-a-muscle",
                weight: 1
            ),
            ExerciseMuscleMapping(
                exerciseNameKey: MuscleMappingEngine.normalizeExerciseName("My cable move"),
                exerciseName: "My cable move",
                muscleID: "chest",
                weight: .nan
            )
        ]

        let sets = RecommendationEngine.weeklyEffectiveSets(
            history: history,
            muscleMappings: mappings,
            now: now
        )

        XCTAssertEqual(try XCTUnwrap(sets["biceps"]), 1.2, accuracy: 0.000_001)
        XCTAssertNil(sets["not-a-muscle"])
        XCTAssertNil(sets["chest"])
    }

    func testWeeklyTargetsFollowGoalAndCalorieRecoveryBudget() {
        XCTAssertEqual(RecommendationEngine.weeklyTargetSets(profile: .init(
            goal: .muscleGain,
            calorieMode: .surplus
        )), 11)
        XCTAssertEqual(RecommendationEngine.weeklyTargetSets(profile: .init(
            goal: .muscleGain,
            calorieMode: .deficit
        )), 9)
        XCTAssertEqual(RecommendationEngine.weeklyTargetSets(profile: .init(
            goal: .strength,
            calorieMode: .maintenance
        )), 8)
        XCTAssertEqual(RecommendationEngine.weeklyTargetSets(profile: .init(
            goal: .aestheticFatLoss,
            calorieMode: .deficit
        )), 7)

        let targets = RecommendationEngine.weeklyMuscleTargets(profile: .init(
            goal: .muscleGain,
            calorieMode: .surplus
        ))
        XCTAssertEqual(targets["chest"], 11)
        XCTAssertEqual(targets["biceps"], 8.25)
        XCTAssertEqual(targets["forearms"], 5.5)
    }

    func testWeeklyCoverageRewardsNeglectedMusclesAndPenalizesSaturatedOnes() {
        let contributions = [
            MuscleContribution(muscleID: "chest", weight: 1),
            MuscleContribution(muscleID: "triceps", weight: 0.5)
        ]
        let neglected = RecommendationEngine.weeklyCoverageScore(
            contributions: contributions,
            plannedSetCount: 3,
            projectedSets: [:],
            targetSets: 8
        )
        let almostCovered = RecommendationEngine.weeklyCoverageScore(
            contributions: contributions,
            plannedSetCount: 3,
            projectedSets: ["chest": 7, "triceps": 7],
            targetSets: 8
        )
        let saturated = RecommendationEngine.weeklyCoverageScore(
            contributions: contributions,
            plannedSetCount: 3,
            projectedSets: ["chest": 8, "triceps": 8],
            targetSets: 8
        )

        XCTAssertEqual(neglected, 81, accuracy: 0.000_001)
        XCTAssertEqual(almostCovered, 36, accuracy: 0.000_001)
        XCTAssertEqual(saturated, -18, accuracy: 0.000_001)
    }

    func testEveryBuiltInExerciseHasTwoBundledPreviewFrames() {
        for definition in BuiltInExerciseCatalog.definitions {
            XCTAssertEqual(
                ExerciseMediaStore.bundledImages(
                    catalogKey: definition.key,
                    rawExerciseName: definition.englishName
                ).count,
                2,
                "Missing preview frames for \(definition.key)"
            )
        }
    }

    func testPackagedExerciseMediaContainsOnlyCanonicalFrames() throws {
        let expected = Set(
            BuiltInExerciseCatalog.definitions.flatMap { definition in
                (0 ... 1).map { "\(definition.key)_\($0).jpg" }
            }
        )
        let packaged = Set(
            try XCTUnwrap(Bundle.main.urls(forResourcesWithExtension: "jpg", subdirectory: nil))
                .map(\.lastPathComponent)
        )

        XCTAssertEqual(packaged, expected)
        XCTAssertEqual(packaged.count, BuiltInExerciseCatalog.definitions.count * 2)
        XCTAssertFalse(packaged.contains(where: {
            $0.range(of: #" [2-9][0-9]*\.jpg$"#, options: .regularExpression) != nil
        }))
    }

    func testExerciseMediaUsesStableRawIdentityAcrossRussianAndUkrainianDisplay() throws {
        let definition = try XCTUnwrap(BuiltInExerciseCatalog.definition(forKey: "bench_press"))
        let exercise = Exercise(name: definition.englishName, catalogKey: definition.key)

        XCTAssertEqual(gymExerciseName(exercise, languageCode: "uk"), definition.ukrainianName)
        XCTAssertNotEqual(gymExerciseName(exercise, languageCode: "ru"), exercise.name)
        XCTAssertEqual(
            ExerciseMediaStore.bundledImages(
                catalogKey: exercise.catalogKey,
                rawExerciseName: exercise.name
            ).count,
            2
        )
        XCTAssertEqual(
            ExerciseMediaStore.bundledImages(
                catalogKey: definition.key,
                rawExerciseName: definition.ukrainianName
            ).count,
            2
        )
    }

    func testUnknownOrMismatchedImportedExerciseCannotSpoofBundledMedia() {
        XCTAssertTrue(
            ExerciseMediaStore.bundledImages(
                catalogKey: nil,
                rawExerciseName: "My custom press"
            ).isEmpty
        )
        XCTAssertTrue(
            ExerciseMediaStore.bundledImages(
                catalogKey: "bench_press",
                rawExerciseName: "My custom press"
            ).isEmpty
        )
    }

    func testExerciseMediaPresentationMatchesCompactMobileContract() {
        XCTAssertEqual(ExerciseMediaPresentation.thumbnailWidth, 76)
        XCTAssertEqual(ExerciseMediaPresentation.thumbnailHeight, 64)
        XCTAssertEqual(ExerciseMediaPresentation.thumbnailCornerRadius, 13)
        XCTAssertEqual(ExerciseMediaPresentation.playOverlayDiameter, 28)
        XCTAssertEqual(ExerciseMediaPresentation.thumbnailMaximumPixelSize, 256)
        XCTAssertTrue(
            ExerciseMediaPresentation.showsPlayOverlay(
                hasCustomImage: false,
                bundledFrameCount: 2
            )
        )
        XCTAssertFalse(
            ExerciseMediaPresentation.showsPlayOverlay(
                hasCustomImage: true,
                bundledFrameCount: 2
            )
        )
        XCTAssertFalse(
            ExerciseMediaPresentation.showsPlayOverlay(
                hasCustomImage: false,
                bundledFrameCount: 1
            )
        )
        XCTAssertTrue(ExerciseMediaPresentation.isEditable(on: .library))
        XCTAssertTrue(ExerciseMediaPresentation.isEditable(on: .editor))
        XCTAssertFalse(ExerciseMediaPresentation.isEditable(on: .picker))
        XCTAssertFalse(ExerciseMediaPresentation.isEditable(on: .activeWorkout))
        XCTAssertEqual(
            ExerciseMediaPresentation.emptyPreviewLabel(editable: true, languageCode: "ru"),
            "Добавить фото"
        )
        XCTAssertEqual(
            ExerciseMediaPresentation.emptyPreviewLabel(editable: false, languageCode: "uk"),
            "Немає демонстрації"
        )

        XCTAssertEqual(WorkoutRecommendationKind.newExercise.coachCompactDisplayName(languageCode: "en"), "New")
        XCTAssertEqual(WorkoutRecommendationKind.newExercise.coachCompactDisplayName(languageCode: "uk"), "Нова")
        XCTAssertEqual(WorkoutRecommendationKind.newExercise.coachCompactDisplayName(languageCode: "ru"), "Новое")
        XCTAssertEqual(WorkoutRecommendationKind.holdAndBuild.coachCompactDisplayName(languageCode: "uk"), "Утримати")
        XCTAssertEqual(WorkoutRecommendationKind.holdAndBuild.coachCompactDisplayName(languageCode: "ru"), "Удержать")
        XCTAssertEqual(WorkoutRecommendationKind.deload.coachCompactDisplayName(languageCode: "uk"), "Делоад")
        XCTAssertEqual(WorkoutRecommendationKind.comeback.coachCompactDisplayName(languageCode: "ru"), "Возврат")
    }

    func testCustomExerciseMediaRemainsAccountScoped() throws {
        let exerciseID = UUID()
        let ownerA = "media-owner-a-\(UUID().uuidString)"
        let ownerB = "media-owner-b-\(UUID().uuidString)"
        let image = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40)).image { context in
            UIColor.systemBlue.setFill()
            context.cgContext.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
        }
        let data = try XCTUnwrap(image.jpegData(compressionQuality: 0.9))
        defer { try? ExerciseMediaStore.deleteCustomImage(ownerKey: ownerA, exerciseID: exerciseID) }

        try ExerciseMediaStore.saveCustomImage(data, ownerKey: ownerA, exerciseID: exerciseID)

        XCTAssertNotNil(ExerciseMediaStore.customImage(ownerKey: ownerA, exerciseID: exerciseID))
        XCTAssertNil(ExerciseMediaStore.customImage(ownerKey: ownerB, exerciseID: exerciseID))
    }

    func testRemovePhotoIsOfferedWheneverCustomImageExistsAndDeleteRemovesTheFile() throws {
        XCTAssertTrue(ExerciseMediaStore.shouldShowRemovePhoto(hasCustomImage: true))
        XCTAssertFalse(ExerciseMediaStore.shouldShowRemovePhoto(hasCustomImage: false))

        let mediaDirectory = try temporaryDirectory(named: "exercise-media-remove-photo")
        let exerciseID = UUID()
        let owner = "local_\(UUID().uuidString.lowercased())"
        let image = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40)).image { context in
            UIColor.systemRed.setFill()
            context.cgContext.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
        }
        try ExerciseMediaStore.saveCustomImage(
            try XCTUnwrap(image.jpegData(compressionQuality: 0.9)),
            ownerKey: owner,
            exerciseID: exerciseID,
            mediaDirectoryURL: mediaDirectory
        )
        XCTAssertNotNil(ExerciseMediaStore.customImage(ownerKey: owner, exerciseID: exerciseID, mediaDirectoryURL: mediaDirectory))
        try ExerciseMediaStore.deleteCustomImage(ownerKey: owner, exerciseID: exerciseID, mediaDirectoryURL: mediaDirectory)
        XCTAssertNil(ExerciseMediaStore.customImage(ownerKey: owner, exerciseID: exerciseID, mediaDirectoryURL: mediaDirectory))
        // Deleting a photo that no longer exists is a no-op.
        XCTAssertNoThrow(
            try ExerciseMediaStore.deleteCustomImage(ownerKey: owner, exerciseID: exerciseID, mediaDirectoryURL: mediaDirectory)
        )
    }

    func testCloudRestoreKeepsCustomPhotoOnSameExerciseWhenIdsChange() throws {
        let mediaDirectory = try temporaryDirectory(named: "restore-photo-media")
        let accountID = "cloud_photo-restore"
        let owner = BackupOwner(accountID: accountID, userID: "photo-restore", remote: true)
        let source = try WorkoutStore(
            accountStorageKey: accountID,
            directoryURL: try temporaryDirectory(named: "restore-photo-source")
        )
        _ = try source.addExercise(name: "Zercher Squat Custom")
        _ = try source.addExercise(name: "Sled Drag Custom")
        let remoteData = try source.exportBackupData(owner: owner)

        let target = try WorkoutStore(
            accountStorageKey: accountID,
            directoryURL: try temporaryDirectory(named: "restore-photo-target")
        )
        target.exerciseMediaDirectoryURL = mediaDirectory
        let zercherBefore = try target.addExercise(name: "Zercher Squat Custom")
        let sledBefore = try target.addExercise(name: "Sled Drag Custom")
        let goneBefore = try target.addExercise(name: "Removed Remotely Custom")
        let image = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40)).image { context in
            UIColor.systemGreen.setFill()
            context.cgContext.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
        }
        let jpeg = try XCTUnwrap(image.jpegData(compressionQuality: 0.9))
        for exercise in [zercherBefore, sledBefore, goneBefore] {
            try ExerciseMediaStore.saveCustomImage(
                jpeg,
                ownerKey: accountID,
                exerciseID: exercise.id,
                mediaDirectoryURL: mediaDirectory
            )
        }

        _ = try target.restoreBackup(data: remoteData, activeOwner: owner)

        let zercherAfter = try XCTUnwrap(target.exercise(named: "Zercher Squat Custom"))
        let sledAfter = try XCTUnwrap(target.exercise(named: "Sled Drag Custom"))
        XCTAssertNotEqual(zercherAfter.id, zercherBefore.id, "restore is expected to regenerate ids")
        XCTAssertNil(target.exercise(named: "Removed Remotely Custom"))
        for (before, after) in [(zercherBefore, zercherAfter), (sledBefore, sledAfter)] {
            XCTAssertNotNil(ExerciseMediaStore.customImage(
                ownerKey: accountID, exerciseID: after.id, mediaDirectoryURL: mediaDirectory
            ))
            XCTAssertNil(ExerciseMediaStore.customImage(
                ownerKey: accountID, exerciseID: before.id, mediaDirectoryURL: mediaDirectory
            ))
        }
        XCTAssertNil(ExerciseMediaStore.customImage(
            ownerKey: accountID, exerciseID: goneBefore.id, mediaDirectoryURL: mediaDirectory
        ), "a photo whose exercise disappeared in the restore must be deleted")
    }

    func testRemapCustomImagesSurvivesSwappedIdsAndMissingFiles() throws {
        let mediaDirectory = try temporaryDirectory(named: "remap-photo-media")
        let owner = "local_\(UUID().uuidString.lowercased())"
        let a = UUID(), b = UUID()
        func solid(_ color: UIColor) throws -> Data {
            let image = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40)).image { context in
                color.setFill()
                context.cgContext.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
            }
            return try XCTUnwrap(image.jpegData(compressionQuality: 0.9))
        }
        try ExerciseMediaStore.saveCustomImage(try solid(.systemRed), ownerKey: owner, exerciseID: a, mediaDirectoryURL: mediaDirectory)
        try ExerciseMediaStore.saveCustomImage(try solid(.systemBlue), ownerKey: owner, exerciseID: b, mediaDirectoryURL: mediaDirectory)
        let aBytesBefore = try Data(contentsOf: mediaFileURL(owner: owner, id: a, root: mediaDirectory))

        ExerciseMediaStore.remapCustomImages(
            ownerKey: owner,
            moves: [(a, b), (b, a), (UUID(), UUID())],
            mediaDirectoryURL: mediaDirectory
        )

        XCTAssertEqual(
            try Data(contentsOf: mediaFileURL(owner: owner, id: b, root: mediaDirectory)),
            aBytesBefore,
            "the photo of exercise a must now live under b after a swap"
        )
        XCTAssertNotNil(ExerciseMediaStore.customImage(ownerKey: owner, exerciseID: a, mediaDirectoryURL: mediaDirectory))
        // Invalid owner key is a silent no-op, never a throw.
        ExerciseMediaStore.remapCustomImages(ownerKey: "", moves: [(a, b)], mediaDirectoryURL: mediaDirectory)
    }

    private func mediaFileURL(owner: String, id: UUID, root: URL) throws -> URL {
        let fingerprint = SHA256.hash(data: Data("gymapp-exercise-media-v1:\(owner)".utf8))
            .map { String(format: "%02x", $0) }
            .joined()
        return root.appendingPathComponent(fingerprint, isDirectory: true)
            .appendingPathComponent("\(id.uuidString).jpg")
    }

    func testDownsampledMediaThumbnailIsOwnerScopedAndInvalidatedAfterClear() async throws {
        let mediaDirectory = try temporaryDirectory(named: "exercise-media-thumbnail-cache")
        let exerciseID = UUID()
        let ownerA = "local_\(UUID().uuidString.lowercased())"
        let ownerB = "local_\(UUID().uuidString.lowercased())"
        let image = UIGraphicsImageRenderer(size: CGSize(width: 160, height: 80)).image { context in
            UIColor.systemBlue.setFill()
            context.cgContext.fill(CGRect(x: 0, y: 0, width: 160, height: 80))
        }
        try ExerciseMediaStore.saveCustomImage(
            try XCTUnwrap(image.jpegData(compressionQuality: 0.9)),
            ownerKey: ownerA,
            exerciseID: exerciseID,
            mediaDirectoryURL: mediaDirectory
        )

        let ownerAThumbnail = await ExerciseMediaStore.thumbnail(
            ownerKey: ownerA,
            exerciseID: exerciseID,
            catalogKey: nil,
            rawExerciseName: "Private thumbnail exercise",
            maximumPixelSize: 64,
            mediaDirectoryURL: mediaDirectory
        )
        XCTAssertTrue(ownerAThumbnail.hasCustomImage)
        let cgImage = try XCTUnwrap(ownerAThumbnail.image?.cgImage)
        XCTAssertLessThanOrEqual(max(cgImage.width, cgImage.height), 64)

        let ownerBThumbnail = await ExerciseMediaStore.thumbnail(
            ownerKey: ownerB,
            exerciseID: exerciseID,
            catalogKey: nil,
            rawExerciseName: "Private thumbnail exercise",
            maximumPixelSize: 64,
            mediaDirectoryURL: mediaDirectory
        )
        XCTAssertFalse(ownerBThumbnail.hasCustomImage)
        XCTAssertNil(ownerBThumbnail.image)

        try ExerciseMediaStore.clearAccount(
            ownerKey: ownerA,
            mediaDirectoryURL: mediaDirectory
        )
        let clearedThumbnail = await ExerciseMediaStore.thumbnail(
            ownerKey: ownerA,
            exerciseID: exerciseID,
            catalogKey: nil,
            rawExerciseName: "Private thumbnail exercise",
            maximumPixelSize: 64,
            mediaDirectoryURL: mediaDirectory
        )
        XCTAssertFalse(clearedThumbnail.hasCustomImage)
        XCTAssertNil(clearedThumbnail.image)
    }

    func testThumbnailCacheEpochRejectsDecodeFinishingAfterConcurrentInvalidation() async {
        let cache = ExerciseMediaThumbnailCache(
            countLimit: 4,
            totalCostLimit: 1_024 * 1_024
        )
        let cacheKey = "owner-private-thumbnail"
        // Capturing the generation models a decode that has already started.
        let decodeStart = cache.lookup(for: cacheKey)
        let decodedImage = UIGraphicsImageRenderer(
            size: CGSize(width: 40, height: 40)
        ).image { context in
            UIColor.systemPurple.setFill()
            context.cgContext.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
        }

        // Complete invalidation on another executor before the simulated decode returns.
        await Task.detached {
            cache.removeAll()
        }.value

        XCTAssertFalse(
            cache.insert(
                decodedImage,
                for: cacheKey,
                ifGeneration: decodeStart.generation
            )
        )
        let afterInvalidation = cache.lookup(for: cacheKey)
        XCTAssertNotEqual(afterInvalidation.generation, decodeStart.generation)
        XCTAssertNil(afterInvalidation.image)
    }

    func testExerciseMediaAccountClearRemovesOnlyTargetOwnerAndRejectsMalformedOwner() throws {
        let mediaDirectory = try temporaryDirectory(named: "exercise-media-owner-clear")
        let ownerA = "local_\(UUID().uuidString.lowercased())"
        let ownerB = "local_\(UUID().uuidString.lowercased())"
        let exerciseID = UUID()
        let image = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40)).image { context in
            UIColor.systemBlue.setFill()
            context.cgContext.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
        }
        let data = try XCTUnwrap(image.jpegData(compressionQuality: 0.9))

        try ExerciseMediaStore.saveCustomImage(
            data,
            ownerKey: ownerA,
            exerciseID: exerciseID,
            mediaDirectoryURL: mediaDirectory
        )
        try ExerciseMediaStore.saveCustomImage(
            data,
            ownerKey: ownerB,
            exerciseID: exerciseID,
            mediaDirectoryURL: mediaDirectory
        )
        try ExerciseMediaStore.clearAccount(
            ownerKey: ownerA,
            mediaDirectoryURL: mediaDirectory
        )

        XCTAssertNil(
            ExerciseMediaStore.customImage(
                ownerKey: ownerA,
                exerciseID: exerciseID,
                mediaDirectoryURL: mediaDirectory
            )
        )
        XCTAssertNotNil(
            ExerciseMediaStore.customImage(
                ownerKey: ownerB,
                exerciseID: exerciseID,
                mediaDirectoryURL: mediaDirectory
            )
        )
        XCTAssertThrowsError(
            try ExerciseMediaStore.clearAccount(
                ownerKey: " ../foreign-owner ",
                mediaDirectoryURL: mediaDirectory
            )
        ) { error in
            XCTAssertEqual(error as? ExerciseMediaStore.MediaError, .invalidOwner)
        }
        XCTAssertNotNil(
            ExerciseMediaStore.customImage(
                ownerKey: ownerB,
                exerciseID: exerciseID,
                mediaDirectoryURL: mediaDirectory
            )
        )
    }

    func testExerciseMediaDeletionFailureDoesNotReportDurableSuccess() throws {
        let mediaDirectory = try temporaryDirectory(named: "exercise-media-delete-failure")
        let owner = "local_\(UUID().uuidString.lowercased())"
        let exerciseID = UUID()
        let image = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40)).image { context in
            UIColor.systemRed.setFill()
            context.cgContext.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
        }
        let data = try XCTUnwrap(image.jpegData(compressionQuality: 0.9))
        try ExerciseMediaStore.saveCustomImage(
            data,
            ownerKey: owner,
            exerciseID: exerciseID,
            mediaDirectoryURL: mediaDirectory
        )
        let failingFileManager = RemovalFailingFileManager()

        XCTAssertThrowsError(
            try ExerciseMediaStore.deleteCustomImage(
                ownerKey: owner,
                exerciseID: exerciseID,
                mediaDirectoryURL: mediaDirectory,
                fileManager: failingFileManager
            )
        )
        XCTAssertNotNil(
            ExerciseMediaStore.customImage(
                ownerKey: owner,
                exerciseID: exerciseID,
                mediaDirectoryURL: mediaDirectory
            )
        )

        failingFileManager.failRemoval = false
        try ExerciseMediaStore.deleteCustomImage(
            ownerKey: owner,
            exerciseID: exerciseID,
            mediaDirectoryURL: mediaDirectory,
            fileManager: failingFileManager
        )
        XCTAssertNil(
            ExerciseMediaStore.customImage(
                ownerKey: owner,
                exerciseID: exerciseID,
                mediaDirectoryURL: mediaDirectory
            )
        )
    }

    func testPendingAccountDeletionRetriesExerciseMediaBeforeClearingMarker() throws {
        let mediaDirectory = try temporaryDirectory(named: "pending-delete-media")
        let workoutDirectory = try temporaryDirectory(named: "pending-delete-workouts")
        let storageKey = "local_\(UUID().uuidString.lowercased())"
        let exerciseID = UUID()
        let image = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40)).image { context in
            UIColor.systemGreen.setFill()
            context.cgContext.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
        }
        let data = try XCTUnwrap(image.jpegData(compressionQuality: 0.9))
        try ExerciseMediaStore.saveCustomImage(
            data,
            ownerKey: storageKey,
            exerciseID: exerciseID,
            mediaDirectoryURL: mediaDirectory
        )
        let defaults = temporaryDefaults(named: "pending-delete-media-marker")
        defaults.set(storageKey, forKey: "gymapp.pending-account-deletion-storage-key")
        let auth = AuthService(keychain: InMemoryKeychainStore(), defaults: defaults)
        let failingFileManager = RemovalFailingFileManager()

        _ = try AppState(
            auth: auth,
            defaults: defaults,
            workoutDirectoryURL: workoutDirectory,
            exerciseMediaDirectoryURL: mediaDirectory,
            exerciseMediaFileManager: failingFileManager
        )
        XCTAssertEqual(
            defaults.string(forKey: "gymapp.pending-account-deletion-storage-key"),
            storageKey
        )
        XCTAssertNotNil(
            ExerciseMediaStore.customImage(
                ownerKey: storageKey,
                exerciseID: exerciseID,
                mediaDirectoryURL: mediaDirectory
            )
        )

        failingFileManager.failRemoval = false
        _ = try AppState(
            auth: auth,
            defaults: defaults,
            workoutDirectoryURL: workoutDirectory,
            exerciseMediaDirectoryURL: mediaDirectory,
            exerciseMediaFileManager: failingFileManager
        )
        XCTAssertNil(defaults.string(forKey: "gymapp.pending-account-deletion-storage-key"))
        XCTAssertNil(
            ExerciseMediaStore.customImage(
                ownerKey: storageKey,
                exerciseID: exerciseID,
                mediaDirectoryURL: mediaDirectory
            )
        )
    }

    private func makeStatusAppState(named name: String) throws -> AppState {
        let defaults = temporaryDefaults(named: name)
        return try AppState(
            auth: AuthService(keychain: InMemoryKeychainStore(), defaults: defaults),
            defaults: defaults,
            workoutDirectoryURL: try temporaryDirectory(named: name)
        )
    }

    func testStatusMessagesRouteToTheToastHost() throws {
        let appState = try makeStatusAppState(named: "status-toast-route")

        appState.show(message: "Saved.", isError: false)
        XCTAssertEqual(appState.toasts.current?.message, "Saved.")
        XCTAssertEqual(appState.toasts.current?.kind, .info)

        appState.show(message: "Failed.", isError: true)
        XCTAssertEqual(appState.toasts.current?.message, "Failed.")
        XCTAssertEqual(appState.toasts.current?.kind, .error)

        appState.clearStatus()
        XCTAssertNil(appState.toasts.current)
    }

    func testSmartPlanRotatesOneTrunkSlotInEveryWorkout() {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let exercises = [
            Exercise(name: "Bench Press"),
            Exercise(name: "Shoulder Press"),
            Exercise(name: "Barbell Row"),
            Exercise(name: "Pull Up"),
            Exercise(name: "Squat"),
            Exercise(name: "Romanian Deadlift"),
            Exercise(name: "Leg Press"),
            Exercise(name: "Plank"),
            Exercise(name: "Hyperextension"),
            Exercise(name: "Dumbbell Bench Press"),
            Exercise(name: "Lat Pulldown"),
            Exercise(name: "Biceps Curl")
        ]
        let trunkKeys: Set<String> = ["plank", "hyperextension", "side_hyperextension"]
        func selectedTrunkKeys(_ plan: SmartWorkoutPlan) -> Set<String> {
            Set(plan.exercises.compactMap(\.exercise.catalogKey)).intersection(trunkKeys)
        }

        let fullBodyA = RecommendationEngine.buildWorkoutPlan(
            exercises: exercises,
            history: [],
            trainingProfile: TrainingProfile(
                split: .fullBody,
                workoutsPerWeek: 3,
                goal: .balanced,
                calorieMode: .maintenance
            ),
            now: now,
            calendar: utcCalendar()
        )
        XCTAssertEqual(fullBodyA.variant, .a)
        XCTAssertEqual(selectedTrunkKeys(fullBodyA), ["plank"])

        let bench = try! XCTUnwrap(exercises.first { $0.catalogKey == "bench_press" })
        let oneCompletedSession = coachSession(
            exerciseID: bench.id,
            exerciseName: bench.name,
            exerciseCatalogKey: bench.catalogKey,
            date: now.addingTimeInterval(-86_400),
            weights: [50, 50, 50],
            reps: [8, 8, 8]
        )
        let fullBodyB = RecommendationEngine.buildWorkoutPlan(
            exercises: exercises,
            history: oneCompletedSession,
            trainingProfile: TrainingProfile(
                split: .fullBody,
                workoutsPerWeek: 3,
                goal: .balanced,
                calorieMode: .maintenance
            ),
            now: now,
            calendar: utcCalendar()
        )
        XCTAssertEqual(fullBodyB.variant, .b)
        XCTAssertEqual(selectedTrunkKeys(fullBodyB), ["plank"])
        XCTAssertEqual(fullBodyB.exercises.last?.exercise.catalogKey, "plank")

        let upperWithoutRecentTrunk = RecommendationEngine.buildWorkoutPlan(
            exercises: exercises,
            history: [],
            trainingProfile: TrainingProfile(
                split: .upperLower,
                workoutsPerWeek: 4,
                goal: .balanced,
                calorieMode: .maintenance
            ),
            now: now,
            calendar: utcCalendar()
        )
        XCTAssertTrue((4 ... 8).contains(upperWithoutRecentTrunk.exercises.count))
        XCTAssertEqual(selectedTrunkKeys(upperWithoutRecentTrunk).count, 1)

        let plank = try! XCTUnwrap(exercises.first { $0.catalogKey == "plank" })
        let recentTrunkHistory = coachSession(
            exerciseID: plank.id,
            exerciseName: plank.name,
            exerciseCatalogKey: plank.catalogKey,
            date: now.addingTimeInterval(-86_400),
            weights: [0, 0, 0],
            reps: [10, 10, 10]
        )
        let upperWithRecentTrunk = RecommendationEngine.buildWorkoutPlan(
            exercises: exercises,
            history: recentTrunkHistory,
            trainingProfile: TrainingProfile(
                split: .upperLower,
                workoutsPerWeek: 4,
                goal: .balanced,
                calorieMode: .maintenance
            ),
            now: now,
            calendar: utcCalendar()
        )
        XCTAssertTrue((4 ... 8).contains(upperWithRecentTrunk.exercises.count))
        XCTAssertEqual(selectedTrunkKeys(upperWithRecentTrunk), ["hyperextension"])

        let hyperextension = try! XCTUnwrap(exercises.first { $0.catalogKey == "hyperextension" })
        let recentHyperHistory = coachSession(
            exerciseID: hyperextension.id,
            exerciseName: hyperextension.name,
            exerciseCatalogKey: hyperextension.catalogKey,
            date: now.addingTimeInterval(-86_400),
            weights: [20, 20, 20],
            reps: [10, 10, 10]
        )
        let upperWithRecentHyper = RecommendationEngine.buildWorkoutPlan(
            exercises: exercises,
            history: recentHyperHistory,
            trainingProfile: TrainingProfile(
                split: .upperLower,
                workoutsPerWeek: 4,
                goal: .balanced,
                calorieMode: .maintenance
            ),
            now: now,
            calendar: utcCalendar()
        )
        XCTAssertTrue((4 ... 8).contains(upperWithRecentHyper.exercises.count))
        XCTAssertEqual(selectedTrunkKeys(upperWithRecentHyper), ["plank"])
    }

    func testTwoDayProfileForcesFullBodyAndBalancedPlansPreferCompounds() {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let exercises = [
            Exercise(name: "Machine Chest Fly"),
            Exercise(name: "Bench Press"),
            Exercise(name: "Face Pull"),
            Exercise(name: "Barbell Row"),
            Exercise(name: "Leg Extension"),
            Exercise(name: "Squat"),
            Exercise(name: "Plank")
        ]
        let lowerHistory = coachSession(
            exerciseID: UUID(),
            exerciseName: "Squat",
            date: now.addingTimeInterval(-86_400),
            weights: [80, 80, 80],
            reps: [8, 8, 8]
        )
        let twoDay = RecommendationEngine.buildWorkoutPlan(
            exercises: exercises,
            history: lowerHistory,
            trainingProfile: TrainingProfile(
                split: .upperLower,
                workoutsPerWeek: 2,
                goal: .balanced,
                calorieMode: .maintenance
            ),
            now: now,
            calendar: utcCalendar()
        )
        XCTAssertEqual(twoDay.focus, .fullBody)
        let selectedKeys = Set(twoDay.exercises.compactMap { $0.exercise.catalogKey })
        XCTAssertTrue(selectedKeys.contains("bench_press"))
        XCTAssertTrue(selectedKeys.contains("barbell_row"))
        XCTAssertTrue(selectedKeys.contains("squat"))
    }

    func testUpperPlanAlwaysContainsAPressAndAPullPattern() {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let exercises = [
            Exercise(name: "Machine Chest Fly"),
            Exercise(name: "Lateral Raise"),
            Exercise(name: "Bench Press"),
            Exercise(name: "Face Pull"),
            Exercise(name: "Biceps Curl"),
            Exercise(name: "Barbell Row")
        ]
        let plan = RecommendationEngine.buildWorkoutPlan(
            exercises: exercises,
            history: coachSession(
                exerciseID: UUID(),
                exerciseName: "Squat",
                date: now.addingTimeInterval(-86_400),
                weights: [80, 80, 80],
                reps: [8, 8, 8]
            ),
            trainingProfile: TrainingProfile(
                split: .upperLower,
                workoutsPerWeek: 4,
                goal: .balanced,
                calorieMode: .maintenance
            ),
            now: now,
            calendar: utcCalendar()
        )
        let selectedKeys = Set(plan.exercises.compactMap { $0.exercise.catalogKey })
        XCTAssertEqual(plan.focus, .upper)
        XCTAssertTrue(selectedKeys.contains("bench_press"))
        XCTAssertTrue(selectedKeys.contains("barbell_row"))
    }

    func testCoachDeloadRequiresTwoComparableRegressions() {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let exercise = Exercise(name: "Bench Press")
        let profile = TrainingProfile(goal: .balanced, calorieMode: .maintenance)
        let history = [
            coachSession(
                exerciseID: exercise.id,
                exerciseName: exercise.name,
                date: now.addingTimeInterval(-86_400),
                weights: [100, 100, 100],
                reps: [6, 6, 6]
            ),
            coachSession(
                exerciseID: exercise.id,
                exerciseName: exercise.name,
                date: now.addingTimeInterval(-3 * 86_400),
                weights: [100, 100, 100],
                reps: [8, 8, 8]
            ),
            coachSession(
                exerciseID: exercise.id,
                exerciseName: exercise.name,
                date: now.addingTimeInterval(-5 * 86_400),
                weights: [100, 100, 100],
                reps: [10, 10, 10]
            )
        ].flatMap { $0 }

        let recommendation = RecommendationEngine.buildForExercise(
            exerciseID: exercise.id,
            history: history,
            trainingProfile: profile,
            now: now,
            calendar: utcCalendar()
        )

        XCTAssertEqual(recommendation.kind, .deload)
        XCTAssertEqual(recommendation.sets.compactMap(\.weight), [90, 90, 90])
    }

    func testSingleRegressionDoesNotTriggerDeload() {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let exercise = Exercise(name: "Bench Press")
        let history = [
            coachSession(
                exerciseID: exercise.id,
                exerciseName: exercise.name,
                date: now.addingTimeInterval(-86_400),
                weights: [100, 100, 100],
                reps: [8, 8, 8]
            ),
            coachSession(
                exerciseID: exercise.id,
                exerciseName: exercise.name,
                date: now.addingTimeInterval(-3 * 86_400),
                weights: [100, 100, 100],
                reps: [10, 10, 10]
            )
        ].flatMap { $0 }

        let recommendation = RecommendationEngine.buildForExercise(
            exerciseID: exercise.id,
            history: history,
            trainingProfile: TrainingProfile(goal: .balanced, calorieMode: .maintenance),
            now: now,
            calendar: utcCalendar()
        )

        XCTAssertEqual(recommendation.kind, .holdAndBuild)
    }

    func testImprovingRepsAtSameWeightAreNotClassifiedAsPlateau() {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let exercise = Exercise(name: "Bench Press")
        let history = [5, 6, 7, 8].enumerated().flatMap { offset, reps in
            coachSession(
                exerciseID: exercise.id,
                exerciseName: exercise.name,
                date: now.addingTimeInterval(-Double(7 - offset * 2) * 86_400),
                weights: [80, 80, 80],
                reps: [reps, reps, reps]
            )
        }

        let recommendation = RecommendationEngine.buildForExercise(
            exerciseID: exercise.id,
            history: history,
            trainingProfile: TrainingProfile(goal: .balanced, calorieMode: .maintenance),
            now: now,
            calendar: utcCalendar()
        )

        XCTAssertEqual(recommendation.kind, .holdAndBuild)
        XCTAssertEqual(recommendation.sets.map(\.reps), [8, 8, 8, 8])
    }

    func testFourUnchangedSessionsUsePlateauBreakRepVariation() {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let exercise = Exercise(name: "Bench Press")
        let history = (1 ... 4).flatMap { daysAgo in
            coachSession(
                exerciseID: exercise.id,
                exerciseName: exercise.name,
                date: now.addingTimeInterval(-Double(daysAgo) * 86_400),
                weights: [80, 80, 80],
                reps: [7, 7, 7]
            )
        }

        let recommendation = RecommendationEngine.buildForExercise(
            exerciseID: exercise.id,
            history: history,
            trainingProfile: TrainingProfile(goal: .balanced, calorieMode: .maintenance),
            now: now,
            calendar: utcCalendar()
        )

        XCTAssertEqual(recommendation.kind, .plateauBreak)
        XCTAssertEqual(recommendation.sets.compactMap(\.weight), [80, 80, 80, 80])
        XCTAssertEqual(recommendation.sets.map(\.reps), [5, 5, 5, 5])
    }

    func testFullBodyVariantRotatesABCAndLegacyPlansDecodeAsA() throws {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let exercise = Exercise(name: "Bench Press")
        let profile = TrainingProfile(
            split: .fullBody,
            workoutsPerWeek: 3,
            goal: .balanced,
            calorieMode: .maintenance
        )
        let sessions = (1 ... 3).map { offset in
            coachSession(
                exerciseID: exercise.id,
                exerciseName: exercise.name,
                date: now.addingTimeInterval(-Double(offset) * 86_400),
                weights: [50, 50, 50],
                reps: [8, 8, 8]
            )
        }

        func variant(sessionCount: Int) -> SmartWorkoutVariant {
            RecommendationEngine.buildWorkoutPlan(
                exercises: [exercise],
                history: Array(sessions.prefix(sessionCount)).flatMap { $0 },
                trainingProfile: profile,
                now: now,
                calendar: utcCalendar()
            ).variant
        }

        XCTAssertEqual(variant(sessionCount: 0), .a)
        XCTAssertEqual(variant(sessionCount: 1), .b)
        XCTAssertEqual(variant(sessionCount: 2), .c)
        XCTAssertEqual(variant(sessionCount: 3), .a)

        let rotationExercises = [
            Exercise(name: "Bench Press"),
            Exercise(name: "Shoulder Press"),
            Exercise(name: "Barbell Row"),
            Exercise(name: "Pull Up"),
            Exercise(name: "Squat"),
            Exercise(name: "Romanian Deadlift"),
            Exercise(name: "Leg Press"),
            Exercise(name: "Leg Extension"),
            Exercise(name: "Calf Raise"),
            Exercise(name: "Plank")
        ]
        let rotationHistory = (1 ... 2).map { daysAgo in
            coachSession(
                exerciseID: UUID(),
                exerciseName: "Unmapped rotation marker",
                date: now.addingTimeInterval(-Double(daysAgo) * 86_400),
                weights: [1],
                reps: [1]
            )
        }
        let rotationProfile = TrainingProfile(
            split: .fullBody,
            workoutsPerWeek: 6,
            goal: .balanced,
            calorieMode: .maintenance
        )
        func composition(sessionCount: Int) -> Set<String> {
            Set(RecommendationEngine.buildWorkoutPlan(
                exercises: rotationExercises,
                history: Array(rotationHistory.prefix(sessionCount)).flatMap { $0 },
                trainingProfile: rotationProfile,
                now: now,
                calendar: utcCalendar()
            ).exercises.map { $0.exercise.catalogKey ?? $0.exercise.name })
        }
        let compositionA = composition(sessionCount: 0)
        let compositionB = composition(sessionCount: 1)
        let compositionC = composition(sessionCount: 2)
        XCTAssertGreaterThanOrEqual(
            Set([compositionA, compositionB, compositionC]).count,
            2,
            "Weekly muscle deficits may converge two variants, but rotation must still change composition. A=\(compositionA), B=\(compositionB), C=\(compositionC)"
        )

        let legacy = Data(#"{"focus":"fullBody","exercises":[]}"#.utf8)
        XCTAssertEqual(try JSONDecoder().decode(SmartWorkoutPlan.self, from: legacy).variant, .a)
    }

    func testCatalogAliasesShareHistoryAndDriveFocusClassification() throws {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let canonicalExercise = Exercise(name: "Bench Press")
        let aliasHistory = coachSession(
            exerciseID: UUID(),
            exerciseName: "Жим штанги лежачи",
            date: now.addingTimeInterval(-86_400),
            weights: [60, 60, 60],
            reps: [8, 8, 8]
        )
        let fullBodyPlan = RecommendationEngine.buildWorkoutPlan(
            exercises: [canonicalExercise],
            history: aliasHistory,
            trainingProfile: TrainingProfile(
                split: .fullBody,
                workoutsPerWeek: 3,
                goal: .balanced,
                calorieMode: .maintenance
            ),
            now: now,
            calendar: utcCalendar()
        )

        XCTAssertNotEqual(try XCTUnwrap(fullBodyPlan.exercises.first).recommendation.kind, .newExercise)

        let pplPlan = RecommendationEngine.buildWorkoutPlan(
            exercises: [Exercise(name: "Pull Up")],
            history: aliasHistory,
            trainingProfile: TrainingProfile(
                split: .pushPullLegs,
                workoutsPerWeek: 6,
                goal: .balanced,
                calorieMode: .maintenance
            ),
            now: now,
            calendar: utcCalendar()
        )
        XCTAssertEqual(pplPlan.focus, .pull)
    }

    func testCoachIgnoresNonFiniteHistoryAndProducesDeterministicSetIDs() {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let exercise = Exercise(name: "Bench Press")
        let invalidHistory = coachSession(
            exerciseID: exercise.id,
            exerciseName: exercise.name,
            date: now.addingTimeInterval(-86_400),
            weights: [.nan],
            reps: [10]
        )

        let first = RecommendationEngine.buildForExercise(
            exerciseID: exercise.id,
            history: invalidHistory,
            now: now,
            calendar: utcCalendar()
        )
        let second = RecommendationEngine.buildForExercise(
            exerciseID: exercise.id,
            history: invalidHistory,
            now: now,
            calendar: utcCalendar()
        )

        XCTAssertEqual(first.kind, .newExercise)
        XCTAssertEqual(first.sets.map(\.id), second.sets.map(\.id))
    }

    func testCoachCapsOversizedSessionAndProgressiveWeight() throws {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let exercise = Exercise(name: "Bench Press")
        let workoutID = UUID()
        let olderWorkoutID = UUID()
        var history = (0 ..< 100).map { index in
            ExerciseHistoryEntry(
                setID: UUID(),
                workoutID: workoutID,
                sessionDate: now.addingTimeInterval(-86_400),
                exerciseID: exercise.id,
                exerciseName: exercise.name,
                weight: 1_000_000,
                reps: 8,
                setOrderIndex: index
            )
        }
        history += (0 ..< 100).map { index in
            ExerciseHistoryEntry(
                setID: UUID(),
                workoutID: olderWorkoutID,
                sessionDate: now.addingTimeInterval(-3 * 86_400),
                exerciseID: exercise.id,
                exerciseName: exercise.name,
                weight: 1_000_000,
                reps: 8,
                setOrderIndex: index
            )
        }
        history.append(ExerciseHistoryEntry(
            setID: try XCTUnwrap(UUID(uuidString: "ffffffff-ffff-4fff-bfff-ffffffffffff")),
            workoutID: workoutID,
            sessionDate: now.addingTimeInterval(-86_400),
            exerciseID: exercise.id,
            exerciseName: exercise.name,
            weight: 1_000_000,
            reps: 1,
            setOrderIndex: 99
        ))

        let recommendation = RecommendationEngine.buildForExercise(
            exerciseID: exercise.id,
            history: history,
            trainingProfile: TrainingProfile(goal: .balanced, calorieMode: .maintenance),
            now: now,
            calendar: utcCalendar()
        )

        XCTAssertEqual(recommendation.kind, .progressiveOverload)
        XCTAssertEqual(recommendation.sets.count, 4)
        XCTAssertEqual(recommendation.sets.compactMap(\.weight), Array(repeating: 1_000_000, count: 4))
        XCTAssertEqual(recommendation.sets.map(\.reps), Array(repeating: 5, count: 4))
    }

    func testEveryProfileKeepsPrescriptionsWithinThreeToFourSetsAndTenReps() {
        for goal in TrainingGoal.allCases {
            for calorieMode in CalorieMode.allCases {
                for workoutsPerWeek in 2 ... 6 {
                    let profile = TrainingProfile(
                        split: workoutsPerWeek <= 3 ? .fullBody : workoutsPerWeek == 4 ? .upperLower : .pushPullLegs,
                        workoutsPerWeek: workoutsPerWeek,
                        goal: goal,
                        calorieMode: calorieMode
                    )
                    for exercise in [Exercise(name: "Bench Press"), Exercise(name: "Biceps Curl")] {
                        let recommendation = RecommendationEngine.buildForExercise(
                            exerciseID: exercise.id,
                            history: [],
                            exerciseCatalogKey: exercise.catalogKey,
                            exerciseName: exercise.name,
                            trainingProfile: profile
                        )
                        XCTAssertTrue((3 ... 4).contains(recommendation.sets.count))
                        XCTAssertTrue(recommendation.sets.allSatisfy { (4 ... 10).contains($0.reps) })
                    }
                }
            }
        }
    }

    func testRoleAwareStrengthTargetsAndRestDurationsStayBounded() {
        let profile = TrainingProfile(
            split: .upperLower,
            workoutsPerWeek: 4,
            goal: .strength,
            calorieMode: .maintenance
        )
        let fixtures: [(String, Int, Int)] = [
            ("bench_press", 5, 180),
            ("incline_dumbbell_press", 6, 120),
            ("biceps_curl", 8, 75),
            ("plank", 8, 60)
        ]

        for (catalogKey, expectedReps, expectedRest) in fixtures {
            let definition = try! XCTUnwrap(
                BuiltInExerciseCatalog.definition(forKey: catalogKey)
            )
            let exercise = Exercise(name: definition.englishName, catalogKey: catalogKey)
            let recommendation = RecommendationEngine.buildForExercise(
                exerciseID: exercise.id,
                history: [],
                exerciseCatalogKey: catalogKey,
                exerciseName: exercise.name,
                trainingProfile: profile
            )
            XCTAssertEqual(recommendation.sets.map(\.reps), [Int](
                repeating: expectedReps,
                count: recommendation.sets.count
            ))
            XCTAssertTrue(recommendation.sets.allSatisfy { (4 ... 10).contains($0.reps) })
            XCTAssertEqual(
                RecommendationEngine.restDurationSeconds(
                    exerciseCatalogKey: catalogKey,
                    exerciseName: exercise.name
                ),
                expectedRest
            )
        }
    }

    func testSessionSetBudgetRespondsToCaloriesGoalAndFrequency() {
        let deficit = RecommendationEngine.targetSessionSetBudget(
            profile: TrainingProfile(
                split: .upperLower,
                workoutsPerWeek: 4,
                goal: .balanced,
                calorieMode: .deficit
            )
        )
        let maintenance = RecommendationEngine.targetSessionSetBudget(
            profile: TrainingProfile(
                split: .upperLower,
                workoutsPerWeek: 4,
                goal: .balanced,
                calorieMode: .maintenance
            )
        )
        let surplus = RecommendationEngine.targetSessionSetBudget(
            profile: TrainingProfile(
                split: .upperLower,
                workoutsPerWeek: 4,
                goal: .balanced,
                calorieMode: .surplus
            )
        )
        let hypertrophy = RecommendationEngine.targetSessionSetBudget(
            profile: TrainingProfile(
                split: .upperLower,
                workoutsPerWeek: 4,
                goal: .muscleGain,
                calorieMode: .maintenance
            )
        )
        let lowFrequency = RecommendationEngine.targetSessionSetBudget(
            profile: TrainingProfile(workoutsPerWeek: 2, calorieMode: .maintenance)
        )
        let highFrequency = RecommendationEngine.targetSessionSetBudget(
            profile: TrainingProfile(workoutsPerWeek: 6, calorieMode: .maintenance)
        )

        XCTAssertLessThan(deficit, maintenance)
        XCTAssertLessThan(maintenance, surplus)
        XCTAssertGreaterThan(hypertrophy, maintenance)
        XCTAssertGreaterThan(lowFrequency, highFrequency)
    }

    func testDefaultAestheticDeficitPlanMatchesCrossPlatformTwelveSetContract() {
        let exercises = BuiltInExerciseCatalog.definitions.map {
            Exercise(name: $0.englishName, catalogKey: $0.key)
        }
        let plan = RecommendationEngine.buildWorkoutPlan(
            exercises: exercises,
            history: [],
            trainingProfile: TrainingProfile(
                split: .upperLower,
                workoutsPerWeek: 4,
                goal: .aestheticFatLoss,
                calorieMode: .deficit
            ),
            effort: .standard
        )

        XCTAssertEqual(plan.focus, .upper)
        XCTAssertEqual(plan.exercises.count, 4)
        XCTAssertEqual(
            plan.exercises.reduce(0) { $0 + $1.recommendation.sets.count },
            12
        )
    }

    func testBuiltInCatalogFillsEveryProfileBudgetWithExactlyOneTrunkExercise() {
        let exercises = BuiltInExerciseCatalog.definitions.map {
            Exercise(name: $0.englishName, catalogKey: $0.key)
        }
        let trunkKeys: Set<String> = [
            "hyperextension",
            "side_hyperextension",
            "plank",
            "weighted_crunch",
            "hanging_leg_raise",
            "plate_twist",
            "weighted_side_bend"
        ]

        for goal in TrainingGoal.allCases {
            for calorieMode in CalorieMode.allCases {
                for workoutsPerWeek in 2 ... 6 {
                    for split in TrainingSplit.allCases {
                        for effort in SmartWorkoutEffort.allCases {
                            let context = "\(goal)/\(calorieMode)/\(workoutsPerWeek)/\(split)/\(effort)"
                            let plan = RecommendationEngine.buildWorkoutPlan(
                                exercises: exercises,
                                history: [],
                                trainingProfile: TrainingProfile(
                                    split: split,
                                    workoutsPerWeek: workoutsPerWeek,
                                    goal: goal,
                                    calorieMode: calorieMode
                                ),
                                effort: effort
                            )
                            let appliedEffort: SmartWorkoutEffort = effort == .recovery
                                ? .recovery
                                : .standard
                            let budget = RecommendationEngine.targetSessionSetBudget(
                                profile: TrainingProfile(
                                    split: split,
                                    workoutsPerWeek: workoutsPerWeek,
                                    goal: goal,
                                    calorieMode: calorieMode
                                ),
                                effort: appliedEffort
                            )
                            let plannedSets = plan.exercises.reduce(0) {
                                $0 + $1.recommendation.sets.count
                            }

                            XCTAssertTrue((4 ... 8).contains(plan.exercises.count), context)
                            XCTAssertLessThanOrEqual(plannedSets, 24, context)
                            XCTAssertLessThanOrEqual(plannedSets, budget + 4, context)
                            XCTAssertEqual(plan.requestedEffort, effort, context)
                            XCTAssertEqual(
                                plan.appliedEffort,
                                effort == .recovery ? .recovery : .standard,
                                context
                            )
                            let expectedTrunkCount = plan.focus == .upper && plan.exercises.count == 4
                                ? 0
                                : 1
                            XCTAssertEqual(
                                plan.exercises.filter { exercise in
                                    exercise.exercise.catalogKey.map(trunkKeys.contains) ?? false
                                }.count,
                                expectedTrunkCount,
                                "\(context) trunk"
                            )
                            if expectedTrunkCount == 1 {
                                XCTAssertTrue(
                                    plan.exercises.last?.exercise.catalogKey.map(trunkKeys.contains) ?? false,
                                    "\(context) trunk last"
                                )
                            }
                            XCTAssertEqual(
                                Set(plan.exercises.map { $0.exercise.id }).count,
                                plan.exercises.count,
                                "\(context) unique"
                            )
                            XCTAssertTrue(
                                plan.exercises.allSatisfy {
                                    effort == .recovery
                                        ? $0.recommendation.sets.count == 3
                                        : (3 ... 4).contains($0.recommendation.sets.count)
                                },
                                "\(context) sets"
                            )
                            XCTAssertTrue(
                                plan.exercises.allSatisfy { exercise in
                                    exercise.recommendation.sets.allSatisfy { (4 ... 10).contains($0.reps) }
                                },
                                "\(context) reps"
                            )
                        }
                    }
                }
            }
        }
    }

    func testSmartPlanNeverTreatsWarmUpAsAWorkingExercise() {
        let exercises = [
            Exercise(name: "Warm Up"),
            Exercise(name: "Bench Press"),
            Exercise(name: "Barbell Row"),
            Exercise(name: "Squat"),
            Exercise(name: "Shoulder Press"),
            Exercise(name: "Pull Up"),
            Exercise(name: "Romanian Deadlift")
        ]
        let plan = RecommendationEngine.buildWorkoutPlan(
            exercises: exercises,
            history: [],
            trainingProfile: TrainingProfile(
                split: .fullBody,
                workoutsPerWeek: 3,
                goal: .balanced,
                calorieMode: .maintenance
            )
        )

        XCTAssertFalse(plan.exercises.contains { $0.exercise.catalogKey == "warm_up" })
    }

    func testPostWorkoutXPFormulaParity() {
        let summary = WorkoutSessionSummary(
            workoutID: UUID(),
            date: Date(),
            note: nil,
            exerciseCount: 2,
            setCount: 5,
            totalVolume: 1_200
        )
        XCTAssertEqual(GamificationEngine.xpForSession(summary), 177)
    }

    func testProgressionIgnoresEmptySessionsAndCapsSessionXP() {
        let empty = WorkoutSessionSummary(
            workoutID: UUID(),
            date: Date(),
            note: nil,
            exerciseCount: 1,
            setCount: 0,
            totalVolume: 10_000
        )
        let oversized = WorkoutSessionSummary(
            workoutID: UUID(),
            date: Date(),
            note: nil,
            exerciseCount: Int.max,
            setCount: Int.max,
            totalVolume: .greatestFiniteMagnitude
        )

        XCTAssertEqual(GamificationEngine.xpForSession(empty), 0)
        XCTAssertEqual(GamificationEngine.xpForSession(oversized), 5_000)
    }

    func testWorkoutStoreAllowsMoreThanFiveSessionsOnOneDay() throws {
        let calendar = utcCalendar()
        let day = try utcDate(year: 2026, month: 7, day: 13, calendar: calendar)
        let store = try WorkoutStore(
            accountStorageKey: "six-sessions-one-day",
            directoryURL: try temporaryDirectory(named: "six-sessions-one-day")
        )
        let exercise = try store.addExercise(name: "Bench Press")

        for offset in 0..<6 {
            _ = try store.createWorkout(
                date: day.addingTimeInterval(Double(offset * 60)),
                exercises: [
                    WorkoutExerciseDraft(
                        exerciseID: exercise.id,
                        sets: [WorkoutSetDraft(weight: 10, reps: 10)]
                    )
                ]
            )
        }

        let sessions = store.workoutSummaries
        let snapshot = GamificationEngine.buildSnapshot(
            sessions: sessions,
            now: day,
            calendar: calendar
        )
        XCTAssertEqual(sessions.count, 6)
        XCTAssertEqual(snapshot.summary.workoutCount, 6)
        XCTAssertEqual(snapshot.summary.workoutDayCount, 1)
        XCTAssertEqual(
            snapshot.progression.totalXP,
            sessions.reduce(0) { $0 + GamificationEngine.xpForSession($1) }
        )
    }

    func testCanonicalProgressionMatchesCrossPlatformGoldenFixture() throws {
        let calendar = utcCalendar()

        for row in try progressionGoldenRows() {
            let sessions = row.sessions.enumerated().map { index, input in
                WorkoutSessionSummary(
                    workoutID: UUID(),
                    date: Date(timeIntervalSince1970: 1_700_000_000 + Double(index * 86_400)),
                    note: nil,
                    exerciseCount: input.exerciseCount,
                    setCount: input.setCount,
                    totalVolume: input.volume
                )
            }
            let snapshot = GamificationEngine.buildSnapshot(
                sessions: sessions,
                now: Date(timeIntervalSince1970: 1_800_000_000),
                calendar: calendar
            )

            XCTAssertEqual(sessions.reduce(0) { $0 + GamificationEngine.xpForSession($1) }, row.totalXP, row.id)
            XCTAssertEqual(snapshot.progression.totalXP, row.totalXP, row.id)
            XCTAssertEqual(snapshot.progression.baseXP, row.totalXP, row.id)
            XCTAssertEqual(snapshot.progression.bonusXP, 0, row.id)
            XCTAssertEqual(snapshot.progression.level, row.level, row.id)
            XCTAssertEqual(GamificationEngine.xpForLevelStart(row.level), row.levelStartXP, row.id)
            XCTAssertEqual(GamificationEngine.xpForLevelStart(row.level + 1), row.nextLevelXP, row.id)
        }
    }

    func testProgressionHandlesMaximumXPWithoutLinearLevelScanning() {
        XCTAssertEqual(GamificationEngine.level(for: Int.max), 1_512_304)
        XCTAssertEqual(
            GamificationEngine.xpForLevelStart(1_512_304),
            9_223_363_383_716_056_445
        )
        XCTAssertEqual(GamificationEngine.xpForLevelStart(1_512_305), Int.max)
    }

    func testDisplayedRankTitlesComeFromTheSharedRankCatalogNotTheCoarseTiers() throws {
        // Level 3 sits inside GamificationEngine.title(for:)'s coarse "Rookie" tier (levels 1-4),
        // but the cross-client rank contract names level 3 "Starter" / «Начинающий» / «Стартовий».
        // Every UI that shows a rank name must read RankCatalog, not GamificationEngine.title(for:).
        XCTAssertEqual(GamificationEngine.title(for: 3).name, "Rookie")
        XCTAssertEqual(RankCatalog.title(forLevel: 3, languageCode: "en"), "Starter")
        XCTAssertEqual(RankCatalog.title(forLevel: 3, languageCode: "ru"), "Начинающий")
        XCTAssertEqual(RankCatalog.title(forLevel: 3, languageCode: "uk"), "Стартовий")

        // Level 1 (below the first named-rank threshold) still resolves to the lowest catalog rank.
        XCTAssertEqual(RankCatalog.title(forLevel: 1, languageCode: "en"), "Rookie")
        XCTAssertEqual(RankCatalog.next(afterLevel: 1)?.title("en"), "Starter")
        XCTAssertNil(RankCatalog.next(afterLevel: 80))

        let summarySource = try iosSource("GymApp/UI/Screens/PostWorkoutSummaryView.swift")
        let missionsSource = try iosSource("GymApp/UI/Screens/MissionsView.swift")
        let dashboardSource = try iosSource("GymApp/UI/Components/WorkoutDashboardComponents.swift")

        for source in [summarySource, missionsSource, dashboardSource] {
            XCTAssertFalse(source.contains("progression.title.name"))
            XCTAssertFalse(source.contains("progression.nextTitle"))
            XCTAssertFalse(source.contains("snapshot.progression.title.name"))
        }
        XCTAssertTrue(missionsSource.contains("RankCatalog.title(forLevel:"))
        XCTAssertTrue(dashboardSource.contains("RankCatalog.title(forLevel:"))
        XCTAssertTrue(dashboardSource.contains("RankCatalog.next(afterLevel:"))
    }

    func testWorkoutStorageAndFilesAreExcludedFromBackup() throws {
        let directory = try temporaryDirectory(named: "backup-exclusion")
        let store = try WorkoutStore(accountStorageKey: "private-account", directoryURL: directory)
        _ = try store.addExercise(name: "Private Exercise")

        XCTAssertEqual(
            try directory.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup,
            true
        )
        XCTAssertEqual(
            try store.storageURL.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup,
            true
        )
    }

    func testDestroyAccountDataRemovesOnlyMatchingRecoveryCopies() throws {
        let directory = try temporaryDirectory(named: "recovery-deletion")
        let store = try WorkoutStore(accountStorageKey: "delete-recovery", directoryURL: directory)
        _ = try store.addExercise(name: "Private Exercise")
        let stem = store.storageURL.deletingPathExtension().lastPathComponent
        let matchingRecovery = directory.appendingPathComponent(
            "\(stem).recovery-\(UUID().uuidString.lowercased()).json"
        )
        try Data("private recovery".utf8).write(to: matchingRecovery)

        let otherStore = try WorkoutStore(accountStorageKey: "keep-recovery", directoryURL: directory)
        let otherStem = otherStore.storageURL.deletingPathExtension().lastPathComponent
        let otherRecovery = directory.appendingPathComponent(
            "\(otherStem).recovery-\(UUID().uuidString.lowercased()).json"
        )
        try Data("other account".utf8).write(to: otherRecovery)

        try store.destroyAccountData()

        XCTAssertFalse(FileManager.default.fileExists(atPath: matchingRecovery.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: otherRecovery.path))
    }

    func testBackupImportRejectsOversizedUnicodeBeforeMutation() throws {
        let store = try WorkoutStore(
            accountStorageKey: "unicode-limit",
            directoryURL: try temporaryDirectory(named: "unicode-limit")
        )
        let maliciousName = "a" + String(repeating: "\u{0301}", count: 321)
        XCTAssertEqual(maliciousName.count, 1)
        XCTAssertGreaterThan(maliciousName.utf8.count, BackupImportLimits.standard.maximumExerciseNameBytes)
        let object: [String: Any] = [
            "schemaVersion": GymBackup.currentSchemaVersion,
            "exportedAt": 1_750_000_000_000 as Int64,
            "app": "GymApp",
            "diagnostics": false,
            "exercises": [["name": maliciousName]],
            "sessions": []
        ]
        let data = try JSONSerialization.data(withJSONObject: object)

        XCTAssertThrowsError(try store.importBackup(data: data))
        XCTAssertEqual(store.snapshot, WorkoutDataSnapshot())
    }

    func testBackupImportRejectsDeepJSONAndOversizedFileBeforeMutation() throws {
        let store = try WorkoutStore(
            accountStorageKey: "json-limits",
            directoryURL: try temporaryDirectory(named: "json-limits")
        )
        let nested = String(repeating: "[", count: 33) + "0" + String(repeating: "]", count: 33)
        let deepJSON = """
        {"schemaVersion":2,"exportedAt":1750000000000,"diagnostics":false,"exercises":[],"sessions":[],"unknown":\(nested)}
        """
        XCTAssertThrowsError(try store.importBackup(json: deepJSON))

        let escapedString = String(
            repeating: "\\u0061",
            count: BackupImportLimits.standard.maximumJSONStringBytes / 6 + 1
        )
        let escapedJSON = """
        {"schemaVersion":2,"exportedAt":1750000000000,"diagnostics":false,"exercises":[],"sessions":[],"unknown":"\(escapedString)"}
        """
        XCTAssertThrowsError(try store.importBackup(json: escapedJSON))

        let oversized = Data(
            repeating: 0x20,
            count: BackupImportLimits.standard.maximumFileBytes + 1
        )
        XCTAssertThrowsError(try store.importBackup(data: oversized))
        XCTAssertEqual(store.snapshot, WorkoutDataSnapshot())
    }

    func testBackupFileReaderEnforcesActualByteCount() throws {
        let directory = try temporaryDirectory(named: "bounded-reader")
        let file = directory.appendingPathComponent("backup.json")
        try Data(repeating: 0x41, count: 1_025).write(to: file)

        XCTAssertThrowsError(try BackupFileReader.read(from: file, maximumBytes: 1_024))
        XCTAssertEqual(
            try BackupFileReader.read(from: file, maximumBytes: 1_025).count,
            1_025
        )
    }

    func testLegacyBackupImportLimitsDecodeWithNewSecurityDefaults() throws {
        let legacy = Data("""
        {"maximumFileBytes":1024,"maximumExercises":10,"maximumSessions":20,"maximumExercisesPerSession":5,"maximumSetsPerExercise":6,"maximumTotalSets":30,"maximumExerciseNameLength":80,"maximumNoteLength":500}
        """.utf8)
        let decoded = try JSONDecoder().decode(BackupImportLimits.self, from: legacy)

        XCTAssertEqual(decoded.maximumFileBytes, 1_024)
        XCTAssertEqual(decoded.maximumExerciseNameBytes, BackupImportLimits.standard.maximumExerciseNameBytes)
        XCTAssertEqual(decoded.maximumNoteBytes, BackupImportLimits.standard.maximumNoteBytes)
        XCTAssertEqual(decoded.maximumJSONStringBytes, BackupImportLimits.standard.maximumJSONStringBytes)
        XCTAssertEqual(decoded.maximumJSONNestingDepth, BackupImportLimits.standard.maximumJSONNestingDepth)
    }

    func testExtremeBackupTimestampsAreRejectedWithoutTrapping() throws {
        let store = try WorkoutStore(
            accountStorageKey: "timestamp-limits",
            directoryURL: try temporaryDirectory(named: "timestamp-limits")
        )
        let floatingTimestamp = Data("""
        {"schemaVersion":2,"exportedAt":1e308,"diagnostics":false,"exercises":[],"sessions":[]}
        """.utf8)
        XCTAssertThrowsError(try store.importBackup(data: floatingTimestamp))

        let extremeSession = Data("""
        {"schemaVersion":2,"exportedAt":1750000000000,"diagnostics":false,"exercises":[],"sessions":[{"date":9223372036854775807,"exercises":[]}]}
        """.utf8)
        XCTAssertThrowsError(try store.importBackup(data: extremeSession))
        XCTAssertThrowsError(
            try store.makeBackup(exportedAt: Date(timeIntervalSince1970: .infinity))
        )
        XCTAssertEqual(store.snapshot, WorkoutDataSnapshot())
    }

    func testGarminPlanAcceptsSixtySetsAndRejectsSixtyOneAndInvalidNumbers() throws {
        let valid = garminPlan(setCount: 60)
        XCTAssertNoThrow(try GarminPlanValidator.validate(valid))
        XCTAssertThrowsError(try GarminPlanValidator.validate(garminPlan(setCount: 61)))

        let twoHundredByteName = String(repeating: "🙂", count: 50)
        let exactlyBoundedNames = garminPlan(setCount: 60, exerciseName: twoHundredByteName)
        let oversizedFlattenedNames = garminPlan(
            setCount: 60,
            exerciseName: twoHundredByteName + "a"
        )
        XCTAssertNoThrow(try GarminPlanValidator.validate(exactlyBoundedNames))
        XCTAssertThrowsError(try GarminPlanValidator.validate(oversizedFlattenedNames))

        let invalidNumber = GarminWorkoutPlan(
            source: valid.source,
            version: valid.version,
            title: valid.title,
            createdAt: valid.createdAt,
            startedAt: valid.startedAt,
            note: valid.note,
            exercises: [
                GarminPlanExercise(
                    name: "Squat",
                    sets: [GarminPlanSet(weight: .nan, reps: 8, orderIndex: 0)]
                )
            ]
        )
        XCTAssertThrowsError(try GarminPlanValidator.validate(invalidNumber))

        let oversizedName = "a" + String(repeating: "\u{0301}", count: 321)
        let invalidName = GarminWorkoutPlan(
            source: valid.source,
            version: valid.version,
            title: valid.title,
            createdAt: valid.createdAt,
            startedAt: valid.startedAt,
            note: valid.note,
            exercises: [
                GarminPlanExercise(
                    name: oversizedName,
                    sets: [GarminPlanSet(weight: 100, reps: 8, orderIndex: 0)]
                )
            ]
        )
        XCTAssertThrowsError(try GarminPlanValidator.validate(invalidName))

        let oversizedMetadata = GarminWorkoutPlan(
            source: valid.source,
            version: valid.version,
            title: String(repeating: "T", count: 121),
            createdAt: valid.createdAt,
            startedAt: valid.startedAt,
            note: String(repeating: "n", count: 2_001),
            exercises: valid.exercises
        )
        XCTAssertThrowsError(try GarminPlanValidator.validate(oversizedMetadata))
    }

    func testGarminRequestForcesOneRefreshAfterDirectUnauthorized() async throws {
        let userID = "00000000-0000-4000-8000-0000000000f1"
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: temporaryDefaults(named: "garmin-forced-refresh")
        )
        let account = cloudSession(userID: userID)
        try auth.installSessionForTesting(.cloud(account))
        let garmin = GarminCloudService(
            auth: auth,
            urlSession: urlSession,
            bindingStore: GarminDeviceBindingStore(keychain: InMemoryKeychainStore())
        )
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            switch request.url?.path {
            case "/functions/v1/garmin-sync":
                let bearer = request.value(forHTTPHeaderField: "Authorization")
                if bearer == "Bearer \(account.accessToken)" {
                    return try AuthURLProtocolStub.response(
                        for: request,
                        statusCode: 401,
                        json: #"{"error":"JWT expired"}"#
                    )
                }
                XCTAssertEqual(bearer, "Bearer refreshed-garmin-access")
                return try AuthURLProtocolStub.response(for: request, json: #"{"devices":[]}"#)
            case "/auth/v1/token":
                XCTAssertTrue(request.url?.query?.contains("grant_type=refresh_token") == true)
                return try AuthURLProtocolStub.response(
                    for: request,
                    json: #"{"access_token":"refreshed-garmin-access","refresh_token":"refreshed-garmin-refresh","expires_in":3600,"user":{"id":"00000000-0000-4000-8000-0000000000f1","email":"garmin@example.com","user_metadata":{"display_name":"Garmin"}}}"#
                )
            default:
                XCTFail("Unexpected Garmin forced-refresh request: \(request.url?.absoluteString ?? "nil")")
                return try AuthURLProtocolStub.response(for: request, statusCode: 404, json: "{}")
            }
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        try await garmin.refreshDevices()

        XCTAssertTrue(garmin.availableDevices.isEmpty)
        XCTAssertEqual(
            recorder.requests.map(\.url?.path),
            ["/functions/v1/garmin-sync", "/auth/v1/token", "/functions/v1/garmin-sync"]
        )
        XCTAssertEqual(auth.session?.cloud?.accessToken, "refreshed-garmin-access")
    }

    func testGarminSubmitRequiresAndUsesPersistedAccountDeviceBinding() async throws {
        let userID = "00000000-0000-4000-8000-0000000000a1"
        let requestID = try XCTUnwrap(UUID(uuidString: "10000000-0000-4000-8000-000000000001"))
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: temporaryDefaults(named: "garmin-submit")
        )
        let bindingKeychain = InMemoryKeychainStore()
        let garmin = GarminCloudService(
            auth: auth,
            urlSession: urlSession,
            bindingStore: GarminDeviceBindingStore(keychain: bindingKeychain)
        )
        try auth.installSessionForTesting(.cloud(cloudSession(userID: userID)))

        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            if request.url?.path == "/functions/v1/garmin-sync" {
                let body = try XCTUnwrap(
                    JSONSerialization.jsonObject(with: try XCTUnwrap(request.httpBody)) as? [String: Any]
                )
                XCTAssertEqual(body["action"] as? String, "createDeviceIdempotent")
                XCTAssertEqual(body["displayName"] as? String, "Gym Watch")
                XCTAssertEqual(body["capabilityVersion"] as? Int, 3)
                let createRequestID = try XCTUnwrap(body["requestId"] as? String)
                let deviceID = try XCTUnwrap(body["deviceId"] as? String)
                let rawToken = try XCTUnwrap(body["deviceNonce"] as? String)
                let capability = garminTestV3Capability(deviceID: deviceID, nonce: rawToken)
                return try AuthURLProtocolStub.response(
                    for: request,
                    json: """
                    {"status":"created","requestId":"\(createRequestID)","device":{"id":"\(deviceID)","device_token":"\(capability)","display_name":"Gym Watch","created_at":"2026-07-14T01:00:00Z","last_seen_at":null,"binding_version":2,"token_revision":1},"capabilityVersion":3}
                    """
                )
            }
            XCTAssertEqual(request.url?.path, "/rest/v1/rpc/garmin_enqueue_plan")
            return try AuthURLProtocolStub.response(
                for: request,
                json: #"{"status":"queued","planId":"20000000-0000-4000-8000-000000000001","planRevision":1,"planStatus":"pending"}"#
            )
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        do {
            try await garmin.submit(
                plan: garminPlan(setCount: 1),
                clientRequestID: requestID
            )
            XCTFail("A plan without an account-scoped Garmin binding must not be sent.")
        } catch GarminCloudError.pairingRequired {
            // Expected.
        } catch {
            XCTFail("Unexpected pre-pairing error: \(error)")
        }
        XCTAssertTrue(recorder.requests.isEmpty)

        let credential = try await garmin.createDevice(displayName: "Gym Watch")
        let createRequest = try XCTUnwrap(recorder.requests.first)
        let createBody = try XCTUnwrap(
            JSONSerialization.jsonObject(with: try XCTUnwrap(createRequest.httpBody)) as? [String: Any]
        )
        XCTAssertEqual(credential.id, createBody["deviceId"] as? String)
        XCTAssertEqual(
            credential.deviceToken,
            garminTestV3Capability(
                deviceID: try XCTUnwrap(createBody["deviceId"] as? String),
                nonce: try XCTUnwrap(createBody["deviceNonce"] as? String)
            )
        )
        XCTAssertEqual(garmin.selectedDevice?.userID, userID)
        XCTAssertEqual(garmin.selectedDevice?.deviceID, credential.id)
        XCTAssertFalse(bindingKeychain.allData.contains {
            String(decoding: $0, as: UTF8.self).contains(credential.deviceToken)
        })

        try await garmin.submit(
            plan: garminPlan(setCount: 1),
            clientRequestID: requestID
        )

        let planRequest = try XCTUnwrap(
            recorder.requests.first(where: {
                $0.url?.path == "/rest/v1/rpc/garmin_enqueue_plan"
            })
        )
        XCTAssertEqual(planRequest.value(forHTTPHeaderField: "Authorization"), "Bearer access-\(userID)")
        XCTAssertNil(planRequest.value(forHTTPHeaderField: "Prefer"))
        let row = try XCTUnwrap(
            JSONSerialization.jsonObject(with: try XCTUnwrap(planRequest.httpBody)) as? [String: Any]
        )
        XCTAssertEqual(row["p_device_id"] as? String, credential.id)
        XCTAssertEqual(row["p_client_request_id"] as? String, requestID.uuidString.lowercased())
        XCTAssertNotNil(row["p_plan"] as? [String: Any])
        XCTAssertNil(row["user_id"])
        XCTAssertNil(row["status"])
    }

    func testGarminCreateRetriesLostResponseWithExactDurableCredential() async throws {
        let userID = "00000000-0000-4000-8000-0000000000a1"
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: temporaryDefaults(named: "garmin-create-idempotent-retry")
        )
        try auth.installSessionForTesting(.cloud(cloudSession(userID: userID)))
        let keychain = InMemoryKeychainStore()
        let bindingStore = GarminDeviceBindingStore(keychain: keychain)
        let garmin = GarminCloudService(
            auth: auth,
            urlSession: urlSession,
            bindingStore: bindingStore
        )

        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            let body = try garminRequestBody(request)
            XCTAssertEqual(body["action"] as? String, "createDeviceIdempotent")
            if recorder.requests.count == 1 {
                throw URLError(.networkConnectionLost)
            }
            return try garminIdempotentCreateResponse(
                for: request,
                status: "already_created"
            )
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        let credential = try await garmin.createDevice(displayName: "Retry Watch")
        XCTAssertEqual(recorder.requests.count, 2)
        let bodies = try recorder.requests.map(garminRequestBody)
        XCTAssertEqual(
            try JSONSerialization.data(withJSONObject: bodies[0], options: [.sortedKeys]),
            try JSONSerialization.data(withJSONObject: bodies[1], options: [.sortedKeys])
        )
        let requestID = try XCTUnwrap(bodies[0]["requestId"] as? String)
        let deviceID = try XCTUnwrap(bodies[0]["deviceId"] as? String)
        let nonce = try XCTUnwrap(bodies[0]["deviceNonce"] as? String)
        XCTAssertTrue(garminTestUUIDv4(requestID))
        XCTAssertTrue(garminTestUUIDv4(deviceID))
        XCTAssertTrue(nonce.range(of: "^[a-f0-9]{64}$", options: .regularExpression) != nil)
        XCTAssertEqual(credential.id, deviceID)
        XCTAssertEqual(
            credential.deviceToken,
            garminTestV3Capability(deviceID: deviceID, nonce: nonce)
        )
        XCTAssertNil(try bindingStore.pendingCreation(for: userID))
        XCTAssertFalse(keychain.allData.contains {
            String(decoding: $0, as: UTF8.self).contains(nonce)
        })
    }

    func testGarminIdempotentCreateRejectsWrongNonceDeviceAndMalformedV3Capabilities() async throws {
        let userID = "00000000-0000-4000-8000-0000000000a1"
        let wrongDeviceID = "00000000-0000-4000-8000-0000000000d2"
        let wrongNonce = String(repeating: "c", count: 64)
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: temporaryDefaults(named: "garmin-create-v3-validation")
        )
        try auth.installSessionForTesting(.cloud(cloudSession(userID: userID)))
        let bindingStore = GarminDeviceBindingStore(keychain: InMemoryKeychainStore())
        let garmin = GarminCloudService(
            auth: auth,
            urlSession: urlSession,
            bindingStore: bindingStore
        )

        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            let body = try garminRequestBody(request)
            XCTAssertEqual(body["action"] as? String, "createDeviceIdempotent")
            XCTAssertEqual(body["capabilityVersion"] as? Int, 3)
            let requestID = try XCTUnwrap(body["requestId"] as? String)
            let requestedDeviceID = try XCTUnwrap(body["deviceId"] as? String)
            let requestedNonce = try XCTUnwrap(body["deviceNonce"] as? String)
            let mismatchedNonce = requestedNonce == wrongNonce
                ? String(repeating: "d", count: 64)
                : wrongNonce
            let responseDeviceID: String
            let capability: String
            switch recorder.requests.count {
            case 1:
                responseDeviceID = requestedDeviceID
                capability = garminTestV3Capability(
                    deviceID: requestedDeviceID,
                    nonce: mismatchedNonce
                )
            case 2:
                responseDeviceID = wrongDeviceID
                capability = garminTestV3Capability(
                    deviceID: wrongDeviceID,
                    nonce: requestedNonce
                )
            case 3:
                responseDeviceID = requestedDeviceID
                capability = garminTestV3Capability(
                    deviceID: wrongDeviceID,
                    nonce: requestedNonce
                )
            case 4:
                responseDeviceID = requestedDeviceID
                capability = garminTestV3Capability(
                    deviceID: requestedDeviceID,
                    nonce: requestedNonce
                ) + ".extra"
            case 5:
                responseDeviceID = requestedDeviceID
                capability = garminTestV3Capability(
                    deviceID: requestedDeviceID,
                    nonce: requestedNonce,
                    accountBinding: String(repeating: "a", count: 63)
                )
            case 6:
                responseDeviceID = requestedDeviceID
                capability = garminTestV3Capability(
                    deviceID: requestedDeviceID,
                    nonce: requestedNonce,
                    accountBinding: String(repeating: "c", count: 64)
                )
            default:
                responseDeviceID = requestedDeviceID
                capability = requestedNonce
            }
            return try AuthURLProtocolStub.response(
                for: request,
                json: """
                {"status":"already_created","requestId":"\(requestID)","device":{"id":"\(responseDeviceID)","device_token":"\(capability)","display_name":"Strict v3 Watch","created_at":"2026-08-10T12:00:00Z","last_seen_at":null,"binding_version":2,"token_revision":1},"capabilityVersion":3}
                """
            )
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        for _ in 0..<7 {
            do {
                _ = try await garmin.createDevice(displayName: "Strict v3 Watch")
                XCTFail("A mismatched, malformed, or downgraded v3 response must fail closed.")
            } catch GarminCloudError.invalidResponse {
                // Expected.
            } catch {
                XCTFail("Unexpected v3 create validation error: \(error)")
            }
        }

        XCTAssertEqual(recorder.requests.count, 7)
        XCTAssertNil(garmin.selectedDevice)
        XCTAssertNil(try bindingStore.binding(for: userID))
        XCTAssertNotNil(try bindingStore.pendingCreation(for: userID))
    }

    func testGarminCreateResumesExactKeychainRequestAfterRestart() async throws {
        let userID = "00000000-0000-4000-8000-0000000000a1"
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: temporaryDefaults(named: "garmin-create-idempotent-restart")
        )
        try auth.installSessionForTesting(.cloud(cloudSession(userID: userID)))
        let keychain = InMemoryKeychainStore()
        let bindingStore = GarminDeviceBindingStore(keychain: keychain)
        let firstService = GarminCloudService(
            auth: auth,
            urlSession: urlSession,
            bindingStore: bindingStore
        )

        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            XCTAssertEqual(try garminRequestBody(request)["action"] as? String, "createDeviceIdempotent")
            throw URLError(.networkConnectionLost)
        }
        do {
            _ = try await firstService.createDevice(displayName: "Restart Watch")
            XCTFail("Both exact attempts should fail with an unknown network outcome.")
        } catch let error as URLError {
            XCTAssertEqual(error.code, .networkConnectionLost)
        }

        let pending = try XCTUnwrap(bindingStore.pendingCreation(for: userID))
        XCTAssertFalse(pending.legacyFallbackAttempted)
        let secondService = GarminCloudService(
            auth: auth,
            urlSession: urlSession,
            bindingStore: bindingStore
        )
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            return try garminIdempotentCreateResponse(
                for: request,
                status: "already_created"
            )
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        let credential = try await secondService.createDevice(displayName: "Restart Watch")
        XCTAssertEqual(recorder.requests.count, 3)
        let bodies = try recorder.requests.map(garminRequestBody)
        for body in bodies {
            XCTAssertEqual(body["requestId"] as? String, pending.requestID)
            XCTAssertEqual(body["deviceId"] as? String, pending.deviceID)
            XCTAssertEqual(body["deviceNonce"] as? String, pending.deviceToken)
        }
        XCTAssertEqual(credential.id, pending.deviceID)
        XCTAssertEqual(
            credential.deviceToken,
            garminTestV3Capability(deviceID: pending.deviceID, nonce: pending.deviceToken)
        )
        XCTAssertNil(try bindingStore.pendingCreation(for: userID))
    }

    func testGarminCreateLegacyFallbackIsExactOnceAndRecoversLostOutcomeByList() async throws {
        let userID = "00000000-0000-4000-8000-0000000000a1"
        let legacyDeviceID = "00000000-0000-4000-8000-0000000000d1"
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: temporaryDefaults(named: "garmin-create-legacy-recovery")
        )
        try auth.installSessionForTesting(.cloud(cloudSession(userID: userID)))
        let bindingStore = GarminDeviceBindingStore(keychain: InMemoryKeychainStore())
        let firstService = GarminCloudService(
            auth: auth,
            urlSession: urlSession,
            bindingStore: bindingStore
        )

        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            let body = try garminRequestBody(request)
            if body["action"] as? String != "listDevices" {
                XCTAssertEqual(body["capabilityVersion"] as? Int, 3)
            }
            if body["action"] as? String == "createDeviceIdempotent" {
                return try AuthURLProtocolStub.response(
                    for: request,
                    statusCode: 501,
                    json: #"{"error":"Idempotent device creation unavailable"}"#
                )
            }
            XCTAssertEqual(body["action"] as? String, "createDevice")
            throw URLError(.networkConnectionLost)
        }
        do {
            _ = try await firstService.createDevice(displayName: "Legacy Watch")
            XCTFail("The outcome-unknown legacy request must not be retried.")
        } catch let error as URLError {
            XCTAssertEqual(error.code, .networkConnectionLost)
        }
        let pending = try XCTUnwrap(bindingStore.pendingCreation(for: userID))
        XCTAssertTrue(pending.legacyFallbackAttempted)

        let secondService = GarminCloudService(
            auth: auth,
            urlSession: urlSession,
            bindingStore: bindingStore
        )
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            XCTAssertEqual(try garminRequestBody(request)["action"] as? String, "listDevices")
            return try AuthURLProtocolStub.response(
                for: request,
                json: """
                {"devices":[{"id":"\(legacyDeviceID)","display_name":"Legacy Watch","created_at":"2026-08-10T12:00:00Z","last_seen_at":null,"binding_version":2,"token_revision":1}]}
                """
            )
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        do {
            _ = try await secondService.createDevice(displayName: "Legacy Watch")
            XCTFail("A lost legacy outcome must recover by list, not issue another create.")
        } catch GarminCloudError.deviceCreationRecoveryRequired {
            // Expected.
        }
        XCTAssertEqual(
            try recorder.requests.map { try garminRequestBody($0)["action"] as? String },
            ["createDeviceIdempotent", "createDevice", "listDevices"]
        )
        let recovered = try XCTUnwrap(secondService.availableDevices.first)
        XCTAssertEqual(recovered.id, legacyDeviceID)
        XCTAssertNotNil(try bindingStore.pendingCreation(for: userID))
        try secondService.selectDevice(recovered)
        XCTAssertEqual(secondService.selectedDevice?.deviceID, legacyDeviceID)
        XCTAssertNil(try bindingStore.pendingCreation(for: userID))
    }

    func testGarminSuccessfulLegacyCreateCorrelatesServerDeviceByExactRequestID() async throws {
        let userID = "00000000-0000-4000-8000-0000000000a1"
        let serverDeviceID = "30000000-0000-4000-8000-000000000003"
        let serverToken = String(repeating: "ab", count: 32)
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: temporaryDefaults(named: "garmin-legacy-created-correlation")
        )
        try auth.installSessionForTesting(.cloud(cloudSession(userID: userID)))
        let keychain = InMemoryKeychainStore()
        let bindingStore = GarminDeviceBindingStore(keychain: keychain)
        let garmin = GarminCloudService(
            auth: auth,
            urlSession: urlSession,
            bindingStore: bindingStore
        )
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            let body = try garminRequestBody(request)
            XCTAssertEqual(body["capabilityVersion"] as? Int, 3)
            switch body["action"] as? String {
            case "createDeviceIdempotent":
                return try AuthURLProtocolStub.response(
                    for: request,
                    statusCode: 501,
                    json: #"{"error":"Idempotent device creation unavailable"}"#
                )
            case "createDevice":
                return try AuthURLProtocolStub.response(
                    for: request,
                    json: """
                    {"device":{"id":"\(serverDeviceID)","device_token":"\(serverToken)","display_name":"Legacy Success","created_at":"2026-08-10T12:00:00Z","last_seen_at":null,"binding_version":2,"token_revision":1}}
                    """
                )
            default:
                XCTFail("Unexpected Garmin legacy-success action")
                return try AuthURLProtocolStub.response(for: request, statusCode: 400, json: "{}")
            }
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        let credential = try await garmin.createDevice(displayName: "Legacy Success")
        let firstBody = try garminRequestBody(try XCTUnwrap(recorder.requests.first))
        let clientDeviceID = try XCTUnwrap(firstBody["deviceId"] as? String)
        let requestID = try XCTUnwrap(firstBody["requestId"] as? String)
        let clientToken = try XCTUnwrap(firstBody["deviceNonce"] as? String)

        XCTAssertNotEqual(clientDeviceID, serverDeviceID)
        XCTAssertTrue(garminTestUUIDv4(requestID))
        XCTAssertEqual(credential.id, serverDeviceID)
        XCTAssertEqual(credential.deviceToken, serverToken)
        XCTAssertEqual(garmin.selectedDevice?.deviceID, serverDeviceID)
        XCTAssertEqual(try bindingStore.binding(for: userID)?.deviceID, serverDeviceID)
        XCTAssertNil(try bindingStore.pendingCreation(for: userID))
        XCTAssertNil(try bindingStore.pendingRevocation(for: userID))
        XCTAssertEqual(
            try recorder.requests.map { try garminRequestBody($0)["action"] as? String },
            ["createDeviceIdempotent", "createDevice"]
        )
        XCTAssertFalse(keychain.allData.contains {
            let text = String(decoding: $0, as: UTF8.self)
            return text.contains(clientToken) || text.contains(serverToken)
        })
    }

    func testGarminLegacyRawDeleteFailureRetriesExactCleanupAfterRestart() async throws {
        let userID = "00000000-0000-4000-8000-0000000000a1"
        let serverDeviceID = "30000000-0000-4000-8000-000000000003"
        let serverToken = String(repeating: "cd", count: 32)
        let pendingCreationAccount = "pending-creation-v1.\(userID)"
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: temporaryDefaults(named: "garmin-legacy-delete-restart")
        )
        try auth.installSessionForTesting(.cloud(cloudSession(userID: userID)))
        let keychain = InMemoryKeychainStore()
        keychain.accountsThatFailDeletion = [pendingCreationAccount]
        let bindingStore = GarminDeviceBindingStore(keychain: keychain)
        let firstService = GarminCloudService(
            auth: auth,
            urlSession: urlSession,
            bindingStore: bindingStore
        )
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            let body = try garminRequestBody(request)
            if body["action"] as? String == "createDeviceIdempotent" ||
                body["action"] as? String == "createDevice" {
                XCTAssertEqual(body["capabilityVersion"] as? Int, 3)
            }
            switch body["action"] as? String {
            case "createDeviceIdempotent":
                return try AuthURLProtocolStub.response(
                    for: request,
                    statusCode: 501,
                    json: #"{"error":"Idempotent device creation unavailable"}"#
                )
            case "createDevice":
                return try AuthURLProtocolStub.response(
                    for: request,
                    json: """
                    {"device":{"id":"\(serverDeviceID)","device_token":"\(serverToken)","display_name":"Legacy Restart","created_at":"2026-08-10T12:00:00Z","last_seen_at":null,"binding_version":2,"token_revision":1}}
                    """
                )
            case "revokeDevice":
                XCTAssertEqual(body["deviceId"] as? String, serverDeviceID)
                return try AuthURLProtocolStub.response(for: request, json: #"{"status":"revoked"}"#)
            case "listDevices":
                return try AuthURLProtocolStub.response(for: request, json: #"{"devices":[]}"#)
            default:
                XCTFail("Unexpected Garmin legacy-restart action")
                return try AuthURLProtocolStub.response(for: request, statusCode: 400, json: "{}")
            }
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        do {
            _ = try await firstService.createDevice(displayName: "Legacy Restart")
            XCTFail("Raw credential deletion failure must not return the pairing token.")
        } catch GarminCloudError.bindingPersistenceFailed {
            // Expected: the remote row was revoked, while both durable cleanup
            // records remain until their exact Keychain deletion can succeed.
        }
        let firstBody = try garminRequestBody(try XCTUnwrap(recorder.requests.first))
        let requestID = try XCTUnwrap(firstBody["requestId"] as? String)
        let clientToken = try XCTUnwrap(firstBody["deviceNonce"] as? String)
        let raw = try XCTUnwrap(bindingStore.pendingCreation(for: userID))
        let cleanup = try XCTUnwrap(bindingStore.pendingRevocation(for: userID))
        XCTAssertTrue(raw.legacyFallbackAttempted)
        XCTAssertEqual(raw.requestID, requestID)
        XCTAssertEqual(cleanup.deviceID, serverDeviceID)
        XCTAssertEqual(cleanup.creationRequestID, requestID)
        XCTAssertNil(try bindingStore.binding(for: userID))

        keychain.accountsThatFailDeletion = []
        let restarted = GarminCloudService(
            auth: auth,
            urlSession: urlSession,
            bindingStore: bindingStore
        )
        try await restarted.refreshDevices()

        XCTAssertNil(try bindingStore.pendingCreation(for: userID))
        XCTAssertNil(try bindingStore.pendingRevocation(for: userID))
        XCTAssertNil(try bindingStore.binding(for: userID))
        XCTAssertTrue(restarted.availableDevices.isEmpty)
        XCTAssertEqual(
            try recorder.requests.map { try garminRequestBody($0)["action"] as? String },
            [
                "createDeviceIdempotent",
                "createDevice",
                "revokeDevice",
                "revokeDevice",
                "listDevices"
            ]
        )
        XCTAssertFalse(keychain.allData.contains {
            let text = String(decoding: $0, as: UTF8.self)
            return text.contains(clientToken) || text.contains(serverToken)
        })
    }

    func testGarminLegacyEmptyOwnerListStartsFreshIdempotentRequestOnly() async throws {
        let userID = "00000000-0000-4000-8000-0000000000a1"
        let spentRequestID = "10000000-0000-4000-8000-000000000001"
        let keychain = InMemoryKeychainStore()
        let bindingStore = GarminDeviceBindingStore(keychain: keychain)
        try bindingStore.save(
            pendingCreation: GarminPendingDeviceCreation(
                version: GarminPendingDeviceCreation.currentVersion,
                userID: userID,
                requestID: spentRequestID,
                deviceID: "20000000-0000-4000-8000-000000000002",
                deviceToken: String(repeating: "34", count: 32),
                displayName: "Legacy Watch",
                createdAt: Date(),
                legacyFallbackAttempted: true
            )
        )
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: temporaryDefaults(named: "garmin-legacy-empty-recovery")
        )
        try auth.installSessionForTesting(.cloud(cloudSession(userID: userID)))
        let garmin = GarminCloudService(
            auth: auth,
            urlSession: urlSession,
            bindingStore: bindingStore
        )
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            let body = try garminRequestBody(request)
            if body["action"] as? String == "listDevices" {
                return try AuthURLProtocolStub.response(
                    for: request,
                    json: #"{"devices":[]}"#
                )
            }
            XCTAssertEqual(body["action"] as? String, "createDeviceIdempotent")
            XCTAssertNotEqual(body["requestId"] as? String, spentRequestID)
            return try garminIdempotentCreateResponse(for: request, status: "created")
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        let credential = try await garmin.createDevice(displayName: "Legacy Watch")
        let actions = try recorder.requests.map {
            try garminRequestBody($0)["action"] as? String
        }
        XCTAssertEqual(actions, ["listDevices", "createDeviceIdempotent"])
        XCTAssertFalse(actions.contains("createDevice"))
        XCTAssertEqual(credential.id, garmin.selectedDevice?.deviceID)
        XCTAssertNil(try bindingStore.pendingCreation(for: userID))
    }

    func testGarminCreateDoesNotFallbackForGenericOrOutcomeUnknownErrors() async throws {
        let userID = "00000000-0000-4000-8000-0000000000a1"
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: temporaryDefaults(named: "garmin-create-no-unsafe-fallback")
        )
        try auth.installSessionForTesting(.cloud(cloudSession(userID: userID)))
        let bindingStore = GarminDeviceBindingStore(keychain: InMemoryKeychainStore())
        let garmin = GarminCloudService(
            auth: auth,
            urlSession: urlSession,
            bindingStore: bindingStore
        )

        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            XCTAssertEqual(try garminRequestBody(request)["action"] as? String, "createDeviceIdempotent")
            return try AuthURLProtocolStub.response(
                for: request,
                statusCode: 400,
                json: #"{"error":"Unknown action","detail":"not the exact compatibility response"}"#
            )
        }
        do {
            _ = try await garmin.createDevice(displayName: "Strict Watch")
            XCTFail("A generic 400 must not enter the legacy creator.")
        } catch GarminCloudError.requestFailed(let statusCode, _) {
            XCTAssertEqual(statusCode, 400)
        }
        XCTAssertEqual(recorder.requests.count, 1)
        XCTAssertFalse(try XCTUnwrap(bindingStore.pendingCreation(for: userID)).legacyFallbackAttempted)

        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            let attempt = recorder.requests.count
            return try AuthURLProtocolStub.response(
                for: request,
                statusCode: attempt == 2 ? 500 : 501,
                json: attempt == 2
                    ? #"{"error":"Temporary gateway failure"}"#
                    : #"{"error":"Idempotent device creation unavailable"}"#
            )
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }
        do {
            _ = try await garmin.createDevice(displayName: "Strict Watch")
            XCTFail("A post-unknown compatibility response must not fall back.")
        } catch GarminCloudError.deviceCreationRecoveryRequired {
            // Expected.
        }
        XCTAssertEqual(recorder.requests.count, 3)
        XCTAssertTrue(try recorder.requests.allSatisfy {
            try garminRequestBody($0)["action"] as? String == "createDeviceIdempotent"
        })
        XCTAssertFalse(try XCTUnwrap(bindingStore.pendingCreation(for: userID)).legacyFallbackAttempted)
    }

    func testGarminPendingCreationStoreRejectsMalformedExpiredAndWrongOwnerRecords() throws {
        let userA = "00000000-0000-4000-8000-0000000000a1"
        let userB = "00000000-0000-4000-8000-0000000000b2"
        let request = GarminPendingDeviceCreation(
            version: GarminPendingDeviceCreation.currentVersion,
            userID: userA,
            requestID: "10000000-0000-4000-8000-000000000001",
            deviceID: "20000000-0000-4000-8000-000000000002",
            deviceToken: String(repeating: "ab", count: 32),
            displayName: "Watch",
            createdAt: Date(timeIntervalSince1970: 1_700_000_000),
            legacyFallbackAttempted: false
        )
        let keychain = InMemoryKeychainStore()
        let bindingStore = GarminDeviceBindingStore(keychain: keychain)

        XCTAssertThrowsError(
            try bindingStore.save(
                pendingCreation: GarminPendingDeviceCreation(
                    version: request.version,
                    userID: request.userID,
                    requestID: request.requestID,
                    deviceID: request.deviceID,
                    deviceToken: "ABC",
                    displayName: request.displayName,
                    createdAt: request.createdAt,
                    legacyFallbackAttempted: false
                )
            )
        )
        try keychain.save(
            JSONEncoder().encode(request),
            account: "pending-creation-v1.\(userB)"
        )
        XCTAssertThrowsError(
            try bindingStore.pendingCreation(
                for: userB,
                now: request.createdAt.addingTimeInterval(60)
            )
        )
        XCTAssertNil(try keychain.read(account: "pending-creation-v1.\(userB)"))

        try bindingStore.save(pendingCreation: request)
        XCTAssertThrowsError(
            try bindingStore.pendingCreation(
                for: userA,
                now: request.createdAt.addingTimeInterval(24 * 60 * 60 + 1)
            )
        )
        XCTAssertNil(try keychain.read(account: "pending-creation-v1.\(userA)"))
        let expiredCleanup = try XCTUnwrap(bindingStore.pendingRevocation(for: userA))
        XCTAssertEqual(expiredCleanup.deviceID, request.deviceID)
        XCTAssertEqual(expiredCleanup.cleanupKind, .revoke)
    }

    func testGarminPendingRevocationDecodesRecordWithoutCreationRequestID() throws {
        let userID = "00000000-0000-4000-8000-0000000000a1"
        let deviceID = "20000000-0000-4000-8000-000000000002"
        let keychain = InMemoryKeychainStore()
        try keychain.save(
            Data(
                """
                {"version":2,"userID":"\(userID)","deviceID":"\(deviceID)","cleanupKind":"revoke"}
                """.utf8
            ),
            account: "pending-revocation-v2.\(userID)"
        )

        let pending = try XCTUnwrap(
            GarminDeviceBindingStore(keychain: keychain).pendingRevocation(for: userID)
        )
        XCTAssertEqual(pending.deviceID, deviceID)
        XCTAssertEqual(pending.cleanupKind, .revoke)
        XCTAssertNil(pending.creationRequestID)
    }

    func testGarminCleanupWithDifferentCreationRequestCannotScrubRawCredential() throws {
        let userID = "00000000-0000-4000-8000-0000000000a1"
        let raw = GarminPendingDeviceCreation(
            version: GarminPendingDeviceCreation.currentVersion,
            userID: userID,
            requestID: "10000000-0000-4000-8000-000000000001",
            deviceID: "20000000-0000-4000-8000-000000000002",
            deviceToken: String(repeating: "ab", count: 32),
            displayName: "Legacy Watch",
            createdAt: Date(),
            legacyFallbackAttempted: true
        )
        let keychain = InMemoryKeychainStore()
        let bindingStore = GarminDeviceBindingStore(keychain: keychain)
        try bindingStore.save(pendingCreation: raw)
        let unrelatedCleanup = GarminPendingRevocation(
            version: GarminDeviceBinding.currentVersion,
            userID: userID,
            deviceID: "30000000-0000-4000-8000-000000000003",
            creationRequestID: "40000000-0000-4000-8000-000000000004"
        )

        XCTAssertThrowsError(
            try bindingStore.clearPendingCreation(matching: unrelatedCleanup)
        ) { error in
            guard case GarminCloudError.pendingRevocation = error else {
                return XCTFail("Unexpected cleanup mismatch error: \(error)")
            }
        }
        XCTAssertEqual(try bindingStore.pendingCreation(for: userID), raw)
        XCTAssertNotNil(try keychain.read(account: "pending-creation-v1.\(userID)"))
    }

    func testGarminPendingCreationPromotionKeepsMarkerUntilRawDeletionSucceeds() throws {
        let userID = "00000000-0000-4000-8000-0000000000a1"
        let request = GarminPendingDeviceCreation(
            version: GarminPendingDeviceCreation.currentVersion,
            userID: userID,
            requestID: "10000000-0000-4000-8000-000000000001",
            deviceID: "20000000-0000-4000-8000-000000000002",
            deviceToken: String(repeating: "ab", count: 32),
            displayName: "Watch",
            createdAt: Date(),
            legacyFallbackAttempted: false
        )
        let keychain = InMemoryKeychainStore()
        let bindingStore = GarminDeviceBindingStore(keychain: keychain)
        try bindingStore.save(pendingCreation: request)
        keychain.accountsThatFailDeletion = ["pending-creation-v1.\(userID)"]

        XCTAssertThrowsError(
            try bindingStore.promotePendingCreationToCleanup(for: userID)
        )
        let cleanup = try XCTUnwrap(bindingStore.pendingRevocation(for: userID))
        XCTAssertEqual(cleanup.deviceID, request.deviceID)
        XCTAssertNotNil(try keychain.read(account: "pending-creation-v1.\(userID)"))

        keychain.accountsThatFailDeletion = []
        try bindingStore.clearPendingCreation(matching: cleanup)
        try bindingStore.clearPendingRevocation(for: userID)
        XCTAssertNil(try bindingStore.pendingCreation(for: userID))
        XCTAssertNil(try bindingStore.pendingRevocation(for: userID))
        XCTAssertFalse(keychain.allData.contains {
            String(decoding: $0, as: UTF8.self).contains(request.deviceToken)
        })
    }

    func testGarminExpiredCreationBecomesRevokeOnlyAndRetriesBeforeRefresh() async throws {
        let userID = "00000000-0000-4000-8000-0000000000a1"
        let request = GarminPendingDeviceCreation(
            version: GarminPendingDeviceCreation.currentVersion,
            userID: userID,
            requestID: "10000000-0000-4000-8000-000000000001",
            deviceID: "20000000-0000-4000-8000-000000000002",
            deviceToken: String(repeating: "cd", count: 32),
            displayName: "Expired Watch",
            createdAt: Date(timeIntervalSince1970: 1_700_000_000),
            legacyFallbackAttempted: false
        )
        let keychain = InMemoryKeychainStore()
        let bindingStore = GarminDeviceBindingStore(keychain: keychain)
        try bindingStore.save(pendingCreation: request)
        XCTAssertThrowsError(
            try bindingStore.pendingCreation(
                for: userID,
                now: request.createdAt.addingTimeInterval(24 * 60 * 60 + 1)
            )
        )
        XCTAssertNil(try bindingStore.pendingCreation(for: userID))
        XCTAssertEqual(
            try bindingStore.pendingRevocation(for: userID)?.deviceID,
            request.deviceID
        )

        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: temporaryDefaults(named: "garmin-expired-create-cleanup")
        )
        try auth.installSessionForTesting(.cloud(cloudSession(userID: userID)))
        let garmin = GarminCloudService(
            auth: auth,
            urlSession: urlSession,
            bindingStore: bindingStore
        )
        AuthURLProtocolStub.handler = { requestURL in
            recorder.append(requestURL)
            switch try garminRequestBody(requestURL)["action"] as? String {
            case "revokeDevice":
                return try AuthURLProtocolStub.response(
                    for: requestURL,
                    json: #"{"status":"revoked"}"#
                )
            case "listDevices":
                return try AuthURLProtocolStub.response(
                    for: requestURL,
                    json: #"{"devices":[]}"#
                )
            default:
                XCTFail("Unexpected Garmin cleanup request")
                return try AuthURLProtocolStub.response(for: requestURL, statusCode: 400, json: "{}")
            }
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        try await garmin.refreshDevices()
        XCTAssertEqual(
            try recorder.requests.map { try garminRequestBody($0)["action"] as? String },
            ["revokeDevice", "listDevices"]
        )
        XCTAssertNil(try bindingStore.pendingRevocation(for: userID))
        XCTAssertFalse(keychain.allData.contains {
            String(decoding: $0, as: UTF8.self).contains(request.deviceToken)
        })
    }

    func testGarminSessionEndStripsRawSecretAndKeepsFailedRevokeDurably() async throws {
        let userID = "00000000-0000-4000-8000-0000000000a1"
        let request = GarminPendingDeviceCreation(
            version: GarminPendingDeviceCreation.currentVersion,
            userID: userID,
            requestID: "10000000-0000-4000-8000-000000000001",
            deviceID: "20000000-0000-4000-8000-000000000002",
            deviceToken: String(repeating: "ef", count: 32),
            displayName: "Logout Watch",
            createdAt: Date(),
            legacyFallbackAttempted: false
        )
        let keychain = InMemoryKeychainStore()
        let bindingStore = GarminDeviceBindingStore(keychain: keychain)
        try bindingStore.save(pendingCreation: request)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: temporaryDefaults(named: "garmin-session-end-cleanup")
        )
        try auth.installSessionForTesting(.cloud(cloudSession(userID: userID)))
        let garmin = GarminCloudService(
            auth: auth,
            urlSession: urlSession,
            bindingStore: bindingStore
        )
        var revokeShouldSucceed = false
        AuthURLProtocolStub.handler = { requestURL in
            XCTAssertEqual(
                try garminRequestBody(requestURL)["action"] as? String,
                "revokeDevice"
            )
            return try AuthURLProtocolStub.response(
                for: requestURL,
                statusCode: revokeShouldSucceed ? 200 : 503,
                json: revokeShouldSucceed ? #"{"status":"revoked"}"# : #"{"error":"retry"}"#
            )
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        try await garmin.prepareForSessionEnd(expectedUserID: userID)
        XCTAssertNil(try bindingStore.pendingCreation(for: userID))
        XCTAssertEqual(
            try bindingStore.pendingRevocation(for: userID)?.deviceID,
            request.deviceID
        )
        XCTAssertFalse(keychain.allData.contains {
            String(decoding: $0, as: UTF8.self).contains(request.deviceToken)
        })

        revokeShouldSucceed = true
        try await garmin.prepareForSessionEnd(expectedUserID: userID)
        XCTAssertNil(try bindingStore.pendingRevocation(for: userID))
    }

    func testGarminSessionEndOfflineRefreshStillStripsSecretAndAllowsLogout() async throws {
        let userID = "00000000-0000-4000-8000-0000000000a1"
        let request = GarminPendingDeviceCreation(
            version: GarminPendingDeviceCreation.currentVersion,
            userID: userID,
            requestID: "10000000-0000-4000-8000-000000000001",
            deviceID: "20000000-0000-4000-8000-000000000002",
            deviceToken: String(repeating: "ef", count: 32),
            displayName: "Offline Logout Watch",
            createdAt: Date(),
            legacyFallbackAttempted: false
        )
        let keychain = InMemoryKeychainStore()
        let bindingStore = GarminDeviceBindingStore(keychain: keychain)
        try bindingStore.save(pendingCreation: request)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: temporaryDefaults(named: "garmin-session-end-offline-refresh")
        )
        try auth.installSessionForTesting(.cloud(CloudAccountSession(
            userID: userID,
            email: "offline-logout@example.invalid",
            displayName: "Offline Logout",
            accessToken: "expired-access-token",
            refreshToken: "synthetic-refresh-token",
            expiresAt: Date().addingTimeInterval(-60)
        )))
        let garmin = GarminCloudService(
            auth: auth,
            urlSession: urlSession,
            bindingStore: bindingStore
        )
        AuthURLProtocolStub.handler = { _ in throw URLError(.notConnectedToInternet) }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        try await garmin.prepareForSessionEnd(expectedUserID: userID)

        XCTAssertNil(try bindingStore.pendingCreation(for: userID))
        XCTAssertEqual(
            try bindingStore.pendingRevocation(for: userID)?.deviceID,
            request.deviceID
        )
        XCTAssertFalse(keychain.allData.contains {
            String(decoding: $0, as: UTF8.self).contains(request.deviceToken)
        })
        XCTAssertNotNil(auth.session)
    }

    func testGarminLegacyCleanupListsForExplicitRecoveryWithoutRevokingClientID() async throws {
        let userID = "00000000-0000-4000-8000-0000000000a1"
        let clientDeviceID = "20000000-0000-4000-8000-000000000002"
        let serverDeviceID = "30000000-0000-4000-8000-000000000003"
        let keychain = InMemoryKeychainStore()
        let bindingStore = GarminDeviceBindingStore(keychain: keychain)
        try bindingStore.save(
            pendingCreation: GarminPendingDeviceCreation(
                version: GarminPendingDeviceCreation.currentVersion,
                userID: userID,
                requestID: "10000000-0000-4000-8000-000000000001",
                deviceID: clientDeviceID,
                deviceToken: String(repeating: "12", count: 32),
                displayName: "Legacy Watch",
                createdAt: Date(),
                legacyFallbackAttempted: true
            )
        )
        let marker = try XCTUnwrap(
            bindingStore.promotePendingCreationToCleanup(for: userID)
        )
        XCTAssertEqual(marker.cleanupKind, .legacyRecovery)

        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: temporaryDefaults(named: "garmin-legacy-cleanup")
        )
        try auth.installSessionForTesting(.cloud(cloudSession(userID: userID)))
        let garmin = GarminCloudService(
            auth: auth,
            urlSession: urlSession,
            bindingStore: bindingStore
        )
        AuthURLProtocolStub.handler = { requestURL in
            recorder.append(requestURL)
            XCTAssertEqual(try garminRequestBody(requestURL)["action"] as? String, "listDevices")
            return try AuthURLProtocolStub.response(
                for: requestURL,
                json: """
                {"devices":[{"id":"\(serverDeviceID)","display_name":"Legacy Watch","created_at":"2026-08-10T12:00:00Z","last_seen_at":null,"binding_version":2,"token_revision":1}]}
                """
            )
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        do {
            try await garmin.refreshDevices()
            XCTFail("Legacy outcome recovery must require explicit selection.")
        } catch GarminCloudError.deviceCreationRecoveryRequired {
            // Expected.
        }
        XCTAssertEqual(recorder.requests.count, 1)
        XCTAssertEqual(garmin.availableDevices.map(\.id), [serverDeviceID])
        try garmin.selectDevice(try XCTUnwrap(garmin.availableDevices.first))
        XCTAssertEqual(try bindingStore.binding(for: userID)?.deviceID, serverDeviceID)
        XCTAssertNil(try bindingStore.pendingRevocation(for: userID))
    }

    func testGarminEnqueueRetriesLostResponseWithSameDurableWorkoutID() async throws {
        let userID = "00000000-0000-4000-8000-0000000000a1"
        let deviceID = "00000000-0000-4000-8000-0000000000d1"
        let requestID = try XCTUnwrap(UUID(uuidString: "10000000-0000-4000-8000-000000000001"))
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: temporaryDefaults(named: "garmin-enqueue-retry")
        )
        try auth.installSessionForTesting(.cloud(cloudSession(userID: userID)))
        let bindingStore = GarminDeviceBindingStore(keychain: InMemoryKeychainStore())
        try bindingStore.save(
            binding: GarminDeviceBinding(
                version: GarminDeviceBinding.currentVersion,
                userID: userID,
                deviceID: deviceID
            )
        )
        let garmin = GarminCloudService(
            auth: auth,
            urlSession: urlSession,
            bindingStore: bindingStore
        )

        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            XCTAssertEqual(request.url?.path, "/rest/v1/rpc/garmin_enqueue_plan")
            if recorder.requests.count == 1 {
                throw URLError(.networkConnectionLost)
            }
            return try AuthURLProtocolStub.response(
                for: request,
                json: #"{"status":"already_queued","planId":"20000000-0000-4000-8000-000000000001","planRevision":1,"planStatus":"downloaded"}"#
            )
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        try await garmin.submit(
            plan: garminPlan(setCount: 1),
            clientRequestID: requestID
        )

        XCTAssertEqual(recorder.requests.count, 2)
        let bodies = try recorder.requests.map { request in
            try XCTUnwrap(
                JSONSerialization.jsonObject(with: try XCTUnwrap(request.httpBody)) as? [String: Any]
            )
        }
        for body in bodies {
            XCTAssertEqual(body["p_device_id"] as? String, deviceID)
            XCTAssertEqual(body["p_client_request_id"] as? String, requestID.uuidString.lowercased())
            XCTAssertNotNil(body["p_plan"] as? [String: Any])
            XCTAssertNil(body["user_id"])
            XCTAssertNil(body["status"])
        }
        XCTAssertEqual(
            try JSONSerialization.data(withJSONObject: bodies[0], options: [.sortedKeys]),
            try JSONSerialization.data(withJSONObject: bodies[1], options: [.sortedKeys])
        )
        XCTAssertEqual(
            garmin.lastMessage,
            "This workout was already submitted to the selected Garmin watch."
        )
    }

    func testGarminEnqueueRejectsNonV4IDAndDoesNotDuplicateConflict() async throws {
        let userID = "00000000-0000-4000-8000-0000000000a1"
        let deviceID = "00000000-0000-4000-8000-0000000000d1"
        let validRequestID = try XCTUnwrap(
            UUID(uuidString: "10000000-0000-4000-8000-000000000001")
        )
        let nonV4RequestID = try XCTUnwrap(
            UUID(uuidString: "10000000-0000-3000-8000-000000000001")
        )
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: temporaryDefaults(named: "garmin-enqueue-conflict")
        )
        try auth.installSessionForTesting(.cloud(cloudSession(userID: userID)))
        let bindingStore = GarminDeviceBindingStore(keychain: InMemoryKeychainStore())
        try bindingStore.save(
            binding: GarminDeviceBinding(
                version: GarminDeviceBinding.currentVersion,
                userID: userID,
                deviceID: deviceID
            )
        )
        let garmin = GarminCloudService(
            auth: auth,
            urlSession: urlSession,
            bindingStore: bindingStore
        )

        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            return try AuthURLProtocolStub.response(
                for: request,
                json: #"{"status":"conflict"}"#
            )
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        do {
            try await garmin.submit(
                plan: garminPlan(setCount: 1),
                clientRequestID: nonV4RequestID
            )
            XCTFail("A non-v4 idempotency key must be rejected locally.")
        } catch GarminCloudError.invalidRequest {
            // Expected.
        } catch {
            XCTFail("Unexpected non-v4 request-ID error: \(error)")
        }
        XCTAssertTrue(recorder.requests.isEmpty)

        do {
            try await garmin.submit(
                plan: garminPlan(setCount: 1),
                clientRequestID: validRequestID
            )
            XCTFail("A definitive enqueue conflict must not be retried with a new ID.")
        } catch GarminCloudError.enqueueConflict {
            // Expected.
        } catch {
            XCTFail("Unexpected enqueue-conflict error: \(error)")
        }
        XCTAssertEqual(recorder.requests.count, 1)
        let body = try XCTUnwrap(
            JSONSerialization.jsonObject(
                with: try XCTUnwrap(recorder.requests.first?.httpBody)
            ) as? [String: Any]
        )
        XCTAssertEqual(
            body["p_client_request_id"] as? String,
            validRequestID.uuidString.lowercased()
        )
    }

    func testGarminExistingDeviceSelectionIsIsolatedAcrossAccountSwitches() async throws {
        let userA = "00000000-0000-4000-8000-0000000000a1"
        let userB = "00000000-0000-4000-8000-0000000000b2"
        let deviceA = "00000000-0000-4000-8000-0000000000d1"
        let deviceB = "00000000-0000-4000-8000-0000000000d2"
        let requestA = try XCTUnwrap(UUID(uuidString: "10000000-0000-4000-8000-000000000001"))
        let requestB = try XCTUnwrap(UUID(uuidString: "10000000-0000-4000-8000-000000000002"))
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: temporaryDefaults(named: "garmin-account-isolation")
        )
        let garmin = GarminCloudService(
            auth: auth,
            urlSession: urlSession,
            bindingStore: GarminDeviceBindingStore(keychain: InMemoryKeychainStore())
        )
        try auth.installSessionForTesting(.cloud(cloudSession(userID: userA)))

        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            if request.url?.path == "/rest/v1/rpc/garmin_enqueue_plan" {
                return try AuthURLProtocolStub.response(
                    for: request,
                    json: #"{"status":"queued","planId":"20000000-0000-4000-8000-000000000001","planRevision":1,"planStatus":"pending"}"#
                )
            }
            let authorization = request.value(forHTTPHeaderField: "Authorization")
            let device = authorization == "Bearer access-\(userA)" ? deviceA : deviceB
            let name = device == deviceA ? "Watch A" : "Watch B"
            return try AuthURLProtocolStub.response(
                for: request,
                json: """
                {"devices":[{"id":"\(device)","display_name":"\(name)","created_at":"2026-07-14T01:00:00Z","last_seen_at":null,"binding_version":2,"token_revision":1}]}
                """
            )
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        try await garmin.refreshDevices()
        try garmin.selectDevice(try XCTUnwrap(garmin.availableDevices.first))
        XCTAssertEqual(garmin.selectedDevice?.deviceID, deviceA)

        try auth.installSessionForTesting(.cloud(cloudSession(userID: userB)))
        let clearedAfterAccountSwitch = await waitUntil { garmin.selectedDevice == nil }
        XCTAssertTrue(clearedAfterAccountSwitch)
        let requestCountBeforeBlockedSubmit = recorder.requests.count
        do {
            try await garmin.submit(
                plan: garminPlan(setCount: 1),
                clientRequestID: requestB
            )
            XCTFail("Account B must not reuse account A's selected device.")
        } catch GarminCloudError.pairingRequired {
            // Expected.
        } catch {
            XCTFail("Unexpected account-isolation error: \(error)")
        }
        XCTAssertEqual(recorder.requests.count, requestCountBeforeBlockedSubmit)

        try await garmin.refreshDevices()
        try garmin.selectDevice(try XCTUnwrap(garmin.availableDevices.first))
        try await garmin.submit(
            plan: garminPlan(setCount: 1),
            clientRequestID: requestB
        )
        XCTAssertEqual(garmin.selectedDevice?.deviceID, deviceB)

        try auth.installSessionForTesting(.cloud(cloudSession(userID: userA)))
        let restoredAccountABinding = await waitUntil {
            garmin.selectedDevice?.deviceID == deviceA
        }
        XCTAssertTrue(restoredAccountABinding)
        try await garmin.submit(
            plan: garminPlan(setCount: 1),
            clientRequestID: requestA
        )

        let planRequests = recorder.requests.filter {
            $0.url?.path == "/rest/v1/rpc/garmin_enqueue_plan"
        }
        XCTAssertEqual(planRequests.count, 2)
        let planRows = try planRequests.map { request in
            try XCTUnwrap(
                JSONSerialization.jsonObject(with: try XCTUnwrap(request.httpBody)) as? [String: Any]
            )
        }
        XCTAssertEqual(planRequests[0].value(forHTTPHeaderField: "Authorization"), "Bearer access-\(userB)")
        XCTAssertEqual(planRows[0]["p_device_id"] as? String, deviceB)
        XCTAssertEqual(planRows[0]["p_client_request_id"] as? String, requestB.uuidString.lowercased())
        XCTAssertEqual(planRequests[1].value(forHTTPHeaderField: "Authorization"), "Bearer access-\(userA)")
        XCTAssertEqual(planRows[1]["p_device_id"] as? String, deviceA)
        XCTAssertEqual(planRows[1]["p_client_request_id"] as? String, requestA.uuidString.lowercased())
    }

    func testLateGarminCreateRevokesWithOriginalAccountAndCannotBindReplacement() async throws {
        let userA = "00000000-0000-4000-8000-0000000000a1"
        let userB = "00000000-0000-4000-8000-0000000000b2"
        let recorder = AuthRequestRecorder()
        let started = expectation(description: "Garmin create started")
        let release = DispatchSemaphore(value: 0)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: temporaryDefaults(named: "garmin-stale-create")
        )
        let bindingKeychain = InMemoryKeychainStore()
        let bindingStore = GarminDeviceBindingStore(keychain: bindingKeychain)
        let garmin = GarminCloudService(
            auth: auth,
            urlSession: urlSession,
            bindingStore: bindingStore
        )
        try auth.installSessionForTesting(.cloud(cloudSession(userID: userA)))

        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            let body = try XCTUnwrap(
                JSONSerialization.jsonObject(with: try XCTUnwrap(request.httpBody)) as? [String: Any]
            )
            if body["action"] as? String == "createDeviceIdempotent" {
                started.fulfill()
                _ = release.wait(timeout: .now() + 5)
                let createRequestID = try XCTUnwrap(body["requestId"] as? String)
                let deviceID = try XCTUnwrap(body["deviceId"] as? String)
                let rawToken = try XCTUnwrap(body["deviceNonce"] as? String)
                let capability = garminTestV3Capability(deviceID: deviceID, nonce: rawToken)
                return try AuthURLProtocolStub.response(
                    for: request,
                    json: """
                    {"status":"created","requestId":"\(createRequestID)","device":{"id":"\(deviceID)","device_token":"\(capability)","display_name":"Watch A","created_at":"2026-07-14T01:00:00Z","last_seen_at":null,"binding_version":2,"token_revision":1},"capabilityVersion":3}
                    """
                )
            }
            XCTAssertEqual(body["action"] as? String, "revokeDevice")
            let createBody = try XCTUnwrap(
                JSONSerialization.jsonObject(
                    with: try XCTUnwrap(recorder.requests.first?.httpBody)
                ) as? [String: Any]
            )
            XCTAssertEqual(body["deviceId"] as? String, createBody["deviceId"] as? String)
            return try AuthURLProtocolStub.response(for: request, json: #"{"status":"revoked"}"#)
        }
        defer {
            release.signal()
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        let pending = Task { try await garmin.createDevice(displayName: "Watch A") }
        await fulfillment(of: [started], timeout: 2)
        try auth.installSessionForTesting(.cloud(cloudSession(userID: userB)))
        release.signal()

        do {
            _ = try await pending.value
            XCTFail("A late create response must not bind a replacement account.")
        } catch AuthServiceError.sessionChanged {
            // Expected.
        } catch {
            XCTFail("Unexpected stale-create error: \(error)")
        }

        XCTAssertNil(garmin.selectedDevice)
        XCTAssertNil(try bindingStore.binding(for: userA))
        XCTAssertNil(try bindingStore.binding(for: userB))
        XCTAssertNil(try bindingStore.pendingRevocation(for: userA))
        XCTAssertNil(try bindingStore.pendingCreation(for: userA))
        let createBody = try XCTUnwrap(
            JSONSerialization.jsonObject(
                with: try XCTUnwrap(recorder.requests.first?.httpBody)
            ) as? [String: Any]
        )
        let rawToken = try XCTUnwrap(createBody["deviceNonce"] as? String)
        XCTAssertFalse(bindingKeychain.allData.contains {
            String(decoding: $0, as: UTF8.self).contains(rawToken)
        })
        let revokeRequest = try XCTUnwrap(recorder.requests.last)
        XCTAssertEqual(revokeRequest.value(forHTTPHeaderField: "Authorization"), "Bearer access-\(userA)")
    }

    func testGarminBindingSaveFailureRevokesUnseenTokenAndClearsPendingRecovery() async throws {
        let userID = "00000000-0000-4000-8000-0000000000a1"
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: temporaryDefaults(named: "garmin-binding-failure")
        )
        let bindingKeychain = InMemoryKeychainStore()
        bindingKeychain.accountsThatFailSave = ["selected-device-v2.\(userID)"]
        let bindingStore = GarminDeviceBindingStore(keychain: bindingKeychain)
        let garmin = GarminCloudService(
            auth: auth,
            urlSession: urlSession,
            bindingStore: bindingStore
        )
        try auth.installSessionForTesting(.cloud(cloudSession(userID: userID)))

        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            let body = try XCTUnwrap(
                JSONSerialization.jsonObject(with: try XCTUnwrap(request.httpBody)) as? [String: Any]
            )
            if body["action"] as? String == "createDeviceIdempotent" {
                let createRequestID = try XCTUnwrap(body["requestId"] as? String)
                let deviceID = try XCTUnwrap(body["deviceId"] as? String)
                let rawToken = try XCTUnwrap(body["deviceNonce"] as? String)
                let capability = garminTestV3Capability(deviceID: deviceID, nonce: rawToken)
                return try AuthURLProtocolStub.response(
                    for: request,
                    json: """
                    {"status":"created","requestId":"\(createRequestID)","device":{"id":"\(deviceID)","device_token":"\(capability)","display_name":"Watch","created_at":"2026-07-14T01:00:00Z","last_seen_at":null,"binding_version":2,"token_revision":1},"capabilityVersion":3}
                    """
                )
            }
            XCTAssertEqual(body["action"] as? String, "revokeDevice")
            let createBody = try XCTUnwrap(
                JSONSerialization.jsonObject(
                    with: try XCTUnwrap(recorder.requests.first?.httpBody)
                ) as? [String: Any]
            )
            XCTAssertEqual(body["deviceId"] as? String, createBody["deviceId"] as? String)
            return try AuthURLProtocolStub.response(for: request, json: #"{"status":"revoked"}"#)
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        do {
            _ = try await garmin.createDevice(displayName: "Watch")
            XCTFail("The raw token must not be exposed when durable binding storage fails.")
        } catch GarminCloudError.bindingPersistenceFailed {
            // Expected.
        } catch {
            XCTFail("Unexpected binding-persistence error: \(error)")
        }

        XCTAssertNil(garmin.selectedDevice)
        XCTAssertNil(try bindingStore.binding(for: userID))
        XCTAssertNil(try bindingStore.pendingRevocation(for: userID))
        XCTAssertNil(try bindingStore.pendingCreation(for: userID))
        XCTAssertEqual(recorder.requests.count, 2)
        let createBody = try XCTUnwrap(
            JSONSerialization.jsonObject(
                with: try XCTUnwrap(recorder.requests.first?.httpBody)
            ) as? [String: Any]
        )
        let rawToken = try XCTUnwrap(createBody["deviceNonce"] as? String)
        XCTAssertFalse(bindingKeychain.allData.contains {
            String(decoding: $0, as: UTF8.self).contains(rawToken)
        })
    }

    func testGarminTokenRotationRetriesNonObject5xxWithSameEphemeralCSPRNGToken() async throws {
        let userID = "00000000-0000-4000-8000-0000000000a1"
        let deviceID = "00000000-0000-4000-8000-0000000000d1"
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: temporaryDefaults(named: "garmin-rotation-retry")
        )
        let bindingKeychain = InMemoryKeychainStore()
        let garmin = GarminCloudService(
            auth: auth,
            urlSession: urlSession,
            bindingStore: GarminDeviceBindingStore(keychain: bindingKeychain)
        )
        try auth.installSessionForTesting(.cloud(cloudSession(userID: userID)))

        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            let body = try XCTUnwrap(
                JSONSerialization.jsonObject(with: try XCTUnwrap(request.httpBody)) as? [String: Any]
            )
            if body["action"] as? String == "listDevices" {
                return try AuthURLProtocolStub.response(
                    for: request,
                    json: """
                    {"devices":[{"id":"\(deviceID)","display_name":"Watch","created_at":"2026-07-14T01:00:00Z","last_seen_at":null,"binding_version":2,"token_revision":7}]}
                    """
                )
            }

            XCTAssertEqual(body["action"] as? String, "rotateDeviceToken")
            XCTAssertEqual(body["deviceId"] as? String, deviceID)
            XCTAssertEqual(body["expectedTokenRevision"] as? Int, 7)
            XCTAssertEqual(body["capabilityVersion"] as? Int, 3)
            XCTAssertNil(body["replacementToken"])
            let replacement = try XCTUnwrap(body["replacementNonce"] as? String)
            let rotationCount = recorder.requests.filter { request in
                guard let data = request.httpBody,
                      let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
                else { return false }
                return object["action"] as? String == "rotateDeviceToken"
            }.count
            if rotationCount == 1 {
                return try AuthURLProtocolStub.response(
                    for: request,
                    statusCode: 500,
                    json: #"["Temporary gateway failure"]"#
                )
            }
            return try AuthURLProtocolStub.response(
                for: request,
                json: """
                {"status":"already_rotated","device":{"id":"\(deviceID)","device_token":"\(garminTestV3Capability(deviceID: deviceID, nonce: replacement))","display_name":"Watch","created_at":"2026-07-14T01:00:00Z","last_seen_at":null,"binding_version":2,"token_revision":8},"capabilityVersion":3}
                """
            )
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        try await garmin.refreshDevices()
        try garmin.selectDevice(try XCTUnwrap(garmin.availableDevices.first))
        let credential = try await garmin.rotateSelectedDeviceToken()

        XCTAssertEqual(credential.id, deviceID)
        XCTAssertEqual(credential.deviceToken.utf8.count, 234)
        XCTAssertNotNil(
            credential.deviceToken.range(
                of: #"^g3\.[0-9a-f]{64}\.[0-9a-f-]{36}\.[0-9a-f]{64}\.[0-9a-f]{64}$"#,
                options: .regularExpression
            )
        )
        let rotationBodies = try recorder.requests.compactMap { request -> [String: Any]? in
            guard let data = request.httpBody,
                  let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  object["action"] as? String == "rotateDeviceToken" else {
                return nil
            }
            return object
        }
        XCTAssertEqual(rotationBodies.count, 2)
        XCTAssertEqual(
            rotationBodies[0]["replacementNonce"] as? String,
            rotationBodies[1]["replacementNonce"] as? String
        )
        XCTAssertEqual(garmin.availableDevices.first?.tokenRevision, 8)
        XCTAssertFalse(bindingKeychain.allData.contains {
            String(decoding: $0, as: UTF8.self).contains(credential.deviceToken)
        })
    }

    func testGarminRotationRejectsWrongNonceDeviceAndMalformedV3Capabilities() async throws {
        let userID = "00000000-0000-4000-8000-0000000000a1"
        let deviceID = "00000000-0000-4000-8000-0000000000d1"
        let wrongDeviceID = "00000000-0000-4000-8000-0000000000d2"
        let wrongNonce = String(repeating: "d", count: 64)
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: temporaryDefaults(named: "garmin-rotation-v3-validation")
        )
        let bindingStore = GarminDeviceBindingStore(keychain: InMemoryKeychainStore())
        let garmin = GarminCloudService(
            auth: auth,
            urlSession: urlSession,
            bindingStore: bindingStore
        )
        try auth.installSessionForTesting(.cloud(cloudSession(userID: userID)))

        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            let body = try garminRequestBody(request)
            if body["action"] as? String == "listDevices" {
                return try AuthURLProtocolStub.response(
                    for: request,
                    json: """
                    {"devices":[{"id":"\(deviceID)","display_name":"Watch","created_at":"2026-07-14T01:00:00Z","last_seen_at":null,"binding_version":2,"token_revision":7}]}
                    """
                )
            }

            XCTAssertEqual(body["action"] as? String, "rotateDeviceToken")
            XCTAssertEqual(body["deviceId"] as? String, deviceID)
            XCTAssertEqual(body["expectedTokenRevision"] as? Int, 7)
            XCTAssertEqual(body["capabilityVersion"] as? Int, 3)
            XCTAssertNil(body["replacementToken"])
            let requestedNonce = try XCTUnwrap(body["replacementNonce"] as? String)
            let mismatchedNonce = requestedNonce == wrongNonce
                ? String(repeating: "c", count: 64)
                : wrongNonce
            let rotationCount = recorder.requests.count - 1
            let responseDeviceID: String
            let capability: String
            switch rotationCount {
            case 1:
                responseDeviceID = deviceID
                capability = garminTestV3Capability(deviceID: deviceID, nonce: mismatchedNonce)
            case 2:
                responseDeviceID = wrongDeviceID
                capability = garminTestV3Capability(
                    deviceID: wrongDeviceID,
                    nonce: requestedNonce
                )
            case 3:
                responseDeviceID = deviceID
                capability = garminTestV3Capability(
                    deviceID: wrongDeviceID,
                    nonce: requestedNonce
                )
            case 4:
                responseDeviceID = deviceID
                capability = garminTestV3Capability(
                    deviceID: deviceID,
                    nonce: requestedNonce
                ) + ".extra"
            case 5:
                responseDeviceID = deviceID
                capability = garminTestV3Capability(
                    deviceID: deviceID,
                    nonce: requestedNonce,
                    tag: String(repeating: "B", count: 64)
                )
            case 6:
                responseDeviceID = deviceID
                capability = garminTestV3Capability(
                    deviceID: deviceID,
                    nonce: requestedNonce,
                    accountBinding: String(repeating: "c", count: 64)
                )
            default:
                responseDeviceID = deviceID
                capability = requestedNonce
            }
            return try AuthURLProtocolStub.response(
                for: request,
                json: """
                {"status":"already_rotated","device":{"id":"\(responseDeviceID)","device_token":"\(capability)","display_name":"Watch","created_at":"2026-07-14T01:00:00Z","last_seen_at":null,"binding_version":2,"token_revision":8},"capabilityVersion":3}
                """
            )
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        try await garmin.refreshDevices()
        try garmin.selectDevice(try XCTUnwrap(garmin.availableDevices.first))
        for _ in 0..<7 {
            do {
                _ = try await garmin.rotateSelectedDeviceToken()
                XCTFail("A mismatched, malformed, or downgraded rotation response must fail closed.")
            } catch GarminCloudError.invalidResponse {
                // Expected.
            } catch {
                XCTFail("Unexpected v3 rotation validation error: \(error)")
            }
        }

        XCTAssertEqual(recorder.requests.count, 8)
        XCTAssertEqual(garmin.selectedDevice?.deviceID, deviceID)
        XCTAssertEqual(garmin.availableDevices.first?.tokenRevision, 7)
        XCTAssertEqual(try bindingStore.binding(for: userID)?.deviceID, deviceID)
    }

    func testGarminRotationConflictRefreshesRevisionWithoutExposingReplacementToken() async throws {
        let userID = "00000000-0000-4000-8000-0000000000a1"
        let deviceID = "00000000-0000-4000-8000-0000000000d1"
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: temporaryDefaults(named: "garmin-rotation-conflict")
        )
        let bindingKeychain = InMemoryKeychainStore()
        let garmin = GarminCloudService(
            auth: auth,
            urlSession: urlSession,
            bindingStore: GarminDeviceBindingStore(keychain: bindingKeychain)
        )
        try auth.installSessionForTesting(.cloud(cloudSession(userID: userID)))

        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            let body = try XCTUnwrap(
                JSONSerialization.jsonObject(with: try XCTUnwrap(request.httpBody)) as? [String: Any]
            )
            if body["action"] as? String == "rotateDeviceToken" {
                return try AuthURLProtocolStub.response(
                    for: request,
                    statusCode: 409,
                    json: #"{"error":"Device token rotation conflict","status":"conflict","tokenRevision":8}"#
                )
            }
            let listCount = recorder.requests.filter { request in
                guard let data = request.httpBody,
                      let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
                else { return false }
                return object["action"] as? String == "listDevices"
            }.count
            let revision = listCount == 1 ? 7 : 8
            return try AuthURLProtocolStub.response(
                for: request,
                json: """
                {"devices":[{"id":"\(deviceID)","display_name":"Watch","created_at":"2026-07-14T01:00:00Z","last_seen_at":null,"binding_version":2,"token_revision":\(revision)}]}
                """
            )
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        try await garmin.refreshDevices()
        try garmin.selectDevice(try XCTUnwrap(garmin.availableDevices.first))
        do {
            _ = try await garmin.rotateSelectedDeviceToken()
            XCTFail("A stale token revision must not return a replacement token.")
        } catch GarminCloudError.rotationConflict {
            // Expected.
        } catch {
            XCTFail("Unexpected rotation-conflict error: \(error)")
        }

        XCTAssertEqual(garmin.availableDevices.first?.tokenRevision, 8)
        XCTAssertEqual(garmin.selectedDevice?.deviceID, deviceID)
        let attemptedToken = try XCTUnwrap(
            recorder.requests.compactMap { request -> String? in
                guard let data = request.httpBody,
                      let body = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      body["action"] as? String == "rotateDeviceToken" else {
                    return nil
                }
                return body["replacementNonce"] as? String
            }.first
        )
        XCTAssertFalse(bindingKeychain.allData.contains {
            String(decoding: $0, as: UTF8.self).contains(attemptedToken)
        })
    }

    func testLateGarminRotationConflictDoesNotRepublishDeviceListAfterAccountSwitch() async throws {
        let userA = "00000000-0000-4000-8000-0000000000a1"
        let userB = "00000000-0000-4000-8000-0000000000b2"
        let deviceA = "00000000-0000-4000-8000-0000000000d1"
        let rotationStarted = expectation(description: "Garmin rotation started")
        let releaseRotation = DispatchSemaphore(value: 0)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: temporaryDefaults(named: "garmin-late-rotation-conflict")
        )
        let garmin = GarminCloudService(
            auth: auth,
            urlSession: urlSession,
            bindingStore: GarminDeviceBindingStore(keychain: InMemoryKeychainStore())
        )
        try auth.installSessionForTesting(.cloud(cloudSession(userID: userA)))

        AuthURLProtocolStub.handler = { request in
            let body = try XCTUnwrap(
                JSONSerialization.jsonObject(with: try XCTUnwrap(request.httpBody)) as? [String: Any]
            )
            if body["action"] as? String == "listDevices" {
                return try AuthURLProtocolStub.response(
                    for: request,
                    json: """
                    {"devices":[{"id":"\(deviceA)","display_name":"Watch A","created_at":"2026-07-14T01:00:00Z","last_seen_at":null,"binding_version":2,"token_revision":7}]}
                    """
                )
            }

            XCTAssertEqual(body["action"] as? String, "rotateDeviceToken")
            XCTAssertEqual(body["deviceId"] as? String, deviceA)
            rotationStarted.fulfill()
            _ = releaseRotation.wait(timeout: .now() + 5)
            return try AuthURLProtocolStub.response(
                for: request,
                statusCode: 409,
                json: #"{"error":"Device token rotation conflict","status":"conflict","tokenRevision":8}"#
            )
        }
        defer {
            releaseRotation.signal()
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        try await garmin.refreshDevices()
        try garmin.selectDevice(try XCTUnwrap(garmin.availableDevices.first))

        var deviceListEmissions = [[GarminDeviceSummary]]()
        let deviceListSubscription = garmin.$availableDevices
            .dropFirst()
            .sink { deviceListEmissions.append($0) }

        let pendingRotation = Task {
            try await garmin.rotateSelectedDeviceToken()
        }
        await fulfillment(of: [rotationStarted], timeout: 2)

        try auth.installSessionForTesting(.cloud(cloudSession(userID: userB)))
        XCTAssertEqual(deviceListEmissions.count, 1)
        XCTAssertTrue(try XCTUnwrap(deviceListEmissions.first).isEmpty)
        releaseRotation.signal()

        do {
            _ = try await pendingRotation.value
            XCTFail("A late rotation conflict must not succeed after an account switch.")
        } catch GarminCloudError.rotationConflict {
            // Expected. The stale account's refresh must not publish any device list.
        } catch {
            XCTFail("Unexpected late rotation-conflict error: \(error)")
        }

        XCTAssertEqual(deviceListEmissions.count, 1)
        XCTAssertTrue(try XCTUnwrap(deviceListEmissions.first).isEmpty)
        withExtendedLifetime(deviceListSubscription) {}
    }

    func testGarminStreamingTransportRejectsResponseAbove256KiB() async throws {
        let userID = "00000000-0000-4000-8000-0000000000a1"
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: temporaryDefaults(named: "garmin-response-limit")
        )
        let garmin = GarminCloudService(
            auth: auth,
            urlSession: urlSession,
            bindingStore: GarminDeviceBindingStore(keychain: InMemoryKeychainStore())
        )
        try auth.installSessionForTesting(.cloud(cloudSession(userID: userID)))

        AuthURLProtocolStub.handler = { request in
            let url = try XCTUnwrap(request.url)
            let response = try XCTUnwrap(
                HTTPURLResponse(
                    url: url,
                    statusCode: 200,
                    httpVersion: "HTTP/1.1",
                    headerFields: ["Content-Type": "application/json"]
                )
            )
            return (response, Data(repeating: 0x61, count: 256 * 1_024 + 1))
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        do {
            try await garmin.refreshDevices()
            XCTFail("An oversized response must be cancelled before JSON parsing.")
        } catch GarminCloudError.invalidResponse {
            // Expected.
        } catch {
            XCTFail("Unexpected response-limit error: \(error)")
        }
        XCTAssertFalse(garmin.isWorking)
        XCTAssertTrue(garmin.availableDevices.isEmpty)
    }

    func testFailedKeychainDeletionCannotResurrectSessionAfterRelaunch() throws {
        let keychain = InMemoryKeychainStore()
        let defaults = temporaryDefaults(named: "keychain-delete")
        let cloud = cloudSession(userID: "keychain-user")
        try keychain.save(
            JSONEncoder().encode(AppAccountSession.cloud(cloud)),
            account: "current-session"
        )
        let auth = AuthService(keychain: keychain, defaults: defaults)
        XCTAssertEqual(auth.session?.cloud?.userID, cloud.userID)
        XCTAssertFalse(auth.needsPasswordUpdate)

        keychain.accountsThatFailDeletion = ["current-session"]
        XCTAssertThrowsError(try auth.clearSession())
        XCTAssertNil(auth.session)

        let relaunched = AuthService(keychain: keychain, defaults: defaults)
        XCTAssertNil(relaunched.session)
        keychain.accountsThatFailDeletion = []
        try relaunched.clearSession()

        let cleanedRelaunch = AuthService(keychain: keychain, defaults: defaults)
        XCTAssertNil(cleanedRelaunch.session)
        XCTAssertNil(try keychain.read(account: "current-session"))
    }

    func testPendingCloudSessionDeletionBlocksOfflineCommitAndResumeAcrossRelaunch() throws {
        let keychain = InMemoryKeychainStore()
        let defaults = temporaryDefaults(named: "pending-cloud-delete-blocks-offline")
        let auth = AuthService(keychain: keychain, defaults: defaults)

        try auth.continueOffline(displayName: "Saved Local")
        let savedProfile = try XCTUnwrap(auth.savedLocalProfiles.first)
        try auth.clearSession()
        try auth.installSessionForTesting(.cloud(cloudSession(userID: "stale-cloud-user")))

        keychain.accountsThatFailDeletion = ["current-session"]
        XCTAssertThrowsError(try auth.clearSession())
        XCTAssertNil(auth.session)
        XCTAssertNotNil(try keychain.read(account: "current-session"))
        XCTAssertTrue(defaults.bool(forKey: "gymapp.auth.pending-secure-session-deletion"))

        let profilesBeforeBlockedAttempts = auth.savedLocalProfiles
        XCTAssertThrowsError(try auth.continueOffline(displayName: "Fresh Local")) { error in
            guard case AuthServiceError.secureSessionCleanupPending = error else {
                return XCTFail("Expected secureSessionCleanupPending, got \(error)")
            }
        }
        XCTAssertThrowsError(try auth.continueOffline(profileID: savedProfile.id)) { error in
            guard case AuthServiceError.secureSessionCleanupPending = error else {
                return XCTFail("Expected secureSessionCleanupPending, got \(error)")
            }
        }
        XCTAssertNil(auth.session)
        XCTAssertEqual(auth.savedLocalProfiles, profilesBeforeBlockedAttempts)
        XCTAssertNotNil(try keychain.read(account: "current-session"))
        XCTAssertTrue(defaults.bool(forKey: "gymapp.auth.pending-secure-session-deletion"))

        let blockedRelaunch = AuthService(keychain: keychain, defaults: defaults)
        XCTAssertNil(blockedRelaunch.session)
        XCTAssertEqual(blockedRelaunch.savedLocalProfiles, profilesBeforeBlockedAttempts)
        XCTAssertNotNil(try keychain.read(account: "current-session"))
        XCTAssertTrue(defaults.bool(forKey: "gymapp.auth.pending-secure-session-deletion"))
        XCTAssertThrowsError(try blockedRelaunch.continueOffline(profileID: savedProfile.id)) { error in
            guard case AuthServiceError.secureSessionCleanupPending = error else {
                return XCTFail("Expected secureSessionCleanupPending, got \(error)")
            }
        }

        keychain.accountsThatFailDeletion = []
        let recoveredRelaunch = AuthService(keychain: keychain, defaults: defaults)
        XCTAssertNil(recoveredRelaunch.session)
        XCTAssertNil(try keychain.read(account: "current-session"))
        XCTAssertFalse(defaults.bool(forKey: "gymapp.auth.pending-secure-session-deletion"))
        try recoveredRelaunch.continueOffline(profileID: savedProfile.id)
        XCTAssertEqual(
            recoveredRelaunch.session,
            .local(id: savedProfile.id, displayName: savedProfile.displayName)
        )
        XCTAssertNil(try keychain.read(account: "current-session"))
        XCTAssertEqual(
            AuthService(keychain: keychain, defaults: defaults).session,
            .local(id: savedProfile.id, displayName: savedProfile.displayName)
        )
    }

    func testUnknownLegacySessionSlotBlocksOfflineCommitAndSchedulesCleanup() throws {
        let keychain = InMemoryKeychainStore()
        let defaults = temporaryDefaults(named: "unknown-legacy-session-blocks-offline")
        try keychain.save(Data("not-a-session".utf8), account: "current-session")
        let auth = AuthService(keychain: keychain, defaults: defaults)

        XCTAssertNil(auth.session)
        keychain.accountsThatFailDeletion = ["current-session"]
        XCTAssertThrowsError(try auth.continueOffline(displayName: "Local")) { error in
            guard case AuthServiceError.secureSessionCleanupPending = error else {
                return XCTFail("Expected secureSessionCleanupPending, got \(error)")
            }
        }
        XCTAssertNil(auth.session)
        XCTAssertTrue(auth.savedLocalProfiles.isEmpty)
        XCTAssertNil(try keychain.read(account: "local-profile-index-v1"))
        XCTAssertNotNil(try keychain.read(account: "current-session"))
        XCTAssertTrue(defaults.bool(forKey: "gymapp.auth.pending-secure-session-deletion"))
    }

    func testStaleSessionSlotAndMarkerAreClearedInPlaceSoOfflineEntryProceeds() throws {
        let keychain = InMemoryKeychainStore()
        let defaults = temporaryDefaults(named: "stale-slot-offline-retry")
        try keychain.save(Data("not-a-session".utf8), account: "current-session")
        defaults.set(true, forKey: "gymapp.auth.pending-secure-session-deletion")
        let auth = AuthService(keychain: keychain, defaults: defaults)
        // Simulate a marker left behind after launch cleanup (e.g. earlier failed delete).
        try keychain.save(Data("not-a-session".utf8), account: "current-session")
        defaults.set(true, forKey: "gymapp.auth.pending-secure-session-deletion")

        try auth.continueOffline(displayName: "Local")

        XCTAssertEqual(auth.session?.storageKey.hasPrefix("local_"), true)
        XCTAssertNil(try keychain.read(account: "current-session"))
        XCTAssertFalse(defaults.bool(forKey: "gymapp.auth.pending-secure-session-deletion"))
    }

    func testOccupiedSlotWithoutMarkerIsClearedInPlaceAndOfflineEntryProceeds() throws {
        let keychain = InMemoryKeychainStore()
        let defaults = temporaryDefaults(named: "occupied-slot-no-marker")
        try keychain.save(Data("not-a-session".utf8), account: "current-session")
        let auth = AuthService(keychain: keychain, defaults: defaults)
        XCTAssertNil(auth.session)
        XCTAssertFalse(defaults.bool(forKey: "gymapp.auth.pending-secure-session-deletion"))

        try auth.continueOffline(displayName: "Local")

        XCTAssertEqual(auth.session?.storageKey.hasPrefix("local_"), true)
        XCTAssertNil(try keychain.read(account: "current-session"))
        XCTAssertFalse(defaults.bool(forKey: "gymapp.auth.pending-secure-session-deletion"))
    }

    func testCloudSlotWithPendingAccountDeletionIsClearedAndPendingRecordUntouched() throws {
        let keychain = InMemoryKeychainStore()
        let defaults = temporaryDefaults(named: "cloud-slot-pending-account-deletion")
        let cloud = cloudSession(userID: "pending-delete-user")
        try keychain.save(
            JSONEncoder().encode(AppAccountSession.cloud(cloud)),
            account: "current-session"
        )
        let pendingKey = AppAccountSession.cloud(cloud).storageKey
        try PendingAccountDeletionStore.begin(pendingKey, defaults: defaults)
        let auth = AuthService(keychain: keychain, defaults: defaults)
        XCTAssertNil(auth.session)
        XCTAssertNotNil(try keychain.read(account: "current-session"))

        try auth.continueOffline(displayName: "Local")

        XCTAssertEqual(auth.session?.storageKey.hasPrefix("local_"), true)
        XCTAssertNil(try keychain.read(account: "current-session"))
        XCTAssertEqual(
            defaults.string(forKey: "gymapp.pending-account-deletion-storage-key"),
            pendingKey
        )
        XCTAssertFalse(defaults.bool(forKey: "gymapp.auth.pending-secure-session-deletion"))
    }

    func testInPlaceSlotCleanupKeepsSavedLocalProfilesAndActivatesNewProfileAcrossRelaunch() throws {
        let keychain = InMemoryKeychainStore()
        let defaults = temporaryDefaults(named: "in-place-cleanup-keeps-profiles")
        let seed = AuthService(keychain: keychain, defaults: defaults)
        try seed.continueOffline(displayName: "Saved")
        let saved = try XCTUnwrap(seed.savedLocalProfiles.first)
        try seed.clearSession()
        try keychain.save(Data("not-a-session".utf8), account: "current-session")
        let auth = AuthService(keychain: keychain, defaults: defaults)
        XCTAssertNil(auth.session)

        try auth.continueOffline(displayName: "Fresh")

        let fresh = try XCTUnwrap(auth.savedLocalProfiles.first { $0.displayName == "Fresh" })
        XCTAssertEqual(auth.savedLocalProfiles.count, 2)
        XCTAssertTrue(auth.savedLocalProfiles.contains(saved))
        XCTAssertEqual(auth.session, .local(id: fresh.id, displayName: fresh.displayName))
        XCTAssertNil(try keychain.read(account: "current-session"))

        let relaunched = AuthService(keychain: keychain, defaults: defaults)
        XCTAssertEqual(relaunched.session, .local(id: fresh.id, displayName: fresh.displayName))
        XCTAssertEqual(relaunched.savedLocalProfiles.count, 2)
        XCTAssertTrue(relaunched.savedLocalProfiles.contains(saved))
    }

    func testPendingAuthTransactionSlotIsDeletedByInPlaceCleanup() throws {
        let keychain = InMemoryKeychainStore()
        let defaults = temporaryDefaults(named: "in-place-cleanup-auth-transaction")
        try keychain.save(Data("not-a-session".utf8), account: "current-session")
        let auth = AuthService(keychain: keychain, defaults: defaults)
        try keychain.save(Data("stale-transaction".utf8), account: "pending-auth-transaction")
        try keychain.save(Data("not-a-session".utf8), account: "current-session")

        try auth.continueOffline(displayName: "Local")

        XCTAssertNil(try keychain.read(account: "pending-auth-transaction"))
        XCTAssertNil(try keychain.read(account: "current-session"))
        XCTAssertFalse(defaults.bool(forKey: "gymapp.auth.pending-secure-session-deletion"))
    }

    func testFailedAuthTransactionDeletionKeepsOfflineEntryBlockedAndMarkerSet() throws {
        let keychain = InMemoryKeychainStore()
        let defaults = temporaryDefaults(named: "in-place-cleanup-transaction-delete-fails")
        try keychain.save(Data("not-a-session".utf8), account: "current-session")
        let auth = AuthService(keychain: keychain, defaults: defaults)
        try keychain.save(Data("stale-transaction".utf8), account: "pending-auth-transaction")
        try keychain.save(Data("not-a-session".utf8), account: "current-session")
        keychain.accountsThatFailDeletion = ["pending-auth-transaction"]

        XCTAssertThrowsError(try auth.continueOffline(displayName: "Local")) { error in
            guard case AuthServiceError.secureSessionCleanupPending = error else {
                return XCTFail("Expected secureSessionCleanupPending, got \(error)")
            }
        }
        XCTAssertNil(auth.session)
        XCTAssertTrue(auth.savedLocalProfiles.isEmpty)
        XCTAssertNotNil(try keychain.read(account: "pending-auth-transaction"))
        XCTAssertTrue(defaults.bool(forKey: "gymapp.auth.pending-secure-session-deletion"))
    }

    func testPendingLocalDeletionHidesAndRejectsExactProfileAcrossRelaunch() throws {
        let keychain = InMemoryKeychainStore()
        let defaults = temporaryDefaults(named: "pending-local-profile-resume")
        let auth = AuthService(keychain: keychain, defaults: defaults)
        try auth.continueOffline(displayName: "Pending")
        let pending = try XCTUnwrap(auth.savedLocalProfiles.first)
        try auth.clearSession()
        try auth.continueOffline(displayName: "Available")
        let available = try XCTUnwrap(auth.savedLocalProfiles.last)
        try auth.clearSession()

        try PendingAccountDeletionStore.begin(
            "local_\(pending.id)",
            defaults: defaults
        )
        auth.pendingAccountDeletionStateDidChange()
        XCTAssertEqual(auth.savedLocalProfiles, [available])
        let indexBeforeRejectedResume = try keychain.read(account: "local-profile-index-v1")
        XCTAssertThrowsError(try auth.continueOffline(profileID: pending.id)) { error in
            guard case AuthServiceError.localProfileNotFound = error else {
                return XCTFail("Expected localProfileNotFound, got \(error)")
            }
        }
        XCTAssertNil(auth.session)
        XCTAssertEqual(
            try keychain.read(account: "local-profile-index-v1"),
            indexBeforeRejectedResume
        )

        let relaunched = AuthService(keychain: keychain, defaults: defaults)
        XCTAssertNil(relaunched.session)
        XCTAssertEqual(relaunched.savedLocalProfiles, [available])
        XCTAssertThrowsError(try relaunched.continueOffline(profileID: pending.id))
        try relaunched.continueOffline(profileID: available.id)
        XCTAssertEqual(
            relaunched.session,
            .local(id: available.id, displayName: available.displayName)
        )
    }

    func testPendingDeletionRecordIsIdempotentForExactOwnerAndCannotBeReplaced() throws {
        let defaults = temporaryDefaults(named: "pending-delete-owner-binding")
        let ownerA = "local_\(UUID().uuidString.lowercased())"
        let ownerB = "local_\(UUID().uuidString.lowercased())"
        try PendingAccountDeletionStore.begin(ownerA, defaults: defaults)
        try PendingAccountDeletionStore.begin(ownerA, defaults: defaults)

        XCTAssertThrowsError(try PendingAccountDeletionStore.begin(ownerB, defaults: defaults)) {
            error in
            guard case AuthServiceError.accountDeletionCleanupPending = error else {
                return XCTFail("Expected accountDeletionCleanupPending, got \(error)")
            }
        }
        XCTAssertEqual(
            defaults.string(forKey: "gymapp.pending-account-deletion-storage-key"),
            ownerA
        )
        XCTAssertFalse(PendingAccountDeletionStore.clearExact(ownerB, defaults: defaults))
        XCTAssertEqual(
            defaults.string(forKey: "gymapp.pending-account-deletion-storage-key"),
            ownerA
        )
        XCTAssertTrue(PendingAccountDeletionStore.clearExact(ownerA, defaults: defaults))
        try PendingAccountDeletionStore.begin(ownerB, defaults: defaults)
        XCTAssertEqual(
            defaults.string(forKey: "gymapp.pending-account-deletion-storage-key"),
            ownerB
        )
    }

    func testUnreadablePendingDeletionFailsClosedBeforeOfflineMutation() throws {
        let keychain = InMemoryKeychainStore()
        let defaults = temporaryDefaults(named: "unreadable-pending-delete")
        defaults.set(["unexpected": "shape"], forKey: "gymapp.pending-account-deletion-storage-key")
        let auth = AuthService(keychain: keychain, defaults: defaults)

        XCTAssertTrue(auth.savedLocalProfiles.isEmpty)
        XCTAssertThrowsError(try auth.continueOffline(displayName: "Local")) { error in
            guard case AuthServiceError.accountDeletionCleanupPending = error else {
                return XCTFail("Expected accountDeletionCleanupPending, got \(error)")
            }
        }
        XCTAssertNil(auth.session)
        XCTAssertNil(try keychain.read(account: "local-profile-index-v1"))
    }

    func testUnreadablePendingDeletionSuppressesCloudRestore() throws {
        let keychain = InMemoryKeychainStore()
        let defaults = temporaryDefaults(named: "unreadable-pending-delete-cloud")
        let auth = AuthService(keychain: keychain, defaults: defaults)
        try auth.installSessionForTesting(.cloud(cloudSession(userID: "pending-corrupt-cloud")))
        defaults.set(
            ["unexpected": "shape"],
            forKey: "gymapp.pending-account-deletion-storage-key"
        )

        let relaunched = AuthService(keychain: keychain, defaults: defaults)
        XCTAssertNil(relaunched.session)
        XCTAssertThrowsError(try relaunched.continueOffline(displayName: "Local"))
        XCTAssertNotNil(try keychain.read(account: "current-session"))
    }

    func testLateTokenRefreshCannotResurrectSignedOutSession() async throws {
        let keychain = InMemoryKeychainStore()
        let defaults = temporaryDefaults(named: "late-refresh")
        var expired = cloudSession(userID: "refresh-user")
        expired.expiresAt = Date(timeIntervalSince1970: 0)
        try keychain.save(
            JSONEncoder().encode(AppAccountSession.cloud(expired)),
            account: "current-session"
        )

        let started = expectation(description: "refresh started")
        let release = DispatchSemaphore(value: 0)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let session = URLSession(configuration: configuration)
        let auth = AuthService(keychain: keychain, urlSession: session, defaults: defaults)
        AuthURLProtocolStub.handler = { request in
            started.fulfill()
            _ = release.wait(timeout: .now() + 5)
            return try AuthURLProtocolStub.response(
                for: request,
                json: #"{"access_token":"new-access","refresh_token":"new-refresh","expires_in":3600,"user":{"id":"refresh-user","email":"refresh@example.com","user_metadata":{"display_name":"Refresh"}}}"#
            )
        }
        defer {
            release.signal()
            AuthURLProtocolStub.handler = nil
            session.invalidateAndCancel()
        }

        let refresh = Task { try await auth.validCloudSession() }
        await fulfillment(of: [started], timeout: 2)
        try auth.clearSession()
        release.signal()

        do {
            _ = try await refresh.value
            XCTFail("A stale refresh must not restore the session.")
        } catch AuthServiceError.sessionChanged {
            // Expected.
        } catch {
            XCTFail("Unexpected refresh error: \(error)")
        }
        XCTAssertNil(auth.session)
        XCTAssertNil(try keychain.read(account: "current-session"))
    }

    func testConcurrentTokenRefreshesShareOneNetworkRequest() async throws {
        let keychain = InMemoryKeychainStore()
        let defaults = temporaryDefaults(named: "concurrent-refresh")
        var expired = cloudSession(userID: "concurrent-refresh-user")
        expired.expiresAt = Date(timeIntervalSince1970: 0)

        let recorder = AuthRequestRecorder()
        let refreshStarted = expectation(description: "shared refresh started")
        let secondCallerStarted = expectation(description: "second refresh caller started")
        let releaseRefresh = DispatchSemaphore(value: 0)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: keychain,
            urlSession: urlSession,
            defaults: defaults
        )
        try auth.installSessionForTesting(.cloud(expired))
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            refreshStarted.fulfill()
            _ = releaseRefresh.wait(timeout: .now() + 5)
            return try AuthURLProtocolStub.response(
                for: request,
                json: #"{"access_token":"shared-access","refresh_token":"shared-refresh","expires_in":3600,"user":{"id":"concurrent-refresh-user","email":"concurrent-refresh-user@example.com","user_metadata":{"display_name":"Concurrent Refresh"}}}"#
            )
        }
        defer {
            releaseRefresh.signal()
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        let first = Task { try await auth.validCloudSession() }
        await fulfillment(of: [refreshStarted], timeout: 2)
        let second = Task {
            secondCallerStarted.fulfill()
            return try await auth.validCloudSession()
        }
        await fulfillment(of: [secondCallerStarted], timeout: 2)
        await Task.yield()
        releaseRefresh.signal()

        let firstResult = try await first.value
        let secondResult = try await second.value
        XCTAssertEqual(firstResult, secondResult)
        XCTAssertEqual(firstResult.accessToken, "shared-access")
        XCTAssertEqual(recorder.requests.count, 1)
        XCTAssertEqual(auth.session?.cloud, firstResult)
    }

    func testTerminalRefreshFailureClearsMatchingPersistedSession() async throws {
        for statusCode in [400, 401] {
            let keychain = InMemoryKeychainStore()
            let defaults = temporaryDefaults(named: "terminal-refresh-\(statusCode)")
            var expired = cloudSession(userID: "terminal-refresh-user")
            expired.expiresAt = Date(timeIntervalSince1970: 0)

            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [AuthURLProtocolStub.self]
            let urlSession = URLSession(configuration: configuration)
            let auth = AuthService(keychain: keychain, urlSession: urlSession, defaults: defaults)
            try auth.installSessionForTesting(.cloud(expired))
            AuthURLProtocolStub.handler = { request in
                XCTAssertTrue(request.url?.query?.contains("grant_type=refresh_token") == true)
                return try AuthURLProtocolStub.response(
                    for: request,
                    statusCode: statusCode,
                    json: #"{"error_code":"refresh_token_not_found","message":"Invalid Refresh Token"}"#
                )
            }

            do {
                _ = try await auth.validCloudSession()
                XCTFail("A terminal refresh rejection must require a new sign-in.")
            } catch AuthServiceError.sessionExpired {
                // Expected.
            } catch {
                XCTFail("Unexpected terminal refresh error: \(error)")
            }

            XCTAssertNil(auth.session)
            XCTAssertEqual(auth.message, "Your session expired. Sign in again.")
            XCTAssertTrue(auth.messageIsError)
            XCTAssertNil(try keychain.read(account: "current-session"))
            XCTAssertNil(
                AuthService(keychain: keychain, urlSession: urlSession, defaults: defaults).session
            )

            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }
    }

    func testTransientRefreshFailurePreservesPersistedSession() async throws {
        for offline in [false, true] {
            let keychain = InMemoryKeychainStore()
            let defaults = temporaryDefaults(named: "transient-refresh-\(offline)")
            var expired = cloudSession(userID: "transient-refresh-user")
            expired.expiresAt = Date(timeIntervalSince1970: 0)

            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [AuthURLProtocolStub.self]
            let urlSession = URLSession(configuration: configuration)
            let auth = AuthService(keychain: keychain, urlSession: urlSession, defaults: defaults)
            try auth.installSessionForTesting(.cloud(expired))
            AuthURLProtocolStub.handler = { request in
                if offline { throw URLError(.notConnectedToInternet) }
                return try AuthURLProtocolStub.response(
                    for: request,
                    statusCode: 503,
                    json: #"{"message":"temporarily unavailable"}"#
                )
            }

            do {
                _ = try await auth.validCloudSession()
                XCTFail("A failed refresh must not return a usable refreshed session.")
            } catch {
                // Expected; only a rejected refresh token clears the session.
            }

            XCTAssertEqual(auth.session?.cloud, expired)
            let relaunched = AuthService(
                keychain: keychain,
                urlSession: urlSession,
                defaults: defaults
            )
            XCTAssertEqual(relaunched.session?.cloud, expired)

            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }
    }

    func testRefreshTerminalRuleMatchesSharedCases() throws {
        let cases = try refreshTerminalCases()
        XCTAssertFalse(cases.isEmpty)
        for item in cases {
            let name = try XCTUnwrap(item["name"] as? String)
            let status = try XCTUnwrap(item["status"] as? Int)
            let expected = try XCTUnwrap(item["terminal"] as? Bool)
            XCTAssertEqual(
                AuthService.isTerminalRefreshFailure(
                    status: status,
                    code: item["errorCode"] as? String,
                    message: item["message"] as? String
                ),
                expected,
                name
            )
            var body: [String: Any] = [:]
            if let code = item["errorCode"] as? String { body["error_code"] = code }
            if let message = item["message"] as? String { body["message"] = message }
            XCTAssertEqual(
                AuthService.isTerminalRefreshFailure(
                    status: status,
                    code: AuthService.authErrorCode(in: body),
                    message: AuthService.authErrorMessage(in: body)
                ),
                expected,
                "\(name) parsed from body"
            )
        }
    }

    func testRefreshResponsesSignOutOrKeepSessionPerSharedRule() async throws {
        for item in try refreshTerminalCases() {
            let name = try XCTUnwrap(item["name"] as? String)
            let status = try XCTUnwrap(item["status"] as? Int)
            let terminal = try XCTUnwrap(item["terminal"] as? Bool)
            var body: [String: Any] = [:]
            if let code = item["errorCode"] as? String { body["error_code"] = code }
            if let message = item["message"] as? String { body["message"] = message }
            let json = String(
                decoding: try JSONSerialization.data(withJSONObject: body),
                as: UTF8.self
            )

            let keychain = InMemoryKeychainStore()
            let defaults = temporaryDefaults(named: "refresh-shared-\(name)")
            var expired = cloudSession(userID: "shared-refresh-user")
            expired.expiresAt = Date(timeIntervalSince1970: 0)
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [AuthURLProtocolStub.self]
            let urlSession = URLSession(configuration: configuration)
            let auth = AuthService(keychain: keychain, urlSession: urlSession, defaults: defaults)
            try auth.installSessionForTesting(.cloud(expired))
            AuthURLProtocolStub.handler = { request in
                try AuthURLProtocolStub.response(for: request, statusCode: status, json: json)
            }

            do {
                _ = try await auth.validCloudSession()
                XCTFail("\(name): a rejected refresh must not return a session.")
            } catch AuthServiceError.sessionExpired {
                XCTAssertTrue(terminal, "\(name): kept-session case signed out")
            } catch {
                XCTAssertFalse(terminal, "\(name): terminal case did not sign out: \(error)")
            }

            if terminal {
                XCTAssertNil(auth.session, name)
                XCTAssertNil(try keychain.read(account: "current-session"), name)
            } else {
                XCTAssertEqual(auth.session?.cloud, expired, name)
                XCTAssertEqual(
                    AuthService(keychain: keychain, urlSession: urlSession, defaults: defaults)
                        .session?.cloud,
                    expired,
                    name
                )
            }

            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }
    }

    private func refreshTerminalCases() throws -> [[String: Any]] {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("shared/auth-refresh-terminal-v1.json")
        let object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        )
        return try XCTUnwrap(object["cases"] as? [[String: Any]])
    }

    func testLateTerminalRefreshCannotClearReplacementSession() async throws {
        let keychain = InMemoryKeychainStore()
        let defaults = temporaryDefaults(named: "late-terminal-refresh")
        var expired = cloudSession(userID: "same-refresh-user")
        expired.expiresAt = Date(timeIntervalSince1970: 0)

        let started = expectation(description: "terminal refresh started")
        let release = DispatchSemaphore(value: 0)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(keychain: keychain, urlSession: urlSession, defaults: defaults)
        try auth.installSessionForTesting(.cloud(expired))
        AuthURLProtocolStub.handler = { request in
            started.fulfill()
            _ = release.wait(timeout: .now() + 5)
            return try AuthURLProtocolStub.response(
                for: request,
                statusCode: 400,
                json: #"{"error_code":"refresh_token_not_found","message":"Invalid Refresh Token"}"#
            )
        }
        defer {
            release.signal()
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        let refresh = Task { try await auth.validCloudSession() }
        await fulfillment(of: [started], timeout: 2)
        var replacement = cloudSession(userID: expired.userID)
        replacement.accessToken = "replacement-access"
        replacement.refreshToken = "replacement-refresh"
        try auth.installSessionForTesting(.cloud(replacement))
        release.signal()

        do {
            _ = try await refresh.value
            XCTFail("A stale terminal response must not clear the replacement session.")
        } catch AuthServiceError.sessionChanged {
            // Expected.
        } catch {
            XCTFail("Unexpected late terminal refresh error: \(error)")
        }

        XCTAssertEqual(auth.session?.cloud, replacement)
        XCTAssertEqual(
            AuthService(keychain: keychain, defaults: defaults).session?.cloud,
            replacement
        )
    }

    func testCloudAccountDeletionCannotTargetAReplacementSession() async throws {
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: temporaryDefaults(named: "delete-identity")
        )
        try auth.installSessionForTesting(.cloud(cloudSession(userID: "replacement-user")))
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            return try AuthURLProtocolStub.response(for: request, json: "{}")
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        var requestDispositions: [AccountDeletionRequestDisposition] = []
        do {
            try await auth.deleteCloudAccountOnServer(
                expectedUserID: "original-user",
                currentPassword: "CurrentPassword123!",
                onRequestDispositionChange: { disposition in
                    requestDispositions.append(disposition)
                }
            )
            XCTFail("Deletion must not follow a replacement authenticated session.")
        } catch AuthServiceError.sessionChanged {
            // Expected.
        } catch {
            XCTFail("Unexpected deletion error: \(error)")
        }
        XCTAssertTrue(requestDispositions.isEmpty)
        XCTAssertTrue(recorder.requests.isEmpty)
        XCTAssertEqual(auth.session?.cloud?.userID, "replacement-user")
    }

    func testAppStateDeletionRequiresTheConfirmedStorageKeyAndCloudUserID() async throws {
        let directory = try temporaryDirectory(named: "delete-confirmed-identity")
        let defaults = temporaryDefaults(named: "delete-confirmed-identity")
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: defaults
        )
        let cloud = cloudSession(userID: "confirmed-delete-user")
        let accountSession = AppAccountSession.cloud(cloud)
        let owner = BackupOwner(
            accountID: accountSession.storageKey,
            userID: cloud.userID,
            email: cloud.email,
            remote: true
        )
        let remote = try remoteBackupData(exerciseName: "Confirmed Account Data", owner: owner)
        try auth.installSessionForTesting(accountSession)
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            return try AuthURLProtocolStub.response(
                for: request,
                json: #"{"deleted":true}"#
            )
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        let appState = try AppState(
            auth: auth,
            defaults: defaults,
            workoutDirectoryURL: directory,
            remoteStateLoader: { requestedUserID in
                XCTAssertEqual(requestedUserID, cloud.userID)
                return remote
            }
        )
        let accountReady = await waitUntil { appState.isAccountReady }
        XCTAssertTrue(accountReady)
        let storageURL = appState.workoutStore.storageURL
        let unconfirmedTargets: [(storageKey: String, cloudUserID: String?)] = [
            (accountSession.storageKey, "different-cloud-user"),
            ("cloud_different-storage-key", cloud.userID)
        ]

        for target in unconfirmedTargets {
            do {
                try await appState.deleteCurrentAccountAndData(
                    expectedStorageKey: target.storageKey,
                    expectedCloudUserID: target.cloudUserID,
                    currentPassword: "CurrentPassword123!"
                )
                XCTFail("Deletion must not follow an identity that was not confirmed.")
            } catch AuthServiceError.sessionChanged {
                // Expected.
            } catch {
                XCTFail("Unexpected confirmed-identity error: \(error)")
            }
        }

        XCTAssertTrue(recorder.requests.isEmpty)
        XCTAssertEqual(auth.session, accountSession)
        XCTAssertTrue(appState.isAccountReady)
        XCTAssertTrue(FileManager.default.fileExists(atPath: storageURL.path))
        XCTAssertNil(defaults.string(forKey: "gymapp.pending-account-deletion-storage-key"))
    }

    func testAppStateDeletionStopsLocalCleanupWhenAccountChangesDuringServerAwait() async throws {
        let directory = try temporaryDirectory(named: "delete-account-switch")
        let defaults = temporaryDefaults(named: "delete-account-switch")
        let recorder = AuthRequestRecorder()
        let requestStarted = expectation(description: "delete request started")
        let releaseRequest = DispatchSemaphore(value: 0)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: defaults
        )
        let originalCloud = cloudSession(userID: "delete-original-user")
        let replacementCloud = cloudSession(userID: "delete-replacement-user")
        let originalSession = AppAccountSession.cloud(originalCloud)
        let replacementSession = AppAccountSession.cloud(replacementCloud)
        let originalOwner = BackupOwner(
            accountID: originalSession.storageKey,
            userID: originalCloud.userID,
            email: originalCloud.email,
            remote: true
        )
        let replacementOwner = BackupOwner(
            accountID: replacementSession.storageKey,
            userID: replacementCloud.userID,
            email: replacementCloud.email,
            remote: true
        )
        let remoteByUserID = [
            originalCloud.userID: try remoteBackupData(
                exerciseName: "Original Account Data",
                owner: originalOwner
            ),
            replacementCloud.userID: try remoteBackupData(
                exerciseName: "Replacement Account Data",
                owner: replacementOwner
            )
        ]
        try auth.installSessionForTesting(originalSession)
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            if let response = try accountDeletionPrerequisiteResponse(
                for: request,
                cloud: originalCloud,
                allowRefresh: true
            ) { return response }
            let body = try request.httpBody.flatMap {
                try XCTUnwrap(JSONSerialization.jsonObject(with: $0) as? [String: Any])
            } ?? [:]
            XCTAssertEqual(request.url?.path, "/functions/v1/delete-account")
            XCTAssertEqual(body["action"] as? String, "delete")
            requestStarted.fulfill()
            _ = releaseRequest.wait(timeout: .now() + 5)
            return try AuthURLProtocolStub.response(
                for: request,
                json: #"{"deleted":true}"#
            )
        }
        defer {
            releaseRequest.signal()
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        let appState = try AppState(
            auth: auth,
            defaults: defaults,
            workoutDirectoryURL: directory,
            remoteStateLoader: { requestedUserID in
                try XCTUnwrap(remoteByUserID[requestedUserID])
            }
        )
        let originalReady = await waitUntil { appState.isAccountReady }
        XCTAssertTrue(originalReady)
        let originalStorageURL = appState.workoutStore.storageURL

        let deletion = Task {
            try await appState.deleteCurrentAccountAndData(
                expectedStorageKey: originalSession.storageKey,
                expectedCloudUserID: originalCloud.userID,
                    currentPassword: "CurrentPassword123!"
            )
        }
        await fulfillment(of: [requestStarted], timeout: 2)
        try auth.installSessionForTesting(replacementSession)
        releaseRequest.signal()

        do {
            try await deletion.value
            XCTFail("A response for the old account must not continue local cleanup.")
        } catch AuthServiceError.sessionChanged {
            // Expected.
        } catch {
            XCTFail("Unexpected account-switch deletion error: \(error)")
        }

        let replacementReady = await waitUntil {
            appState.isAccountReady
                && appState.workoutStore.accountStorageKey == replacementSession.storageKey
        }
        XCTAssertTrue(replacementReady)
        XCTAssertEqual(auth.session, replacementSession)
        XCTAssertTrue(FileManager.default.fileExists(atPath: originalStorageURL.path))
        XCTAssertTrue(
            customExerciseNames(in: appState.workoutStore).contains("Replacement Account Data")
        )
        XCTAssertEqual(
            recorder.requests.map { "\($0.url?.path ?? "nil")?\($0.url?.query ?? "")" },
            [
                "/auth/v1/token?grant_type=password",
                "/functions/v1/delete-account?",
                "/functions/v1/delete-account?"
            ]
        )
        XCTAssertEqual(
            defaults.string(forKey: "gymapp.pending-account-deletion-storage-key"),
            originalSession.storageKey
        )
    }

    func testAppStateDeletionCoalescesDuplicateTasksForTheConfirmedAccount() async throws {
        let directory = try temporaryDirectory(named: "delete-single-flight")
        let defaults = temporaryDefaults(named: "delete-single-flight")
        let recorder = AuthRequestRecorder()
        let requestStarted = expectation(description: "delete request started")
        let releaseRequest = DispatchSemaphore(value: 0)
        let gateLock = NSLock()
        var hasBlockedRequest = false
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: defaults
        )
        let cloud = cloudSession(userID: "00000000-0000-4000-8000-0000000000a1")
        let accountSession = AppAccountSession.cloud(cloud)
        let owner = BackupOwner(
            accountID: accountSession.storageKey,
            userID: cloud.userID,
            email: cloud.email,
            remote: true
        )
        let remote = try remoteBackupData(exerciseName: "Single Flight Data", owner: owner)
        try auth.installSessionForTesting(accountSession)
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            if let response = try accountDeletionPrerequisiteResponse(
                for: request,
                cloud: cloud,
                allowRefresh: true
            ) { return response }
            let body = try request.httpBody.flatMap {
                try XCTUnwrap(JSONSerialization.jsonObject(with: $0) as? [String: Any])
            } ?? [:]
            XCTAssertEqual(request.url?.path, "/functions/v1/delete-account")
            XCTAssertEqual(body["action"] as? String, "delete")
            let shouldBlock = gateLock.withLock {
                guard !hasBlockedRequest else { return false }
                hasBlockedRequest = true
                return true
            }
            if shouldBlock {
                requestStarted.fulfill()
                _ = releaseRequest.wait(timeout: .now() + 20)
            }
            return try AuthURLProtocolStub.response(
                for: request,
                json: #"{"deleted":true}"#
            )
        }
        defer {
            releaseRequest.signal()
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        let appState = try AppState(
            auth: auth,
            defaults: defaults,
            workoutDirectoryURL: directory,
            remoteStateLoader: { requestedUserID in
                XCTAssertEqual(requestedUserID, cloud.userID)
                return remote
            },
            garminBindingStore: GarminDeviceBindingStore(keychain: InMemoryKeychainStore())
        )
        let accountReady = await waitUntil { appState.isAccountReady }
        XCTAssertTrue(accountReady)
        let storageURL = appState.workoutStore.storageURL

        let firstDeletion = Task {
            try await appState.deleteCurrentAccountAndData(
                expectedStorageKey: accountSession.storageKey,
                expectedCloudUserID: cloud.userID,
                    currentPassword: "CurrentPassword123!"
            )
        }
        await fulfillment(of: [requestStarted], timeout: 15)

        do {
            try await appState.deleteCurrentAccountAndData(
                expectedStorageKey: "cloud_unconfirmed-replacement",
                expectedCloudUserID: "unconfirmed-replacement",
                    currentPassword: "CurrentPassword123!"
            )
            XCTFail("An in-flight deletion must not be reused for another target.")
        } catch AuthServiceError.sessionChanged {
            // Expected.
        } catch {
            XCTFail("Unexpected in-flight target error: \(error)")
        }

        let duplicateDeletion = Task {
            try await appState.deleteCurrentAccountAndData(
                expectedStorageKey: accountSession.storageKey,
                expectedCloudUserID: cloud.userID,
                    currentPassword: "CurrentPassword123!"
            )
        }
        await Task.yield()
        releaseRequest.signal()

        try await firstDeletion.value
        try await duplicateDeletion.value
        XCTAssertEqual(
            recorder.requests.map { "\($0.url?.path ?? "nil")?\($0.url?.query ?? "")" },
            [
                "/auth/v1/token?grant_type=password",
                "/functions/v1/delete-account?",
                "/functions/v1/delete-account?"
            ]
        )
        XCTAssertNil(auth.session)
        XCTAssertFalse(FileManager.default.fileExists(atPath: storageURL.path))
        XCTAssertNil(defaults.string(forKey: "gymapp.pending-account-deletion-storage-key"))
    }

    func testMalformedDeleteSuccessPreservesPendingCleanupMarker() async throws {
        let directory = try temporaryDirectory(named: "malformed-delete-success")
        let defaults = temporaryDefaults(named: "malformed-delete-success")
        let keychain = InMemoryKeychainStore()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: keychain,
            urlSession: urlSession,
            defaults: defaults
        )
        let cloud = cloudSession(userID: "delete-contract-user")
        let accountSession = AppAccountSession.cloud(cloud)
        let owner = BackupOwner(
            accountID: accountSession.storageKey,
            userID: cloud.userID,
            email: cloud.email,
            remote: true
        )
        let remote = try remoteBackupData(exerciseName: "Remote Before Delete", owner: owner)
        try auth.installSessionForTesting(accountSession)
        AuthURLProtocolStub.handler = { request in
            if let response = try accountDeletionPrerequisiteResponse(
                for: request,
                cloud: cloud
            ) { return response }
            XCTAssertEqual(request.url?.path, "/functions/v1/delete-account")
            return try AuthURLProtocolStub.response(for: request, json: "{}")
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }
        let appState = try AppState(
            auth: auth,
            defaults: defaults,
            workoutDirectoryURL: directory,
            remoteStateLoader: { requestedUserID in
                XCTAssertEqual(requestedUserID, cloud.userID)
                return remote
            }
        )
        let accountReady = await waitUntil { appState.isAccountReady }
        XCTAssertTrue(accountReady)
        _ = try appState.workoutStore.addExercise(name: "Local Before Delete")
        let storageURL = appState.workoutStore.storageURL

        do {
            try await appState.deleteCurrentAccountAndData(
                expectedStorageKey: accountSession.storageKey,
                expectedCloudUserID: cloud.userID,
                    currentPassword: "CurrentPassword123!"
            )
            XCTFail("A 2xx response without {deleted:true} must be treated as outcome unknown.")
        } catch AuthServiceError.malformedResponse {
            // Expected.
        } catch {
            XCTFail("Unexpected deletion error: \(error)")
        }

        XCTAssertEqual(auth.session?.cloud?.userID, cloud.userID)
        XCTAssertTrue(appState.isAccountReady)
        XCTAssertTrue(FileManager.default.fileExists(atPath: storageURL.path))
        XCTAssertTrue(customExerciseNames(in: appState.workoutStore).contains("Local Before Delete"))
        XCTAssertEqual(
            defaults.string(forKey: "gymapp.pending-account-deletion-storage-key"),
            accountSession.storageKey
        )

        let relaunchedAuth = AuthService(
            keychain: keychain,
            urlSession: urlSession,
            defaults: defaults
        )
        _ = try AppState(
            auth: relaunchedAuth,
            defaults: defaults,
            workoutDirectoryURL: directory
        )

        XCTAssertNil(relaunchedAuth.session)
        XCTAssertFalse(FileManager.default.fileExists(atPath: storageURL.path))
        XCTAssertNil(defaults.string(forKey: "gymapp.pending-account-deletion-storage-key"))
    }

    func testLostDeleteResponsePreservesPendingCleanupMarker() async throws {
        let directory = try temporaryDirectory(named: "lost-delete-response")
        let defaults = temporaryDefaults(named: "lost-delete-response")
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: defaults
        )
        let cloud = cloudSession(userID: "lost-delete-response-user")
        let accountSession = AppAccountSession.cloud(cloud)
        let owner = BackupOwner(
            accountID: accountSession.storageKey,
            userID: cloud.userID,
            email: cloud.email,
            remote: true
        )
        let remote = try remoteBackupData(exerciseName: "Remote Before Lost Delete", owner: owner)
        try auth.installSessionForTesting(accountSession)
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            if let response = try accountDeletionPrerequisiteResponse(
                for: request,
                cloud: cloud
            ) { return response }
            XCTAssertEqual(request.url?.path, "/functions/v1/delete-account")
            throw URLError(.networkConnectionLost)
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        let appState = try AppState(
            auth: auth,
            defaults: defaults,
            workoutDirectoryURL: directory,
            remoteStateLoader: { requestedUserID in
                XCTAssertEqual(requestedUserID, cloud.userID)
                return remote
            }
        )
        let accountReady = await waitUntil { appState.isAccountReady }
        XCTAssertTrue(accountReady)
        let storageURL = appState.workoutStore.storageURL

        do {
            try await appState.deleteCurrentAccountAndData(
                expectedStorageKey: accountSession.storageKey,
                expectedCloudUserID: cloud.userID,
                    currentPassword: "CurrentPassword123!"
            )
            XCTFail("A lost response must not be interpreted as a failed server deletion.")
        } catch {
            XCTAssertEqual((error as? URLError)?.code, .networkConnectionLost)
        }

        XCTAssertEqual(recorder.requests.count, 3)
        XCTAssertEqual(auth.session?.cloud?.userID, cloud.userID)
        XCTAssertTrue(FileManager.default.fileExists(atPath: storageURL.path))
        XCTAssertEqual(
            defaults.string(forKey: "gymapp.pending-account-deletion-storage-key"),
            accountSession.storageKey
        )
    }

    func testDefinitiveDeleteRejectionClearsPendingMarkerWithoutErasingLocalData() async throws {
        let directory = try temporaryDirectory(named: "definitive-delete-rejection")
        let defaults = temporaryDefaults(named: "definitive-delete-rejection")
        let recorder = AuthRequestRecorder()
        let keychain = InMemoryKeychainStore()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: keychain,
            urlSession: urlSession,
            defaults: defaults
        )
        let cloud = cloudSession(userID: "definitive-delete-rejection-user")
        let accountSession = AppAccountSession.cloud(cloud)
        let owner = BackupOwner(
            accountID: accountSession.storageKey,
            userID: cloud.userID,
            email: cloud.email,
            remote: true
        )
        let remote = try remoteBackupData(exerciseName: "Rejected Delete Data", owner: owner)
        try auth.installSessionForTesting(accountSession)
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            if let response = try accountDeletionPrerequisiteResponse(
                for: request,
                cloud: cloud
            ) { return response }
            XCTAssertEqual(request.url?.path, "/functions/v1/delete-account")
            return try AuthURLProtocolStub.response(
                for: request,
                statusCode: 422,
                json: #"{"message":"Deletion confirmation was rejected."}"#
            )
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        let appState = try AppState(
            auth: auth,
            defaults: defaults,
            workoutDirectoryURL: directory,
            remoteStateLoader: { requestedUserID in
                XCTAssertEqual(requestedUserID, cloud.userID)
                return remote
            }
        )
        let accountReady = await waitUntil { appState.isAccountReady }
        XCTAssertTrue(accountReady)
        _ = try appState.workoutStore.addExercise(name: "Local Rejected Delete Data")
        let storageURL = appState.workoutStore.storageURL

        do {
            try await appState.deleteCurrentAccountAndData(
                expectedStorageKey: accountSession.storageKey,
                expectedCloudUserID: cloud.userID,
                    currentPassword: "CurrentPassword123!"
            )
            XCTFail("An authoritative 4xx must reject account deletion.")
        } catch AuthServiceError.requestFailed(let status, _) {
            XCTAssertEqual(status, 422)
        } catch {
            XCTFail("Unexpected definitive deletion rejection: \(error)")
        }

        XCTAssertEqual(recorder.requests.count, 3)
        XCTAssertEqual(auth.session?.cloud?.userID, cloud.userID)
        XCTAssertTrue(appState.isAccountReady)
        XCTAssertTrue(FileManager.default.fileExists(atPath: storageURL.path))
        XCTAssertTrue(
            customExerciseNames(in: appState.workoutStore).contains(
                "Local Rejected Delete Data"
            )
        )
        XCTAssertNil(defaults.string(forKey: "gymapp.pending-account-deletion-storage-key"))

        let relaunchRemote = try appState.workoutStore.exportCloudBackupData(owner: owner)
        let relaunchedAuth = AuthService(
            keychain: keychain,
            urlSession: urlSession,
            defaults: defaults
        )
        let relaunchedState = try AppState(
            auth: relaunchedAuth,
            defaults: defaults,
            workoutDirectoryURL: directory,
            remoteStateLoader: { requestedUserID in
                XCTAssertEqual(requestedUserID, cloud.userID)
                return relaunchRemote
            }
        )
        let relaunchedReady = await waitUntil {
            relaunchedState.isAccountReady
                && relaunchedState.workoutStore.accountStorageKey == accountSession.storageKey
        }

        XCTAssertTrue(relaunchedReady)
        XCTAssertEqual(relaunchedAuth.session?.cloud?.userID, cloud.userID)
        XCTAssertTrue(FileManager.default.fileExists(atPath: storageURL.path))
        XCTAssertTrue(
            customExerciseNames(in: relaunchedState.workoutStore).contains(
                "Local Rejected Delete Data"
            )
        )
    }

    func testDelete401WithFailedRefreshClearsPendingMarkerAndKeepsLocalData() async throws {
        let directory = try temporaryDirectory(named: "delete-401-refresh-failure")
        let defaults = temporaryDefaults(named: "delete-401-refresh-failure")
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: defaults
        )
        let cloud = cloudSession(userID: "delete-401-refresh-failure-user")
        let accountSession = AppAccountSession.cloud(cloud)
        let owner = BackupOwner(
            accountID: accountSession.storageKey,
            userID: cloud.userID,
            email: cloud.email,
            remote: true
        )
        let remote = try remoteBackupData(
            exerciseName: "401 Refresh Failure Data",
            owner: owner
        )
        try auth.installSessionForTesting(accountSession)
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            if let response = try accountDeletionPrerequisiteResponse(
                for: request,
                cloud: cloud
            ) { return response }
            switch request.url?.path {
            case "/functions/v1/delete-account":
                return try AuthURLProtocolStub.response(
                    for: request,
                    statusCode: 401,
                    json: #"{"message":"JWT expired"}"#
                )
            case "/auth/v1/token":
                throw URLError(.notConnectedToInternet)
            default:
                XCTFail("Unexpected 401-refresh request: \(request.url?.absoluteString ?? "nil")")
                return try AuthURLProtocolStub.response(
                    for: request,
                    statusCode: 404,
                    json: "{}"
                )
            }
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        let appState = try AppState(
            auth: auth,
            defaults: defaults,
            workoutDirectoryURL: directory,
            remoteStateLoader: { requestedUserID in
                XCTAssertEqual(requestedUserID, cloud.userID)
                return remote
            }
        )
        let accountReady = await waitUntil { appState.isAccountReady }
        XCTAssertTrue(accountReady)
        _ = try appState.workoutStore.addExercise(name: "Local 401 Refresh Failure Data")
        let storageURL = appState.workoutStore.storageURL

        do {
            try await appState.deleteCurrentAccountAndData(
                expectedStorageKey: accountSession.storageKey,
                expectedCloudUserID: cloud.userID,
                    currentPassword: "CurrentPassword123!"
            )
            XCTFail("A failed refresh must not dispatch or imply a second delete attempt.")
        } catch {
            XCTAssertEqual((error as? URLError)?.code, .notConnectedToInternet)
        }

        XCTAssertEqual(
            recorder.requests.map(\.url?.path),
            [
                "/auth/v1/token",
                "/functions/v1/delete-account",
                "/functions/v1/delete-account",
                "/auth/v1/token"
            ]
        )
        XCTAssertEqual(auth.session?.cloud?.userID, cloud.userID)
        XCTAssertTrue(appState.isAccountReady)
        XCTAssertTrue(FileManager.default.fileExists(atPath: storageURL.path))
        XCTAssertTrue(
            customExerciseNames(in: appState.workoutStore).contains(
                "Local 401 Refresh Failure Data"
            )
        )
        XCTAssertNil(defaults.string(forKey: "gymapp.pending-account-deletion-storage-key"))
    }

    func testInitialTokenRefreshDoesNotCreateDeletionMarkerBeforeDispatch() async throws {
        let directory = try temporaryDirectory(named: "delete-initial-refresh-window")
        let defaults = temporaryDefaults(named: "delete-initial-refresh-window")
        let keychain = InMemoryKeychainStore()
        let recorder = AuthRequestRecorder()
        let refreshStarted = expectation(description: "initial delete token refresh started")
        let releaseRefresh = DispatchSemaphore(value: 0)
        let gateLock = NSLock()
        var hasBlockedRefresh = false
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: keychain,
            urlSession: urlSession,
            defaults: defaults
        )
        var cloud = cloudSession(userID: "delete-initial-refresh-window-user")
        cloud.expiresAt = Date(timeIntervalSince1970: 0)
        let accountSession = AppAccountSession.cloud(cloud)
        let owner = BackupOwner(
            accountID: cloud.userID,
            userID: cloud.userID,
            email: cloud.email,
            remote: true
        )
        let nativeRemote = try remoteBackupData(
            exerciseName: "Initial Refresh Preserved Data",
            owner: owner
        )
        var remoteRoot = try XCTUnwrap(
            JSONSerialization.jsonObject(with: nativeRemote) as? [String: Any]
        )
        remoteRoot["catalogSeedVersion"] = BuiltInExerciseCatalog.seedVersion
        let remote = try JSONSerialization.data(
            withJSONObject: remoteRoot,
            options: [.sortedKeys]
        )
        // This test isolates the deletion refresh window. A freshly created local
        // store would seed the catalog during activation and legitimately queue a
        // separate canonical cloud save before deletion starts.
        do {
            let seededLocalStore = try WorkoutStore(
                accountStorageKey: accountSession.storageKey,
                directoryURL: directory
            )
            _ = try seededLocalStore.seedBuiltInExercises()
            _ = try seededLocalStore.seedDefaultMuscleMappings()
            try seededLocalStore.saveNow()
        }
        try auth.installSessionForTesting(accountSession)
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            guard request.url?.path == "/auth/v1/token" else {
                XCTFail("Delete must not dispatch before the initial refresh: \(request.url?.absoluteString ?? "nil")")
                return try AuthURLProtocolStub.response(
                    for: request,
                    statusCode: 404,
                    json: "{}"
                )
            }
            let shouldBlock = gateLock.withLock {
                guard !hasBlockedRefresh else { return false }
                hasBlockedRefresh = true
                return true
            }
            if shouldBlock {
                refreshStarted.fulfill()
                _ = releaseRefresh.wait(timeout: .now() + 5)
            }
            return try AuthURLProtocolStub.response(
                for: request,
                statusCode: 503,
                json: #"{"message":"Refresh temporarily unavailable"}"#
            )
        }
        defer {
            releaseRefresh.signal()
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        let appState = try AppState(
            auth: auth,
            defaults: defaults,
            workoutDirectoryURL: directory,
            remoteStateLoader: { requestedUserID in
                XCTAssertEqual(requestedUserID, cloud.userID)
                return remote
            }
        )
        let accountReady = await waitUntil { appState.isAccountReady }
        XCTAssertTrue(accountReady)
        let storageURL = appState.workoutStore.storageURL
        let relaunchRemote = try appState.workoutStore.exportCloudBackupData(owner: owner)

        let deletion = Task {
            try await appState.deleteCurrentAccountAndData(
                expectedStorageKey: accountSession.storageKey,
                expectedCloudUserID: cloud.userID,
                    currentPassword: "CurrentPassword123!"
            )
        }
        await fulfillment(of: [refreshStarted], timeout: 2)

        // No delete attempt exists yet, so relaunch must not interpret the refresh as an
        // outcome-unknown account deletion.
        XCTAssertNil(defaults.string(forKey: "gymapp.pending-account-deletion-storage-key"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: storageURL.path))

        let relaunchedAuth = AuthService(
            keychain: keychain,
            urlSession: urlSession,
            defaults: defaults
        )
        let relaunchedState = try AppState(
            auth: relaunchedAuth,
            defaults: defaults,
            workoutDirectoryURL: directory,
            remoteStateLoader: { requestedUserID in
                XCTAssertEqual(requestedUserID, cloud.userID)
                return relaunchRemote
            }
        )
        let relaunchedReady = await waitUntil {
            relaunchedState.isAccountReady
                && relaunchedState.workoutStore.accountStorageKey == accountSession.storageKey
        }

        XCTAssertTrue(relaunchedReady)
        XCTAssertEqual(relaunchedAuth.session?.cloud?.userID, cloud.userID)
        XCTAssertTrue(FileManager.default.fileExists(atPath: storageURL.path))
        XCTAssertTrue(
            customExerciseNames(in: relaunchedState.workoutStore).contains(
                "Initial Refresh Preserved Data"
            )
        )

        releaseRefresh.signal()
        do {
            try await deletion.value
            XCTFail("A failed initial refresh must not complete account deletion.")
        } catch AuthServiceError.requestFailed(let status, _) {
            XCTAssertEqual(status, 503)
        } catch {
            XCTFail("Unexpected initial refresh error: \(error)")
        }

        XCTAssertEqual(recorder.requests.map(\.url?.path), ["/auth/v1/token"])
        XCTAssertNil(defaults.string(forKey: "gymapp.pending-account-deletion-storage-key"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: storageURL.path))
    }

    func testDefinitive401ClearsMarkerWhileRefreshIsStillSuspended() async throws {
        let directory = try temporaryDirectory(named: "delete-refresh-crash-window")
        let defaults = temporaryDefaults(named: "delete-refresh-crash-window")
        let keychain = InMemoryKeychainStore()
        let recorder = AuthRequestRecorder()
        let refreshStarted = expectation(description: "delete token refresh started")
        let releaseRefresh = DispatchSemaphore(value: 0)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: keychain,
            urlSession: urlSession,
            defaults: defaults
        )
        let cloud = cloudSession(userID: "delete-refresh-crash-window-user")
        let accountSession = AppAccountSession.cloud(cloud)
        let owner = BackupOwner(
            accountID: accountSession.storageKey,
            userID: cloud.userID,
            email: cloud.email,
            remote: true
        )
        let remote = try remoteBackupData(
            exerciseName: "Refresh Crash Window Remote Data",
            owner: owner
        )
        try auth.installSessionForTesting(accountSession)
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            if let response = try accountDeletionPrerequisiteResponse(
                for: request,
                cloud: cloud
            ) { return response }
            switch request.url?.path {
            case "/functions/v1/delete-account":
                return try AuthURLProtocolStub.response(
                    for: request,
                    statusCode: 401,
                    json: #"{"message":"JWT expired"}"#
                )
            case "/auth/v1/token":
                refreshStarted.fulfill()
                _ = releaseRefresh.wait(timeout: .now() + 5)
                throw URLError(.notConnectedToInternet)
            default:
                XCTFail("Unexpected crash-window request: \(request.url?.absoluteString ?? "nil")")
                return try AuthURLProtocolStub.response(
                    for: request,
                    statusCode: 404,
                    json: "{}"
                )
            }
        }
        defer {
            releaseRefresh.signal()
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        let appState = try AppState(
            auth: auth,
            defaults: defaults,
            workoutDirectoryURL: directory,
            remoteStateLoader: { requestedUserID in
                XCTAssertEqual(requestedUserID, cloud.userID)
                return remote
            }
        )
        let accountReady = await waitUntil { appState.isAccountReady }
        XCTAssertTrue(accountReady)
        _ = try appState.workoutStore.addExercise(name: "Refresh Crash Window Local Data")
        try appState.workoutStore.saveNow()
        let storageURL = appState.workoutStore.storageURL

        let deletion = Task {
            try await appState.deleteCurrentAccountAndData(
                expectedStorageKey: accountSession.storageKey,
                expectedCloudUserID: cloud.userID,
                    currentPassword: "CurrentPassword123!"
            )
        }
        await fulfillment(of: [refreshStarted], timeout: 2)

        // The first delete was rejected. This must already be durable before the refresh
        // completes, otherwise a termination in this window would erase valid local data.
        XCTAssertNil(defaults.string(forKey: "gymapp.pending-account-deletion-storage-key"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: storageURL.path))

        let relaunchRemote = try appState.workoutStore.exportCloudBackupData(owner: owner)
        let relaunchedAuth = AuthService(
            keychain: keychain,
            urlSession: urlSession,
            defaults: defaults
        )
        let relaunchedState = try AppState(
            auth: relaunchedAuth,
            defaults: defaults,
            workoutDirectoryURL: directory,
            remoteStateLoader: { requestedUserID in
                XCTAssertEqual(requestedUserID, cloud.userID)
                return relaunchRemote
            }
        )
        let relaunchedReady = await waitUntil {
            relaunchedState.isAccountReady
                && relaunchedState.workoutStore.accountStorageKey == accountSession.storageKey
        }

        XCTAssertTrue(relaunchedReady)
        XCTAssertEqual(relaunchedAuth.session?.cloud?.userID, cloud.userID)
        XCTAssertTrue(FileManager.default.fileExists(atPath: storageURL.path))
        XCTAssertTrue(
            customExerciseNames(in: relaunchedState.workoutStore).contains(
                "Refresh Crash Window Local Data"
            )
        )

        releaseRefresh.signal()
        do {
            try await deletion.value
            XCTFail("A failed refresh must not complete account deletion.")
        } catch {
            XCTAssertEqual((error as? URLError)?.code, .notConnectedToInternet)
        }

        XCTAssertEqual(
            recorder.requests.map(\.url?.path),
            [
                "/auth/v1/token",
                "/functions/v1/delete-account",
                "/functions/v1/delete-account",
                "/auth/v1/token"
            ]
        )
        XCTAssertNil(defaults.string(forKey: "gymapp.pending-account-deletion-storage-key"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: storageURL.path))
    }

    func testDeleteRetryRecommitsExactMarkerImmediatelyBeforeEachDispatch() async throws {
        let directory = try temporaryDirectory(named: "delete-retry-marker-continuity")
        let defaults = temporaryDefaults(named: "delete-retry-marker-continuity")
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: defaults
        )
        let cloud = cloudSession(userID: "delete-retry-marker-continuity-user")
        let accountSession = AppAccountSession.cloud(cloud)
        let owner = BackupOwner(
            accountID: accountSession.storageKey,
            userID: cloud.userID,
            email: cloud.email,
            remote: true
        )
        let remote = try remoteBackupData(exerciseName: "Retry Marker Data", owner: owner)
        try auth.installSessionForTesting(accountSession)
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            if let response = try accountDeletionPrerequisiteResponse(
                for: request,
                cloud: cloud
            ) { return response }
            switch request.url?.path {
            case "/functions/v1/delete-account"
                    where request.value(forHTTPHeaderField: "Authorization")
                        == "Bearer \(cloud.accessToken)":
                XCTAssertEqual(
                    defaults.string(forKey: "gymapp.pending-account-deletion-storage-key"),
                    accountSession.storageKey
                )
                return try AuthURLProtocolStub.response(
                    for: request,
                    statusCode: 401,
                    json: #"{"message":"JWT expired"}"#
                )
            case "/auth/v1/token":
                XCTAssertNil(
                    defaults.string(forKey: "gymapp.pending-account-deletion-storage-key")
                )
                return try AuthURLProtocolStub.response(
                    for: request,
                    json: #"{"access_token":"retry-marker-access","refresh_token":"retry-marker-refresh","expires_in":3600,"user":{"id":"delete-retry-marker-continuity-user","email":"delete-retry-marker@example.com","user_metadata":{"display_name":"Delete"}}}"#
                )
            case "/functions/v1/delete-account":
                XCTAssertEqual(
                    defaults.string(forKey: "gymapp.pending-account-deletion-storage-key"),
                    accountSession.storageKey
                )
                throw URLError(.networkConnectionLost)
            default:
                XCTFail("Unexpected retry-marker request: \(request.url?.absoluteString ?? "nil")")
                return try AuthURLProtocolStub.response(
                    for: request,
                    statusCode: 404,
                    json: "{}"
                )
            }
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        let appState = try AppState(
            auth: auth,
            defaults: defaults,
            workoutDirectoryURL: directory,
            remoteStateLoader: { requestedUserID in
                XCTAssertEqual(requestedUserID, cloud.userID)
                return remote
            }
        )
        let accountReady = await waitUntil { appState.isAccountReady }
        XCTAssertTrue(accountReady)

        do {
            try await appState.deleteCurrentAccountAndData(
                expectedStorageKey: accountSession.storageKey,
                expectedCloudUserID: cloud.userID,
                    currentPassword: "CurrentPassword123!"
            )
            XCTFail("A lost retry response must preserve pending cleanup.")
        } catch {
            XCTAssertEqual((error as? URLError)?.code, .networkConnectionLost)
        }

        XCTAssertEqual(
            recorder.requests.map(\.url?.path),
            [
                "/auth/v1/token",
                "/functions/v1/delete-account",
                "/functions/v1/delete-account",
                "/auth/v1/token",
                "/functions/v1/delete-account"
            ]
        )
        XCTAssertEqual(
            defaults.string(forKey: "gymapp.pending-account-deletion-storage-key"),
            accountSession.storageKey
        )
    }

    func testPendingDifferentDeletionPreventsCloudDeleteRequestAndCannotBeReplaced() async throws {
        let directory = try temporaryDirectory(named: "delete-existing-marker-no-request")
        let defaults = temporaryDefaults(named: "delete-existing-marker-no-request")
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: defaults
        )
        let cloud = cloudSession(userID: "delete-existing-marker-user")
        let accountSession = AppAccountSession.cloud(cloud)
        let owner = BackupOwner(
            accountID: accountSession.storageKey,
            userID: cloud.userID,
            email: cloud.email,
            remote: true
        )
        let remote = try remoteBackupData(exerciseName: "Existing Marker Data", owner: owner)
        try auth.installSessionForTesting(accountSession)
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            return try AuthURLProtocolStub.response(for: request, json: #"{"deleted":true}"#)
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        let appState = try AppState(
            auth: auth,
            defaults: defaults,
            workoutDirectoryURL: directory,
            remoteStateLoader: { _ in remote }
        )
        let accountReady = await waitUntil { appState.isAccountReady }
        XCTAssertTrue(accountReady)
        let firstPending = "local_\(UUID().uuidString.lowercased())"
        try PendingAccountDeletionStore.begin(firstPending, defaults: defaults)

        do {
            try await appState.deleteCurrentAccountAndData(
                expectedStorageKey: accountSession.storageKey,
                expectedCloudUserID: cloud.userID,
                    currentPassword: "CurrentPassword123!"
            )
            XCTFail("Another pending deletion must block a cloud delete request.")
        } catch AuthServiceError.accountDeletionCleanupPending {
            // Expected.
        } catch {
            XCTFail("Unexpected pending-deletion error: \(error)")
        }

        XCTAssertTrue(recorder.requests.isEmpty)
        XCTAssertEqual(auth.session, accountSession)
        XCTAssertEqual(
            defaults.string(forKey: "gymapp.pending-account-deletion-storage-key"),
            firstPending
        )
    }

    func testDeleteDispositionReturnsToUnknownWhenRefreshedRequestIsDispatched() async throws {
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: temporaryDefaults(named: "delete-retry-disposition")
        )
        let cloud = cloudSession(userID: "delete-retry-disposition-user")
        try auth.installSessionForTesting(.cloud(cloud))
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            if let response = try accountDeletionPrerequisiteResponse(
                for: request,
                cloud: cloud
            ) { return response }
            switch request.url?.path {
            case "/functions/v1/delete-account"
                    where request.value(forHTTPHeaderField: "Authorization")
                        == "Bearer \(cloud.accessToken)":
                return try AuthURLProtocolStub.response(
                    for: request,
                    statusCode: 401,
                    json: #"{"message":"JWT expired"}"#
                )
            case "/auth/v1/token":
                return try AuthURLProtocolStub.response(
                    for: request,
                    json: #"{"access_token":"refreshed-delete-access","refresh_token":"refreshed-delete-refresh","expires_in":3600,"user":{"id":"delete-retry-disposition-user","email":"delete-retry-disposition-user@example.com","user_metadata":{"display_name":"Delete"}}}"#
                )
            case "/functions/v1/delete-account":
                throw URLError(.networkConnectionLost)
            default:
                XCTFail("Unexpected delete retry request: \(request.url?.absoluteString ?? "nil")")
                return try AuthURLProtocolStub.response(
                    for: request,
                    statusCode: 404,
                    json: "{}"
                )
            }
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        var dispositions: [AccountDeletionRequestDisposition] = []
        do {
            try await auth.deleteCloudAccountOnServer(
                expectedUserID: cloud.userID,
                currentPassword: "CurrentPassword123!",
                onRequestDispositionChange: { dispositions.append($0) }
            )
            XCTFail("A lost refreshed deletion response must remain outcome-unknown.")
        } catch {
            XCTAssertEqual((error as? URLError)?.code, .networkConnectionLost)
        }

        XCTAssertEqual(
            recorder.requests.map(\.url?.path),
            [
                "/auth/v1/token",
                "/functions/v1/delete-account",
                "/functions/v1/delete-account",
                "/auth/v1/token",
                "/functions/v1/delete-account"
            ]
        )
        XCTAssertEqual(
            dispositions,
            [.outcomeUnknown, .definitivelyRejected, .outcomeUnknown]
        )
        XCTAssertEqual(auth.session?.cloud?.accessToken, "refreshed-delete-access")
    }

    func testDeleteDispositionStaysRejectedWhenRefreshFailsBeforeRetry() async throws {
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: temporaryDefaults(named: "delete-refresh-failure-disposition")
        )
        let cloud = cloudSession(userID: "delete-refresh-failure-user")
        try auth.installSessionForTesting(.cloud(cloud))
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            if let response = try accountDeletionPrerequisiteResponse(
                for: request,
                cloud: cloud
            ) { return response }
            switch request.url?.path {
            case "/functions/v1/delete-account":
                return try AuthURLProtocolStub.response(
                    for: request,
                    statusCode: 401,
                    json: #"{"message":"JWT expired"}"#
                )
            case "/auth/v1/token":
                throw URLError(.notConnectedToInternet)
            default:
                XCTFail("Unexpected refresh-failure request: \(request.url?.absoluteString ?? "nil")")
                return try AuthURLProtocolStub.response(
                    for: request,
                    statusCode: 404,
                    json: "{}"
                )
            }
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        var dispositions: [AccountDeletionRequestDisposition] = []
        do {
            try await auth.deleteCloudAccountOnServer(
                expectedUserID: cloud.userID,
                currentPassword: "CurrentPassword123!",
                onRequestDispositionChange: { dispositions.append($0) }
            )
            XCTFail("A failed refresh must not dispatch a second deletion request.")
        } catch {
            XCTAssertEqual((error as? URLError)?.code, .notConnectedToInternet)
        }

        XCTAssertEqual(
            recorder.requests.map(\.url?.path),
            [
                "/auth/v1/token",
                "/functions/v1/delete-account",
                "/functions/v1/delete-account",
                "/auth/v1/token"
            ]
        )
        XCTAssertEqual(dispositions, [.outcomeUnknown, .definitivelyRejected])
        XCTAssertEqual(auth.session?.cloud?.userID, cloud.userID)
    }

    func testDeleteAccountAcceptsExactServerContract() async throws {
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: temporaryDefaults(named: "valid-delete-contract")
        )
        let cloud = cloudSession(userID: "valid-delete-user")
        try auth.installSessionForTesting(.cloud(cloud))
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            if let response = try accountDeletionPrerequisiteResponse(
                for: request,
                cloud: cloud
            ) { return response }
            return try AuthURLProtocolStub.response(for: request, json: #"{"deleted":true}"#)
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        try await auth.deleteCloudAccountOnServer(
            expectedUserID: cloud.userID,
            currentPassword: "CurrentPassword123!"
        )

        XCTAssertEqual(recorder.requests.count, 3)
        let request = try XCTUnwrap(recorder.requests.last)
        XCTAssertEqual(request.url?.path, "/functions/v1/delete-account")
        XCTAssertEqual(request.value(forHTTPHeaderField: "X-GymApp-Delete"), "confirmed")
        XCTAssertEqual(try jsonObject(from: request)["confirmation"] as? String, "DELETE")
    }

    func testPendingDeletionCleanupDoesNotClearAReplacementAccount() async throws {
        let directory = try temporaryDirectory(named: "pending-delete-replacement")
        let defaults = temporaryDefaults(named: "pending-delete-replacement")
        let deletedGarminUserID = "00000000-0000-4000-8000-0000000000a1"
        let deletedGarminDeviceID = "00000000-0000-4000-8000-0000000000d1"
        let deletedSession = AppAccountSession.cloud(cloudSession(userID: deletedGarminUserID))
        let replacementSession = AppAccountSession.local(
            id: "00000000-0000-4000-8000-000000000001",
            displayName: "Replacement"
        )
        let garminBindingStore = GarminDeviceBindingStore(keychain: InMemoryKeychainStore())
        try garminBindingStore.save(
            binding: GarminDeviceBinding(
                version: GarminDeviceBinding.currentVersion,
                userID: deletedGarminUserID,
                deviceID: deletedGarminDeviceID
            )
        )
        try garminBindingStore.savePendingRevocation(
            userID: deletedGarminUserID,
            deviceID: deletedGarminDeviceID
        )
        let deletedStore = try WorkoutStore(
            accountStorageKey: deletedSession.storageKey,
            directoryURL: directory
        )
        _ = try deletedStore.addExercise(name: "Deleted Secret")
        defaults.set(
            deletedSession.storageKey,
            forKey: "gymapp.pending-account-deletion-storage-key"
        )

        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            defaults: defaults
        )
        try auth.installSessionForTesting(replacementSession)
        let appState = try AppState(
            auth: auth,
            defaults: defaults,
            workoutDirectoryURL: directory,
            garminBindingStore: garminBindingStore
        )

        XCTAssertEqual(auth.session?.storageKey, replacementSession.storageKey)
        XCTAssertFalse(FileManager.default.fileExists(atPath: deletedStore.storageURL.path))
        XCTAssertNil(defaults.string(forKey: "gymapp.pending-account-deletion-storage-key"))
        XCTAssertNil(defaults.string(forKey: "gymapp.pending-account-deletion-garmin-user-id"))
        XCTAssertNil(try garminBindingStore.binding(for: deletedGarminUserID))
        XCTAssertNil(try garminBindingStore.pendingRevocation(for: deletedGarminUserID))
        let replacementReady = await waitUntil { appState.isAccountReady }
        XCTAssertTrue(replacementReady)
        XCTAssertEqual(appState.workoutStore.accountStorageKey, replacementSession.storageKey)
    }

    func testOrphanLegacyGarminDeletionMarkerCannotDeleteAWorkingBinding() async throws {
        let directory = try temporaryDirectory(named: "orphan-garmin-delete-marker")
        let defaults = temporaryDefaults(named: "orphan-garmin-delete-marker")
        let userID = "00000000-0000-4000-8000-0000000000a1"
        let deviceID = "00000000-0000-4000-8000-0000000000d1"
        let bindingStore = GarminDeviceBindingStore(keychain: InMemoryKeychainStore())
        try bindingStore.save(
            binding: GarminDeviceBinding(
                version: GarminDeviceBinding.currentVersion,
                userID: userID,
                deviceID: deviceID
            )
        )
        defaults.set(userID, forKey: "gymapp.pending-account-deletion-garmin-user-id")

        let auth = AuthService(keychain: InMemoryKeychainStore(), defaults: defaults)
        try auth.installSessionForTesting(.cloud(cloudSession(userID: userID)))
        let appState = try AppState(
            auth: auth,
            defaults: defaults,
            workoutDirectoryURL: directory,
            remoteStateLoader: { _ in throw URLError(.notConnectedToInternet) },
            garminBindingStore: bindingStore
        )

        XCTAssertNil(defaults.string(forKey: "gymapp.pending-account-deletion-garmin-user-id"))
        XCTAssertEqual(try bindingStore.binding(for: userID)?.deviceID, deviceID)
        let activationFailed = await waitUntil { appState.accountPreparationError != nil }
        XCTAssertTrue(activationFailed)
        XCTAssertFalse(appState.isAccountReady)
    }

    func testTransientCloudLoadFailureRequiresRetryBeforePublishingAccount() async throws {
        let directory = try temporaryDirectory(named: "transient-cloud-activation")
        let defaults = temporaryDefaults(named: "transient-cloud-activation")
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            defaults: defaults
        )
        let cloud = cloudSession(userID: "transient-cloud-user")
        let session = AppAccountSession.cloud(cloud)
        let owner = BackupOwner(
            accountID: session.storageKey,
            userID: cloud.userID,
            email: cloud.email,
            remote: true
        )
        let remote = try remoteBackupData(exerciseName: "Remote After Retry", owner: owner)
        let firstLoad = expectation(description: "first remote load failed")
        var loadAttempts = 0
        let appState = try AppState(
            auth: auth,
            defaults: defaults,
            workoutDirectoryURL: directory,
            remoteStateLoader: { requestedUserID in
                XCTAssertEqual(requestedUserID, cloud.userID)
                loadAttempts += 1
                if loadAttempts == 1 {
                    firstLoad.fulfill()
                    throw URLError(.notConnectedToInternet)
                }
                return remote
            }
        )

        try auth.installSessionForTesting(session)
        await fulfillment(of: [firstLoad], timeout: 2)
        let activationFailed = await waitUntil { appState.accountPreparationError != nil }

        XCTAssertTrue(activationFailed)
        XCTAssertFalse(appState.isAccountReady)
        XCTAssertNil(appState.activeAccountStorageKey)
        XCTAssertNotEqual(appState.workoutStore.accountStorageKey, session.storageKey)

        appState.retryAccountActivation()
        let accountReady = await waitUntil {
            appState.isAccountReady &&
                self.customExerciseNames(in: appState.workoutStore) == ["Remote After Retry"]
        }

        XCTAssertTrue(accountReady)
        XCTAssertEqual(loadAttempts, 2)
        XCTAssertNil(appState.accountPreparationError)
        XCTAssertFalse(appState.isCloudWritePaused)
    }

    func testKnownCloudAccountOpensOwnerBoundLocalSnapshotOfflineThenReconcilesOnline() async throws {
        let directory = try temporaryDirectory(named: "known-cloud-offline-activation")
        let defaults = temporaryDefaults(named: "known-cloud-offline-activation")
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: defaults
        )
        AuthURLProtocolStub.handler = { request in
            XCTFail(
                "Unexpected offline reconciliation request: " +
                    "\(request.httpMethod ?? "nil") \(request.url?.absoluteString ?? "nil")"
            )
            return try AuthURLProtocolStub.response(
                for: request,
                statusCode: 404,
                json: "{}"
            )
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }
        let cloud = cloudSession(userID: "known-cloud-offline-user")
        let session = AppAccountSession.cloud(cloud)
        let owner = BackupOwner(
            accountID: cloud.userID,
            userID: cloud.userID,
            email: cloud.email,
            remote: true
        )
        let priorStore = try WorkoutStore(
            accountStorageKey: session.storageKey,
            directoryURL: directory
        )
        _ = try priorStore.seedBuiltInExercises()
        _ = try priorStore.seedDefaultMuscleMappings()
        let localExercise = try priorStore.addExercise(name: "Offline Preserved Exercise")
        _ = try priorStore.createWorkout(
            date: Date(timeIntervalSince1970: 1_755_000_000),
            exercises: [
                WorkoutExerciseDraft(
                    exerciseID: localExercise.id,
                    sets: [.init(weight: 42.5, reps: 9)]
                )
            ]
        )
        let authoritative = try priorStore.exportCloudBackupData(owner: owner)
        var offline = true
        var loadAttempts = 0
        let appState = try AppState(
            auth: auth,
            defaults: defaults,
            workoutDirectoryURL: directory,
            cloudURLSession: urlSession,
            remoteStateLoader: { requestedUserID in
                XCTAssertEqual(requestedUserID, cloud.userID)
                loadAttempts += 1
                if offline { throw URLError(.notConnectedToInternet) }
                return authoritative
            }
        )

        try auth.installSessionForTesting(session)
        let openedOffline = await waitUntil {
            appState.isAccountReady && appState.isCloudWritePaused
        }
        XCTAssertTrue(openedOffline)
        XCTAssertNil(appState.accountPreparationError)
        XCTAssertEqual(customExerciseNames(in: appState.workoutStore), ["Offline Preserved Exercise"])
        XCTAssertEqual(appState.workoutStore.workoutSummaries.count, 1)
        XCTAssertEqual(loadAttempts, 1)

        offline = false
        await appState.forceCloudSync()
        let reconciled = await waitUntil { !appState.isCloudWritePaused }

        XCTAssertTrue(reconciled)
        XCTAssertTrue(appState.isAccountReady)
        XCTAssertEqual(loadAttempts, 2)
        XCTAssertEqual(customExerciseNames(in: appState.workoutStore), ["Offline Preserved Exercise"])
        XCTAssertEqual(appState.workoutStore.workoutSummaries.count, 1)
    }

    func testCanonicalCloudConflictRequiresChoiceAndCanLoadVerifiedCloudHistory() async throws {
        let directory = try temporaryDirectory(named: "cloud-conflict-use-cloud")
        let defaults = temporaryDefaults(named: "cloud-conflict-use-cloud")
        let auth = AuthService(keychain: InMemoryKeychainStore(), defaults: defaults)
        let cloud = cloudSession(userID: "cloud-conflict-use-cloud-user")
        let session = AppAccountSession.cloud(cloud)
        let owner = BackupOwner(
            accountID: session.storageKey,
            userID: cloud.userID,
            email: cloud.email,
            remote: true
        )
        let localStore = try WorkoutStore(
            accountStorageKey: session.storageKey,
            directoryURL: directory
        )
        let localExercise = try localStore.addExercise(name: "Local Conflict Exercise")
        _ = try localStore.createWorkout(
            date: Date(timeIntervalSince1970: 1_750_000_100),
            exercises: [
                WorkoutExerciseDraft(
                    exerciseID: localExercise.id,
                    sets: [.init(weight: 80, reps: 8)]
                )
            ]
        )
        let remote = try remoteBackupData(
            exerciseName: "Cloud Conflict Exercise",
            owner: owner
        )
        let appState = try AppState(
            auth: auth,
            defaults: defaults,
            workoutDirectoryURL: directory,
            remoteStateLoader: { requestedUserID in
                XCTAssertEqual(requestedUserID, cloud.userID)
                return remote
            }
        )

        try auth.installSessionForTesting(session)
        let conflictReady = await waitUntil { appState.cloudSyncConflict != nil }

        XCTAssertTrue(conflictReady)
        XCTAssertFalse(appState.isAccountReady)
        XCTAssertEqual(appState.cloudSyncConflict?.localWorkoutCount, 1)
        XCTAssertEqual(appState.cloudSyncConflict?.cloudWorkoutCount, 1)
        let localBackup = String(decoding: try appState.cloudSyncConflictBackupData(), as: UTF8.self)
        XCTAssertTrue(localBackup.contains("Local Conflict Exercise"))
        XCTAssertFalse(localBackup.contains("Cloud Conflict Exercise"))

        appState.resolveCloudSyncConflict(useCloudVersion: true)
        let accountReady = await waitUntil {
            appState.isAccountReady &&
                self.customExerciseNames(in: appState.workoutStore) ==
                    ["Cloud Conflict Exercise"]
        }

        XCTAssertTrue(accountReady)
        XCTAssertNil(appState.cloudSyncConflict)
    }

    func testCloudConflictChoiceRejectsAChangedRemoteWithoutReplacingLocalHistory() async throws {
        let directory = try temporaryDirectory(named: "cloud-conflict-stale-remote")
        let defaults = temporaryDefaults(named: "cloud-conflict-stale-remote")
        let auth = AuthService(keychain: InMemoryKeychainStore(), defaults: defaults)
        let cloud = cloudSession(userID: "cloud-conflict-stale-user")
        let session = AppAccountSession.cloud(cloud)
        let owner = BackupOwner(
            accountID: session.storageKey,
            userID: cloud.userID,
            email: cloud.email,
            remote: true
        )
        let localStore = try WorkoutStore(
            accountStorageKey: session.storageKey,
            directoryURL: directory
        )
        _ = try localStore.addExercise(name: "Preserved Local Exercise")
        let firstRemote = try remoteBackupData(exerciseName: "First Cloud Exercise", owner: owner)
        let changedRemote = try remoteBackupData(exerciseName: "Changed Cloud Exercise", owner: owner)
        var loads = 0
        let appState = try AppState(
            auth: auth,
            defaults: defaults,
            workoutDirectoryURL: directory,
            remoteStateLoader: { _ in
                loads += 1
                return loads == 1 ? firstRemote : changedRemote
            }
        )

        try auth.installSessionForTesting(session)
        let conflictReady = await waitUntil { appState.cloudSyncConflict != nil }
        XCTAssertTrue(conflictReady)

        appState.resolveCloudSyncConflict(useCloudVersion: true)
        let rejected = await waitUntil {
            appState.accountPreparationError != nil &&
                !appState.isResolvingCloudSyncConflict
        }

        XCTAssertTrue(rejected)
        XCTAssertFalse(appState.isAccountReady)
        XCTAssertNotNil(appState.cloudSyncConflict)
        let preserved = try WorkoutStore(
            accountStorageKey: session.storageKey,
            directoryURL: directory
        )
        XCTAssertEqual(customExerciseNames(in: preserved), ["Preserved Local Exercise"])
    }

    func testCloudConflictCanKeepLocalHistoryWithFreshRevisionCAS() async throws {
        let directory = try temporaryDirectory(named: "cloud-conflict-keep-local")
        let defaults = temporaryDefaults(named: "cloud-conflict-keep-local")
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: defaults
        )
        let cloud = cloudSession(userID: "00000000-0000-4000-8000-000000000101")
        let session = AppAccountSession.cloud(cloud)
        let owner = BackupOwner(
            accountID: cloud.userID,
            userID: cloud.userID,
            email: cloud.email,
            remote: true
        )
        let localStore = try WorkoutStore(
            accountStorageKey: session.storageKey,
            directoryURL: directory
        )
        _ = try localStore.addExercise(name: "Keep Local Exercise")
        let remoteData = try remoteBackupData(exerciseName: "Replace Cloud Exercise", owner: owner)
        let remoteObject = try XCTUnwrap(
            JSONSerialization.jsonObject(with: remoteData) as? [String: Any]
        )
        let revision0 = "2026-07-23T09:00:00.000000Z"
        let revision1 = "2026-07-23T09:00:01.000000Z"
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            switch (request.url?.path, request.httpMethod) {
            case ("/rest/v1/user_states", "GET"):
                let response: [[String: Any]] = [[
                    "state": remoteObject,
                    "updated_at": revision0
                ]]
                let data = try JSONSerialization.data(withJSONObject: response)
                return (HTTPURLResponse(
                    url: try XCTUnwrap(request.url),
                    statusCode: 200,
                    httpVersion: nil,
                    headerFields: ["Content-Type": "application/json"]
                )!, data)
            case ("/rest/v1/user_states", "PATCH"):
                let revisionFilter = URLComponents(
                    url: try XCTUnwrap(request.url),
                    resolvingAgainstBaseURL: false
                )?.queryItems?.first(where: { $0.name == "updated_at" })?.value
                XCTAssertEqual(revisionFilter, "eq.\(revision0)")
                let body = String(decoding: try XCTUnwrap(request.httpBody), as: UTF8.self)
                XCTAssertTrue(body.contains("Keep Local Exercise"))
                return try AuthURLProtocolStub.response(
                    for: request,
                    json: #"[{"updated_at":"\#(revision1)"}]"#
                )
            case ("/rest/v1/profiles", "POST"):
                return try AuthURLProtocolStub.response(for: request, json: "{}")
            case ("/rest/v1/rpc/social_sync_workout_durations", "POST"):
                return try workoutDurationSyncResponse(for: request)
            default:
                XCTFail("Unexpected conflict request: \(request.url?.absoluteString ?? "nil")")
                return try AuthURLProtocolStub.response(
                    for: request,
                    statusCode: 404,
                    json: "{}"
                )
            }
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }
        let appState = try AppState(
            auth: auth,
            defaults: defaults,
            workoutDirectoryURL: directory,
            cloudURLSession: urlSession
        )

        try auth.installSessionForTesting(session)
        let conflictReady = await waitUntil { appState.cloudSyncConflict != nil }
        XCTAssertTrue(conflictReady)
        appState.resolveCloudSyncConflict(useCloudVersion: false)
        let accountReady = await waitUntil { appState.isAccountReady }
        XCTAssertTrue(accountReady)

        XCTAssertEqual(
            customExerciseNames(in: appState.workoutStore),
            ["Keep Local Exercise"]
        )
        XCTAssertEqual(
            recorder.requests.filter {
                $0.url?.path == "/rest/v1/user_states" && $0.httpMethod == "PATCH"
            }.count,
            1
        )
    }

    func testStaleCASMergesChangesFromBothDevicesWithPersistedBaseline() async throws {
        let directory = try temporaryDirectory(named: "manual-sync-three-way")
        let defaults = temporaryDefaults(named: "manual-sync-three-way")
        let recorder = AuthRequestRecorder()
        let patchProbe = BlockingPatchConcurrencyProbe()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: defaults
        )
        let cloud = cloudSession(userID: "00000000-0000-4000-8000-000000000109")
        let session = AppAccountSession.cloud(cloud)
        let owner = BackupOwner(
            accountID: cloud.userID,
            userID: cloud.userID,
            email: cloud.email,
            remote: true
        )
        let baselineData = try remoteBackupData(
            exerciseName: "Shared Baseline Exercise",
            owner: owner
        )
        let changedRemoteData = try remoteBackupData(
            exerciseName: "Other Device Exercise",
            owner: owner
        )
        let baselineObject = try XCTUnwrap(
            JSONSerialization.jsonObject(with: baselineData) as? [String: Any]
        )
        let changedRemoteObject = try XCTUnwrap(
            JSONSerialization.jsonObject(with: changedRemoteData) as? [String: Any]
        )
        var getCount = 0
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            switch (request.url?.path, request.httpMethod) {
            case ("/rest/v1/user_states", "GET"):
                getCount += 1
                let response: [[String: Any]] = [[
                    "state": getCount == 1 ? baselineObject : changedRemoteObject,
                    "updated_at": getCount == 1
                        ? "2026-08-05T09:00:00.000000Z"
                        : "2026-08-05T09:00:01.000000Z"
                ]]
                let data = try JSONSerialization.data(withJSONObject: response)
                return try AuthURLProtocolStub.response(
                    for: request,
                    json: String(decoding: data, as: UTF8.self)
                )
            case ("/rest/v1/user_states", "PATCH"):
                // A successful HTTP response with no returned row means the CAS predicate
                // no longer matched and must trigger a fresh GET.
                let requestNumber = patchProbe.beginRequest()
                defer { patchProbe.finishRequest() }
                if requestNumber == 1 {
                    if !patchProbe.waitForFirstRequestRelease() {
                        throw URLError(.timedOut)
                    }
                    return try AuthURLProtocolStub.response(for: request, json: "[]")
                }
                return try AuthURLProtocolStub.response(
                    for: request,
                    json: #"[{"updated_at":"2026-08-05T09:00:02.000000Z"}]"#
                )
            case ("/rest/v1/profiles", "POST"):
                // A successful state write is followed by the usual profile upsert.
                return try AuthURLProtocolStub.response(for: request, json: "{}")
            case ("/rest/v1/rpc/social_sync_workout_durations", "POST"):
                return try workoutDurationSyncResponse(for: request)
            default:
                XCTFail("Unexpected manual three-way request: \(request.url?.absoluteString ?? "nil")")
                return try AuthURLProtocolStub.response(
                    for: request,
                    statusCode: 404,
                    json: "{}"
                )
            }
        }
        defer {
            patchProbe.releaseFirstRequest()
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }
        let appState = try AppState(
            auth: auth,
            defaults: defaults,
            workoutDirectoryURL: directory,
            cloudURLSession: urlSession
        )

        try auth.installSessionForTesting(session)
        let accountBecameReady = await waitUntil { appState.isAccountReady }
        XCTAssertTrue(accountBecameReady)
        let automaticSaveStarted = await waitUntil { patchProbe.requestCount == 1 }
        guard automaticSaveStarted else {
            XCTFail("The activation save did not start.")
            return
        }
        let manualSync = Task { await appState.forceCloudSync() }
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(patchProbe.maximumConcurrentRequestCount, 1)
        _ = try appState.workoutStore.addExercise(name: "This Device Exercise")
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertEqual(patchProbe.maximumConcurrentRequestCount, 1)
        patchProbe.releaseFirstRequest()
        await manualSync.value
        try await Task.sleep(for: .seconds(2))

        // The stale write is reloaded and merged workout by workout against the
        // persisted baseline: the other device's workout edit and this device's new
        // exercise both survive, and no whole-history choice is shown.
        XCTAssertNil(appState.cloudSyncConflict)
        XCTAssertNotEqual(appState.cloudSyncStatus, .conflict)
        XCTAssertEqual(getCount, 2)
        let patchRequests = recorder.requests.filter {
            $0.url?.path == "/rest/v1/user_states" && $0.httpMethod == "PATCH"
        }
        XCTAssertGreaterThanOrEqual(patchRequests.count, 2)
        let mergedPatchBody = String(
            decoding: try XCTUnwrap(patchRequests.last?.httpBody),
            as: UTF8.self
        )
        XCTAssertTrue(mergedPatchBody.contains("This Device Exercise"))
        XCTAssertTrue(mergedPatchBody.contains("Other Device Exercise"))
        XCTAssertFalse(mergedPatchBody.contains("Shared Baseline Exercise"))
        XCTAssertEqual(patchProbe.maximumConcurrentRequestCount, 1)
        let localNames: Set<String> = Set(customExerciseNames(in: appState.workoutStore))
        XCTAssertTrue(localNames.contains("This Device Exercise"))
        XCTAssertTrue(localNames.contains("Other Device Exercise"))
        XCTAssertFalse(localNames.contains("Shared Baseline Exercise"))
        XCTAssertEqual(appState.workoutStore.workouts.count, 1)
    }

    func testSignOutFlushesPendingWritableCloudStateBeforeLogout() async throws {
        let directory = try temporaryDirectory(named: "signout-cloud-flush")
        let defaults = temporaryDefaults(named: "signout-cloud-flush")
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: defaults
        )
        let cloud = cloudSession(userID: "00000000-0000-4000-8000-000000000102")
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            switch (request.url?.path, request.httpMethod) {
            case ("/rest/v1/user_states", "GET"):
                return try AuthURLProtocolStub.response(for: request, json: "[]")
            case ("/rest/v1/user_states", "POST"):
                return try AuthURLProtocolStub.response(
                    for: request,
                    json: #"[{"updated_at":"2026-07-22T12:00:00.000000Z"}]"#
                )
            case ("/rest/v1/user_states", "PATCH"):
                return try AuthURLProtocolStub.response(
                    for: request,
                    json: #"[{"updated_at":"2026-07-22T12:00:01.000000Z"}]"#
                )
            case ("/rest/v1/profiles", "POST"), ("/auth/v1/logout", "POST"):
                return try AuthURLProtocolStub.response(for: request, json: "{}")
            case ("/rest/v1/rpc/social_sync_workout_durations", "POST"):
                return try workoutDurationSyncResponse(for: request)
            default:
                XCTFail("Unexpected cloud/logout request: \(request.httpMethod ?? "nil") \(request.url?.absoluteString ?? "nil")")
                return try AuthURLProtocolStub.response(for: request, statusCode: 404, json: "{}")
            }
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        let appState = try AppState(
            auth: auth,
            defaults: defaults,
            workoutDirectoryURL: directory,
            cloudURLSession: urlSession,
            garminBindingStore: GarminDeviceBindingStore(keychain: InMemoryKeychainStore())
        )
        try auth.installSessionForTesting(.cloud(cloud))
        let accountReady = await waitUntil { appState.isAccountReady }
        XCTAssertTrue(accountReady)
        let baselineRequestCount = recorder.requests.count

        _ = try appState.workoutStore.addExercise(name: "Last-second cloud edit")
        await Task.yield()
        let signedOut = await appState.signOut()

        XCTAssertTrue(signedOut)
        XCTAssertNil(auth.session)
        let finalRequests = Array(recorder.requests.dropFirst(baselineRequestCount))
        let stateWrites = finalRequests.filter {
            $0.url?.path == "/rest/v1/user_states" && $0.httpMethod == "PATCH"
        }
        XCTAssertFalse(stateWrites.isEmpty)
        let finalStateWrite = try XCTUnwrap(stateWrites.last)
        let finalBody = String(decoding: try XCTUnwrap(finalStateWrite.httpBody), as: UTF8.self)
        XCTAssertTrue(finalBody.contains("Last-second cloud edit"))

        let patchIndex = try XCTUnwrap(finalRequests.lastIndex(where: {
            $0.url?.path == "/rest/v1/user_states" && $0.httpMethod == "PATCH"
        }))
        let profileIndex = try XCTUnwrap(finalRequests.lastIndex(where: {
            $0.url?.path == "/rest/v1/profiles" && $0.httpMethod == "POST"
        }))
        let logoutIndex = try XCTUnwrap(finalRequests.firstIndex(where: {
            $0.url?.path == "/auth/v1/logout" && $0.httpMethod == "POST"
        }))
        XCTAssertLessThan(patchIndex, profileIndex)
        XCTAssertLessThan(profileIndex, logoutIndex)
    }

    func testSignOutUploadFailureClearsLocalSessionAndRetainsAccountStore() async throws {
        let directory = try temporaryDirectory(named: "signout-cloud-failure")
        let defaults = temporaryDefaults(named: "signout-cloud-failure")
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: defaults
        )
        let cloud = cloudSession(userID: "00000000-0000-4000-8000-000000000103")
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            switch (request.url?.path, request.httpMethod) {
            case ("/rest/v1/user_states", "GET"):
                return try AuthURLProtocolStub.response(for: request, json: "[]")
            case ("/rest/v1/user_states", "POST"):
                return try AuthURLProtocolStub.response(
                    for: request,
                    json: #"[{"updated_at":"2026-07-22T12:00:00.000000Z"}]"#
                )
            case ("/rest/v1/user_states", "PATCH"):
                return try AuthURLProtocolStub.response(
                    for: request,
                    statusCode: 503,
                    json: #"{"message":"temporarily unavailable"}"#
                )
            case ("/rest/v1/profiles", "POST"), ("/auth/v1/logout", "POST"):
                return try AuthURLProtocolStub.response(for: request, json: "{}")
            case ("/rest/v1/rpc/social_sync_workout_durations", "POST"):
                return try workoutDurationSyncResponse(for: request)
            default:
                XCTFail("Unexpected failed-upload logout request: \(request.url?.absoluteString ?? "nil")")
                return try AuthURLProtocolStub.response(for: request, statusCode: 404, json: "{}")
            }
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        let appState = try AppState(
            auth: auth,
            defaults: defaults,
            workoutDirectoryURL: directory,
            cloudURLSession: urlSession,
            garminBindingStore: GarminDeviceBindingStore(keychain: InMemoryKeychainStore())
        )
        try auth.installSessionForTesting(.cloud(cloud))
        let accountReady = await waitUntil { appState.isAccountReady }
        XCTAssertTrue(accountReady)
        let baselineRequestCount = recorder.requests.count

        _ = try appState.workoutStore.addExercise(name: "Unsynced logout edit")
        await Task.yield()
        let signedOut = await appState.signOut()

        XCTAssertTrue(signedOut)
        XCTAssertNil(auth.session)
        let retainedStore = try WorkoutStore(
            accountStorageKey: AppAccountSession.cloud(cloud).storageKey,
            directoryURL: directory
        )
        XCTAssertTrue(customExerciseNames(in: retainedStore).contains("Unsynced logout edit"))
        XCTAssertNotEqual(appState.toasts.current?.kind, .error)
        XCTAssertNotNil(appState.toasts.current)
        let finalRequests = Array(recorder.requests.dropFirst(baselineRequestCount))
        let failedStateWrites = finalRequests.filter {
            $0.url?.path == "/rest/v1/user_states" && $0.httpMethod == "PATCH"
        }
        XCTAssertFalse(failedStateWrites.isEmpty)
        let finalFailedBody = String(
            decoding: try XCTUnwrap(failedStateWrites.last?.httpBody),
            as: UTF8.self
        )
        XCTAssertTrue(finalFailedBody.contains("Unsynced logout edit"))
        XCTAssertEqual(finalRequests.filter {
            $0.url?.path == "/auth/v1/logout" && $0.httpMethod == "POST"
        }.count, 1)
    }

    func testSignOutRepeatsFinalUploadWhenStoreChangesDuringAwait() async throws {
        let directory = try temporaryDirectory(named: "signout-stable-snapshot")
        let defaults = temporaryDefaults(named: "signout-stable-snapshot")
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: defaults
        )
        let account = cloudSession(userID: "00000000-0000-4000-8000-000000000104")
        let accountSession = AppAccountSession.cloud(account)
        let seededStore = try WorkoutStore(
            accountStorageKey: accountSession.storageKey,
            directoryURL: directory
        )
        _ = try seededStore.seedBuiltInExercises()
        _ = try seededStore.seedDefaultMuscleMappings()

        let firstFinalPatchStarted = expectation(description: "first final PATCH started")
        let firstFinalPatchGate = DispatchSemaphore(value: 0)
        let revision0 = "2026-07-22T12:10:00.000000Z"
        let revision1 = "2026-07-22T12:10:01.000000Z"
        let revision2 = "2026-07-22T12:10:02.000000Z"
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            switch (request.url?.path, request.httpMethod) {
            case ("/rest/v1/user_states", "GET"):
                return try AuthURLProtocolStub.response(for: request, json: "[]")
            case ("/rest/v1/user_states", "POST"):
                return try AuthURLProtocolStub.response(
                    for: request,
                    json: #"[{"updated_at":"\#(revision0)"}]"#
                )
            case ("/rest/v1/user_states", "PATCH"):
                let patchCount = recorder.requests.filter {
                    $0.url?.path == "/rest/v1/user_states" && $0.httpMethod == "PATCH"
                }.count
                if patchCount == 1 {
                    firstFinalPatchStarted.fulfill()
                    _ = firstFinalPatchGate.wait(timeout: .now() + 5)
                }
                let revision = patchCount == 1 ? revision1 : revision2
                return try AuthURLProtocolStub.response(
                    for: request,
                    json: #"[{"updated_at":"\#(revision)"}]"#
                )
            case ("/rest/v1/profiles", "POST"), ("/auth/v1/logout", "POST"):
                return try AuthURLProtocolStub.response(for: request, json: "{}")
            case ("/rest/v1/rpc/social_sync_workout_durations", "POST"):
                return try workoutDurationSyncResponse(for: request)
            default:
                XCTFail("Unexpected stable-signout request: \(request.url?.absoluteString ?? "nil")")
                return try AuthURLProtocolStub.response(for: request, statusCode: 404, json: "{}")
            }
        }
        defer {
            firstFinalPatchGate.signal()
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        let appState = try AppState(
            auth: auth,
            defaults: defaults,
            workoutDirectoryURL: directory,
            cloudURLSession: urlSession,
            garminBindingStore: GarminDeviceBindingStore(keychain: InMemoryKeychainStore())
        )
        try auth.installSessionForTesting(accountSession)
        let accountReady = await waitUntil { appState.isAccountReady }
        XCTAssertTrue(accountReady)
        let baselineRequestCount = recorder.requests.count

        _ = try appState.workoutStore.addExercise(name: "Before final sign-out upload")
        let signOutTask = Task { await appState.signOut() }
        await fulfillment(of: [firstFinalPatchStarted], timeout: 3)
        _ = try appState.workoutStore.addExercise(name: "Added during final upload")
        firstFinalPatchGate.signal()

        let signedOut = await signOutTask.value
        XCTAssertTrue(signedOut)
        let finalRequests = Array(recorder.requests.dropFirst(baselineRequestCount))
        let patches = finalRequests.filter {
            $0.url?.path == "/rest/v1/user_states" && $0.httpMethod == "PATCH"
        }
        XCTAssertGreaterThanOrEqual(patches.count, 2)
        let firstBody = String(decoding: try XCTUnwrap(patches.first?.httpBody), as: UTF8.self)
        let lastBody = String(decoding: try XCTUnwrap(patches.last?.httpBody), as: UTF8.self)
        XCTAssertFalse(firstBody.contains("Added during final upload"))
        XCTAssertTrue(lastBody.contains("Added during final upload"))
        let lastPatchIndex = try XCTUnwrap(finalRequests.lastIndex(where: {
            $0.url?.path == "/rest/v1/user_states" && $0.httpMethod == "PATCH"
        }))
        let logoutIndex = try XCTUnwrap(finalRequests.firstIndex(where: {
            $0.url?.path == "/auth/v1/logout"
        }))
        XCTAssertLessThan(lastPatchIndex, logoutIndex)
    }

    func testSignOutWaitsForInFlightAutosaveAndUsesReturnedRevision() async throws {
        let directory = try temporaryDirectory(named: "signout-inflight-cas")
        let defaults = temporaryDefaults(named: "signout-inflight-cas")
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: defaults
        )
        let account = cloudSession(userID: "00000000-0000-4000-8000-000000000105")
        let accountSession = AppAccountSession.cloud(account)
        let seededStore = try WorkoutStore(
            accountStorageKey: accountSession.storageKey,
            directoryURL: directory
        )
        _ = try seededStore.seedBuiltInExercises()
        _ = try seededStore.seedDefaultMuscleMappings()

        let inFlightPatchStarted = expectation(description: "autosave PATCH started")
        let inFlightPatchGate = DispatchSemaphore(value: 0)
        let revision0 = "2026-07-22T12:20:00.000000Z"
        let revision1 = "2026-07-22T12:20:01.000000Z"
        let revision2 = "2026-07-22T12:20:02.000000Z"
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            switch (request.url?.path, request.httpMethod) {
            case ("/rest/v1/user_states", "GET"):
                return try AuthURLProtocolStub.response(for: request, json: "[]")
            case ("/rest/v1/user_states", "POST"):
                return try AuthURLProtocolStub.response(
                    for: request,
                    json: #"[{"updated_at":"\#(revision0)"}]"#
                )
            case ("/rest/v1/user_states", "PATCH"):
                let patchCount = recorder.requests.filter {
                    $0.url?.path == "/rest/v1/user_states" && $0.httpMethod == "PATCH"
                }.count
                let revisionFilter = URLComponents(
                    url: try XCTUnwrap(request.url),
                    resolvingAgainstBaseURL: false
                )?.queryItems?.first(where: { $0.name == "updated_at" })?.value
                if patchCount == 1 {
                    XCTAssertEqual(revisionFilter, "eq.\(revision0)")
                    inFlightPatchStarted.fulfill()
                    _ = inFlightPatchGate.wait(timeout: .now() + 5)
                    return try AuthURLProtocolStub.response(
                        for: request,
                        json: #"[{"updated_at":"\#(revision1)"}]"#
                    )
                }
                guard revisionFilter == "eq.\(revision1)" else {
                    return try AuthURLProtocolStub.response(for: request, json: "[]")
                }
                return try AuthURLProtocolStub.response(
                    for: request,
                    json: #"[{"updated_at":"\#(revision2)"}]"#
                )
            case ("/rest/v1/profiles", "POST"), ("/auth/v1/logout", "POST"):
                return try AuthURLProtocolStub.response(for: request, json: "{}")
            case ("/rest/v1/rpc/social_sync_workout_durations", "POST"):
                return try workoutDurationSyncResponse(for: request)
            default:
                XCTFail("Unexpected in-flight-signout request: \(request.url?.absoluteString ?? "nil")")
                return try AuthURLProtocolStub.response(for: request, statusCode: 404, json: "{}")
            }
        }
        defer {
            inFlightPatchGate.signal()
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }

        let appState = try AppState(
            auth: auth,
            defaults: defaults,
            workoutDirectoryURL: directory,
            cloudURLSession: urlSession,
            garminBindingStore: GarminDeviceBindingStore(keychain: InMemoryKeychainStore())
        )
        try auth.installSessionForTesting(accountSession)
        let accountReady = await waitUntil { appState.isAccountReady }
        XCTAssertTrue(accountReady)
        let baselineRequestCount = recorder.requests.count

        _ = try appState.workoutStore.addExercise(name: "In-flight autosave")
        await Task.yield()
        appState.saveBeforeBackgrounding()
        await fulfillment(of: [inFlightPatchStarted], timeout: 3)
        _ = try appState.workoutStore.addExercise(name: "Queued behind autosave")
        let signOutTask = Task { await appState.signOut() }
        let signOutStarted = await waitUntil { appState.isSigningOut }
        XCTAssertTrue(signOutStarted)
        inFlightPatchGate.signal()

        let signedOut = await signOutTask.value
        XCTAssertTrue(signedOut)
        let finalRequests = Array(recorder.requests.dropFirst(baselineRequestCount))
        let patches = finalRequests.filter {
            $0.url?.path == "/rest/v1/user_states" && $0.httpMethod == "PATCH"
        }
        XCTAssertEqual(patches.count, 2)
        let firstBody = String(decoding: try XCTUnwrap(patches.first?.httpBody), as: UTF8.self)
        let lastBody = String(decoding: try XCTUnwrap(patches.last?.httpBody), as: UTF8.self)
        XCTAssertTrue(firstBody.contains("In-flight autosave"))
        XCTAssertFalse(firstBody.contains("Queued behind autosave"))
        XCTAssertTrue(lastBody.contains("Queued behind autosave"))
        XCTAssertNil(auth.session)
    }

    func testPWACloudActivationKeepsExtensionsLocalAndWritesLegacyCore() async throws {
        let directory = try temporaryDirectory(named: "pwa-shared-activation")
        let defaults = temporaryDefaults(named: "pwa-shared-activation")
        let recorder = AuthRequestRecorder()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthURLProtocolStub.self]
        let urlSession = URLSession(configuration: configuration)
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            urlSession: urlSession,
            defaults: defaults
        )
        let cloud = cloudSession(userID: "pwa-shared-user")
        let pwaData = try pwaFlatCloudData(exerciseName: "Browser Workout")
        let pwaObject = try XCTUnwrap(
            JSONSerialization.jsonObject(with: pwaData) as? [String: Any]
        )
        let revision0 = "2026-08-04T08:00:00.000000Z"
        AuthURLProtocolStub.handler = { request in
            recorder.append(request)
            switch (request.url?.path, request.httpMethod) {
            case ("/rest/v1/user_states", "GET"):
                let response = try JSONSerialization.data(withJSONObject: [[
                    "state": pwaObject,
                    "updated_at": revision0
                ]])
                return try AuthURLProtocolStub.response(
                    for: request,
                    json: String(decoding: response, as: UTF8.self)
                )
            case ("/rest/v1/user_states", "PATCH"):
                let body = try XCTUnwrap(request.httpBody)
                let object = try XCTUnwrap(
                    JSONSerialization.jsonObject(with: body) as? [String: Any]
                )
                let revision = try XCTUnwrap(object["updated_at"] as? String)
                let response = try JSONSerialization.data(withJSONObject: [[
                    "updated_at": revision
                ]])
                return try AuthURLProtocolStub.response(
                    for: request,
                    json: String(decoding: response, as: UTF8.self)
                )
            case ("/rest/v1/profiles", "POST"):
                return try AuthURLProtocolStub.response(for: request, json: "{}")
            case ("/rest/v1/rpc/social_sync_workout_durations", "POST"):
                return try workoutDurationSyncResponse(for: request)
            case ("/rest/v1/rpc/social_dashboard", "POST"):
                return try AuthURLProtocolStub.response(
                    for: request,
                    json: """
                    {
                      "version": 1,
                      "self": {
                        "profileId": "p_00000000000000000000000000000001",
                        "friendCode": "p_00000000000000000000000000000001",
                        "displayName": "Cloud Athlete",
                        "xp": 0,
                        "level": 1,
                        "workouts": 0,
                        "statsAvailable": true,
                        "progressUpdatedAt": "2026-08-09T12:00:00Z",
                        "privacy": {
                          "allowRequests": true,
                          "shareProgress": true,
                          "shareRecentWorkouts": true,
                          "shareRecords": true
                        },
                        "settingsRevision": 1
                      },
                      "friends": [],
                      "incoming": [],
                      "outgoing": [],
                      "blocked": [],
                      "pendingWorkoutInviteCount": 0
                    }
                    """
                )
            case ("/rest/v1/rpc/social_my_friend_code", "POST"):
                return try AuthURLProtocolStub.response(
                    for: request,
                    statusCode: 404,
                    json: #"{"code":"PGRST202","message":"function unavailable"}"#
                )
            default:
                XCTFail("Unexpected PWA shared-state request: \(request.url?.absoluteString ?? "nil")")
                return try AuthURLProtocolStub.response(for: request, statusCode: 404, json: "{}")
            }
        }
        defer {
            AuthURLProtocolStub.handler = nil
            urlSession.invalidateAndCancel()
        }
        let appState = try AppState(
            auth: auth,
            defaults: defaults,
            workoutDirectoryURL: directory,
            cloudURLSession: urlSession
        )

        try auth.installSessionForTesting(.cloud(cloud))
        let accountReady = await waitUntil {
            appState.isAccountReady &&
                self.customExerciseNames(in: appState.workoutStore) == ["Browser Workout"]
        }
        XCTAssertTrue(accountReady)
        XCTAssertFalse(appState.isCloudWritePaused)
        let migrationUploaded = await waitUntil {
            recorder.requests.contains {
                $0.url?.path == "/rest/v1/user_states" && $0.httpMethod == "PATCH"
            }
        }
        XCTAssertTrue(migrationUploaded)

        _ = try appState.workoutStore.addExercise(name: "Native Local Change")
        appState.saveBeforeBackgrounding()
        let nativeChangeUploaded = await waitUntil {
            recorder.requests.contains { request in
                guard request.url?.path == "/rest/v1/user_states",
                      request.httpMethod == "PATCH",
                      let body = request.httpBody else { return false }
                return String(decoding: body, as: UTF8.self).contains("Native Local Change")
            }
        }
        XCTAssertTrue(nativeChangeUploaded)
        await appState.forceCloudSync()
        let dashboard = try await appState.refreshSocialDashboard()

        XCTAssertTrue(dashboard.friends.isEmpty)
        XCTAssertFalse(appState.isCloudWritePaused)
        let patches = recorder.requests.filter {
            $0.url?.path == "/rest/v1/user_states" && $0.httpMethod == "PATCH"
        }
        XCTAssertGreaterThanOrEqual(patches.count, 3)
        for patch in patches {
            let body = try XCTUnwrap(patch.httpBody)
            let object = try XCTUnwrap(
                JSONSerialization.jsonObject(with: body) as? [String: Any]
            )
            let state = try XCTUnwrap(object["state"] as? [String: Any])
            XCTAssertEqual(
                Set(state.keys),
                Set([
                    "schemaVersion", "exportedAt", "app", "diagnostics", "owner",
                    "exercises", "sessions", "summary"
                ])
            )
            XCTAssertNil(state["extensions"])
            XCTAssertNil(state["language"])
            XCTAssertFalse((state["exercises"] as? [[String: Any]])?.contains {
                $0["loadProfile"] != nil
            } ?? true)
        }

        let reopened = try WorkoutStore(
            accountStorageKey: AppAccountSession.cloud(cloud).storageKey,
            directoryURL: directory
        )
        let persistedExtensions = try XCTUnwrap(reopened.cloudExtensionsData)
        let persistedRoot = try XCTUnwrap(
            JSONSerialization.jsonObject(with: persistedExtensions) as? [String: Any]
        )
        XCTAssertNotNil(persistedRoot["pwa"])
    }

    func testForeignPWAOwnerCannotReplacePersistedAccountState() async throws {
        let directory = try temporaryDirectory(named: "pwa-owner-mismatch")
        let defaults = temporaryDefaults(named: "pwa-owner-mismatch")
        let auth = AuthService(
            keychain: InMemoryKeychainStore(),
            defaults: defaults
        )
        let cloud = cloudSession(userID: "expected-user")
        let session = AppAccountSession.cloud(cloud)
        let persisted = try WorkoutStore(
            accountStorageKey: session.storageKey,
            directoryURL: directory
        )
        _ = try persisted.addExercise(name: "Persisted Private Exercise")
        let foreign = try pwaSchemaCloudData(
            exerciseName: "Foreign Exercise",
            userID: "other-user"
        )
        let appState = try AppState(
            auth: auth,
            defaults: defaults,
            workoutDirectoryURL: directory,
            remoteStateLoader: { _ in foreign }
        )

        try auth.installSessionForTesting(session)
        let accountReady = await waitUntil { appState.isAccountReady }

        XCTAssertTrue(accountReady)
        XCTAssertEqual(
            customExerciseNames(in: appState.workoutStore),
            ["Persisted Private Exercise"]
        )
        XCTAssertTrue(appState.isCloudWritePaused)
        XCTAssertEqual(appState.toasts.current?.kind, .error)
    }

    func testAccountActivationHidesPriorStoreAndDiscardsLateOwnerlessRestore() async throws {
        let directory = try temporaryDirectory(named: "account-race")
        let defaults = temporaryDefaults(named: "account-race")
        let keychain = InMemoryKeychainStore()
        let auth = AuthService(keychain: keychain, defaults: defaults)
        let ownerlessA = try remoteBackupData(exerciseName: "Late Account A", owner: nil)
        let cloudB = cloudSession(userID: "user-b")
        let ownerB = BackupOwner(
            accountID: AppAccountSession.cloud(cloudB).storageKey,
            userID: cloudB.userID,
            email: cloudB.email,
            remote: true
        )
        let remoteB = try remoteBackupData(exerciseName: "Account B", owner: ownerB)
        let gate = RemoteStateGate(
            values: ["user-a": ownerlessA, "user-b": remoteB],
            expectations: [
                "user-a": expectation(description: "account A load started"),
                "user-b": expectation(description: "account B load started")
            ]
        )
        let appState = try AppState(
            auth: auth,
            defaults: defaults,
            workoutDirectoryURL: directory,
            remoteStateLoader: { userID in try await gate.load(userID: userID) }
        )

        try auth.installSessionForTesting(
            .local(
                id: "00000000-0000-4000-8000-000000000002",
                displayName: "Prior"
            )
        )
        let priorReady = await waitUntil { appState.isAccountReady }
        XCTAssertTrue(priorReady)
        _ = try appState.workoutStore.addExercise(name: "Prior Account Secret")

        let cloudA = cloudSession(userID: "user-a")
        try auth.installSessionForTesting(.cloud(cloudA))
        await fulfillment(of: [gate.expectation(for: "user-a")], timeout: 2)
        XCTAssertFalse(appState.isAccountReady)
        XCTAssertEqual(customExerciseNames(in: appState.workoutStore), ["Prior Account Secret"])

        try auth.installSessionForTesting(.cloud(cloudB))
        await fulfillment(of: [gate.expectation(for: "user-b")], timeout: 2)
        XCTAssertFalse(appState.isAccountReady)
        gate.release(userID: "user-b")
        let accountBReady = await waitUntil {
            appState.isAccountReady && self.customExerciseNames(in: appState.workoutStore) == ["Account B"]
        }
        XCTAssertTrue(accountBReady)

        gate.release(userID: "user-a")
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(auth.session?.cloud?.userID, "user-b")
        XCTAssertTrue(appState.isAccountReady)
        XCTAssertEqual(customExerciseNames(in: appState.workoutStore), ["Account B"])
    }

    func testSmartWorkoutPlanLegacyCodableDefaultsEffortSafely() throws {
        let legacy = Data(#"{"focus":"fullBody","exercises":[],"variant":"A"}"#.utf8)
        let plan = try JSONDecoder().decode(SmartWorkoutPlan.self, from: legacy)

        XCTAssertEqual(plan.requestedEffort, .auto)
        XCTAssertEqual(plan.appliedEffort, .standard)
        XCTAssertNil(plan.effortAdjustment)

        let unknown = Data(
            #"{"focus":"fullBody","exercises":[],"variant":"A","requestedEffort":"future","appliedEffort":"auto"}"#.utf8
        )
        let unknownPlan = try JSONDecoder().decode(SmartWorkoutPlan.self, from: unknown)
        XCTAssertEqual(unknownPlan.requestedEffort, .auto)
        XCTAssertEqual(unknownPlan.appliedEffort, .standard)
        XCTAssertNil(unknownPlan.effortAdjustment)
    }

    func testTrainingGuidanceDefaultsActivationMappingAndAccountPersistence() throws {
        XCTAssertEqual(
            TrainingActivationChoices.goals.map(\.rawValue),
            ["aestheticFatLoss", "muscleGain", "strength", "balanced"]
        )
        XCTAssertEqual(TrainingActivationChoices.days, [2, 3, 4, 5, 6])
        XCTAssertEqual(
            TrainingActivationChoices.efforts.map(\.rawValue),
            ["recovery", "standard", "hard"]
        )
        XCTAssertEqual(
            TrainingProfile(),
            TrainingProfile(
                split: .upperLower,
                workoutsPerWeek: 4,
                goal: .aestheticFatLoss,
                calorieMode: .deficit
            )
        )

        let expected: [(TrainingGoal, Int, TrainingSplit, CalorieMode)] = [
            (.aestheticFatLoss, 2, .fullBody, .deficit),
            (.muscleGain, 3, .fullBody, .surplus),
            (.strength, 4, .upperLower, .maintenance),
            (.balanced, 5, .pushPullLegs, .maintenance),
            (.balanced, 6, .pushPullLegs, .maintenance)
        ]
        for (goal, days, split, calories) in expected {
            let profile = TrainingProfile.activationProfile(
                goal: goal,
                workoutsPerWeek: days
            )
            XCTAssertEqual(profile.workoutsPerWeek, days)
            XCTAssertEqual(profile.split, split)
            XCTAssertEqual(profile.goal, goal)
            XCTAssertEqual(profile.calorieMode, calories)
        }

        let suiteName = "TrainingProfileStoreTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let profileStore = TrainingProfileStore(defaults: defaults)
        let saved = TrainingProfile(
            split: .custom,
            workoutsPerWeek: 6,
            goal: .strength,
            calorieMode: .surplus
        )
        defaults.set(
            try JSONEncoder().encode(saved),
            forKey: "gymapp.training-profile.v1.account-a"
        )

        XCTAssertEqual(profileStore.load(accountStorageKey: "account-a"), saved)
        XCTAssertEqual(profileStore.load(accountStorageKey: "account-b"), TrainingProfile())
        profileStore.setActivationDismissed(true, accountStorageKey: "account-a")
        XCTAssertTrue(profileStore.activationDismissed(accountStorageKey: "account-a"))
        XCTAssertFalse(profileStore.activationDismissed(accountStorageKey: "account-b"))
        XCTAssertEqual(
            profileStore.load(accountStorageKey: "account-a"),
            saved,
            "Skip/dismissal must not apply activation selections or overwrite the saved profile."
        )

        profileStore.clear(accountStorageKey: "account-a")
        XCTAssertEqual(profileStore.load(accountStorageKey: "account-a"), TrainingProfile())
        XCTAssertFalse(profileStore.activationDismissed(accountStorageKey: "account-a"))
    }

    func testFirstWorkoutActivationIsTransactionalAndRejectsEmptyPlan() throws {
        let suiteName = "FirstWorkoutActivationTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let profileStore = TrainingProfileStore(defaults: defaults)
        let account = "activation-account"
        let previousProfile = TrainingProfile(
            split: .custom,
            workoutsPerWeek: 2,
            goal: .balanced,
            calorieMode: .maintenance
        )
        XCTAssertTrue(profileStore.save(previousProfile, accountStorageKey: account))

        let selectedProfile = TrainingProfile.activationProfile(
            goal: .muscleGain,
            workoutsPerWeek: 5
        )
        let emptyPlan = SmartWorkoutPlan(
            focus: .fullBody,
            exercises: [],
            requestedEffort: .standard,
            appliedEffort: .standard
        )
        let emptySeed = WorkoutLaunchSeed(
            accountStorageKey: account,
            profile: selectedProfile,
            requestedEffort: .standard,
            plan: emptyPlan,
            catalog: []
        )
        var launched = false
        XCTAssertFalse(FirstWorkoutActivation.commit(
            seed: emptySeed,
            accountStorageKey: account,
            catalog: [],
            profileStore: profileStore
        ) { _ in
            launched = true
            return true
        })
        XCTAssertFalse(launched)
        XCTAssertEqual(profileStore.load(accountStorageKey: account), previousProfile)
        XCTAssertFalse(profileStore.activationDismissed(accountStorageKey: account))

        let exercise = Exercise(name: "Bench Press")
        let recommendation = WorkoutRecommendation(
            exerciseID: exercise.id,
            sets: [
                RecommendedWorkoutSet(weight: 60, reps: 8),
                RecommendedWorkoutSet(weight: 60, reps: 8),
                RecommendedWorkoutSet(weight: 60, reps: 8)
            ],
            kind: .holdAndBuild,
            confidence: 0.8,
            estimatedVolume: 1_440,
            daysSinceLastSession: 3,
            reasons: []
        )
        let plan = SmartWorkoutPlan(
            focus: .upper,
            exercises: [SmartWorkoutExercise(
                exercise: exercise,
                recommendation: recommendation
            )],
            requestedEffort: .standard,
            appliedEffort: .standard
        )
        let seed = WorkoutLaunchSeed(
            accountStorageKey: account,
            profile: selectedProfile,
            requestedEffort: .standard,
            plan: plan,
            catalog: [exercise]
        )

        XCTAssertFalse(FirstWorkoutActivation.commit(
            seed: seed,
            accountStorageKey: account,
            catalog: [exercise],
            profileStore: profileStore,
            launch: { _ in false }
        ))
        XCTAssertEqual(profileStore.load(accountStorageKey: account), previousProfile)
        XCTAssertFalse(profileStore.activationDismissed(accountStorageKey: account))

        XCTAssertTrue(FirstWorkoutActivation.commit(
            seed: seed,
            accountStorageKey: account,
            catalog: [exercise],
            profileStore: profileStore,
            launch: { $0.plan == plan }
        ))
        XCTAssertEqual(profileStore.load(accountStorageKey: account), selectedProfile)
        XCTAssertTrue(profileStore.activationDismissed(accountStorageKey: account))
    }

    func testTodayHeroExposesTrainWithFriendPillUsingParityCopyAndHidesWhenBlocked() throws {
        let source = try iosSource("GymApp/UI/Screens/WorkoutsView.swift")

        // The pill exists as a first-class action in all three hero states.
        XCTAssertTrue(source.contains("private func trainWithFriendRowItem(forcedVisible: Bool = false) -> TodayRowItem?"))
        XCTAssertTrue(source.contains("enum TodayFriendEntryState: Equatable"))
        let focusLensSource = try XCTUnwrap(
            source.split(separator: "private var focusLens: some View {", maxSplits: 1).last?
                .split(separator: "private func planHeader(", maxSplits: 1).first
        )
        XCTAssertTrue(source.contains("if let friend = trainWithFriendRowItem() {"))
        XCTAssertFalse(focusLensSource.isEmpty)
        let activationPanelSource = try XCTUnwrap(
            source.split(separator: "private var activationPanel: some View {", maxSplits: 1).last?
                .split(separator: "private func createActivationManually()", maxSplits: 1).first
        )
        XCTAssertTrue(activationPanelSource.contains("trainWithFriendRowItem()"))
        let activeFocusLensSource = try XCTUnwrap(
            source.split(separator: "private var activeFocusLens: some View {", maxSplits: 1).last?
                .split(separator: "private func todayPlanExplanation(", maxSplits: 1).first
        )
        XCTAssertTrue(activeFocusLensSource.contains("trainWithFriendRowItem(forcedVisible: true)"))
        // The destructive discard lives in the card's ⋯ menu behind the existing confirmation.
        XCTAssertTrue(activeFocusLensSource.contains("activeWorkoutMenu"))
        XCTAssertTrue(activeFocusLensSource.contains("Button(role: .destructive, action: onDiscardWorkout)"))
        XCTAssertFalse(activeFocusLensSource.contains("showsActiveMoreActions"))

        // Hidden whenever a live workout already blocks (only checked outside
        // the forced-visible solo-workout hero).
        XCTAssertTrue(source.contains("if !forcedVisible, state.isHidden {"))
        XCTAssertTrue(source.contains("if hasBlockingLiveWorkout {\n            self = .hidden"))

        // Exact 4-arg gymText copy required by the plan; never the 2-arg form.
        XCTAssertTrue(source.contains(
            "gymText(\"Invitation\", \"Запрошення\", \"Приглашение\", languageCode: languageCode)"
        ))
        XCTAssertTrue(source.contains(
            "gymText(\"With a friend\", \"З другом\", \"С другом\", languageCode: languageCode)"
        ))
        XCTAssertTrue(source.contains("\"Train with a friend\""))
        XCTAssertTrue(source.contains("\"Тренуватися з другом\""))
        XCTAssertTrue(source.contains("\"Тренироваться с другом\""))
        XCTAssertFalse(source.contains("gymText(\"With a friend\", \"З другом\")"))
    }

    func testTodayFriendEntryStateDecidesHeroPillFromPlainInputs() {
        // Live workout already blocking wins over everything else, including
        // a pending invite.
        XCTAssertEqual(
            TodayFriendEntryState(
                isCloudAccount: true,
                friendCount: 3,
                pendingInvitationCount: 2,
                hasBlockingLiveWorkout: true
            ),
            .hidden
        )

        // A pending invite is surfaced before the cloud/friends checks.
        XCTAssertEqual(
            TodayFriendEntryState(
                isCloudAccount: false,
                friendCount: 0,
                pendingInvitationCount: 1,
                hasBlockingLiveWorkout: false
            ),
            .pendingInvite(count: 1)
        )

        // Local-only account, no invite: prompt for a cloud account.
        XCTAssertEqual(
            TodayFriendEntryState(
                isCloudAccount: false,
                friendCount: 0,
                pendingInvitationCount: 0,
                hasBlockingLiveWorkout: false
            ),
            .needsCloudAccount
        )

        // Cloud account with zero friends: prompt to add a friend.
        XCTAssertEqual(
            TodayFriendEntryState(
                isCloudAccount: true,
                friendCount: 0,
                pendingInvitationCount: 0,
                hasBlockingLiveWorkout: false
            ),
            .needsFriends
        )

        // Cloud account with friends: open the picker.
        XCTAssertEqual(
            TodayFriendEntryState(
                isCloudAccount: true,
                friendCount: 4,
                pendingInvitationCount: 0,
                hasBlockingLiveWorkout: false
            ),
            .pickFriend
        )

        XCTAssertTrue(TodayFriendEntryState.hidden.isHidden)
        XCTAssertFalse(TodayFriendEntryState.pickFriend.isHidden)
    }

    func testTodayFriendEntryStateTapActionOpensInvitesForPendingInviteEvenWhenForcedVisible() {
        // A solo workout is active (forcedVisible) but a live-workout invite
        // is pending: tapping must open the invite, not block with the
        // "finish your workout" message. Accepting the invite is guarded
        // downstream by the existing live-workout logic.
        XCTAssertEqual(
            TodayFriendEntryState.pendingInvite(count: 1).tapAction(forcedVisible: true),
            .openInvites
        )
        // Every other forced-visible state still blocks, matching prior
        // behavior.
        XCTAssertEqual(
            TodayFriendEntryState.pickFriend.tapAction(forcedVisible: true),
            .blockedBySoloWorkout
        )
        XCTAssertEqual(
            TodayFriendEntryState.needsCloudAccount.tapAction(forcedVisible: true),
            .blockedBySoloWorkout
        )
        XCTAssertEqual(
            TodayFriendEntryState.needsFriends.tapAction(forcedVisible: true),
            .blockedBySoloWorkout
        )
        XCTAssertEqual(
            TodayFriendEntryState.hidden.tapAction(forcedVisible: true),
            .blockedBySoloWorkout
        )
        // Non-forced behavior is unchanged.
        XCTAssertEqual(
            TodayFriendEntryState.pendingInvite(count: 1).tapAction(forcedVisible: false),
            .openInvites
        )
        XCTAssertEqual(
            TodayFriendEntryState.pickFriend.tapAction(forcedVisible: false),
            .pickFriend
        )
        XCTAssertEqual(
            TodayFriendEntryState.needsCloudAccount.tapAction(forcedVisible: false),
            .openAccount
        )
        XCTAssertEqual(
            TodayFriendEntryState.needsFriends.tapAction(forcedVisible: false),
            .openFriends
        )
        XCTAssertEqual(
            TodayFriendEntryState.hidden.tapAction(forcedVisible: false),
            .none
        )
    }

    func testFirstWorkoutActivationUsesParityChipRowsAndOneTodayHeader() throws {
        let source = try iosSource("GymApp/UI/Screens/WorkoutsView.swift")
        // One entry point to the history: the card, not a second header button.
        XCTAssertTrue(source.contains("private var screenHeader: some View"))
        XCTAssertFalse(source.contains("clock.arrow.circlepath"))
        XCTAssertTrue(source.contains("store.workoutSummaries.isEmpty, !activationDismissed"))
        XCTAssertFalse(source.contains("activationGoalChoiceGrid("))
        XCTAssertFalse(source.contains("options: TrainingActivationChoices.goals"))
        XCTAssertFalse(source.contains("options: TrainingActivationChoices.days"))
        XCTAssertTrue(source.contains("options: TrainingActivationChoices.efforts"))
        XCTAssertTrue(source.contains("TrainingSettingsSummaryRow("))
        XCTAssertTrue(source.contains("profile: activationProfile"))
        XCTAssertTrue(source.contains("showsTrainingSettings = true"))
        XCTAssertFalse(source.contains("\"Days / week\""))
        XCTAssertTrue(source.contains("\"Today’s effort\""))
        XCTAssertTrue(source.contains("activationLensShape.fill(GymTheme.heroSurface)"))
        XCTAssertTrue(source.contains("topLeadingRadius: 28"))
        XCTAssertTrue(source.contains("topTrailingRadius: 28"))
        XCTAssertTrue(source.contains("ActivationChipButtonStyle"))
        XCTAssertTrue(source.contains(".accessibilityAddTraits(isSelected ? .isSelected : [])"))
        XCTAssertFalse(source.contains("Stepper(value: $activationDays"))
        XCTAssertFalse(source.contains("Picker(gymLocalized(\"Goal\")"))
        XCTAssertFalse(source.contains("todayReason(for:"))
        XCTAssertTrue(source.contains("weeklyGuidance.decision == .train"))
        for exactCopy in [
            "Use suggested plan", "Використати пораду", "Использовать рекомендацию",
            "Review exercises", "Переглянути вправи", "Посмотреть упражнения",
            "Start", "Почати", "Начать",
            "Edit plan", "Редагувати план", "Редактировать план",
            "Build manually", "Створити вручну", "Собрать вручную",
            "Train anyway", "Усе одно тренуватися", "Всё равно тренироваться"
        ] {
            XCTAssertTrue(source.contains("\"\(exactCopy)\""))
        }
        XCTAssertFalse(source.contains("\"Start recommended\""))
        XCTAssertFalse(source.contains("\"Начать рекомендованное\""))
        XCTAssertTrue(source.contains("\"This week\""))
        XCTAssertTrue(source.contains("\"Цього тижня\""))
        XCTAssertTrue(source.contains("\"На этой неделе\""))
        XCTAssertTrue(source.contains("private var completedTodayHeader: some View"))
        XCTAssertTrue(source.contains("Text(HomeWidgetText.workoutComplete(languageCode))"))
        XCTAssertFalse(source.contains("Today's work is saved in your history."))
        XCTAssertFalse(source.contains("Сегодняшняя тренировка сохранена в истории."))
        XCTAssertFalse(source.contains("Сьогоднішнє тренування збережено в історії."))
        XCTAssertTrue(source.contains("projection.weeklySummary"))
        XCTAssertTrue(source.contains("todayHeroMetricsRow(projection.heroMetrics)"))
        XCTAssertTrue(source.contains("_ = onStartPlan(launchSeed)"))
        XCTAssertTrue(source.contains("_ = onAddWorkout(launchSeed)"))
        XCTAssertTrue(source.contains("_ = onAddWorkout(nil)"))
        XCTAssertTrue(source.contains("launch: onStartPlan"))
        let guidanceSource = try iosSource("GymApp/Domain/TrainingGuidance.swift")
        for exactEffort in [
            "Легке", "Звичайне", "Важке",
            "Лёгкая", "Обычная", "Тяжёлая"
        ] {
            XCTAssertTrue(guidanceSource.contains(exactEffort))
        }
        XCTAssertTrue(guidanceSource.contains("\"Aesthetic Cut\""))

        let editorSource = try iosSource("GymApp/UI/Screens/AddWorkoutView.swift")
        for title in ["Workout plan", "План тренування", "План тренировки"] {
            XCTAssertTrue(editorSource.contains("\"\(title)\""))
        }
        XCTAssertFalse(editorSource.contains("private var hero: some View"))
        let editorStack = try XCTUnwrap(
            editorSource.split(separator: "LazyVStack(spacing: 14) {", maxSplits: 1).last?
                .split(separator: ".padding(.horizontal, GymTheme.screenHorizontalInset)", maxSplits: 1).first
        )
        XCTAssertFalse(editorStack.contains("hero"))
        XCTAssertTrue(editorSource.contains("ScrollViewReader { scrollProxy in"))
        XCTAssertTrue(editorSource.contains(".id(\"workout-plan-editor-top\")"))
        XCTAssertTrue(editorSource.contains(".onChange(of: drafts.isEmpty) { _, isEmpty in"))
        XCTAssertTrue(editorSource.contains("guard isEmpty else { return }"))
        XCTAssertTrue(editorSource.contains(
            "scrollProxy.scrollTo(\"workout-plan-editor-top\", anchor: .top)"
        ))
        // A newly added exercise is appended to the end and the editor scrolls
        // the new card into view.
        XCTAssertTrue(editorSource.contains("drafts.append(newDraft)\n        lastInsertedDraftID = newDraft.id"))
        XCTAssertTrue(editorSource.contains(".onChange(of: lastInsertedDraftID)"))
        XCTAssertTrue(editorSource.contains("scrollProxy.scrollTo(newID, anchor: .center)"))
        XCTAssertTrue(editorSource.contains(".id(item.id)"))
        XCTAssertTrue(editorSource.contains(".id(\"workout-plan-exercises-header\")"))
        XCTAssertTrue(editorSource.contains("Text(\"Smart Coach\")"))
        XCTAssertTrue(editorSource.contains("title: \"Exercises\""))
        XCTAssertTrue(editorSource.contains(
            "latestSmartPlan.requestedEffort != latestSmartPlan.appliedEffort"
        ))
        for removedCopy in [
            "SMART COACH",
            "PLAN BUILDER",
            "Generate the next workout",
            "Planned exercises and sets",
            "Planned rows are targets",
            "Build today's session"
        ] {
            XCTAssertFalse(editorSource.contains(removedCopy))
        }
        XCTAssertFalse(editorSource.contains("                    profilePanel\n"))
        let coachPosition = try XCTUnwrap(
            editorSource.range(of: "                    smartCoachPanel\n")?.lowerBound
        )
        let exercisesPosition = try XCTUnwrap(
            editorSource.range(of: "                    editorSection\n")?.lowerBound
        )
        let startPosition = try XCTUnwrap(
            editorSource.range(of: "                    primaryWorkoutAction\n")?.lowerBound
        )
        let morePosition = try XCTUnwrap(
            editorSource.range(of: "                    secondaryOptions\n")?.lowerBound
        )
        XCTAssertLessThan(coachPosition, exercisesPosition)
        XCTAssertLessThan(exercisesPosition, startPosition)
        XCTAssertLessThan(startPosition, morePosition)
        let secondaryOptionsSource = try XCTUnwrap(
            editorSource.split(separator: "private var secondaryOptions: some View", maxSplits: 1)
                .last
        )
        XCTAssertFalse(secondaryOptionsSource.contains("profilePanel"))

        let languageMenuSource = try iosSource("GymApp/UI/Components/AppLanguageMenu.swift")
        XCTAssertFalse(source.contains("AppLanguageMenu("))
        let profileSourceForLanguage = try iosSource("GymApp/UI/Screens/ProfileView.swift")
        XCTAssertTrue(profileSourceForLanguage.contains("AppLanguageMenu("))
        XCTAssertTrue(languageMenuSource.contains("systemImage: \"globe\""))
        XCTAssertTrue(languageMenuSource.contains(
            "AppLanguage(rawValue: languageCode)?.title ?? AppLanguage.english.title"
        ))
        for copy in [
            "Sync plan to Garmin",
            "Синхронізувати план із Garmin",
            "Синхронизировать план с Garmin",
            "Close",
            "Закрити",
            "Закрыть",
            "Discard plan changes?",
            "Відкинути зміни плану?",
            "Отменить изменения плана?",
            "Your edits will be lost.",
            "Зміни буде втрачено.",
            "Изменения будут потеряны.",
            "Keep editing",
            "Продовжити редагування",
            "Продолжить редактирование",
            "Discard draft",
            "Відкинути чернетку",
            "Удалить черновик"
        ] {
            XCTAssertTrue(editorSource.contains("\"\(copy)\""))
        }
        XCTAssertTrue(editorSource.contains("onDraftChange(currentEditorDraftState)"))
        XCTAssertTrue(editorSource.contains("draft.belongs(to: store.accountStorageKey)"))
        XCTAssertTrue(editorSource.contains("Button(action: sendDirectLiveInvite)"))
        XCTAssertTrue(editorSource.contains("liveInviteRecipient: liveInviteRecipient"))
        XCTAssertTrue(editorSource.contains("self.liveInviteRecipient = liveInviteRecipient ?? restoredDraft?.liveInviteRecipient"))
        XCTAssertTrue(editorSource.contains("let dashboard = try await loadSocialDashboard()"))
        XCTAssertTrue(editorSource.contains("liveInviteRecipientIsCurrent(friend, in: dashboard)"))
        XCTAssertTrue(editorSource.contains("guard confirmedLiveRoom else"))
        XCTAssertTrue(editorSource.contains("Your draft is kept for retry."))
        XCTAssertTrue(editorSource.contains("onLiveInviteSent()"))
        XCTAssertTrue(editorSource.contains("interactiveDismissDisabled(isSaving || hasUnsavedPlanChanges)"))
        let friendsSource = try iosSource("GymApp/UI/Screens/LeaderboardView.swift")
        XCTAssertTrue(friendsSource.contains("onCreateLiveWorkout(friend)"))
        XCTAssertTrue(friendsSource.contains(".disabled(isMutating)"))
        XCTAssertFalse(friendsSource.contains("workoutShareMode = .live"))
        let rootSource = try iosSource("GymApp/App/AppRootView.swift")
        XCTAssertTrue(rootSource.contains("workoutEditorDraft?.belongs(to: store.accountStorageKey) == true"))
        XCTAssertTrue(rootSource.contains("!liveWorkoutCoordinator.hasBlockingLiveWorkout"))
        XCTAssertTrue(rootSource.contains("workoutEditorLiveRecipient = friend"))
        let liveCoordinatorSource = try iosSource("GymApp/Services/LiveWorkoutCoordinator.swift")
        XCTAssertTrue(liveCoordinatorSource.contains("async throws -> Bool"))
        XCTAssertTrue(liveCoordinatorSource.contains("return result.roomID != nil"))
        XCTAssertTrue(editorSource.contains("action: syncPlanToGarmin"))
        XCTAssertTrue(editorSource.contains("prepareGarminDraftSubmission("))
        XCTAssertFalse(editorSource.contains("queueForGarmin"))
        for exactCopy in [
            "Clear plan", "Очистити план", "Очистить план",
            "Clear workout plan?", "Очистити план тренування?", "Очистить план тренировки?",
            "All exercises and sets will be removed.",
            "Усі вправи й підходи буде видалено.",
            "Все упражнения и подходы будут удалены.",
            "Keep plan", "Залишити план", "Оставить план",
            "Regenerate smart plan", "Оновити розумний план", "Обновить умный план",
            "Build smart workout", "Створити розумне тренування", "Создать умную тренировку"
        ] {
            XCTAssertTrue(editorSource.contains("\"\(exactCopy)\""))
        }
        XCTAssertTrue(editorSource.contains("showingClearPlanConfirmation"))
        let smartCoachSource = try XCTUnwrap(
            editorSource.split(separator: "private var smartCoachPanel: some View", maxSplits: 1)
                .last?
                .split(separator: "private var editorSection: some View", maxSplits: 1).first
        )
        XCTAssertTrue(smartCoachSource.contains("TrainingSettingsSummaryRow("))
        XCTAssertTrue(smartCoachSource.contains("showsWeeklyTargetEditor = true"))
        XCTAssertTrue(smartCoachSource.contains("TrainingSettingsSheet(profile: $profile)"))
        XCTAssertFalse(smartCoachSource.contains("profilePicker("))
        XCTAssertFalse(smartCoachSource.contains("selection: $profile.goal"))
        XCTAssertFalse(smartCoachSource.contains("selection: $profile.calorieMode"))
        XCTAssertFalse(smartCoachSource.contains("selection: $profile.split"))
        for exactValue in [
            "Upper / Lower", "Верх / низ", "Верх/низ",
            "Aesthetic Cut", "Рельєф", "Рельеф",
            "Deficit", "Дефіцит", "Дефицит"
        ] {
            XCTAssertTrue(guidanceSource.contains("\"\(exactValue)\""))
        }
        XCTAssertTrue(smartCoachSource.contains("LazyVGrid("))
        XCTAssertEqual(
            smartCoachSource.components(separatedBy: "GridItem(.flexible(), spacing: 8)").count - 1,
            2
        )
        XCTAssertTrue(smartCoachSource.contains("ForEach(SmartWorkoutEffort.allCases)"))
        XCTAssertTrue(smartCoachSource.contains(".frame(maxWidth: .infinity, minHeight: 44)"))
        XCTAssertFalse(smartCoachSource.contains("ScrollView(.horizontal)"))
        XCTAssertEqual(
            smartCoachSource.components(separatedBy: "Button(action: applySmartCoach)").count - 1,
            1
        )
        XCTAssertEqual(
            smartCoachSource.components(separatedBy: "\"Build smart workout\"").count - 1,
            1
        )

        let editorSectionSource = try XCTUnwrap(
            editorSource.split(separator: "private var editorSection: some View", maxSplits: 1)
                .last?
                .split(separator: "private var garminPanel: some View", maxSplits: 1).first
        )
        let editorHeaderSource = try XCTUnwrap(
            editorSectionSource.split(separator: "HStack {", maxSplits: 1).last?
                .split(separator: ".padding(.horizontal, 4)", maxSplits: 1).first
        )
        XCTAssertEqual(
            editorHeaderSource.components(separatedBy: "if !drafts.isEmpty {").count - 1,
            1
        )
        XCTAssertTrue(editorHeaderSource.contains("showingClearPlanConfirmation = true"))
        XCTAssertTrue(editorHeaderSource.contains("showingExercisePicker = true"))
        XCTAssertTrue(editorHeaderSource.contains("Image(systemName: \"plus\")"))
        XCTAssertTrue(editorHeaderSource.contains(".accessibilityLabel(gymText("))
        XCTAssertTrue(editorHeaderSource.contains("\"Add exercise\""))
        XCTAssertFalse(editorHeaderSource.contains("Label(\"Add\", systemImage: \"plus\")"))
        XCTAssertTrue(editorHeaderSource.contains("Clear plan"))

        let emptyEditorSource = try XCTUnwrap(
            editorSectionSource.split(separator: "if drafts.isEmpty {", maxSplits: 1).last?
                .split(separator: "} else {", maxSplits: 1).first
        )
        XCTAssertEqual(
            emptyEditorSource.components(separatedBy: "\"Add exercise\"").count - 1,
            1
        )
        XCTAssertTrue(emptyEditorSource.contains("showingExercisePicker = true"))
        XCTAssertTrue(emptyEditorSource.contains("systemImage: \"plus\""))
        XCTAssertTrue(emptyEditorSource.contains(".buttonStyle(GymSecondaryButtonStyle())"))
        XCTAssertFalse(emptyEditorSource.contains("GymPanel"))
        XCTAssertFalse(emptyEditorSource.contains("GymContentUnavailableView"))
        XCTAssertFalse(emptyEditorSource.contains("No exercises"))
        XCTAssertFalse(emptyEditorSource.contains("Build smart workout"))
        XCTAssertFalse(emptyEditorSource.contains("Button(action: applySmartCoach)"))
        XCTAssertFalse(editorHeaderSource.contains("if drafts.isEmpty"))
        let clearSource = try XCTUnwrap(
            editorSource.split(separator: "private func clearPlan()", maxSplits: 1).last?
                .split(separator: "private func syncPlanToGarmin()", maxSplits: 1).first
        )
        for clearedState in [
            "drafts.removeAll()", "latestSmartPlan = nil",
            "smartGeneratedDraftIDs.removeAll()", "replacementRequest = nil",
            "garminDraftSubmission = nil", "statusMessage = nil"
        ] {
            XCTAssertTrue(clearSource.contains(clearedState))
        }
        for preservedState in ["profile =", "selectedEffort =", "createWorkout(", "activeWorkoutStore", "garminCloud.submit"] {
            XCTAssertFalse(clearSource.contains(preservedState))
        }
        let directSyncSource = try XCTUnwrap(
            editorSource.split(separator: "private func syncPlanToGarmin()", maxSplits: 1).last?
                .split(separator: "private func show(", maxSplits: 1).first
        )
        XCTAssertFalse(directSyncSource.contains("createWorkout("))
        XCTAssertFalse(directSyncSource.contains("activeWorkoutStore.start("))
    }

    func testProfileIsInsetGroupedAndResumeBannerHasNoDiscardCross() throws {
        let profile = try iosSource("GymApp/UI/Screens/ProfileView.swift")
        // Groups in order, one Garmin row, Friends & live as a pushed screen.
        let titles = ["\"Account\"", "\"Workouts\"", "\"Devices\"", "\"App\"", "\"Data\"", "\"Help\""]
        for title in titles {
            XCTAssertTrue(profile.contains("ProfileGroup(title: gymText(\(title)"), title)
        }
        // Account group renders first, then the rest in order.
        let groups = try XCTUnwrap(profile.range(of: "private var settingsGroups: some View"))
        let tailSource = String(profile[groups.upperBound...])
        XCTAssertLessThan(
            try XCTUnwrap(tailSource.range(of: "settingsGroup\n")).lowerBound,
            try XCTUnwrap(tailSource.range(of: "gymText(\"Workouts\"")).lowerBound
        )
        XCTAssertTrue(profile.contains("private struct ProfileFriendsScreen"))
        XCTAssertTrue(profile.contains("private struct WatchesScreen"))
        XCTAssertFalse(profile.contains("GarminWatchScreen"))
        XCTAssertTrue(profile.contains("watchesRow"))
        XCTAssertFalse(profile.contains("sectionPicker"))
        for copy in [
            "Не гасить экран на тренировке", "Не вимикати екран на тренуванні", "Keep screen on in workouts",
            "gymText(\"Garmin\", \"Garmin\", \"Garmin\"", "Годинники", "Часы",
            "Короткий обзор приложения", "Короткий огляд застосунку", "Quick tour of the app",
            "Резервные копии и диагностика", "Друзья и совместные тренировки"
        ] {
            XCTAssertTrue(profile.contains(copy), copy)
        }
        XCTAssertFalse(profile.contains("Не выключать экран во время тренировки"))

        let root = try iosSource("GymApp/App/AppRootView.swift")
        let bannerStart = try XCTUnwrap(root.range(of: "if let activeDraft = activeWorkoutStore.draft, !showsActiveWorkout, selectedTab != .workouts {"))
        let bannerEnd = try XCTUnwrap(root.range(of: "private func resumeBannerProgressText", range: bannerStart.upperBound..<root.endIndex))
        let banner = String(root[bannerStart.upperBound..<bannerEnd.lowerBound])
        XCTAssertFalse(banner.contains("xmark"))
        XCTAssertFalse(banner.contains("showingActiveDraftDiscardConfirmation"))
        XCTAssertTrue(banner.contains("chevron.right"))
        // Discard stays reachable with its confirmation from Today's menu.
        XCTAssertTrue(root.contains("onDiscardWorkout: {\n                    showingActiveDraftDiscardConfirmation = true"))
    }

    func testResumeBannerProgressPluralForms() {
        // "из N" takes the genitive: 1 → подхода/підходу, everything else → подходов/підходів.
        XCTAssertEqual(
            gymPlural(13, en: ("set", "sets"), uk: ("підходу", "підходів", "підходів"), ru: ("подхода", "подходов", "подходов"), languageCode: "ru"),
            "подходов"
        )
        XCTAssertEqual(
            gymPlural(21, en: ("set", "sets"), uk: ("підходу", "підходів", "підходів"), ru: ("подхода", "подходов", "подходов"), languageCode: "ru"),
            "подхода"
        )
        XCTAssertEqual(
            gymPlural(1, en: ("set", "sets"), uk: ("підходу", "підходів", "підходів"), ru: ("подхода", "подходов", "подходов"), languageCode: "uk"),
            "підходу"
        )
    }

    func testAddWorkoutVisibleAndVoiceOverCatalogHasUkrainianAndRussianCopy() throws {
        let source = try iosSource("GymApp/UI/Screens/AddWorkoutView.swift")
        for exactCopy in [
            "Синхронізація плану…",
            "Синхронизация плана…",
            "Підключіть годинник Garmin у Профілі → Годинники перед синхронізацією плану.",
            "Подключите часы Garmin в Профиле → Часы перед синхронизацией плана.",
            "Оновлює згенеровані рядки",
            "Обновляет созданные строки"
        ] {
            XCTAssertTrue(source.contains(exactCopy))
        }

        let catalogData = Data(try iosSource("GymApp/Resources/Localizable.xcstrings").utf8)
        let root = try XCTUnwrap(
            JSONSerialization.jsonObject(with: catalogData) as? [String: Any]
        )
        let strings = try XCTUnwrap(root["strings"] as? [String: Any])
        let localizedCatalogKeys = [
            "Smart Coach", "Date and notes", "Workout date", "Notes (optional)",
            "Add context such as energy, technique, or the training plan",
            "Choose a training day", "No previous workout is available yet.",
            "Repeat latest", "Copy previous", "Coach settings", "Workouts per week",
            "Exercises", "Add", "Add exercise", "No exercises", "Saving…",
            "Save as completed workout",
            "Adds every planned row to history and summaries as completed",
            "Copies this workout into the editor",
            "Copies the latest values into a planned set", "Cancel"
        ]
        for key in localizedCatalogKeys {
            let entry = try XCTUnwrap(strings[key] as? [String: Any], "Missing \(key)")
            let localizations = try XCTUnwrap(
                entry["localizations"] as? [String: Any],
                "Missing localizations for \(key)"
            )
            for locale in ["uk", "ru"] {
                let localized = try XCTUnwrap(
                    localizations[locale] as? [String: Any],
                    "Missing \(locale) for \(key)"
                )
                let unit = try XCTUnwrap(localized["stringUnit"] as? [String: Any])
                let value = try XCTUnwrap(unit["value"] as? String)
                XCTAssertFalse(value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                XCTAssertNotEqual(value, key, "\(locale) falls back to English for \(key)")
            }
        }
    }

    func testGarminDraftSyncReusesExactRequestAndRotatesForEveryBindingOrPlanChange() throws {
        let exercise = Exercise(name: "Bench Press")
        let workoutDate = Date(timeIntervalSince1970: 1_786_500_000)
        let draft = WorkoutEditorExerciseDraft(
            exerciseID: exercise.id,
            sets: [WorkoutEditorSetDraft(weight: 80, reps: 8)]
        )
        let firstID = try XCTUnwrap(
            UUID(uuidString: "10000000-0000-4000-8000-000000000001")
        )
        let secondID = try XCTUnwrap(
            UUID(uuidString: "20000000-0000-4000-8000-000000000002")
        )
        let key = try makeGarminDraftSyncKey(
            accountStorageKey: "cloud_a",
            deviceID: "30000000-0000-4000-8000-000000000003",
            title: "Workout plan",
            workoutDate: workoutDate,
            note: "",
            drafts: [draft],
            exercises: [exercise.id: exercise]
        )
        let first = try prepareGarminDraftSubmission(
            existing: nil,
            key: key,
            now: workoutDate,
            makeRequestID: { firstID }
        )
        let unchangedRetry = try prepareGarminDraftSubmission(
            existing: first,
            key: key,
            now: workoutDate.addingTimeInterval(60),
            makeRequestID: { secondID }
        )
        XCTAssertEqual(unchangedRetry, first)

        var editedDraft = draft
        editedDraft.sets[0].reps = 9
        let editedKey = try makeGarminDraftSyncKey(
            accountStorageKey: key.accountStorageKey,
            deviceID: key.deviceID,
            title: key.title,
            workoutDate: workoutDate,
            note: "",
            drafts: [editedDraft],
            exercises: [exercise.id: exercise]
        )
        let edited = try prepareGarminDraftSubmission(
            existing: first,
            key: editedKey,
            now: workoutDate,
            makeRequestID: { secondID }
        )
        XCTAssertEqual(edited.clientRequestID, secondID)
        XCTAssertNotEqual(edited.plan, first.plan)

        let otherOwnerKey = GarminDraftSyncKey(
            accountStorageKey: "cloud_b",
            deviceID: key.deviceID,
            title: key.title,
            startedAt: key.startedAt,
            note: key.note,
            exercises: key.exercises
        )
        XCTAssertNotEqual(otherOwnerKey, key)
        let otherDeviceKey = GarminDraftSyncKey(
            accountStorageKey: key.accountStorageKey,
            deviceID: "40000000-0000-4000-8000-000000000004",
            title: key.title,
            startedAt: key.startedAt,
            note: key.note,
            exercises: key.exercises
        )
        XCTAssertNotEqual(otherDeviceKey, key)

        var unresolvedDraft = draft
        unresolvedDraft.sets[0].weight = -1
        XCTAssertThrowsError(try makeGarminDraftSyncKey(
            accountStorageKey: key.accountStorageKey,
            deviceID: key.deviceID,
            title: key.title,
            workoutDate: workoutDate,
            note: "",
            drafts: [unresolvedDraft],
            exercises: [exercise.id: exercise]
        ))
        unresolvedDraft.sets[0].weight = .nan
        XCTAssertThrowsError(try makeGarminDraftSyncKey(
            accountStorageKey: key.accountStorageKey,
            deviceID: key.deviceID,
            title: key.title,
            workoutDate: workoutDate,
            note: "",
            drafts: [unresolvedDraft],
            exercises: [exercise.id: exercise]
        ))
        unresolvedDraft.sets[0].weight = 1_000_001
        XCTAssertThrowsError(try makeGarminDraftSyncKey(
            accountStorageKey: key.accountStorageKey,
            deviceID: key.deviceID,
            title: key.title,
            workoutDate: workoutDate,
            note: "",
            drafts: [unresolvedDraft],
            exercises: [exercise.id: exercise]
        ))
    }

    func testNewGarminDraftPlanAccepts30AndRejects31WhilePhoneProtocolKeeps60() throws {
        let exercises = [Exercise(name: "Squat"), Exercise(name: "Bench Press")]
        let workoutDate = Date(timeIntervalSince1970: 1_786_500_000)
        func key(setCounts: [Int]) throws -> GarminDraftSyncKey {
            let drafts = zip(exercises, setCounts).map { exercise, setCount in
                WorkoutEditorExerciseDraft(
                    exerciseID: exercise.id,
                    sets: (0 ..< setCount).map { _ in
                        WorkoutEditorSetDraft(weight: 80, reps: 8)
                    }
                )
            }
            return try makeGarminDraftSyncKey(
                accountStorageKey: "cloud_a",
                deviceID: "30000000-0000-4000-8000-000000000003",
                title: "Workout plan",
                workoutDate: workoutDate,
                note: "",
                drafts: drafts,
                exercises: Dictionary(uniqueKeysWithValues: exercises.map { ($0.id, $0) })
            )
        }

        XCTAssertEqual(try key(setCounts: [30]).exercises.flatMap(\.sets).count, 30)
        XCTAssertEqual(try key(setCounts: [15, 15]).exercises.flatMap(\.sets).count, 30)
        XCTAssertThrowsError(try key(setCounts: [31])) { error in
            XCTAssertEqual(
                (error as? GarminCloudError)?.errorDescription,
                "Garmin plans support up to 30 sets."
            )
        }
        XCTAssertThrowsError(try key(setCounts: [15, 16])) { error in
            XCTAssertEqual(
                (error as? GarminCloudError)?.errorDescription,
                "Garmin plans support up to 30 sets."
            )
        }

        let legacyPlan = Array(
            repeating: NamedWorkoutSetDraft(exerciseName: "Squat", weight: 80, reps: 8),
            count: 60
        )
        XCTAssertEqual(GarminPhoneSyncProtocol.validatedPlan(legacyPlan)?.count, 60)
        XCTAssertEqual(
            gymErrorMessage(GarminCloudError.planSetLimitExceeded, languageCode: "uk"),
            "План Garmin може містити не більше ніж 30 підходів."
        )
        XCTAssertEqual(
            gymErrorMessage(GarminCloudError.planSetLimitExceeded, languageCode: "ru"),
            "В плане Garmin может быть не больше 30 подходов."
        )
    }

    func testWeeklyGuidanceUsesLocalMondayDistinctDaysAndProfileTarget() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US_POSIX")
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/Kyiv"))
        func localDate(_ day: Int, hour: Int, minute: Int = 0) throws -> Date {
            try XCTUnwrap(calendar.date(from: DateComponents(
                year: 2026,
                month: 8,
                day: day,
                hour: hour,
                minute: minute
            )))
        }

        let exercise = Exercise(name: "Bench Press")
        let monday = try localDate(10, hour: 8)
        let mondayDuplicate = try localDate(10, hour: 20)
        let sunday = try localDate(16, hour: 9)
        let priorSunday = try localDate(9, hour: 23, minute: 55)
        let history = coachSession(
            exerciseID: exercise.id,
            exerciseName: exercise.name,
            exerciseCatalogKey: exercise.catalogKey,
            workoutID: UUID(),
            date: monday,
            weights: [60],
            reps: [8]
        ) + coachSession(
            exerciseID: exercise.id,
            exerciseName: exercise.name,
            exerciseCatalogKey: exercise.catalogKey,
            workoutID: UUID(),
            date: mondayDuplicate,
            weights: [60],
            reps: [8]
        ) + coachSession(
            exerciseID: exercise.id,
            exerciseName: exercise.name,
            exerciseCatalogKey: exercise.catalogKey,
            workoutID: UUID(),
            date: sunday,
            weights: [60],
            reps: [8]
        ) + coachSession(
            exerciseID: exercise.id,
            exerciseName: exercise.name,
            exerciseCatalogKey: exercise.catalogKey,
            workoutID: UUID(),
            date: priorSunday,
            weights: [60],
            reps: [8]
        )
        let reached = RecommendationEngine.weeklyTrainingGuidance(
            history: history,
            trainingProfile: TrainingProfile(workoutsPerWeek: 2),
            now: try localDate(16, hour: 12),
            calendar: calendar
        )
        XCTAssertEqual(reached.decision.rawValue, "rest")
        XCTAssertEqual(reached.completedTrainingDays, 2)
        XCTAssertEqual(reached.targetTrainingDays, 2)

        let boundaryNow = try localDate(17, hour: 0, minute: 30)
        let boundaryHistory = coachSession(
            exerciseID: exercise.id,
            exerciseName: exercise.name,
            exerciseCatalogKey: exercise.catalogKey,
            workoutID: UUID(),
            date: try localDate(16, hour: 23, minute: 55),
            weights: [60],
            reps: [8]
        ) + coachSession(
            exerciseID: exercise.id,
            exerciseName: exercise.name,
            exerciseCatalogKey: exercise.catalogKey,
            workoutID: UUID(),
            date: try localDate(17, hour: 0, minute: 5),
            weights: [60],
            reps: [8]
        )
        let boundary = RecommendationEngine.weeklyTrainingGuidance(
            history: boundaryHistory,
            trainingProfile: TrainingProfile(workoutsPerWeek: 2),
            now: boundaryNow,
            calendar: calendar
        )
        XCTAssertEqual(boundary.completedTrainingDays, 1)
        XCTAssertNotEqual(boundary.decision, .rest)

        let exactNow = try localDate(12, hour: 12)
        let futureToday = try localDate(12, hour: 14)
        let futureTomorrow = try localDate(13, hour: 9)
        let futureHistory = coachSession(
            exerciseID: exercise.id,
            exerciseName: exercise.name,
            exerciseCatalogKey: exercise.catalogKey,
            workoutID: UUID(),
            date: exactNow,
            weights: [60],
            reps: [8]
        ) + coachSession(
            exerciseID: exercise.id,
            exerciseName: exercise.name,
            exerciseCatalogKey: exercise.catalogKey,
            workoutID: UUID(),
            date: futureToday,
            weights: [60],
            reps: [8]
        ) + coachSession(
            exerciseID: exercise.id,
            exerciseName: exercise.name,
            exerciseCatalogKey: exercise.catalogKey,
            workoutID: UUID(),
            date: futureTomorrow,
            weights: [60],
            reps: [8]
        )
        let excludesFuture = RecommendationEngine.weeklyTrainingGuidance(
            history: futureHistory,
            trainingProfile: TrainingProfile(workoutsPerWeek: 2),
            now: exactNow,
            calendar: calendar
        )
        XCTAssertEqual(excludesFuture.completedTrainingDays, 1)
        XCTAssertNotEqual(excludesFuture.decision, .rest)

        let summaries = [monday, sunday].map { date in
            WorkoutSessionSummary(
                workoutID: UUID(),
                date: date,
                note: nil,
                exerciseCount: 1,
                setCount: 3,
                totalVolume: 1_440
            )
        }
        XCTAssertEqual(
            WeeklyStreakCalculator.current(
                sessions: summaries,
                targetTrainingDays: 2,
                now: try localDate(16, hour: 12),
                calendar: calendar
            ),
            1,
            "Rest days between the two target sessions must not break weekly adherence."
        )
        XCTAssertEqual(
            WeeklyStreakCalculator.current(
                sessions: summaries,
                targetTrainingDays: 3,
                now: try localDate(16, hour: 12),
                calendar: calendar
            ),
            0
        )

        let currentWeekNow = try localDate(12, hour: 12)
        let currentWeekWithFuture = [
            WorkoutSessionSummary(
                workoutID: UUID(),
                date: try localDate(10, hour: 8),
                note: nil,
                exerciseCount: 1,
                setCount: 3,
                totalVolume: 1_440
            ),
            WorkoutSessionSummary(
                workoutID: UUID(),
                date: try localDate(13, hour: 8),
                note: nil,
                exerciseCount: 1,
                setCount: 3,
                totalVolume: 1_440
            )
        ]
        XCTAssertEqual(WeeklyStreakCalculator.current(
            sessions: currentWeekWithFuture,
            targetTrainingDays: 2,
            now: currentWeekNow,
            calendar: calendar
        ), 0)
    }

    func testWeeklyRhythmAchievementsKeepStableIDsWithProfileTargets() throws {
        let calendar = utcCalendar()
        let firstMonday = try utcDate(
            year: 2026,
            month: 7,
            day: 20,
            calendar: calendar
        ).addingTimeInterval(12 * 60 * 60)
        var sessions: [WorkoutSessionSummary] = []
        for week in 0 ..< 4 {
            let monday = firstMonday.addingTimeInterval(Double(week * 7) * 86_400)
            sessions.append(missionSummary(date: monday, exerciseCount: 1, setCount: 3))
            sessions.append(missionSummary(
                date: monday.addingTimeInterval(2 * 86_400),
                exerciseCount: 1,
                setCount: 3
            ))
            sessions.append(missionSummary(
                date: monday.addingTimeInterval(60 * 60),
                exerciseCount: 1,
                setCount: 3
            ))
        }
        let now = firstMonday.addingTimeInterval((3 * 7 + 6) * 86_400)

        XCTAssertEqual(WeeklyStreakCalculator.current(
            sessions: sessions,
            targetTrainingDays: 2,
            now: now,
            calendar: calendar
        ), 4)
        XCTAssertEqual(WeeklyStreakCalculator.longest(
            sessions: sessions,
            targetTrainingDays: 2,
            calendar: calendar
        ), 4)
        XCTAssertEqual(WeeklyStreakCalculator.longest(
            sessions: sessions,
            targetTrainingDays: 3,
            calendar: calendar
        ), 0)

        let futureSessions = (4 ..< 6).flatMap { week -> [WorkoutSessionSummary] in
            let monday = firstMonday.addingTimeInterval(Double(week * 7) * 86_400)
            return [
                missionSummary(date: monday, exerciseCount: 1, setCount: 3),
                missionSummary(
                    date: monday.addingTimeInterval(2 * 86_400),
                    exerciseCount: 1,
                    setCount: 3
                )
            ]
        }

        let snapshot = GamificationEngine.buildSnapshot(
            sessions: sessions + futureSessions,
            targetTrainingDays: 2,
            now: now,
            calendar: calendar
        )
        let achievements = Dictionary(
            uniqueKeysWithValues: snapshot.achievements.map { ($0.id, $0) }
        )
        let twoWeeks = try XCTUnwrap(achievements["streak_7"])
        let fourWeeks = try XCTUnwrap(achievements["streak_14"])
        let eightWeeks = try XCTUnwrap(achievements["streak_30"])
        XCTAssertEqual(twoWeeks.title, "Two-Week Rhythm")
        XCTAssertEqual(fourWeeks.title, "Four-Week Rhythm")
        XCTAssertEqual(eightWeeks.title, "Eight-Week Rhythm")
        XCTAssertEqual(twoWeeks.description, "Meet your weekly target for two weeks in a row.")
        XCTAssertEqual(fourWeeks.description, "Meet your weekly target for four weeks in a row.")
        XCTAssertEqual(eightWeeks.description, "Meet your weekly target for eight weeks in a row.")
        XCTAssertEqual([twoWeeks.target, fourWeeks.target, eightWeeks.target], [2, 4, 8])
        XCTAssertEqual([twoWeeks.progress, fourWeeks.progress, eightWeeks.progress], [4, 4, 4])
        XCTAssertTrue(twoWeeks.unlocked)
        XCTAssertTrue(fourWeeks.unlocked)
        XCTAssertFalse(eightWeeks.unlocked)
        XCTAssertNotNil(twoWeeks.unlockedAtEpochDay)
        XCTAssertNotNil(fourWeeks.unlockedAtEpochDay)

        let dashboardSource = try iosSource("GymApp/UI/Components/WorkoutDashboardComponents.swift")
        for exactCopy in [
            "Ритм двох тижнів",
            "Ритм чотирьох тижнів",
            "Ритм восьми тижнів",
            "Виконувати тижневу ціль два тижні поспіль.",
            "Виконувати тижневу ціль чотири тижні поспіль.",
            "Виконувати тижневу ціль вісім тижнів поспіль.",
            "Ритм двух недель",
            "Ритм четырёх недель",
            "Ритм восьми недель",
            "Выполнять недельную цель две недели подряд.",
            "Выполнять недельную цель четыре недели подряд.",
            "Выполнять недельную цель восемь недель подряд."
        ] {
            XCTAssertTrue(dashboardSource.contains(exactCopy), "Missing parity copy: \(exactCopy)")
        }
    }

    func testExactSmartPlanMaterializesIntoEditableDraftWithoutRecomputation() throws {
        let exerciseID = UUID()
        let firstSetID = UUID()
        let secondSetID = UUID()
        let thirdSetID = UUID()
        let exercise = Exercise(id: exerciseID, name: "Bench Press")
        let recommendation = WorkoutRecommendation(
            exerciseID: exerciseID,
            sets: [
                RecommendedWorkoutSet(id: firstSetID, weight: nil, reps: 8),
                RecommendedWorkoutSet(id: secondSetID, weight: 62.5, reps: 7),
                RecommendedWorkoutSet(id: thirdSetID, weight: 62.5, reps: 7)
            ],
            kind: .holdAndBuild,
            confidence: 0.8,
            estimatedVolume: 437.5,
            daysSinceLastSession: 3,
            reasons: [.conservativeIncrease]
        )
        let plan = SmartWorkoutPlan(
            focus: .upper,
            exercises: [SmartWorkoutExercise(
                exercise: exercise,
                recommendation: recommendation
            )],
            variant: .b,
            requestedEffort: .standard,
            appliedEffort: .standard
        )
        let seed = WorkoutLaunchSeed(
            accountStorageKey: "launch-account-a",
            profile: TrainingProfile(),
            requestedEffort: .standard,
            plan: plan,
            catalog: [exercise]
        )
        let drafts = makeWorkoutEditorDrafts(from: seed.plan)

        XCTAssertEqual(seed.plan, plan)
        XCTAssertTrue(seed.belongs(to: "launch-account-a"))
        XCTAssertFalse(
            seed.belongs(to: "launch-account-b"),
            "A store/account replacement must consume the in-memory launch seed."
        )
        XCTAssertTrue(seed.isValid(
            accountStorageKey: "launch-account-a",
            currentProfile: TrainingProfile(),
            catalog: [exercise]
        ))
        XCTAssertEqual(drafts.count, 1)
        XCTAssertEqual(drafts[0].id, exerciseID)
        XCTAssertEqual(drafts[0].exerciseID, exerciseID)
        XCTAssertEqual(drafts[0].coachRecommendation, recommendation)
        XCTAssertEqual(drafts[0].sets.map(\.id), [firstSetID, secondSetID, thirdSetID])
        XCTAssertEqual(drafts[0].sets.map(\.reps), [8, 7, 7])
        XCTAssertEqual(drafts[0].sets.map(\.weight), [0, 62.5, 62.5])
    }

    func testDirectSmartPlanStartsExactActiveDraftOnceAndRejectsInvalidState() async throws {
        let now = Date(timeIntervalSince1970: 1_786_700_000)
        let directory = try temporaryDirectory(named: "direct-smart-plan")
        let store = try WorkoutStore(
            accountStorageKey: "direct-plan-owner",
            directoryURL: directory
        )
        let exercise = try store.addExercise(name: "Direct Start Press")
        let setIDs = [UUID(), UUID(), UUID()]
        let recommendation = WorkoutRecommendation(
            exerciseID: exercise.id,
            sets: [
                RecommendedWorkoutSet(id: setIDs[0], weight: nil, reps: 8),
                RecommendedWorkoutSet(id: setIDs[1], weight: 52.5, reps: 7),
                RecommendedWorkoutSet(id: setIDs[2], weight: 0, reps: 10)
            ],
            kind: .newExercise,
            confidence: 0.5,
            estimatedVolume: 367.5,
            daysSinceLastSession: nil,
            reasons: [.noHistory]
        )
        let plan = SmartWorkoutPlan(
            focus: .upper,
            exercises: [SmartWorkoutExercise(
                exercise: exercise,
                recommendation: recommendation
            )],
            requestedEffort: .standard,
            appliedEffort: .standard
        )
        func seed(id: UUID = UUID(), createdAt: Date = now) -> WorkoutLaunchSeed {
            WorkoutLaunchSeed(
                id: id,
                accountStorageKey: store.accountStorageKey,
                profile: TrainingProfile(),
                requestedEffort: .standard,
                plan: plan,
                catalog: store.exercises,
                history: store.allExerciseHistory(),
                muscleMappings: store.muscleMappings,
                createdAt: createdAt
            )
        }

        struct InjectedActiveWriteFailure: Error {}
        let failingActiveStore = ActiveWorkoutStore(
            accountStorageKey: store.accountStorageKey,
            workoutStorageURL: store.storageURL,
            envelopeWriter: { _, _ in throw InjectedActiveWriteFailure() }
        )
        let failedSeed = seed()
        XCTAssertNil(DirectWorkoutPlanStarter.start(
            seed: failedSeed,
            currentProfile: TrainingProfile(),
            workoutStore: store,
            activeWorkoutStore: failingActiveStore,
            now: now
        ))
        XCTAssertNil(DirectWorkoutPlanStarter.start(
            seed: failedSeed,
            currentProfile: TrainingProfile(),
            workoutStore: store,
            activeWorkoutStore: failingActiveStore,
            now: now
        ), "A claimed exact seed remains consumed after its durable write fails.")
        XCTAssertNil(failingActiveStore.draft)
        XCTAssertTrue(store.workouts.isEmpty)

        let recoveredActiveStore = ActiveWorkoutStore(
            accountStorageKey: store.accountStorageKey,
            workoutStorageURL: store.storageURL
        )
        let recovered = try XCTUnwrap(DirectWorkoutPlanStarter.start(
            seed: seed(),
            currentProfile: TrainingProfile(),
            workoutStore: store,
            activeWorkoutStore: recoveredActiveStore,
            now: now
        ), "A fresh seed may retry after the failed exact seed without touching history.")
        try recoveredActiveStore.discard(
            draftID: recovered.id,
            expectedRevision: recovered.revision
        )

        let activeStore = ActiveWorkoutStore(
            accountStorageKey: store.accountStorageKey,
            workoutStorageURL: store.storageURL
        )
        let exactSeed = seed()
        let started = try XCTUnwrap(DirectWorkoutPlanStarter.start(
            seed: exactSeed,
            currentProfile: TrainingProfile(),
            workoutStore: store,
            activeWorkoutStore: activeStore,
            now: now
        ))
        XCTAssertEqual(started.exercises.map(\.exerciseID), [exercise.id])
        // Block/set IDs are fresh per-instance UUIDs, decoupled from the catalog exercise
        // ID and the deterministic recommendation set IDs, so repeating this exercise in a
        // later workout cannot collide (WorkoutStore.validate's global uniqueness check).
        XCTAssertNotEqual(started.exercises[0].id, exercise.id)
        XCTAssertEqual(started.exercises[0].sets.count, setIDs.count)
        XCTAssertTrue(Set(started.exercises[0].sets.map(\.id)).isDisjoint(with: Set(setIDs)))
        XCTAssertEqual(started.exercises[0].sets.map(\.weight), [0, 52.5, 0])
        XCTAssertEqual(started.exercises[0].sets.map(\.reps), [8, 7, 10])
        XCTAssertTrue(store.workouts.isEmpty, "Direct start must not write completed history.")

        try activeStore.discard(draftID: started.id, expectedRevision: started.revision)
        XCTAssertNil(DirectWorkoutPlanStarter.start(
            seed: exactSeed,
            currentProfile: TrainingProfile(),
            workoutStore: store,
            activeWorkoutStore: activeStore,
            now: now
        ), "A consumed seed must not replay after the active workout is removed.")

        let foreignStore = try WorkoutStore(
            accountStorageKey: "direct-plan-foreign",
            directoryURL: try temporaryDirectory(named: "direct-smart-plan-foreign")
        )
        let foreignActive = ActiveWorkoutStore(
            accountStorageKey: foreignStore.accountStorageKey,
            workoutStorageURL: foreignStore.storageURL
        )
        XCTAssertNil(DirectWorkoutPlanStarter.start(
            seed: seed(),
            currentProfile: TrainingProfile(),
            workoutStore: foreignStore,
            activeWorkoutStore: foreignActive,
            now: now
        ))
        XCTAssertNil(foreignActive.draft)

        XCTAssertNil(DirectWorkoutPlanStarter.start(
            seed: seed(createdAt: now.addingTimeInterval(-301)),
            currentProfile: TrainingProfile(),
            workoutStore: store,
            activeWorkoutStore: activeStore,
            now: now
        ))
        XCTAssertNil(activeStore.draft)

        let activeSeed = seed()
        let activeBeforeRace = try XCTUnwrap(DirectWorkoutPlanStarter.start(
            seed: activeSeed,
            currentProfile: TrainingProfile(),
            workoutStore: store,
            activeWorkoutStore: activeStore,
            now: now
        ))
        XCTAssertNil(DirectWorkoutPlanStarter.start(
            seed: seed(),
            currentProfile: TrainingProfile(),
            workoutStore: store,
            activeWorkoutStore: activeStore,
            now: now
        ))
        XCTAssertEqual(activeStore.draft, activeBeforeRace)

        try activeStore.discard(
            draftID: activeBeforeRace.id,
            expectedRevision: activeBeforeRace.revision
        )
        let concurrentSeed = seed()
        let concurrentResults = await withTaskGroup(of: Bool.self) { group in
            for _ in 0 ..< 2 {
                group.addTask { @MainActor in
                    DirectWorkoutPlanStarter.start(
                        seed: concurrentSeed,
                        currentProfile: TrainingProfile(),
                        workoutStore: store,
                        activeWorkoutStore: activeStore,
                        now: now
                    ) != nil
                }
            }
            var results: [Bool] = []
            for await result in group { results.append(result) }
            return results
        }
        XCTAssertEqual(concurrentResults.filter { $0 }.count, 1)
        XCTAssertNotNil(activeStore.draft)
        XCTAssertTrue(store.workouts.isEmpty)
    }

    func testTodayDirectStartAndEditUseSeparateNoMutationPresentationPaths() throws {
        let workoutsSource = try iosSource("GymApp/UI/Screens/WorkoutsView.swift")
        XCTAssertTrue(workoutsSource.contains("_ = onStartPlan(launchSeed)"))
        XCTAssertTrue(workoutsSource.contains("_ = onAddWorkout(launchSeed)"))
        XCTAssertTrue(workoutsSource.contains("_ = onAddWorkout(nil)"))
        let rootSource = try iosSource("GymApp/App/AppRootView.swift")
        let directBlock = try XCTUnwrap(
            rootSource.split(separator: "onStartPlan: { launchSeed in", maxSplits: 1).last?
                .split(separator: "onAddWorkout: { launchSeed in", maxSplits: 1).first
        )
        let retainedDraftGuard = try XCTUnwrap(
            directBlock.range(of: "workoutEditorDraft?.belongs(to: store.accountStorageKey) == true")
        )
        let directStarter = try XCTUnwrap(
            directBlock.range(of: "DirectWorkoutPlanStarter.start(")
        )
        XCTAssertLessThan(retainedDraftGuard.lowerBound, directStarter.lowerBound)
        XCTAssertTrue(directBlock.contains("showsAddWorkout = true"))
        XCTAssertTrue(directBlock.contains("showsActiveWorkout = true"))
        XCTAssertFalse(directBlock.contains("createWorkout("))
        XCTAssertFalse(directBlock.lowercased().contains("garmin"))

        let editBlock = try XCTUnwrap(
            rootSource.split(separator: "onAddWorkout: { launchSeed in", maxSplits: 1).last?
                .split(separator: "onContinueWorkout:", maxSplits: 1).first
        )
        XCTAssertTrue(editBlock.contains("showsAddWorkout = true"))
        XCTAssertFalse(editBlock.contains("activeWorkoutStore.start("))
        XCTAssertFalse(editBlock.contains("createWorkout("))
    }

    func testWorkoutLaunchSeedRejectsStaleFutureAndChangedBindings() {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let profile = TrainingProfile()
        let exercise = Exercise(name: "Bench Press")
        func plan(setCount: Int = 3) -> SmartWorkoutPlan {
            let recommendation = WorkoutRecommendation(
                exerciseID: exercise.id,
                sets: (0 ..< setCount).map { _ in
                    RecommendedWorkoutSet(weight: 60, reps: 8)
                },
                kind: .holdAndBuild,
                confidence: 0.8,
                estimatedVolume: Double(setCount * 480),
                daysSinceLastSession: 2,
                reasons: []
            )
            return SmartWorkoutPlan(
                focus: .upper,
                exercises: [SmartWorkoutExercise(
                    exercise: exercise,
                    recommendation: recommendation
                )],
                requestedEffort: .auto,
                appliedEffort: .standard
            )
        }
        func seed(createdAt: Date, workoutPlan: SmartWorkoutPlan? = nil) -> WorkoutLaunchSeed {
            WorkoutLaunchSeed(
                accountStorageKey: "launch-a",
                profile: profile,
                requestedEffort: .auto,
                plan: workoutPlan ?? plan(),
                catalog: [exercise],
                createdAt: createdAt
            )
        }

        XCTAssertTrue(seed(createdAt: now).isValid(
            accountStorageKey: "launch-a",
            currentProfile: profile,
            catalog: [exercise],
            now: now
        ))
        XCTAssertTrue(seed(createdAt: now.addingTimeInterval(60)).isValid(
            accountStorageKey: "launch-a",
            currentProfile: profile,
            catalog: [exercise],
            now: now
        ))
        XCTAssertFalse(seed(createdAt: now).isValid(
            accountStorageKey: "launch-b",
            currentProfile: profile,
            catalog: [exercise],
            now: now
        ))
        XCTAssertFalse(seed(createdAt: now).isValid(
            accountStorageKey: "launch-a",
            currentProfile: TrainingProfile(workoutsPerWeek: 5),
            catalog: [exercise],
            now: now
        ))
        XCTAssertFalse(seed(createdAt: now).isValid(
            accountStorageKey: "launch-a",
            currentProfile: profile,
            catalog: [Exercise(id: exercise.id, name: "Changed name")],
            now: now
        ))
        XCTAssertFalse(seed(createdAt: now).isValid(
            accountStorageKey: "launch-a",
            currentProfile: profile,
            catalog: [exercise],
            now: now.addingTimeInterval(301)
        ))
        XCTAssertFalse(seed(createdAt: now.addingTimeInterval(61)).isValid(
            accountStorageKey: "launch-a",
            currentProfile: profile,
            catalog: [exercise],
            now: now
        ))
        XCTAssertFalse(seed(createdAt: now, workoutPlan: plan(setCount: 2)).isValid(
            accountStorageKey: "launch-a",
            currentProfile: profile,
            catalog: [exercise],
            now: now
        ))

        let relevantHistory = ExerciseHistoryEntry(
            setID: UUID(),
            workoutID: UUID(),
            sessionDate: now.addingTimeInterval(-86_400),
            exerciseID: exercise.id,
            exerciseName: exercise.name,
            exerciseCatalogKey: exercise.catalogKey,
            weight: 60,
            reps: 8,
            setOrderIndex: 0
        )
        let historySeed = WorkoutLaunchSeed(
            accountStorageKey: "launch-a",
            profile: profile,
            requestedEffort: .auto,
            plan: plan(),
            catalog: [exercise],
            history: [relevantHistory],
            createdAt: now
        )
        XCTAssertTrue(historySeed.isValid(
            accountStorageKey: "launch-a",
            currentProfile: profile,
            catalog: [exercise],
            history: [relevantHistory],
            now: now
        ))
        let changedRelevantHistory = ExerciseHistoryEntry(
            setID: relevantHistory.setID,
            workoutID: relevantHistory.workoutID,
            sessionDate: relevantHistory.sessionDate,
            exerciseID: relevantHistory.exerciseID,
            exerciseName: relevantHistory.exerciseName,
            exerciseCatalogKey: relevantHistory.exerciseCatalogKey,
            weight: 62.5,
            reps: relevantHistory.reps,
            setOrderIndex: relevantHistory.setOrderIndex
        )
        XCTAssertFalse(historySeed.isValid(
            accountStorageKey: "launch-a",
            currentProfile: profile,
            catalog: [exercise],
            history: [changedRelevantHistory],
            now: now
        ))
        let unrelatedExercise = Exercise(name: "Unrelated Curl")
        let unrelatedHistory = ExerciseHistoryEntry(
            setID: UUID(),
            workoutID: UUID(),
            sessionDate: now.addingTimeInterval(-86_400),
            exerciseID: unrelatedExercise.id,
            exerciseName: unrelatedExercise.name,
            weight: 12,
            reps: 10,
            setOrderIndex: 0
        )
        XCTAssertFalse(historySeed.isValid(
            accountStorageKey: "launch-a",
            currentProfile: profile,
            catalog: [exercise],
            history: [relevantHistory, unrelatedHistory],
            now: now
        ))
        let tomorrowWithinTwentyFourHours = ExerciseHistoryEntry(
            setID: UUID(),
            workoutID: UUID(),
            sessionDate: now.addingTimeInterval(23 * 60 * 60),
            exerciseID: exercise.id,
            exerciseName: exercise.name,
            exerciseCatalogKey: exercise.catalogKey,
            weight: 65,
            reps: 8,
            setOrderIndex: 0
        )
        XCTAssertTrue(historySeed.isValid(
            accountStorageKey: "launch-a",
            currentProfile: profile,
            catalog: [exercise],
            history: [relevantHistory, tomorrowWithinTwentyFourHours],
            now: now
        ))
        let completedAfterSeedCreation = ExerciseHistoryEntry(
            setID: UUID(),
            workoutID: UUID(),
            sessionDate: now.addingTimeInterval(30),
            exerciseID: exercise.id,
            exerciseName: exercise.name,
            exerciseCatalogKey: exercise.catalogKey,
            weight: 65,
            reps: 8,
            setOrderIndex: 0
        )
        XCTAssertFalse(historySeed.isValid(
            accountStorageKey: "launch-a",
            currentProfile: profile,
            catalog: [exercise],
            history: [relevantHistory, completedAfterSeedCreation],
            now: now.addingTimeInterval(60)
        ))

        let mapping = ExerciseMuscleMapping(
            exerciseNameKey: "bench press",
            exerciseName: exercise.name,
            muscleID: "chest",
            weight: 0.8,
            updatedAt: now
        )
        let mappingSeed = WorkoutLaunchSeed(
            accountStorageKey: "launch-a",
            profile: profile,
            requestedEffort: .auto,
            plan: plan(),
            catalog: [exercise],
            muscleMappings: [mapping],
            createdAt: now
        )
        XCTAssertTrue(mappingSeed.isValid(
            accountStorageKey: "launch-a",
            currentProfile: profile,
            catalog: [exercise],
            muscleMappings: [mapping],
            now: now
        ))
        let changedMapping = ExerciseMuscleMapping(
            exerciseNameKey: mapping.exerciseNameKey,
            exerciseName: mapping.exerciseName,
            muscleID: mapping.muscleID,
            weight: 0.7,
            updatedAt: mapping.updatedAt
        )
        XCTAssertFalse(mappingSeed.isValid(
            accountStorageKey: "launch-a",
            currentProfile: profile,
            catalog: [exercise],
            muscleMappings: [changedMapping],
            now: now
        ))

        let firstConsumer = UUID()
        let replayConsumer = UUID()
        XCTAssertTrue(WorkoutLaunchSeedUseGate.claim(
            historySeed,
            consumerID: firstConsumer,
            now: now
        ))
        XCTAssertTrue(WorkoutLaunchSeedUseGate.accepts(
            historySeed,
            consumerID: firstConsumer,
            now: now
        ))
        XCTAssertFalse(WorkoutLaunchSeedUseGate.claim(
            historySeed,
            consumerID: replayConsumer,
            now: now
        ))
        XCTAssertFalse(WorkoutLaunchSeedUseGate.accepts(
            historySeed,
            consumerID: replayConsumer,
            now: now
        ))
    }

    func testLatestFeedbackAffectsAutoOnlyWithinSevenLocalDaysAndSafeCaps() {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let calendar = utcCalendar()
        let exercises = BuiltInExerciseCatalog.definitions.map {
            Exercise(name: $0.englishName, catalogKey: $0.key)
        }
        let bench = exercises.first { $0.catalogKey == "bench_press" }!
        let workoutID = UUID()
        let sessionDate = now.addingTimeInterval(-3 * 86_400)
        let history = coachSession(
            exerciseID: bench.id,
            exerciseName: bench.name,
            exerciseCatalogKey: bench.catalogKey,
            workoutID: workoutID,
            date: sessionDate,
            weights: [60, 60, 60],
            reps: [8, 8, 8]
        )
        let profile = TrainingProfile()
        let baseline = RecommendationEngine.buildWorkoutPlan(
            exercises: exercises,
            history: history,
            trainingProfile: profile,
            effort: .auto,
            now: now,
            calendar: calendar
        )
        let easy = RecommendationEngine.buildWorkoutPlan(
            exercises: exercises,
            history: history,
            trainingProfile: profile,
            effort: .auto,
            latestFeedback: WorkoutFeedbackContext(
                workoutID: workoutID,
                sessionDate: sessionDate,
                feedback: .easy
            ),
            now: now,
            calendar: calendar
        )
        let baselineSets = baseline.exercises.reduce(0) { $0 + $1.recommendation.sets.count }
        let easySets = easy.exercises.reduce(0) { $0 + $1.recommendation.sets.count }
        XCTAssertEqual(easySets, baselineSets + 1)
        XCTAssertLessThanOrEqual(easy.exercises.count, 8)
        XCTAssertLessThanOrEqual(easySets, 24)
        XCTAssertTrue(easy.exercises.allSatisfy { $0.recommendation.sets.count <= 4 })
        XCTAssertEqual(easy.appliedEffort, .standard)
        XCTAssertEqual(easy.effortAdjustment, .feedbackEasyExtraSet)
        for baselineExercise in baseline.exercises {
            let adjusted = easy.exercises.first { $0.exercise.id == baselineExercise.exercise.id }!
            XCTAssertEqual(
                Array(adjusted.recommendation.sets.prefix(baselineExercise.recommendation.sets.count)),
                baselineExercise.recommendation.sets
            )
            XCTAssertEqual(adjusted.recommendation.targetRIR, baselineExercise.recommendation.targetRIR)
        }

        let hardContext = WorkoutFeedbackContext(
            workoutID: workoutID,
            sessionDate: sessionDate,
            feedback: .hard
        )
        let hardAuto = RecommendationEngine.buildWorkoutPlan(
            exercises: exercises,
            history: history,
            trainingProfile: profile,
            effort: .auto,
            latestFeedback: hardContext,
            now: now,
            calendar: calendar
        )
        XCTAssertEqual(hardAuto.appliedEffort, .recovery)
        XCTAssertEqual(hardAuto.effortAdjustment, .autoFeedbackRecovery)

        let explicitStandard = RecommendationEngine.buildWorkoutPlan(
            exercises: exercises,
            history: history,
            trainingProfile: profile,
            effort: .standard,
            latestFeedback: hardContext,
            now: now,
            calendar: calendar
        )
        XCTAssertEqual(explicitStandard.appliedEffort, .standard)
        XCTAssertNil(explicitStandard.effortAdjustment)

        let staleNow = sessionDate.addingTimeInterval(8 * 86_400)
        let stale = RecommendationEngine.buildWorkoutPlan(
            exercises: exercises,
            history: history,
            trainingProfile: profile,
            effort: .auto,
            latestFeedback: hardContext,
            now: staleNow,
            calendar: calendar
        )
        XCTAssertNotEqual(stale.effortAdjustment, .autoFeedbackRecovery)

        let newerWorkoutID = UUID()
        let newerDate = sessionDate.addingTimeInterval(86_400)
        let newerHistory = history + coachSession(
            exerciseID: bench.id,
            exerciseName: bench.name,
            exerciseCatalogKey: bench.catalogKey,
            workoutID: newerWorkoutID,
            date: newerDate,
            weights: [60],
            reps: [8]
        )
        let olderFeedback = RecommendationEngine.buildWorkoutPlan(
            exercises: exercises,
            history: newerHistory,
            trainingProfile: profile,
            effort: .auto,
            latestFeedback: hardContext,
            now: now,
            calendar: calendar
        )
        XCTAssertNotEqual(olderFeedback.effortAdjustment, .autoFeedbackRecovery)

        let weeklyRecovery = RecommendationEngine.weeklyTrainingGuidance(
            history: history,
            trainingProfile: TrainingProfile(workoutsPerWeek: 4),
            latestFeedback: hardContext,
            now: now,
            calendar: calendar
        )
        XCTAssertEqual(weeklyRecovery.decision.rawValue, "recovery")
    }

    func testEasyFeedbackNeverAdjustsAnyPlanContainingDeloadOrComeback() {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let calendar = utcCalendar()
        let exercises = [
            Exercise(name: "Bench Press"),
            Exercise(name: "Barbell Row"),
            Exercise(name: "Squat"),
            Exercise(name: "Lateral Raise"),
            Exercise(name: "Plank")
        ]
        let bench = exercises[0]
        let latestWorkoutID = UUID()
        let latestDate = now.addingTimeInterval(-86_400)
        let history = coachSession(
            exerciseID: bench.id,
            exerciseName: bench.name,
            exerciseCatalogKey: bench.catalogKey,
            workoutID: latestWorkoutID,
            date: latestDate,
            weights: [100, 100, 100],
            reps: [6, 6, 6]
        ) + coachSession(
            exerciseID: bench.id,
            exerciseName: bench.name,
            exerciseCatalogKey: bench.catalogKey,
            date: now.addingTimeInterval(-3 * 86_400),
            weights: [100, 100, 100],
            reps: [8, 8, 8]
        ) + coachSession(
            exerciseID: bench.id,
            exerciseName: bench.name,
            exerciseCatalogKey: bench.catalogKey,
            date: now.addingTimeInterval(-5 * 86_400),
            weights: [100, 100, 100],
            reps: [10, 10, 10]
        )
        let profile = TrainingProfile(
            split: .fullBody,
            workoutsPerWeek: 6,
            goal: .balanced,
            calorieMode: .maintenance
        )
        let baseline = RecommendationEngine.buildWorkoutPlan(
            exercises: exercises,
            history: history,
            trainingProfile: profile,
            effort: .auto,
            now: now,
            calendar: calendar
        )
        let adjusted = RecommendationEngine.buildWorkoutPlan(
            exercises: exercises,
            history: history,
            trainingProfile: profile,
            effort: .auto,
            latestFeedback: WorkoutFeedbackContext(
                workoutID: latestWorkoutID,
                sessionDate: latestDate,
                feedback: .easy
            ),
            now: now,
            calendar: calendar
        )

        XCTAssertTrue(baseline.exercises.contains { $0.recommendation.kind == .deload })
        XCTAssertEqual(adjusted, baseline)
        XCTAssertNil(adjusted.effortAdjustment)
    }

    func testWorkoutFeedbackSidecarIsLegacySafeMalformedNeutralAndNotInBackup() throws {
        let storageKey = "feedback-envelope"
        let directory = try temporaryDirectory(named: storageKey)
        let store = try WorkoutStore(accountStorageKey: storageKey, directoryURL: directory)
        let exercise = try store.addExercise(name: "Feedback custom")
        let workout = try store.createWorkout(
            date: Date(timeIntervalSince1970: 1_750_000_000),
            exercises: [WorkoutExerciseDraft(
                exerciseID: exercise.id,
                sets: [WorkoutSetDraft(weight: 40, reps: 8)]
            )]
        )
        XCTAssertThrowsError(try store.setWorkoutFeedback(.easy, for: UUID()))
        try store.setWorkoutFeedback(.hard, for: workout.id)
        XCTAssertEqual(store.latestWorkoutFeedbackContext()?.feedback, .hard)

        let persistedData = try Data(contentsOf: store.storageURL)
        let persistedObject = try XCTUnwrap(
            JSONSerialization.jsonObject(with: persistedData) as? [String: Any]
        )
        let persistedSidecar = try XCTUnwrap(
            persistedObject["workoutFeedback"] as? [[String: Any]]
        )
        XCTAssertEqual(persistedSidecar.count, 1)
        XCTAssertEqual(persistedSidecar[0]["value"] as? String, "hard")
        XCTAssertNotNil(persistedSidecar[0]["sessionDate"])
        let backupData = try JSONEncoder().encode(store.makeBackup(
            owner: BackupOwner(accountID: storageKey, remote: false)
        ))
        XCTAssertFalse(String(decoding: backupData, as: UTF8.self).contains("workoutFeedback"))

        func writeSidecar(_ records: [[String: Any]]?) throws {
            var object = try XCTUnwrap(
                JSONSerialization.jsonObject(with: persistedData) as? [String: Any]
            )
            if let records {
                object["workoutFeedback"] = records
            } else {
                object.removeValue(forKey: "workoutFeedback")
            }
            try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
                .write(to: store.storageURL, options: .atomic)
        }

        try writeSidecar(nil)
        let legacy = try WorkoutStore(accountStorageKey: storageKey, directoryURL: directory)
        XCTAssertTrue(legacy.workoutFeedbackByID.isEmpty)
        XCTAssertNotNil(legacy.workout(id: workout.id))

        try writeSidecar([["workoutID": workout.id.uuidString, "value": "normal"]])
        let unboundLegacy = try WorkoutStore(
            accountStorageKey: storageKey,
            directoryURL: directory
        )
        XCTAssertTrue(unboundLegacy.workoutFeedbackByID.isEmpty)
        XCTAssertNotNil(unboundLegacy.workout(id: workout.id))

        try writeSidecar([["workoutID": workout.id.uuidString, "value": "future"]])
        let unknown = try WorkoutStore(accountStorageKey: storageKey, directoryURL: directory)
        XCTAssertTrue(unknown.workoutFeedbackByID.isEmpty)
        XCTAssertNotNil(unknown.workout(id: workout.id))

        try writeSidecar([["workoutID": workout.id.uuidString]])
        let malformed = try WorkoutStore(accountStorageKey: storageKey, directoryURL: directory)
        XCTAssertTrue(malformed.workoutFeedbackByID.isEmpty)
        XCTAssertNotNil(malformed.workout(id: workout.id))

        let validRecord: [String: Any] = [
            "workoutID": workout.id.uuidString,
            "value": "normal"
        ]
        try writeSidecar(Array(repeating: validRecord, count: 129))
        let oversized = try WorkoutStore(accountStorageKey: storageKey, directoryURL: directory)
        XCTAssertTrue(oversized.workoutFeedbackByID.isEmpty)
        XCTAssertNotNil(oversized.workout(id: workout.id))
    }

    func testWorkoutFeedbackDateBindingRejectsEditedSessionReplay() throws {
        let storageKey = "feedback-date-binding"
        let directory = try temporaryDirectory(named: storageKey)
        let store = try WorkoutStore(accountStorageKey: storageKey, directoryURL: directory)
        let exercise = try store.addExercise(name: "Feedback date custom")
        let originalDate = Date(timeIntervalSince1970: 1_750_000_000)
        let workout = try store.createWorkout(
            date: originalDate,
            exercises: [WorkoutExerciseDraft(
                exerciseID: exercise.id,
                sets: [WorkoutSetDraft(weight: 40, reps: 8)]
            )]
        )
        try store.setWorkoutFeedback(.hard, for: workout.id)
        XCTAssertEqual(store.latestWorkoutFeedbackContext()?.sessionDate, originalDate)

        let editedDate = originalDate.addingTimeInterval(86_400)
        try store.updateWorkout(id: workout.id, date: editedDate, note: nil)
        XCTAssertNil(store.feedback(for: workout.id))
        XCTAssertNil(store.latestWorkoutFeedbackContext())

        let reopened = try WorkoutStore(
            accountStorageKey: storageKey,
            directoryURL: directory
        )
        XCTAssertNotNil(reopened.workout(id: workout.id))
        XCTAssertNil(reopened.feedback(for: workout.id))
        XCTAssertNil(reopened.latestWorkoutFeedbackContext())
    }

    func testLatestWorkoutFeedbackIgnoresFutureSessions() throws {
        let storageKey = "feedback-future-session"
        let directory = try temporaryDirectory(named: storageKey)
        let store = try WorkoutStore(accountStorageKey: storageKey, directoryURL: directory)
        let exercise = try store.addExercise(name: "Feedback future custom")
        let now = Date(timeIntervalSince1970: 1_750_000_000)
        let older = try store.createWorkout(
            date: now.addingTimeInterval(-86_400),
            exercises: [WorkoutExerciseDraft(
                exerciseID: exercise.id,
                sets: [WorkoutSetDraft(weight: 40, reps: 8)]
            )]
        )
        let future = try store.createWorkout(
            date: now.addingTimeInterval(3_600),
            exercises: [WorkoutExerciseDraft(
                exerciseID: exercise.id,
                sets: [WorkoutSetDraft(weight: 42.5, reps: 8)]
            )]
        )
        try store.setWorkoutFeedback(.hard, for: older.id)
        try store.setWorkoutFeedback(.easy, for: future.id)

        XCTAssertEqual(store.latestWorkoutFeedbackContext(now: now)?.workoutID, older.id)
        XCTAssertEqual(store.latestWorkoutFeedbackContext(now: now)?.feedback, .hard)
        XCTAssertEqual(
            store.latestWorkoutFeedbackContext(now: now.addingTimeInterval(7_200))?.workoutID,
            future.id
        )
    }

    func testWorkoutFeedbackIsIdempotentAccountBoundAndPrunesOldestOverflow() throws {
        let storageKey = "feedback-prune-a"
        let directory = try temporaryDirectory(named: storageKey)
        let store = try WorkoutStore(accountStorageKey: storageKey, directoryURL: directory)
        let owner = BackupOwner(accountID: storageKey, remote: false)
        let startMilliseconds: Int64 = 1_700_000_000_000
        let backup = GymBackup(
            exportedAt: startMilliseconds,
            diagnostics: false,
            owner: owner,
            exercises: [BackupExercise(name: "Feedback prune custom")],
            sessions: (0 ..< 129).map { index in
                BackupSession(
                    date: startMilliseconds + Int64(index) * 86_400_000,
                    exercises: [BackupWorkoutExercise(
                        name: "Feedback prune custom",
                        sets: [BackupSet(weight: 30, reps: 10)]
                    )]
                )
            },
            summary: nil
        )
        _ = try store.restoreBackup(
            data: JSONEncoder().encode(backup),
            activeOwner: owner
        )
        let oldestFirst = store.workouts.sorted { $0.date < $1.date }
        XCTAssertEqual(oldestFirst.count, 129)
        for workout in oldestFirst {
            try store.setWorkoutFeedback(.normal, for: workout.id)
        }
        XCTAssertEqual(
            store.workoutFeedbackByID.count,
            WorkoutStore.maximumWorkoutFeedbackEntries
        )
        XCTAssertNil(store.feedback(for: oldestFirst[0].id))
        XCTAssertEqual(store.feedback(for: oldestFirst[1].id), .normal)
        XCTAssertEqual(store.feedback(for: oldestFirst[128].id), .normal)

        let beforeIdempotentWrite = try Data(contentsOf: store.storageURL)
        try store.setWorkoutFeedback(.normal, for: oldestFirst[128].id)
        XCTAssertEqual(try Data(contentsOf: store.storageURL), beforeIdempotentWrite)

        try store.switchAccount(to: "feedback-prune-b")
        XCTAssertTrue(store.workoutFeedbackByID.isEmpty)
        try store.switchAccount(to: storageKey)
        XCTAssertEqual(store.workoutFeedbackByID.count, 128)

        try store.deleteWorkout(id: oldestFirst[128].id)
        XCTAssertNil(store.feedback(for: oldestFirst[128].id))
        XCTAssertEqual(store.workoutFeedbackByID.count, 127)
        try store.clearAllData()
        XCTAssertTrue(store.workoutFeedbackByID.isEmpty)
    }

    func testUnknownCoachWeightMaterializesAsReadyZeroAndInvalidWeightsFail() throws {
        let materialized = WorkoutEditorSetDraft(
            recommendedSet: RecommendedWorkoutSet(weight: nil, reps: 8)
        )
        XCTAssertEqual(materialized.weight, 0)
        XCTAssertTrue(materialized.isReadyForSave)

        let bodyweight = WorkoutEditorSetDraft(
            recommendedSet: RecommendedWorkoutSet(weight: 0, reps: 8)
        )
        XCTAssertEqual(bodyweight.weight, 0)
        XCTAssertTrue(bodyweight.isReadyForSave)

        XCTAssertFalse(WorkoutEditorSetDraft(weight: -0.01, reps: 8).isReadyForSave)
        XCTAssertFalse(WorkoutEditorSetDraft(weight: .nan, reps: 8).isReadyForSave)
        XCTAssertFalse(WorkoutEditorSetDraft(weight: .infinity, reps: 8).isReadyForSave)
        XCTAssertFalse(WorkoutEditorSetDraft(weight: 1_000_001, reps: 8).isReadyForSave)

        let exercise = Exercise(name: "Bodyweight movement")
        let zeroDraft = WorkoutEditorExerciseDraft(
            exerciseID: exercise.id,
            sets: [bodyweight]
        )
        let shared = try makeSharedWorkoutDraftPlan(
            drafts: [zeroDraft],
            exercises: [exercise.id: exercise]
        )
        XCTAssertEqual(shared.exercises[0].sets[0].weight, 0)
        let garmin = try makeGarminDraftSyncKey(
            accountStorageKey: "zero-owner",
            deviceID: "zero-device",
            title: "Workout plan",
            workoutDate: Date(timeIntervalSince1970: 1_780_000_000),
            note: "",
            drafts: [zeroDraft],
            exercises: [exercise.id: exercise]
        )
        XCTAssertEqual(garmin.exercises[0].sets[0].weight, 0)
    }

    func testAutoChoosesRecoveryAndRecoveryReducesCountSetsAndBodyweightReps() throws {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let exercises = BuiltInExerciseCatalog.definitions.map {
            Exercise(name: $0.englishName, catalogKey: $0.key)
        }
        let recentWorkoutID = UUID()
        let recent = ["bench_press", "barbell_row", "squat"].flatMap { key -> [ExerciseHistoryEntry] in
            let exercise = exercises.first { $0.catalogKey == key }!
            return coachSession(
                exerciseID: exercise.id,
                exerciseName: exercise.name,
                exerciseCatalogKey: exercise.catalogKey,
                workoutID: recentWorkoutID,
                date: now.addingTimeInterval(-86_400),
                weights: [key == "squat" ? 80 : 50],
                reps: [8]
            )
        }
        let plan = RecommendationEngine.buildWorkoutPlan(
            exercises: exercises,
            history: recent,
            trainingProfile: TrainingProfile(
                split: .fullBody,
                workoutsPerWeek: 3,
                goal: .balanced,
                calorieMode: .maintenance
            ),
            effort: .auto,
            now: now,
            calendar: utcCalendar()
        )

        XCTAssertEqual(plan.requestedEffort, .auto)
        XCTAssertEqual(plan.appliedEffort, .recovery)
        XCTAssertEqual(plan.effortAdjustment, .autoRecovery)
        XCTAssertTrue((4 ... 8).contains(plan.exercises.count))
        XCTAssertTrue(plan.exercises.allSatisfy { $0.recommendation.sets.count == 3 })
        XCTAssertTrue(plan.exercises.allSatisfy { $0.recommendation.targetRIR == 3 ... 4 })
        XCTAssertTrue(plan.exercises.last.map { item in
            ["hyperextension", "side_hyperextension", "plank", "weighted_crunch",
             "hanging_leg_raise", "plate_twist", "weighted_side_bend"]
                .contains(item.exercise.catalogKey ?? "")
        } ?? false)

        let pullUp = Exercise(name: "Pull Up")
        let recoveryPullUp = RecommendationEngine.buildForExercise(
            exerciseID: pullUp.id,
            history: [],
            exerciseCatalogKey: pullUp.catalogKey,
            exerciseName: pullUp.name,
            trainingProfile: TrainingProfile(goal: .balanced, calorieMode: .maintenance),
            effort: .recovery,
            now: now,
            calendar: utcCalendar()
        )
        XCTAssertEqual(recoveryPullUp.sets.compactMap(\.weight), [0, 0, 0])
        XCTAssertEqual(recoveryPullUp.sets.map(\.reps), [7, 7, 7])

        for name in ["Lat Pulldown", "Assisted Pull Up"] {
            let exercise = Exercise(name: name)
            let recommendation = RecommendationEngine.buildForExercise(
                exerciseID: exercise.id,
                history: [],
                exerciseCatalogKey: exercise.catalogKey,
                exerciseName: exercise.name,
                trainingProfile: TrainingProfile(goal: .balanced, calorieMode: .maintenance),
                now: now,
                calendar: utcCalendar()
            )
            XCTAssertTrue(recommendation.sets.allSatisfy { $0.weight == nil }, name)
        }
        let none = Exercise(name: "Warm Up")
        let noneRecommendation = RecommendationEngine.buildForExercise(
            exerciseID: none.id,
            history: [],
            exerciseCatalogKey: none.catalogKey,
            exerciseName: none.name,
            now: now,
            calendar: utcCalendar()
        )
        XCTAssertEqual(noneRecommendation.sets.compactMap(\.weight), [0, 0, 0])
    }

    func testHardRequiresTwoIdentitySessionsAndUsesHardRIROnlyForFirstTwoCompounds() {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let includedKeys: Set<String> = ["bench_press", "barbell_row", "squat", "plank"]
        let exercises = BuiltInExerciseCatalog.definitions.filter {
            includedKeys.contains($0.key)
        }.map {
            Exercise(name: $0.englishName, catalogKey: $0.key)
        }
        let trained = ["bench_press", "barbell_row"]
        let history = [5, 3].flatMap { days -> [ExerciseHistoryEntry] in
            let workoutID = UUID()
            return trained.flatMap { key -> [ExerciseHistoryEntry] in
                let exercise = exercises.first { $0.catalogKey == key }!
                return coachSession(
                    exerciseID: exercise.id,
                    exerciseName: exercise.name,
                    exerciseCatalogKey: exercise.catalogKey,
                    workoutID: workoutID,
                    date: now.addingTimeInterval(-Double(days) * 86_400),
                    weights: [60, 60, 60],
                    reps: [8, 8, 8]
                )
            }
        }
        let plan = RecommendationEngine.buildWorkoutPlan(
            exercises: exercises,
            history: history,
            trainingProfile: TrainingProfile(
                split: .fullBody,
                workoutsPerWeek: 3,
                goal: .balanced,
                calorieMode: .maintenance
            ),
            effort: .hard,
            now: now,
            calendar: utcCalendar()
        )

        XCTAssertEqual(plan.appliedEffort, .hard)
        let hardBlocks = plan.exercises.filter { $0.recommendation.targetRIR == 1 ... 2 }
        XCTAssertEqual(hardBlocks.count, 2)
        XCTAssertTrue(hardBlocks.allSatisfy { $0.recommendation.sets.count == 4 })
        XCTAssertTrue(plan.exercises.filter { $0.recommendation.targetRIR == 2 ... 3 }
            .allSatisfy { $0.recommendation.sets.count == 3 })

        let unfamiliar = Exercise(name: "Shoulder Press")
        let oneSession = coachSession(
            exerciseID: unfamiliar.id,
            exerciseName: unfamiliar.name,
            exerciseCatalogKey: unfamiliar.catalogKey,
            date: now.addingTimeInterval(-3 * 86_400),
            weights: [20, 20, 20],
            reps: [8, 8, 8]
        )
        let recommendation = RecommendationEngine.buildForExercise(
            exerciseID: unfamiliar.id,
            history: oneSession,
            exerciseCatalogKey: unfamiliar.catalogKey,
            exerciseName: unfamiliar.name,
            trainingProfile: TrainingProfile(goal: .balanced, calorieMode: .maintenance),
            effort: .hard,
            now: now,
            calendar: utcCalendar()
        )
        XCTAssertEqual(recommendation.sets.count, 3)
        XCTAssertEqual(recommendation.targetRIR, 2 ... 3)
    }

    func testDeloadAndComebackOverrideHardSetAndRIRSlots() {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let bench = Exercise(name: "Bench Press")
        let profile = TrainingProfile(
            split: .fullBody,
            workoutsPerWeek: 3,
            goal: .balanced,
            calorieMode: .maintenance
        )
        let regressionHistory = [
            (days: 5, reps: 10),
            (days: 3, reps: 8),
            (days: 1, reps: 6)
        ].flatMap { item in
            coachSession(
                exerciseID: bench.id,
                exerciseName: bench.name,
                exerciseCatalogKey: bench.catalogKey,
                date: now.addingTimeInterval(-Double(item.days) * 86_400),
                weights: [100, 100, 100],
                reps: [item.reps, item.reps, item.reps]
            )
        }
        let deload = RecommendationEngine.buildForExercise(
            exerciseID: bench.id,
            history: regressionHistory,
            exerciseCatalogKey: bench.catalogKey,
            exerciseName: bench.name,
            trainingProfile: profile,
            effort: .hard,
            now: now,
            calendar: utcCalendar()
        )
        XCTAssertEqual(deload.kind, .deload)
        XCTAssertEqual(deload.sets.count, 3)
        XCTAssertEqual(deload.targetRIR, 3 ... 4)
        XCTAssertFalse(deload.reasons.contains(.hardSession))

        let comebackHistory = [32, 30].flatMap { days in
            coachSession(
                exerciseID: bench.id,
                exerciseName: bench.name,
                exerciseCatalogKey: bench.catalogKey,
                date: now.addingTimeInterval(-Double(days) * 86_400),
                weights: [100, 100, 100],
                reps: [8, 8, 8]
            )
        }
        let comeback = RecommendationEngine.buildForExercise(
            exerciseID: bench.id,
            history: comebackHistory,
            exerciseCatalogKey: bench.catalogKey,
            exerciseName: bench.name,
            trainingProfile: profile,
            effort: .hard,
            now: now,
            calendar: utcCalendar()
        )
        XCTAssertEqual(comeback.kind, .comeback)
        XCTAssertEqual(comeback.sets.count, 3)
        XCTAssertEqual(comeback.targetRIR, 3 ... 4)
        XCTAssertFalse(comeback.reasons.contains(.hardSession))
    }

    func testHardDowngradesForInsufficientHistoryLongBreakAndUnrecoveredTargets() {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let exercises = BuiltInExerciseCatalog.definitions.map {
            Exercise(name: $0.englishName, catalogKey: $0.key)
        }
        let bench = exercises.first { $0.catalogKey == "bench_press" }!
        func plan(days: [Int]) -> SmartWorkoutPlan {
            let history = days.flatMap { day in
                coachSession(
                    exerciseID: bench.id,
                    exerciseName: bench.name,
                    exerciseCatalogKey: bench.catalogKey,
                    date: now.addingTimeInterval(-Double(day) * 86_400),
                    weights: [60, 60, 60],
                    reps: [8, 8, 8]
                )
            }
            return RecommendationEngine.buildWorkoutPlan(
                exercises: exercises,
                history: history,
                trainingProfile: TrainingProfile(
                    split: .fullBody,
                    workoutsPerWeek: 3,
                    goal: .balanced,
                    calorieMode: .maintenance
                ),
                effort: .hard,
                now: now,
                calendar: utcCalendar()
            )
        }

        let insufficient = plan(days: [3])
        XCTAssertEqual(insufficient.appliedEffort, .standard)
        XCTAssertEqual(insufficient.effortAdjustment, .hardInsufficientHistory)
        let longBreak = plan(days: [14, 16])
        XCTAssertEqual(longBreak.appliedEffort, .standard)
        XCTAssertEqual(longBreak.effortAdjustment, .hardLongBreak)
        XCTAssertEqual(plan(days: [1, 3]).appliedEffort, .hard)
        XCTAssertEqual(plan(days: [3, 5]).appliedEffort, .hard)

        let recentWorkoutID = UUID()
        let recentBroadHistory = ["bench_press", "barbell_row", "squat"].flatMap { key -> [ExerciseHistoryEntry] in
            let exercise = exercises.first { $0.catalogKey == key }!
            return coachSession(
                exerciseID: exercise.id,
                exerciseName: exercise.name,
                exerciseCatalogKey: exercise.catalogKey,
                workoutID: recentWorkoutID,
                date: now.addingTimeInterval(-86_400),
                weights: [50],
                reps: [8]
            )
        } + coachSession(
            exerciseID: bench.id,
            exerciseName: bench.name,
            exerciseCatalogKey: bench.catalogKey,
            date: now.addingTimeInterval(-3 * 86_400),
            weights: [60],
            reps: [8]
        )
        let unrecovered = RecommendationEngine.buildWorkoutPlan(
            exercises: exercises,
            history: recentBroadHistory,
            trainingProfile: TrainingProfile(
                split: .fullBody,
                workoutsPerWeek: 3,
                goal: .balanced,
                calorieMode: .maintenance
            ),
            effort: .hard,
            now: now,
            calendar: utcCalendar()
        )
        XCTAssertEqual(unrecovered.appliedEffort, .standard)
        XCTAssertEqual(unrecovered.effortAdjustment, .hardTargetNotRecovered)
    }

    func testRecoveryUsesRealMachineStackDirectionAndAssistanceVolumeIsZero() throws {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let standard = Exercise(name: "Lat Pulldown")
        let standardProfile = try MachineLoadProfile(
            direction: .higherIsHarder,
            allowedWeightsKg: [40, 50, 60]
        )
        let standardRecommendation = RecommendationEngine.buildForExercise(
            exerciseID: standard.id,
            history: coachSession(
                exerciseID: standard.id,
                exerciseName: standard.name,
                exerciseCatalogKey: standard.catalogKey,
                date: now.addingTimeInterval(-3 * 86_400),
                weights: [50, 50, 50],
                reps: [8, 8, 8]
            ) + coachSession(
                exerciseID: standard.id,
                exerciseName: standard.name,
                exerciseCatalogKey: standard.catalogKey,
                date: now.addingTimeInterval(-86_400),
                weights: [50, 50, 50],
                reps: [8, 8, 8]
            ),
            exerciseCatalogKey: standard.catalogKey,
            exerciseName: standard.name,
            machineLoadProfile: standardProfile,
            trainingProfile: TrainingProfile(goal: .balanced, calorieMode: .maintenance),
            effort: .recovery,
            now: now,
            calendar: utcCalendar()
        )
        XCTAssertEqual(standardRecommendation.kind, .holdAndBuild)
        XCTAssertEqual(standardRecommendation.sets.compactMap(\.weight), [40, 40, 40])
        XCTAssertEqual(standardRecommendation.sets.map(\.reps), [8, 8, 8])

        let plateauHistory = [7, 5, 3, 1].flatMap { days in
            coachSession(
                exerciseID: standard.id,
                exerciseName: standard.name,
                exerciseCatalogKey: standard.catalogKey,
                date: now.addingTimeInterval(-Double(days) * 86_400),
                weights: [50, 50, 50],
                reps: [6, 6, 6]
            )
        }
        let recoveryPlateau = RecommendationEngine.buildForExercise(
            exerciseID: standard.id,
            history: plateauHistory,
            exerciseCatalogKey: standard.catalogKey,
            exerciseName: standard.name,
            machineLoadProfile: standardProfile,
            trainingProfile: TrainingProfile(goal: .balanced, calorieMode: .maintenance),
            effort: .recovery,
            now: now,
            calendar: utcCalendar()
        )
        XCTAssertEqual(recoveryPlateau.kind, .holdAndBuild)
        XCTAssertEqual(recoveryPlateau.sets.compactMap(\.weight), [40, 40, 40])
        XCTAssertEqual(recoveryPlateau.sets.map(\.reps), [6, 6, 6])

        let assisted = Exercise(name: "Assisted Pull Up")
        let assistedProfile = try MachineLoadProfile(
            direction: .lowerIsHarder,
            allowedWeightsKg: [40, 50, 60]
        )
        let assistedRecommendation = RecommendationEngine.buildForExercise(
            exerciseID: assisted.id,
            history: coachSession(
                exerciseID: assisted.id,
                exerciseName: assisted.name,
                exerciseCatalogKey: assisted.catalogKey,
                date: now.addingTimeInterval(-3 * 86_400),
                weights: [40, 40, 40],
                reps: [8, 8, 8]
            ),
            exerciseCatalogKey: assisted.catalogKey,
            exerciseName: assisted.name,
            machineLoadProfile: assistedProfile,
            trainingProfile: TrainingProfile(goal: .balanced, calorieMode: .maintenance),
            effort: .recovery,
            now: now,
            calendar: utcCalendar()
        )
        XCTAssertEqual(assistedRecommendation.sets.compactMap(\.weight), [50, 50, 50])
        XCTAssertEqual(assistedRecommendation.estimatedVolume, 0)
    }

    func testMixedStackBoundaryAndBodyweightCeilingExposeActionableReasons() throws {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let exercise = Exercise(name: "Lat Pulldown")
        let profile = try MachineLoadProfile(
            direction: .higherIsHarder,
            allowedWeightsKg: [50, 60]
        )
        func history(_ weights: [Double]) -> [ExerciseHistoryEntry] {
            [3, 1].flatMap { days in
                coachSession(
                    exerciseID: exercise.id,
                    exerciseName: exercise.name,
                    exerciseCatalogKey: exercise.catalogKey,
                    date: now.addingTimeInterval(-Double(days) * 86_400),
                    weights: weights,
                    reps: Array(repeating: 10, count: weights.count)
                )
            }
        }
        let mixed = RecommendationEngine.buildForExercise(
            exerciseID: exercise.id,
            history: history([50, 60, 60]),
            exerciseCatalogKey: exercise.catalogKey,
            exerciseName: exercise.name,
            machineLoadProfile: profile,
            trainingProfile: TrainingProfile(goal: .muscleGain, calorieMode: .maintenance),
            now: now,
            calendar: utcCalendar()
        )
        XCTAssertEqual(mixed.kind, .progressiveOverload)
        XCTAssertEqual(mixed.sets.compactMap(\.weight), [60, 60, 60])

        let boundary = RecommendationEngine.buildForExercise(
            exerciseID: exercise.id,
            history: history([60, 60, 60]),
            exerciseCatalogKey: exercise.catalogKey,
            exerciseName: exercise.name,
            machineLoadProfile: profile,
            trainingProfile: TrainingProfile(goal: .muscleGain, calorieMode: .maintenance),
            now: now,
            calendar: utcCalendar()
        )
        XCTAssertEqual(boundary.kind, .holdAndBuild)
        XCTAssertTrue(boundary.reasons.contains(.loadBoundaryReached))

        let pullUp = Exercise(name: "Pull Up")
        let bodyweightHistory = [3, 1].flatMap { days in
            coachSession(
                exerciseID: pullUp.id,
                exerciseName: pullUp.name,
                exerciseCatalogKey: pullUp.catalogKey,
                date: now.addingTimeInterval(-Double(days) * 86_400),
                weights: [0, 0, 0],
                reps: [10, 10, 10]
            )
        }
        let bodyweight = RecommendationEngine.buildForExercise(
            exerciseID: pullUp.id,
            history: bodyweightHistory,
            exerciseCatalogKey: pullUp.catalogKey,
            exerciseName: pullUp.name,
            trainingProfile: TrainingProfile(goal: .balanced, calorieMode: .maintenance),
            now: now,
            calendar: utcCalendar()
        )
        XCTAssertTrue(bodyweight.reasons.contains(.harderBodyweightVariation))
    }

    func testAssistedRegressionNeedsMoreThanThreePercentAndPPLSkipsUnknownLatestSession() {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let assisted = Exercise(name: "Assisted Dip")
        let mildHistory = [(5, 40.0), (3, 41.0), (1, 42.0)].flatMap { days, weight in
            coachSession(
                exerciseID: assisted.id,
                exerciseName: assisted.name,
                exerciseCatalogKey: assisted.catalogKey,
                date: now.addingTimeInterval(-Double(days) * 86_400),
                weights: [weight, weight, weight],
                reps: [8, 8, 8]
            )
        }
        let mild = RecommendationEngine.buildForExercise(
            exerciseID: assisted.id,
            history: mildHistory,
            exerciseCatalogKey: assisted.catalogKey,
            exerciseName: assisted.name,
            trainingProfile: TrainingProfile(goal: .balanced, calorieMode: .maintenance),
            now: now,
            calendar: utcCalendar()
        )
        XCTAssertNotEqual(mild.kind, .deload)

        let row = Exercise(name: "Barbell Row")
        let olderPull = coachSession(
            exerciseID: row.id,
            exerciseName: row.name,
            exerciseCatalogKey: row.catalogKey,
            date: now.addingTimeInterval(-3 * 86_400),
            weights: [50],
            reps: [8]
        )
        let latestUnknown = coachSession(
            exerciseID: UUID(),
            exerciseName: "Custom mobility marker",
            date: now.addingTimeInterval(-86_400),
            weights: [0],
            reps: [8]
        )
        let plan = RecommendationEngine.buildWorkoutPlan(
            exercises: BuiltInExerciseCatalog.definitions.map {
                Exercise(name: $0.englishName, catalogKey: $0.key)
            },
            history: olderPull + latestUnknown,
            trainingProfile: TrainingProfile(
                split: .pushPullLegs,
                workoutsPerWeek: 4,
                goal: .balanced,
                calorieMode: .maintenance
            ),
            now: now,
            calendar: utcCalendar()
        )
        XCTAssertEqual(plan.focus, .legs)
    }

    func testAlternativesPreserveMovementExcludeSelectedAndRecalculateOwnHistory() {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let bench = Exercise(name: "Bench Press")
        let dumbbell = Exercise(name: "Dumbbell Bench Press")
        let incline = Exercise(name: "Incline Dumbbell Press")
        let alias = Exercise(name: "жим лежачи", catalogKey: "bench_press")
        let row = Exercise(name: "Barbell Row", isFavorite: true)
        let curl = Exercise(name: "Biceps Curl", isFavorite: true)
        let hostile = Exercise(name: "<img src=x onerror=alert(1)>", isFavorite: true)
        let warmup = Exercise(name: "Warm Up")
        let exercises = [bench, dumbbell, incline, alias, row, curl, hostile, warmup]
        let benchHistory = coachSession(
            exerciseID: bench.id,
            exerciseName: bench.name,
            exerciseCatalogKey: bench.catalogKey,
            date: now.addingTimeInterval(-86_400),
            weights: [100, 100, 100],
            reps: [8, 8, 8]
        )
        let dumbbellHistory = coachSession(
            exerciseID: dumbbell.id,
            exerciseName: dumbbell.name,
            exerciseCatalogKey: dumbbell.catalogKey,
            date: now.addingTimeInterval(-2 * 86_400),
            weights: [22.5, 22.5, 22.5],
            reps: [6, 6, 6]
        )
        let alternatives = RecommendationEngine.findAlternatives(
            currentExercise: bench,
            selectedExerciseIDs: [bench.id, incline.id],
            exercises: exercises,
            history: benchHistory + dumbbellHistory,
            trainingProfile: TrainingProfile(goal: .balanced, calorieMode: .maintenance),
            limit: 50,
            now: now,
            calendar: utcCalendar()
        )

        XCTAssertLessThanOrEqual(alternatives.count, 6)
        XCTAssertTrue(alternatives.contains { $0.exercise.id == dumbbell.id })
        XCTAssertFalse(
            alternatives.contains { [incline.id, alias.id, row.id, curl.id, hostile.id, warmup.id]
                .contains($0.exercise.id) },
            "Unexpected alternatives: \(alternatives.map { $0.exercise.name })"
        )
        let dumbbellAlternative = alternatives.first { $0.exercise.id == dumbbell.id }
        XCTAssertEqual(dumbbellAlternative?.recommendation.sets.compactMap(\.weight), [22.5, 22.5, 22.5])
        XCTAssertFalse(alternatives.contains { $0.recommendation.sets.contains { $0.weight == 100 } })

        let staleRevalidation = RecommendationEngine.findAlternatives(
            currentExercise: bench,
            selectedExerciseIDs: [bench.id, incline.id, dumbbell.id],
            exercises: exercises,
            history: benchHistory + dumbbellHistory,
            trainingProfile: TrainingProfile(goal: .balanced, calorieMode: .maintenance),
            now: now,
            calendar: utcCalendar()
        )
        XCTAssertFalse(staleRevalidation.contains { $0.exercise.id == dumbbell.id })
    }

    func testSmartPlansReserveAllRequiredMovementPlanesWhenCatalogSupportsThem() {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let exercises = BuiltInExerciseCatalog.definitions.map {
            Exercise(name: $0.englishName, catalogKey: $0.key)
        }
        let horizontalPress: Set<String> = [
            "bench_press", "dumbbell_bench_press", "incline_dumbbell_press",
            "incline_bench_press", "push_up", "dips", "assisted_dip"
        ]
        let verticalPress: Set<String> = ["shoulder_press"]
        let horizontalPull: Set<String> = ["barbell_row", "seated_cable_row", "plate_loaded_row"]
        let verticalPull: Set<String> = [
            "pull_up", "assisted_pull_up", "band_assisted_pull_up", "lat_pulldown"
        ]
        let squatOrPress: Set<String> = ["squat", "leg_press", "bulgarian_split_squat", "lunge"]
        let hingeOrFlexion: Set<String> = [
            "romanian_deadlift", "deadlift", "hip_thrust", "lying_leg_curl", "seated_leg_curl"
        ]
        func keys(_ plan: SmartWorkoutPlan) -> Set<String> {
            Set(plan.exercises.compactMap(\.exercise.catalogKey))
        }
        let profile = TrainingProfile(
            split: .upperLower,
            workoutsPerWeek: 4,
            goal: .balanced,
            calorieMode: .maintenance
        )
        let upper = RecommendationEngine.buildWorkoutPlan(
            exercises: exercises,
            history: [],
            trainingProfile: profile,
            effort: .standard,
            now: now,
            calendar: utcCalendar()
        )
        XCTAssertFalse(keys(upper).isDisjoint(with: horizontalPress))
        XCTAssertFalse(keys(upper).isDisjoint(with: verticalPress))
        XCTAssertFalse(keys(upper).isDisjoint(with: horizontalPull))
        XCTAssertFalse(keys(upper).isDisjoint(with: verticalPull))

        let bench = exercises.first { $0.catalogKey == "bench_press" }!
        let upperHistory = coachSession(
            exerciseID: bench.id,
            exerciseName: bench.name,
            exerciseCatalogKey: bench.catalogKey,
            date: now.addingTimeInterval(-3 * 86_400),
            weights: [60],
            reps: [8]
        )
        let lower = RecommendationEngine.buildWorkoutPlan(
            exercises: exercises,
            history: upperHistory,
            trainingProfile: profile,
            effort: .standard,
            now: now,
            calendar: utcCalendar()
        )
        XCTAssertEqual(lower.focus, .lower)
        XCTAssertFalse(keys(lower).isDisjoint(with: squatOrPress))
        XCTAssertFalse(keys(lower).isDisjoint(with: hingeOrFlexion))

        let push = RecommendationEngine.buildWorkoutPlan(
            exercises: exercises,
            history: [],
            trainingProfile: TrainingProfile(
                split: .pushPullLegs,
                workoutsPerWeek: 4,
                goal: .balanced,
                calorieMode: .maintenance
            ),
            effort: .standard,
            now: now,
            calendar: utcCalendar()
        )
        XCTAssertFalse(keys(push).isDisjoint(with: horizontalPress))
        XCTAssertFalse(keys(push).isDisjoint(with: verticalPress))

        let pull = RecommendationEngine.buildWorkoutPlan(
            exercises: exercises,
            history: upperHistory,
            trainingProfile: TrainingProfile(
                split: .pushPullLegs,
                workoutsPerWeek: 4,
                goal: .balanced,
                calorieMode: .maintenance
            ),
            effort: .standard,
            now: now,
            calendar: utcCalendar()
        )
        XCTAssertEqual(pull.focus, .pull)
        XCTAssertFalse(keys(pull).isDisjoint(with: horizontalPull))
        XCTAssertFalse(keys(pull).isDisjoint(with: verticalPull))

        let fallback = RecommendationEngine.buildWorkoutPlan(
            exercises: [bench, Exercise(name: "Barbell Row"), Exercise(name: "Plank")],
            history: [],
            trainingProfile: profile,
            effort: .standard,
            now: now,
            calendar: utcCalendar()
        )
        XCTAssertFalse(fallback.exercises.isEmpty)
        XCTAssertFalse(keys(fallback).isDisjoint(with: horizontalPress))
    }

    func testDemoDataIsExplicitAndIdempotent() throws {
        let store = try WorkoutStore(accountStorageKey: "demo", directoryURL: try temporaryDirectory(named: "demo"))
        XCTAssertTrue(store.exercises.isEmpty)
        XCTAssertTrue(try store.seedDemoData())
        XCTAssertFalse(try store.seedDemoData())
        XCTAssertEqual(store.workouts.count, 2)
    }

    private func coachSession(
        exerciseID: UUID,
        exerciseName: String,
        exerciseCatalogKey: String? = nil,
        workoutID: UUID = UUID(),
        date: Date,
        weights: [Double],
        reps: [Int]
    ) -> [ExerciseHistoryEntry] {
        precondition(weights.count == reps.count)
        return weights.indices.map { index in
            ExerciseHistoryEntry(
                setID: UUID(),
                workoutID: workoutID,
                sessionDate: date,
                exerciseID: exerciseID,
                exerciseName: exerciseName,
                exerciseCatalogKey: exerciseCatalogKey,
                weight: weights[index],
                reps: reps[index],
                setOrderIndex: index
            )
        }
    }

    private func jsonObject(from request: URLRequest) throws -> [String: Any] {
        let body = try XCTUnwrap(request.httpBody)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
    }

    private func pkceChallenge(for verifier: String) -> String {
        Data(SHA256.hash(data: Data(verifier.utf8)))
            .base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    // MARK: - Derived-data performance parity

    /// Reference implementations of the original per-exercise reductions.
    private func referenceProgressStats(
        _ store: WorkoutStore,
        exerciseID: UUID
    ) -> ExerciseProgressStats {
        let history = store.exerciseHistory(exerciseID: exerciseID)
        let newestFirst = store.workouts.sorted { $0.date > $1.date }
        let latest = newestFirst
            .lazy
            .flatMap { workout in
                workout.exercises
                    .filter { $0.exerciseID == exerciseID }
                    .flatMap { $0.sets.reversed() }
            }
            .first?
            .weight
        return ExerciseProgressStats(
            exerciseID: exerciseID,
            sessionCount: Set(history.map(\.workoutID)).count,
            setCount: history.count,
            totalVolume: history.reduce(0) { $0 + $1.volume },
            maxWeight: history.map(\.weight).max() ?? 0,
            bestEstimatedOneRepMax: history.map(\.estimatedOneRepMax).max() ?? 0,
            latestWeight: latest
        )
    }

    private func makeLargeHistoryStore(
        name: String,
        workoutCount: Int,
        names: [String]
    ) throws -> (store: WorkoutStore, exercises: [Exercise]) {
        let store = try WorkoutStore(
            accountStorageKey: name,
            directoryURL: try temporaryDirectory(named: name)
        )
        let exercises = try names.map { try store.addExercise(name: $0) }
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        for index in 0..<workoutCount {
            // Every third workout shares its date with the previous one (same-date ties).
            let day = index - (index % 3 == 2 ? 1 : 0)
            let picked = [
                exercises[index % exercises.count],
                exercises[(index * 7 + 3) % exercises.count]
            ]
            var seen = Set<UUID>()
            var drafts: [WorkoutExerciseDraft] = []
            for exercise in picked where seen.insert(exercise.id).inserted {
                drafts.append(
                    WorkoutExerciseDraft(
                        exerciseID: exercise.id,
                        sets: (0..<(1 + (index + drafts.count) % 4)).map { setIndex in
                            .init(
                                weight: 20 + Double((index * 3 + setIndex * 5) % 17) * 2.5 + 0.1,
                                reps: 3 + (index + setIndex) % 9
                            )
                        }
                    )
                )
            }
            _ = try store.createWorkout(
                date: base.addingTimeInterval(TimeInterval(day) * 86_400),
                exercises: drafts
            )
        }
        return (store, exercises)
    }

    func testBulkProgressStatsMatchPerExerciseReductionsIncludingSameDateTies() throws {
        let (store, exercises) = try makeLargeHistoryStore(
            name: "bulk-progress-stats",
            workoutCount: 50,
            names: ["Alpha lift", "beta lift", "Gamma lift", "delta lift", "Epsilon lift"]
        )
        let unused = try store.addExercise(name: "Never logged")

        let bulk = store.progressStatsByExercise()
        for exercise in exercises + [unused] {
            let expected = referenceProgressStats(store, exerciseID: exercise.id)
            XCTAssertEqual(bulk[exercise.id], expected, exercise.name)
            XCTAssertEqual(store.progressStats(exerciseID: exercise.id), expected, exercise.name)
        }
        XCTAssertEqual(bulk[unused.id]?.sessionCount, 0)
        XCTAssertNil(bulk[unused.id]?.latestWeight)
        let stranger = UUID()
        XCTAssertEqual(store.progressStats(exerciseID: stranger).setCount, 0)
        XCTAssertNil(store.progressStats(exerciseID: stranger).latestWeight)

        // Mutations drop the cache.
        let before = store.progressStats(exerciseID: exercises[0].id).setCount
        _ = try store.createWorkout(
            date: Date(timeIntervalSince1970: 1_900_000_000),
            exercises: [
                WorkoutExerciseDraft(exerciseID: exercises[0].id, sets: [.init(weight: 99, reps: 1)])
            ]
        )
        XCTAssertEqual(store.progressStats(exerciseID: exercises[0].id).setCount, before + 1)
        XCTAssertEqual(store.progressStats(exerciseID: exercises[0].id).latestWeight, 99)
    }

    func testLastWeightKeepsEarlierStoredWorkoutOnEqualDatesAndHonorsBefore() throws {
        let store = try WorkoutStore(
            accountStorageKey: "last-weight-ties",
            directoryURL: try temporaryDirectory(named: "last-weight-ties")
        )
        let lift = try store.addExercise(name: "Tie lift")
        let shared = Date(timeIntervalSince1970: 1_750_000_000)
        let older = Date(timeIntervalSince1970: 1_740_000_000)
        _ = try store.createWorkout(
            date: older,
            exercises: [WorkoutExerciseDraft(exerciseID: lift.id, sets: [.init(weight: 10, reps: 5)])]
        )
        _ = try store.createWorkout(
            date: shared,
            exercises: [
                WorkoutExerciseDraft(
                    exerciseID: lift.id,
                    sets: [.init(weight: 30, reps: 5), .init(weight: 31, reps: 5)]
                )
            ]
        )
        _ = try store.createWorkout(
            date: shared,
            exercises: [WorkoutExerciseDraft(exerciseID: lift.id, sets: [.init(weight: 77, reps: 5)])]
        )

        func reference(before: Date?) -> Double? {
            store.workouts
                .filter { before == nil || $0.date < before! }
                .sorted { $0.date > $1.date }
                .lazy
                .flatMap { w in
                    w.exercises.filter { $0.exerciseID == lift.id }.flatMap { $0.sets.reversed() }
                }
                .first?
                .weight
        }
        for before in [nil, shared, older, shared.addingTimeInterval(1), older.addingTimeInterval(-1)] {
            XCTAssertEqual(store.lastWeight(exerciseID: lift.id, before: before), reference(before: before))
        }
        XCTAssertNil(store.lastWeight(exerciseID: UUID()))
    }

    func testAllExerciseHistoryOrderMatchesOriginalComparatorWithCaseAndCyrillicNames() throws {
        let (store, _) = try makeLargeHistoryStore(
            name: "history-order",
            workoutCount: 30,
            names: ["apple press", "Zebra row", "Берпи", "жим лёжа", "Апельсин", "banana curl"]
        )
        let history = store.allExerciseHistory()
        XCTAssertFalse(history.isEmpty)
        // No adjacent pair may be out of order under the original comparator.
        func original(_ a: ExerciseHistoryEntry, _ b: ExerciseHistoryEntry) -> Bool {
            if a.sessionDate != b.sessionDate { return a.sessionDate > b.sessionDate }
            if a.exerciseName.localizedCaseInsensitiveCompare(b.exerciseName) != .orderedSame {
                return a.exerciseName.localizedCaseInsensitiveCompare(b.exerciseName) == .orderedAscending
            }
            return a.setOrderIndex < b.setOrderIndex
        }
        for (a, b) in zip(history, history.dropFirst()) {
            XCTAssertFalse(original(b, a), "\(b.exerciseName) should not precede \(a.exerciseName)")
        }
        // Same projection as a sort of the entries with the original comparator (ties are identical on these fields).
        let reference = history.shuffled().sorted(by: original(_:_:))
        XCTAssertEqual(history.map(\.exerciseName), reference.map(\.exerciseName))
        XCTAssertEqual(history.map(\.sessionDate), reference.map(\.sessionDate))
        XCTAssertEqual(history.map(\.setOrderIndex), reference.map(\.setOrderIndex))
    }

    private func temporaryDirectory(named name: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("GymAppTests-\(name)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }

    private func utcCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US_POSIX")
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private func utcDate(
        year: Int,
        month: Int,
        day: Int,
        calendar: Calendar
    ) throws -> Date {
        try XCTUnwrap(calendar.date(from: DateComponents(year: year, month: month, day: day)))
    }

    private func progressionGoldenRows() throws -> [ProgressionGoldenRow] {
        let bundle = Bundle(for: Self.self)
        let url = bundle.url(
            forResource: "progression-v1",
            withExtension: "tsv",
            subdirectory: "Fixtures"
        ) ?? bundle.url(forResource: "progression-v1", withExtension: "tsv")
        let fixtureURL = try XCTUnwrap(url, "Missing progression-v1.tsv")
        return try String(contentsOf: fixtureURL, encoding: .utf8)
            .split(whereSeparator: \.isNewline)
            .filter { !$0.isEmpty && !$0.hasPrefix("#") && !$0.hasPrefix("case_id") }
            .map { rawLine in
                let columns = rawLine.split(separator: "\t", omittingEmptySubsequences: false)
                guard columns.count == 6 else {
                    throw NSError(
                        domain: "ProgressionFixture",
                        code: 1,
                        userInfo: [NSLocalizedDescriptionKey: "Invalid fixture row: \(rawLine)"]
                    )
                }
                let sessions = try columns[1].split(separator: ";").map { encoded in
                    let values = encoded.split(separator: ",")
                    guard values.count == 3,
                          let exerciseCount = Int(values[0]),
                          let setCount = Int(values[1]),
                          let volume = Double(values[2]) else {
                        throw NSError(
                            domain: "ProgressionFixture",
                            code: 2,
                            userInfo: [NSLocalizedDescriptionKey: "Invalid session tuple: \(encoded)"]
                        )
                    }
                    return ProgressionSessionInput(
                        exerciseCount: exerciseCount,
                        setCount: setCount,
                        volume: volume
                    )
                }
                guard let totalXP = Int(columns[2]),
                      let level = Int(columns[3]),
                      let levelStartXP = Int(columns[4]),
                      let nextLevelXP = Int(columns[5]) else {
                    throw NSError(
                        domain: "ProgressionFixture",
                        code: 3,
                        userInfo: [NSLocalizedDescriptionKey: "Invalid expected values: \(rawLine)"]
                    )
                }
                return ProgressionGoldenRow(
                    id: String(columns[0]),
                    sessions: sessions,
                    totalXP: totalXP,
                    level: level,
                    levelStartXP: levelStartXP,
                    nextLevelXP: nextLevelXP
                )
            }
    }

    private func garminPlan(setCount: Int, exerciseName: String = "Squat") -> GarminWorkoutPlan {
        GarminWorkoutPlan(
            source: "gymapp-ios",
            version: 1,
            title: "Workout",
            createdAt: "2026-07-13T20:00:00.000Z",
            startedAt: "2026-07-13T20:00:00.000Z",
            note: "",
            exercises: [
                GarminPlanExercise(
                    name: exerciseName,
                    sets: (0 ..< setCount).map {
                        GarminPlanSet(weight: 100, reps: 8, orderIndex: $0)
                    }
                )
            ]
        )
    }

    private func cloudSession(userID: String) -> CloudAccountSession {
        CloudAccountSession(
            userID: userID,
            email: "\(userID)@example.com",
            displayName: userID,
            accessToken: "access-\(userID)",
            refreshToken: "refresh-\(userID)",
            expiresAt: Date().addingTimeInterval(3_600)
        )
    }

    private func remoteBackupData(exerciseName: String, owner: BackupOwner?) throws -> Data {
        let store = try WorkoutStore(
            accountStorageKey: "remote-source-\(UUID().uuidString)",
            directoryURL: try temporaryDirectory(named: "remote-source")
        )
        let exercise = try store.addExercise(name: exerciseName)
        _ = try store.createWorkout(
            date: Date(timeIntervalSince1970: 1_750_000_000),
            exercises: [
                WorkoutExerciseDraft(
                    exerciseID: exercise.id,
                    sets: [.init(weight: 100, reps: 8)]
                )
            ]
        )
        var object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: store.exportBackupData(owner: owner)) as? [String: Any]
        )
        if owner == nil { object.removeValue(forKey: "owner") }
        return try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
    }

    private func pwaFlatCloudData(exerciseName: String) throws -> Data {
        let object: [String: Any] = [
            "language": "uk",
            "exercises": [["id": 1, "name": exerciseName]],
            "sessions": [[
                "id": 10,
                "startedAt": 1_750_000_000_000 as Int64,
                "note": "Browser session",
                "exerciseNames": [exerciseName],
                "sets": [[
                    "id": 11,
                    "exerciseName": exerciseName,
                    "weight": 80.0,
                    "reps": 8,
                    "orderIndex": 0
                ]]
            ]],
            "mappings": [exerciseName.lowercased(): ["chest"]],
            "profile": [
                "split": "Upper / Lower",
                "days": 4,
                "goal": "Strength",
                "calories": "Maintenance"
            ]
        ]
        return try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
    }

    private func pwaSchemaCloudData(exerciseName: String, userID: String) throws -> Data {
        let object: [String: Any] = [
            "schemaVersion": GymBackup.currentSchemaVersion,
            "exportedAt": 1_750_000_000_000 as Int64,
            "source": "gym-pwa",
            "owner": [
                "accountId": "remote-\(userID)",
                "userId": userID,
                "email": "\(userID)@example.com",
                "remote": "supabase"
            ],
            "exercises": [["id": 1, "name": exerciseName]],
            "sessions": [[
                "id": 10,
                "date": 1_750_000_000_000 as Int64,
                "startedAt": 1_750_000_000_000 as Int64,
                "note": "Browser export",
                "exercises": [[
                    "name": exerciseName,
                    "sets": [["id": 11, "weight": 100.0, "reps": 5]]
                ]],
                "sets": [[
                    "id": 11,
                    "exerciseName": exerciseName,
                    "weight": 100.0,
                    "reps": 5,
                    "orderIndex": 0
                ]]
            ]],
            "exerciseCatalog": [exerciseName],
            "mappings": [exerciseName.lowercased(): ["chest"]],
            "profile": [
                "split": "Upper / Lower",
                "days": 4,
                "goal": "Strength",
                "calories": "Maintenance"
            ]
        ]
        return try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
    }

    func testGarminPhoneParserAcceptsBoundWorkoutMetrics() throws {
        let binding = GarminPhoneBinding(
            account: String(repeating: "a", count: 64),
            device: "11111111-2222-3333-4444-555555555555",
            pairingGeneration: String(repeating: "b", count: 64)
        )
        let message: [String: Any] = [
            "type": "create_workout",
            "bindingVersion": 2,
            "accountBinding": binding.account,
            "deviceBinding": binding.device,
            "pairingGeneration": binding.pairingGeneration,
            "requestId": "request-1234567890",
            "startedAtSeconds": 1_750_000_000,
            "sets": [
                ["exerciseName": "Bench Press", "weight": 100.5, "reps": 5],
                ["exerciseName": "Bench Press", "weight": 92.5, "reps": 8]
            ],
            "plannedSetCount": 3,
            "plannedTargetSetCount": 3,
            "completedPlannedSetCount": 1,
            "durationSeconds": 1_800,
            "gymCalories": 225.5,
            "garminCalories": 240,
            "avgHeartRate": 132,
            "maxHeartRate": 168,
            "heartRateZone": 3,
            "setMetrics": [
                [42, 90, 118, 154, 136, 18, 92],
                [NSNull(), NSNull(), NSNull(), NSNull(), NSNull(), NSNull(), NSNull()]
            ],
            "setIntervals": [
                [0, 42, 4.5, 5, 0, 0, 12, 20, 10, 0],
                [132, 160, 3.0, NSNull(), 0, 0, 8, 15, 5, 0]
            ]
        ]

        let command = try XCTUnwrap(
            GarminPhoneWorkoutParser.parse(
                message,
                expectedBinding: binding,
                now: Date(timeIntervalSince1970: 1_750_001_000)
            )
        )

        XCTAssertEqual(command.requestID, "request-1234567890")
        XCTAssertEqual(command.sets, [
            NamedWorkoutSetDraft(exerciseName: "Bench Press", weight: 100.5, reps: 5),
            NamedWorkoutSetDraft(exerciseName: "Bench Press", weight: 92.5, reps: 8)
        ])
        XCTAssertEqual(command.plannedSetCount, 3)
        XCTAssertEqual(command.plannedTargetSetCount, 3)
        XCTAssertEqual(command.completedPlannedSetCount, 1)
        XCTAssertEqual(
            command.setStatistics,
            [
                GarminPhoneSetStatistics(
                    activeSeconds: 42,
                    restBeforeSeconds: 90,
                    startHeartRate: 118,
                    peakHeartRate: 154,
                    endHeartRate: 136,
                    recoveryHeartRateDrop: 18,
                    detectionConfidence: 92
                ),
                nil
            ]
        )
        XCTAssertEqual(
            command.setIntervals,
            [
                GarminPhoneSetInterval(
                    startSeconds: 0,
                    endSeconds: 42,
                    gymCalories: 4.5,
                    garminCalories: 5,
                    heartRateZoneSeconds: [0, 0, 12, 20, 10, 0]
                ),
                GarminPhoneSetInterval(
                    startSeconds: 132,
                    endSeconds: 160,
                    gymCalories: 3,
                    garminCalories: nil,
                    heartRateZoneSeconds: [0, 0, 8, 15, 5, 0]
                )
            ]
        )
        XCTAssertTrue(
            GarminPhoneSyncService.formattedWorkoutNote(command, language: "en")
                .contains("Completed 1/3 sets")
        )

        var legacyMessage = message
        legacyMessage.removeValue(forKey: "plannedSetCount")
        legacyMessage.removeValue(forKey: "plannedTargetSetCount")
        legacyMessage.removeValue(forKey: "completedPlannedSetCount")
        legacyMessage.removeValue(forKey: "setIntervals")
        let legacyCommand = try XCTUnwrap(
            GarminPhoneWorkoutParser.parse(
                legacyMessage,
                expectedBinding: binding,
                now: Date(timeIntervalSince1970: 1_750_001_000)
            )
        )
        XCTAssertEqual(command.digest, legacyCommand.digest)
        XCTAssertNil(legacyCommand.plannedSetCount)
        XCTAssertNil(legacyCommand.plannedTargetSetCount)
        XCTAssertNil(legacyCommand.completedPlannedSetCount)
        XCTAssertEqual(legacyCommand.setIntervals, [nil, nil])

        var resumedSegmentMessage = legacyMessage
        for key in [
            "durationSeconds",
            "gymCalories",
            "garminCalories",
            "avgHeartRate",
            "maxHeartRate",
            "heartRateZone"
        ] {
            resumedSegmentMessage.removeValue(forKey: key)
        }
        let resumedSegment = try XCTUnwrap(
            GarminPhoneWorkoutParser.parse(
                resumedSegmentMessage,
                expectedBinding: binding,
                now: Date(timeIntervalSince1970: 1_750_001_000)
            )
        )
        XCTAssertNil(resumedSegment.durationSeconds)
        XCTAssertNil(resumedSegment.gymCalories)
        XCTAssertNil(resumedSegment.garminCalories)
        XCTAssertNil(resumedSegment.averageHeartRate)
        XCTAssertNil(resumedSegment.maximumHeartRate)
        XCTAssertNil(resumedSegment.endingHeartRateZone)
    }

    func testGarminPhoneParserAcceptsOnlyExplicitMetricsOnlyFreeWorkout() throws {
        let binding = GarminPhoneBinding(
            account: String(repeating: "a", count: 64),
            device: "11111111-2222-3333-4444-555555555555",
            pairingGeneration: String(repeating: "b", count: 64)
        )
        let now = Date(timeIntervalSince1970: 1_750_001_000)
        let free: [String: Any] = [
            "type": "create_workout",
            "bindingVersion": 2,
            "accountBinding": binding.account,
            "deviceBinding": binding.device,
            "pairingGeneration": binding.pairingGeneration,
            "requestId": "free-workout-1234567890",
            "workoutMode": "free",
            "startedAtSeconds": 1_750_000_000,
            "durationSeconds": 1_234,
            "gymCalories": 0.0,
            "sets": []
        ]

        let command = try XCTUnwrap(
            GarminPhoneWorkoutParser.parse(free, expectedBinding: binding, now: now)
        )
        XCTAssertEqual(command.mode, .free)
        XCTAssertTrue(command.sets.isEmpty)
        XCTAssertTrue(command.setStatistics.isEmpty)
        XCTAssertTrue(command.setIntervals.isEmpty)
        XCTAssertEqual(command.durationSeconds, 1_234)
        XCTAssertEqual(command.gymCalories, 0)
        XCTAssertTrue(
            GarminPhoneSyncService.formattedWorkoutNote(command, language: "en")
                .contains("Free workout")
        )

        let plannedBase: [String: Any] = [
            "type": "create_workout",
            "bindingVersion": 2,
            "accountBinding": binding.account,
            "deviceBinding": binding.device,
            "pairingGeneration": binding.pairingGeneration,
            "requestId": "planned-workout-1234567890",
            "startedAtSeconds": 1_750_000_000,
            "sets": [["exerciseName": "Squat", "weight": 120.0, "reps": 5]]
        ]
        let legacyPlanned = try XCTUnwrap(
            GarminPhoneWorkoutParser.parse(plannedBase, expectedBinding: binding, now: now)
        )
        let explicitPlanned = try XCTUnwrap(
            GarminPhoneWorkoutParser.parse(
                plannedBase.merging(["workoutMode": "planned"]) { _, value in value },
                expectedBinding: binding,
                now: now
            )
        )
        XCTAssertEqual(legacyPlanned.mode, .planned)
        XCTAssertEqual(legacyPlanned.digest, explicitPlanned.digest)
        XCTAssertNotEqual(legacyPlanned.digest, command.digest)

        var malformedMessages: [[String: Any]] = []
        for key in ["workoutMode", "startedAtSeconds", "durationSeconds", "gymCalories"] {
            var value = free
            value.removeValue(forKey: key)
            malformedMessages.append(value)
        }
        let malformedFields: [(String, Any)] = [
            ("workoutMode", "unknown"),
            ("durationSeconds", 0),
            ("sets", [["exerciseName": "Squat", "weight": 120.0, "reps": 5]]),
            ("setMetrics", []),
            ("setIntervals", []),
            ("plannedSetCount", 1),
            ("lastHeartRate", Double.nan)
        ]
        for (key, value) in malformedFields {
            var malformed = free
            malformed[key] = value
            malformedMessages.append(malformed)
        }
        for malformed in malformedMessages {
            XCTAssertNil(
                GarminPhoneWorkoutParser.parse(malformed, expectedBinding: binding, now: now),
                "Unexpected free-workout acceptance: \(malformed)"
            )
        }
    }

    func testGarminPhoneParserRejectsWrongBindingAndMalformedMetrics() {
        let binding = GarminPhoneBinding(
            account: String(repeating: "a", count: 64),
            device: "11111111-2222-3333-4444-555555555555",
            pairingGeneration: String(repeating: "b", count: 64)
        )
        var message: [String: Any] = [
            "type": "create_workout",
            "bindingVersion": 2,
            "accountBinding": binding.account,
            "deviceBinding": binding.device,
            "pairingGeneration": binding.pairingGeneration,
            "requestId": "request-1234567890",
            "sets": [
                ["exerciseName": "Squat", "weight": 120.0, "reps": 5]
            ],
            "setMetrics": [[35, 75, 110, 160, 140, 20, 95]]
        ]

        message["accountBinding"] = String(repeating: "c", count: 64)
        XCTAssertNil(
            GarminPhoneWorkoutParser.parse(message, expectedBinding: binding)
        )

        message["accountBinding"] = binding.account
        message["pairingGeneration"] = String(repeating: "d", count: 64)
        XCTAssertNil(
            GarminPhoneWorkoutParser.parse(message, expectedBinding: binding)
        )

        message["pairingGeneration"] = binding.pairingGeneration
        message["setMetrics"] = [[35, 75, 170, 160, 140, 20, 95]]
        XCTAssertNil(
            GarminPhoneWorkoutParser.parse(message, expectedBinding: binding)
        )

        message["setMetrics"] = [[35, 75, 110, 160, 140, 20, Double.nan]]
        XCTAssertNil(
            GarminPhoneWorkoutParser.parse(message, expectedBinding: binding)
        )

        message["setMetrics"] = [[35, 75, 110, 160, 140, 20, 95]]
        message["plannedSetCount"] = 0
        XCTAssertNil(
            GarminPhoneWorkoutParser.parse(message, expectedBinding: binding)
        )

        message["plannedSetCount"] = 2
        message["setIntervals"] = [[0, 7_201, 1.0, 1, 0, 0, 0, 0, 0, 0]]
        XCTAssertNil(
            GarminPhoneWorkoutParser.parse(message, expectedBinding: binding)
        )

        message["setIntervals"] = [[0, 10, 1.0, 1, 0, 0, 0, 0, 11, 0]]
        XCTAssertNil(
            GarminPhoneWorkoutParser.parse(message, expectedBinding: binding)
        )

        message.removeValue(forKey: "setIntervals")
        message.removeValue(forKey: "plannedSetCount")
        message["completedPlannedSetCount"] = 0
        XCTAssertNil(GarminPhoneWorkoutParser.parse(message, expectedBinding: binding))

        message["plannedSetCount"] = 1
        message["plannedTargetSetCount"] = 1
        message["completedPlannedSetCount"] = 2
        XCTAssertNil(GarminPhoneWorkoutParser.parse(message, expectedBinding: binding))

        message["plannedSetCount"] = 3
        message["plannedTargetSetCount"] = 3
        XCTAssertNil(GarminPhoneWorkoutParser.parse(message, expectedBinding: binding))

        message["completedPlannedSetCount"] = NSNull()
        XCTAssertNil(GarminPhoneWorkoutParser.parse(message, expectedBinding: binding))
    }

    func testGarminPendingReceiptRecoveryMatchesGroupedMixedExerciseWorkoutAcrossNoteVersions() throws {
        let binding = GarminPhoneBinding(
            account: String(repeating: "a", count: 64),
            device: "11111111-2222-3333-4444-555555555555",
            pairingGeneration: String(repeating: "b", count: 64)
        )
        let legacyMessage: [String: Any] = [
            "type": "create_workout",
            "bindingVersion": 2,
            "accountBinding": binding.account,
            "deviceBinding": binding.device,
            "pairingGeneration": binding.pairingGeneration,
            "requestId": "request-mixed-recovery-1234",
            "startedAtSeconds": 1_750_000_000,
            "sets": [
                ["exerciseName": "Bench Press", "weight": 100.0, "reps": 5],
                ["exerciseName": "Squat", "weight": 120.0, "reps": 5],
                ["exerciseName": "Bench Press", "weight": 92.5, "reps": 8],
                ["exerciseName": "Squat", "weight": 110.0, "reps": 7]
            ],
            "durationSeconds": 40,
            "gymCalories": 10.0,
            "garminCalories": 10
        ]
        let legacyCommand = try XCTUnwrap(
            GarminPhoneWorkoutParser.parse(
                legacyMessage,
                expectedBinding: binding,
                now: Date(timeIntervalSince1970: 1_750_001_000)
            )
        )
        var enrichedMessage = legacyMessage
        enrichedMessage["plannedSetCount"] = 5
        enrichedMessage["plannedTargetSetCount"] = 5
        enrichedMessage["completedPlannedSetCount"] = 4
        enrichedMessage["setIntervals"] = [
            [0, 10, 2.5, 2, 0, 0, 5, 5, 0, 0],
            [10, 20, 2.5, 2, 0, 0, 5, 5, 0, 0],
            [20, 30, 2.5, 2, 0, 0, 5, 5, 0, 0],
            [30, 40, 2.5, 2, 0, 0, 5, 5, 0, 0]
        ]
        let enrichedCommand = try XCTUnwrap(
            GarminPhoneWorkoutParser.parse(
                enrichedMessage,
                expectedBinding: binding,
                now: Date(timeIntervalSince1970: 1_750_001_000)
            )
        )
        XCTAssertEqual(legacyCommand.digest, enrichedCommand.digest)

        let store = try WorkoutStore(
            accountStorageKey: "garmin-pending-mixed",
            directoryURL: try temporaryDirectory(named: "garmin-pending-mixed")
        )
        let legacyLocalizedNote = GarminPhoneSyncService.formattedWorkoutNote(
            legacyCommand,
            language: "uk"
        )
        _ = try store.createWorkout(
            date: Date(timeIntervalSince1970: TimeInterval(legacyCommand.startedAtSeconds)),
            note: legacyLocalizedNote,
            namedSets: legacyCommand.sets
        )
        let persistedWorkout = try XCTUnwrap(store.workouts.first)
        let names = Dictionary(uniqueKeysWithValues: store.exercises.map { ($0.id, $0.name) })
        let persistedOrder = persistedWorkout.exercises.flatMap { block in
            block.sets.map { _ in names[block.exerciseID] ?? "" }
        }
        XCTAssertEqual(persistedOrder, ["Bench Press", "Bench Press", "Squat", "Squat"])
        XCTAssertNotEqual(
            legacyLocalizedNote,
            GarminPhoneSyncService.formattedWorkoutNote(enrichedCommand, language: "en")
        )

        XCTAssertTrue(
            GarminPhoneSyncService.matchesPersistedWorkout(enrichedCommand, in: store)
        )

        var conflictingMessage = enrichedMessage
        var conflictingSets = try XCTUnwrap(conflictingMessage["sets"] as? [[String: Any]])
        conflictingSets[2]["weight"] = 91.0
        conflictingMessage["sets"] = conflictingSets
        let conflictingCommand = try XCTUnwrap(
            GarminPhoneWorkoutParser.parse(
                conflictingMessage,
                expectedBinding: binding,
                now: Date(timeIntervalSince1970: 1_750_001_000)
            )
        )
        XCTAssertFalse(
            GarminPhoneSyncService.matchesPersistedWorkout(conflictingCommand, in: store)
        )
    }

    func testGarminPhoneExactTargetKeepsLegacyPlannedCountCompatibleWithExtraSets() throws {
        let binding = GarminPhoneBinding(
            account: String(repeating: "a", count: 64),
            device: "11111111-2222-3333-4444-555555555555",
            pairingGeneration: String(repeating: "b", count: 64)
        )
        var message: [String: Any] = [
            "type": "create_workout",
            "bindingVersion": 2,
            "accountBinding": binding.account,
            "deviceBinding": binding.device,
            "pairingGeneration": binding.pairingGeneration,
            "requestId": "request-legacy-plan-1",
            "sets": (0 ..< 4).map { index in
                ["exerciseName": "Squat", "weight": 120.0 - Double(index), "reps": 5]
            },
            "plannedSetCount": 4,
            "plannedTargetSetCount": 3,
            "completedPlannedSetCount": 2
        ]
        let command = try XCTUnwrap(
            GarminPhoneWorkoutParser.parse(message, expectedBinding: binding)
        )
        XCTAssertEqual(command.plannedSetCount, 4)
        XCTAssertEqual(command.plannedTargetSetCount, 3)
        XCTAssertEqual(command.completedPlannedSetCount, 2)
        XCTAssertTrue(
            GarminPhoneSyncService.formattedWorkoutNote(command, language: "en")
                .contains("Completed 2/3 sets")
        )

        message.removeValue(forKey: "plannedTargetSetCount")
        message.removeValue(forKey: "completedPlannedSetCount")
        let legacyCommand = try XCTUnwrap(
            GarminPhoneWorkoutParser.parse(message, expectedBinding: binding)
        )
        XCTAssertEqual(legacyCommand.plannedSetCount, 4)
        XCTAssertEqual(command.digest, legacyCommand.digest)
    }

    func testGarminPhoneParserEnforcesStructuredIntervalConsistency() throws {
        let binding = GarminPhoneBinding(
            account: String(repeating: "a", count: 64),
            device: "11111111-2222-3333-4444-555555555555",
            pairingGeneration: String(repeating: "b", count: 64)
        )
        var message: [String: Any] = [
            "type": "create_workout",
            "bindingVersion": 2,
            "accountBinding": binding.account,
            "deviceBinding": binding.device,
            "pairingGeneration": binding.pairingGeneration,
            "requestId": "request-interval-1234",
            "sets": [
                ["exerciseName": "Squat", "weight": 120.0, "reps": 5],
                ["exerciseName": "Squat", "weight": 110.0, "reps": 7]
            ],
            "plannedSetCount": 2,
            "plannedTargetSetCount": 1,
            "completedPlannedSetCount": 1,
            "durationSeconds": 50,
            "gymCalories": 9.91,
            "garminCalories": 10,
            "setIntervals": [
                [0, 42, 5.0, 5, 0, 0, 12, 20, 10, 0],
                [42, 50, 5.0, 5, 0, 0, 0, 8, 0, 0]
            ]
        ]

        XCTAssertNotNil(GarminPhoneWorkoutParser.parse(message, expectedBinding: binding))
        var zeroCompletedMessage = message
        zeroCompletedMessage["plannedSetCount"] = 3
        zeroCompletedMessage["plannedTargetSetCount"] = 3
        zeroCompletedMessage["completedPlannedSetCount"] = 0
        let zeroCompletedCommand = try XCTUnwrap(
            GarminPhoneWorkoutParser.parse(zeroCompletedMessage, expectedBinding: binding)
        )
        XCTAssertTrue(
            GarminPhoneSyncService.formattedWorkoutNote(
                zeroCompletedCommand,
                language: "en"
            ).contains("Completed 0/3 sets")
        )

        message["setIntervals"] = [
            [0, 42, 5.0, 5, 0, 0, 12, 20, 10, 0],
            [41, 50, 5.0, 5, 0, 0, 0, 8, 0, 0]
        ]
        XCTAssertNil(GarminPhoneWorkoutParser.parse(message, expectedBinding: binding))

        message["setIntervals"] = [
            [0, 42, 5.0, 5, 0, 0, 12, 20, 10, 0],
            [42, 51, 5.0, 5, 0, 0, 0, 8, 0, 0]
        ]
        XCTAssertNil(GarminPhoneWorkoutParser.parse(message, expectedBinding: binding))

        message["setIntervals"] = [
            [0, 42, 5.0, 5, 0, 0, 12, 20, 10, 0],
            [42, 50, 5.0, 5, 0, 0, 0, 8, 0, 0]
        ]
        message.removeValue(forKey: "durationSeconds")
        XCTAssertNil(GarminPhoneWorkoutParser.parse(message, expectedBinding: binding))
        message["durationSeconds"] = 50

        message["setIntervals"] = [
            [0, 42, 5.0, 5, 0, 0, 12, 20, 10, 0],
            [42, 50, 5.0, NSNull(), 0, 0, 0, 8, 0, 0]
        ]
        message["gymCalories"] = 9.89
        XCTAssertNil(GarminPhoneWorkoutParser.parse(message, expectedBinding: binding))

        message.removeValue(forKey: "gymCalories")
        XCTAssertNil(GarminPhoneWorkoutParser.parse(message, expectedBinding: binding))

        message["gymCalories"] = 10.0
        message.removeValue(forKey: "garminCalories")
        XCTAssertNil(GarminPhoneWorkoutParser.parse(message, expectedBinding: binding))

        message["setIntervals"] = [
            [0, 42, 5.0, NSNull(), 0, 0, 12, 20, 10, 0],
            [42, 50, 5.0, NSNull(), 0, 0, 0, 8, 0, 0]
        ]
        XCTAssertNotNil(GarminPhoneWorkoutParser.parse(message, expectedBinding: binding))

        message["setIntervals"] = [
            [0, 42, 5.0, 5, 0, 0, 12, 20, 10, 0],
            [42, 50, 5.0, 5, 0, 0, 0, 8, 0, 0]
        ]
        message["garminCalories"] = 9
        XCTAssertNil(GarminPhoneWorkoutParser.parse(message, expectedBinding: binding))
    }

    func testGarminPhoneMaximumMetricNoteStaysImportableAndMarksOmittedRows() throws {
        let binding = GarminPhoneBinding(
            account: String(repeating: "a", count: 64),
            device: "11111111-2222-3333-4444-555555555555",
            pairingGeneration: String(repeating: "b", count: 64)
        )
        let message: [String: Any] = [
            "type": "create_workout",
            "bindingVersion": 2,
            "accountBinding": binding.account,
            "deviceBinding": binding.device,
            "pairingGeneration": binding.pairingGeneration,
            "requestId": "request-max-note-1234",
            "sets": Array(
                repeating: ["exerciseName": "Bench Press", "weight": 100.5, "reps": 5],
                count: 60
            ),
            "plannedSetCount": 60,
            "durationSeconds": 432_000,
            "gymCalories": 100_000.0,
            "garminCalories": 100_000,
            "setMetrics": Array(
                repeating: [7200, 86400, 240, 240, 240, 240, 100],
                count: 60
            ),
            "setIntervals": (0 ..< 60).map { index in
                [
                    index * 7_200,
                    (index + 1) * 7_200,
                    1_666.66,
                    1_666,
                    1_200,
                    1_200,
                    1_200,
                    1_200,
                    1_200,
                    1_200
                ] as [Any]
            }
        ]
        let command = try XCTUnwrap(
            GarminPhoneWorkoutParser.parse(message, expectedBinding: binding)
        )

        let note = GarminPhoneSyncService.formattedWorkoutNote(command, language: "en")

        XCTAssertLessThanOrEqual(note.count, 4_000)
        XCTAssertLessThanOrEqual(note.utf8.count, 16_000)
        XCTAssertNotNil(note.range(of: #"S\+[1-9][0-9]*"#, options: .regularExpression))
        XCTAssertNotNil(GarminWorkoutNoteParser.parse(note)?.omittedMetricRows)
    }

    func testGarminWorkoutNoteParserReadsPartialIntervalsAndRejectsInvalidSlices() throws {
        let summary = try XCTUnwrap(
            GarminWorkoutNoteParser.parse(
                "Garmin · Частично 2/3 подходов · " +
                    "S1 42s I0-42s K4.5/5 Z0/0/12/20/10/0s · " +
                    "S2 I132-160s K3/- Z0/0/8/15/5/0s"
            )
        )

        XCTAssertEqual(summary.completedSetCount, 2)
        XCTAssertEqual(summary.plannedSetCount, 3)
        XCTAssertNil(summary.omittedMetricRows)
        XCTAssertEqual(
            summary.intervals,
            [
                GarminWorkoutNoteInterval(
                    setIndex: 1,
                    startSeconds: 0,
                    endSeconds: 42,
                    gymCalories: 4.5,
                    garminCalories: 5,
                    heartRateZoneSeconds: [0, 0, 12, 20, 10, 0]
                ),
                GarminWorkoutNoteInterval(
                    setIndex: 2,
                    startSeconds: 132,
                    endSeconds: 160,
                    gymCalories: 3,
                    garminCalories: nil,
                    heartRateZoneSeconds: [0, 0, 8, 15, 5, 0]
                )
            ]
        )
        XCTAssertNil(
            GarminWorkoutNoteParser.parse(
                "Garmin · S1 I0-10s K1/1 Z0/0/0/0/11/0s"
            )
        )
        XCTAssertNil(
            GarminWorkoutNoteParser.parse(
                "Garmin · S1 I0-7201s K1/1 Z0/0/0/0/0/0s"
            )
        )
        XCTAssertNil(
            GarminWorkoutNoteParser.parse(
                "Garmin · " + String(repeating: "x", count: 4_000)
            )
        )
        XCTAssertEqual(
            GarminWorkoutNoteParser.parse(
                "Garmin · S1 I0-10s K1/1 Z0/0/0/0/10/0s · S+2"
            )?.omittedMetricRows,
            2
        )
        XCTAssertNil(GarminWorkoutNoteParser.parse("Garmin · S+0"))
        XCTAssertNil(GarminWorkoutNoteParser.parse("Garmin · S+61"))
        XCTAssertNil(GarminWorkoutNoteParser.parse("Garmin · S+1 · S+2"))
        XCTAssertNil(
            GarminWorkoutNoteParser.parse(
                "Garmin · Duration 0:20 · " +
                    "S1 I0-10s K1/1 Z0/0/0/0/10/0s · " +
                    "S2 I9-15s K1/1 Z0/0/0/0/6/0s"
            )
        )
        XCTAssertNil(
            GarminWorkoutNoteParser.parse(
                "Garmin · Duration 0:20 · " +
                    "S1 I10-15s K1/1 Z0/0/0/0/5/0s · " +
                    "S2 I0-5s K1/1 Z0/0/0/0/5/0s"
            )
        )
        XCTAssertNil(
            GarminWorkoutNoteParser.parse(
                "Garmin · Duration 0:20 · S1 I0-21s K1/1 Z0/0/0/0/21/0s"
            )
        )
        XCTAssertNil(
            GarminWorkoutNoteParser.parse(
                "Garmin · Duration 0:20 · " +
                    "S2 I0-5s K1/1 Z0/0/0/0/5/0s · " +
                    "S1 I5-10s K1/1 Z0/0/0/0/5/0s"
            )
        )
        XCTAssertEqual(
            GarminWorkoutNoteParser.parse("Garmin · Completed 0/3 sets")?.completedSetCount,
            0
        )
    }

    func testGarminWorkoutNoteParserBuildsBoundedChartMetrics() throws {
        let summary = try XCTUnwrap(
            GarminWorkoutNoteParser.parse(
                "Garmin · Duration 12:34 · Gym kcal 40 · Garmin kcal 38 · " +
                    "Avg HR 130 · Max HR 165 · Ending HR zone Z3 · " +
                    "S1 42s R90s HR118/154/136 ↓18 C92% " +
                    "I0-42s K4.5/5 Z0/0/12/20/10/0s"
            )
        )

        XCTAssertEqual(summary.durationSeconds, 754)
        XCTAssertEqual(summary.gymCalories, 40)
        XCTAssertEqual(summary.garminCalories, 38)
        XCTAssertEqual(summary.averageHeartRate, 130)
        XCTAssertEqual(summary.maximumHeartRate, 165)
        XCTAssertEqual(summary.endingHeartRateZone, 3)
        XCTAssertTrue(summary.hasWorkoutMetrics)
        XCTAssertEqual(summary.visualSetIndexes, [1])
        XCTAssertEqual(
            summary.metrics(for: 1),
            GarminWorkoutNoteSetMetrics(
                setIndex: 1,
                activeSeconds: 42,
                restBeforeSeconds: 90,
                startHeartRate: 118,
                peakHeartRate: 154,
                endHeartRate: 136,
                recoveryHeartRateDrop: 18,
                detectionConfidence: 92
            )
        )
        XCTAssertEqual(summary.interval(for: 1)?.heartRateZoneSeconds, [0, 0, 12, 20, 10, 0])

        XCTAssertNil(GarminWorkoutNoteParser.parse("Garmin · Avg HR 180 · Max HR 150"))
        XCTAssertNil(GarminWorkoutNoteParser.parse("Garmin · Ending HR zone Z6"))
        XCTAssertNil(GarminWorkoutNoteParser.parse("Garmin · S1 HR118/999/136"))
        XCTAssertNil(GarminWorkoutNoteParser.parse("Garmin · S1 C101%"))
        XCTAssertNil(GarminWorkoutNoteParser.parse("Garmin · S2 10s · S1 10s"))
    }

    func testGarminWorkoutChartModelClampsHeartRateAndNormalizesZones() {
        XCTAssertEqual(GarminWorkoutChartModel.heartRatePosition(0), 0, accuracy: 0.0001)
        XCTAssertEqual(GarminWorkoutChartModel.heartRatePosition(140), 0.5, accuracy: 0.0001)
        XCTAssertEqual(GarminWorkoutChartModel.heartRatePosition(999), 1, accuracy: 0.0001)

        let fractions = GarminWorkoutChartModel.zoneFractions([0, 0, 10, 20, 10, 0])
        XCTAssertEqual(fractions.count, 6)
        XCTAssertEqual(fractions.reduce(0, +), 1, accuracy: 0.0001)
        XCTAssertEqual(fractions[2], 0.25, accuracy: 0.0001)
        XCTAssertEqual(fractions[3], 0.5, accuracy: 0.0001)
        XCTAssertTrue(GarminWorkoutChartModel.zoneFractions([1, 2]).isEmpty)
        XCTAssertTrue(GarminWorkoutChartModel.zoneFractions([0, 0, 0, 0, 0, 0]).isEmpty)
        XCTAssertTrue(GarminWorkoutChartModel.zoneFractions([0, 0, -1, 0, 0, 0]).isEmpty)
    }

    func testSharedWorkoutLinkMatchesPWACompactFormatWithoutPrivateMetrics() throws {
        let exerciseID = UUID()
        let workout = WorkoutSession(
            date: Date(timeIntervalSince1970: 1_700_000_000),
            note: "private Garmin HR 150 calories 300 account-id",
            exercises: [
                WorkoutExercise(
                    exerciseID: exerciseID,
                    sets: [
                        WorkoutSet(weight: 50, reps: 8),
                        WorkoutSet(weight: 52.5, reps: 7)
                    ]
                )
            ]
        )
        let exercise = Exercise(
            id: exerciseID,
            name: "Lat pulldown",
            catalogKey: "lat_pulldown"
        )

        let url = try SharedWorkoutLinkEncoder.makeURL(
            workout: workout,
            exercises: [exerciseID: exercise]
        )

        XCTAssertEqual(url.scheme, "https")
        XCTAssertEqual(url.host, "gymapptracker.com")
        let components = try XCTUnwrap(
            URLComponents(url: url, resolvingAgainstBaseURL: false)
        )
        XCTAssertEqual(components.percentEncodedPath, "/workout/")
        XCTAssertTrue(
            url.absoluteString.hasPrefix("https://gymapptracker.com/workout/#workout=")
        )
        XCTAssertNil(url.query)
        let fragment = try XCTUnwrap(url.fragment)
        XCTAssertTrue(fragment.hasPrefix("workout="))
        let encoded = String(fragment.dropFirst("workout=".count))
        XCTAssertLessThanOrEqual(encoded.count, SharedWorkoutLinkEncoder.maximumEncodedLength)
        XCTAssertNotNil(encoded.range(of: "^[A-Za-z0-9_-]+$", options: .regularExpression))

        var base64 = encoded.replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
        let data = try XCTUnwrap(Data(base64Encoded: base64))
        let payload = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )
        XCTAssertEqual((payload["v"] as? NSNumber)?.intValue, 1)
        let compactExercises = try XCTUnwrap(payload["e"] as? [Any])
        let compactExercise = try XCTUnwrap(compactExercises.first as? [Any])
        XCTAssertEqual(compactExercise[0] as? String, "lat_pulldown")
        XCTAssertEqual(compactExercise[1] as? String, "Lat pulldown")
        let compactSets = try XCTUnwrap(compactExercise[2] as? [Any])
        XCTAssertEqual(compactSets.count, 2)
        let firstSet = try XCTUnwrap(compactSets[0] as? [Any])
        XCTAssertEqual((firstSet[0] as? NSNumber)?.doubleValue, 50)
        XCTAssertEqual((firstSet[1] as? NSNumber)?.intValue, 8)

        let serialized = String(decoding: data, as: UTF8.self)
        for privateValue in ["private", "Garmin", "HR", "calories", "account-id"] {
            XCTAssertFalse(serialized.contains(privateValue))
        }
    }

    func testSharedWorkoutLinkRejectsUnboundedOrMalformedPlans() throws {
        func workout(
            name: String = "Exercise",
            catalogKey: String? = nil,
            sets: [WorkoutSet]
        ) -> (WorkoutSession, [UUID: Exercise]) {
            let exerciseID = UUID()
            return (
                WorkoutSession(
                    date: Date(),
                    exercises: [WorkoutExercise(exerciseID: exerciseID, sets: sets)]
                ),
                [exerciseID: Exercise(id: exerciseID, name: name, catalogKey: catalogKey)]
            )
        }

        let empty = workout(sets: [])
        XCTAssertThrowsError(
            try SharedWorkoutLinkEncoder.makeURL(workout: empty.0, exercises: empty.1)
        )

        let tooManySets = workout(
            sets: (0 ... SharedWorkoutLinkEncoder.maximumSetsPerExercise).map {
                WorkoutSet(weight: Double($0), reps: 8)
            }
        )
        XCTAssertThrowsError(
            try SharedWorkoutLinkEncoder.makeURL(
                workout: tooManySets.0,
                exercises: tooManySets.1
            )
        )

        func manyExercises(
            count: Int,
            setsPerExercise: Int
        ) -> (WorkoutSession, [UUID: Exercise]) {
            var blocks: [WorkoutExercise] = []
            var definitions: [UUID: Exercise] = [:]
            for index in 0 ..< count {
                let exerciseID = UUID()
                definitions[exerciseID] = Exercise(id: exerciseID, name: "Exercise \(index)")
                blocks.append(
                    WorkoutExercise(
                        exerciseID: exerciseID,
                        sets: (0 ..< setsPerExercise).map { setIndex in
                            WorkoutSet(weight: Double(setIndex), reps: 8)
                        }
                    )
                )
            }
            return (WorkoutSession(date: Date(), exercises: blocks), definitions)
        }
        let tooManyExercises = manyExercises(
            count: SharedWorkoutLinkEncoder.maximumExercises + 1,
            setsPerExercise: 1
        )
        XCTAssertThrowsError(
            try SharedWorkoutLinkEncoder.makeURL(
                workout: tooManyExercises.0,
                exercises: tooManyExercises.1
            )
        )
        let tooManyTotalSets = manyExercises(count: 11, setsPerExercise: 11)
        XCTAssertThrowsError(
            try SharedWorkoutLinkEncoder.makeURL(
                workout: tooManyTotalSets.0,
                exercises: tooManyTotalSets.1
            )
        )

        for invalidWeight in [Double.nan, -1, SharedWorkoutLinkEncoder.maximumWeight + 1] {
            let value = workout(sets: [WorkoutSet(weight: invalidWeight, reps: 8)])
            XCTAssertThrowsError(
                try SharedWorkoutLinkEncoder.makeURL(workout: value.0, exercises: value.1)
            )
        }
        for invalidReps in [0, SharedWorkoutLinkEncoder.maximumRepetitions + 1] {
            let value = workout(sets: [WorkoutSet(weight: 10, reps: invalidReps)])
            XCTAssertThrowsError(
                try SharedWorkoutLinkEncoder.makeURL(workout: value.0, exercises: value.1)
            )
        }

        let controlName = workout(name: "Bad\u{0000}name", sets: [WorkoutSet(weight: 10, reps: 8)])
        XCTAssertThrowsError(
            try SharedWorkoutLinkEncoder.makeURL(
                workout: controlName.0,
                exercises: controlName.1
            )
        )
        let oversizedName = workout(
            name: String(repeating: "é", count: SharedWorkoutLinkEncoder.maximumExerciseNameCharacters + 1),
            sets: [WorkoutSet(weight: 10, reps: 8)]
        )
        XCTAssertThrowsError(
            try SharedWorkoutLinkEncoder.makeURL(
                workout: oversizedName.0,
                exercises: oversizedName.1
            )
        )
        var invalidKey = workout(
            name: "Exercise",
            sets: [WorkoutSet(weight: 10, reps: 8)]
        )
        let invalidKeyExerciseID = invalidKey.0.exercises[0].exerciseID
        var invalidKeyExercise = try XCTUnwrap(invalidKey.1[invalidKeyExerciseID])
        invalidKeyExercise.catalogKey = "../private"
        invalidKey.1[invalidKeyExerciseID] = invalidKeyExercise
        XCTAssertThrowsError(
            try SharedWorkoutLinkEncoder.makeURL(
                workout: invalidKey.0,
                exercises: invalidKey.1
            )
        )
    }

    func testExercisePickerAndLibraryShareAllFilterAndSortRules() {
        let bench = Exercise(
            name: "Bench Press",
            catalogKey: "bench_press",
            isFavorite: true
        )
        let squat = Exercise(name: "Squat", catalogKey: "squat")
        let plank = Exercise(name: "Plank", catalogKey: "plank")
        let custom = Exercise(name: "Custom calf machine")
        let exercises = [squat, custom, plank, bench]
        let mappings = [
            ExerciseMuscleMapping(
                exerciseNameKey: MuscleMappingEngine.normalizeExerciseName(custom.name),
                exerciseName: custom.name,
                muscleID: "calves",
                weight: 1
            )
        ]
        let counts = [bench.id: 5, squat.id: 3, plank.id: 1, custom.id: 0]

        func filtered(
            query: String = "",
            body: ExerciseBodyFilter = .all,
            muscle: String? = nil,
            favoritesOnly: Bool = false,
            sort: ExerciseSortMode = .name
        ) -> [Exercise] {
            ExerciseFilterEngine.filtered(
                exercises: exercises,
                query: query,
                bodyFilter: body,
                muscleFilter: muscle,
                favoritesOnly: favoritesOnly,
                sortMode: sort,
                muscleMappings: mappings,
                sessionCounts: counts
            )
        }

        XCTAssertEqual(filtered(query: "жим лежачи").map(\.id), [bench.id])
        XCTAssertEqual(filtered(favoritesOnly: true).map(\.id), [bench.id])
        XCTAssertEqual(Set(filtered(body: .upper).map(\.id)), [bench.id])
        XCTAssertEqual(Set(filtered(body: .lower).map(\.id)), [squat.id, custom.id])
        XCTAssertEqual(Set(filtered(body: .core).map(\.id)), [plank.id])
        XCTAssertEqual(filtered(muscle: "calves").map(\.id), [custom.id])
        XCTAssertEqual(filtered(sort: .mostFrequent).map(\.id), [bench.id, squat.id, plank.id, custom.id])
        XCTAssertEqual(filtered(sort: .leastFrequent).map(\.id), [custom.id, plank.id, squat.id, bench.id])
    }

    func testExerciseSearchUsesBoundedSearchOnlyMultilingualAliases() throws {
        let exercises = [
            Exercise(name: "Lat Pulldown", catalogKey: "lat_pulldown"),
            Exercise(name: "Upright Row", catalogKey: "upright_row"),
            Exercise(name: "Lateral Raise", catalogKey: "lateral_raise"),
            Exercise(name: "Shoulder Press", catalogKey: "shoulder_press"),
            Exercise(name: "Romanian Deadlift", catalogKey: "romanian_deadlift"),
            Exercise(name: "Machine Chest Fly", catalogKey: "chest_fly_machine"),
            Exercise(name: "Rear Delt Fly", catalogKey: "rear_delt_fly"),
            Exercise(name: "Bulgarian Split Squat", catalogKey: "bulgarian_split_squat"),
            Exercise(name: "Calf Raise", catalogKey: "calf_raise"),
            Exercise(name: "Pull Up", catalogKey: "pull_up"),
            Exercise(name: "Custom cable move")
        ]

        func matchingKeys(_ query: String) -> Set<String> {
            Set(
                ExerciseFilterEngine.filtered(
                    exercises: exercises,
                    query: query,
                    bodyFilter: .all,
                    muscleFilter: nil,
                    favoritesOnly: false,
                    sortMode: .name,
                    muscleMappings: [],
                    sessionCounts: [:]
                ).map { exercise in
                    exercise.catalogKey ?? "custom:\(exercise.name)"
                }
            )
        }

        XCTAssertEqual(matchingKeys("OHP"), ["shoulder_press"])
        XCTAssertEqual(matchingKeys("RDL"), ["romanian_deadlift"])
        XCTAssertEqual(matchingKeys("BSS"), ["bulgarian_split_squat"])
        XCTAssertEqual(matchingKeys("RFESS"), ["bulgarian_split_squat"])
        XCTAssertTrue(matchingKeys("pec-deck").contains("chest_fly_machine"))

        // Connectors are ignored, spelling may mix Ukrainian and Russian, and token order is free.
        XCTAssertEqual(
            matchingKeys("гантелями с махи в сторони"),
            ["lateral_raise"]
        )
        XCTAssertEqual(
            matchingKeys("стороны гантелями махи"),
            ["lateral_raise"]
        )
        XCTAssertEqual(matchingKeys("подтягиваний на турнике"), ["pull_up"])
        XCTAssertEqual(matchingKeys("подъём на носки"), ["calf_raise"])
        XCTAssertEqual(matchingKeys("move-custom"), ["custom:Custom cable move"])

        // The historically accepted identity alias remains valid but no longer misroutes search.
        XCTAssertEqual(
            BuiltInExerciseCatalog.canonicalKey(forName: "вертикальна тяга"),
            "upright_row"
        )
        XCTAssertEqual(matchingKeys("вертикальна тяга"), ["lat_pulldown"])

        for searchOnlyName in [
            "OHP", "RDL", "BSS", "RFESS", "pec deck", "махи с гантелями в стороны"
        ] {
            XCTAssertNil(
                BuiltInExerciseCatalog.canonicalKey(forName: searchOnlyName),
                "Search-only alias became persisted identity: \(searchOnlyName)"
            )
        }

        XCTAssertTrue(matchingKeys(String(repeating: "a", count: 257)).isEmpty)
        XCTAssertTrue(
            matchingKeys(Array(repeating: "bench", count: 17).joined(separator: " ")).isEmpty
        )
        XCTAssertTrue(matchingKeys("with на і під або").isEmpty)
    }

    func testExerciseSearchRanksCanonicalThenAliasBeforePartialAndCategoryMatches() throws {
        func builtIn(_ key: String) throws -> Exercise {
            let definition = try XCTUnwrap(BuiltInExerciseCatalog.definition(forKey: key))
            return Exercise(name: definition.englishName, catalogKey: key)
        }

        let bench = try builtIn("bench_press")
        let dumbbellBench = try builtIn("dumbbell_bench_press")
        let chestFly = try builtIn("chest_fly_machine")
        let rearFly = try builtIn("rear_delt_fly")
        let exercises = [rearFly, dumbbellBench, chestFly, bench]
        let counts = [rearFly.id: 100, dumbbellBench.id: 100, chestFly.id: 0, bench.id: 0]

        func matchingKeys(_ query: String) -> [String] {
            ExerciseFilterEngine.filtered(
                exercises: exercises,
                query: query,
                bodyFilter: .all,
                muscleFilter: nil,
                favoritesOnly: false,
                sortMode: .mostFrequent,
                muscleMappings: [],
                sessionCounts: counts
            ).compactMap(\.catalogKey)
        }

        XCTAssertEqual(Array(matchingKeys("Bench Press").prefix(2)), [
            "bench_press", "dumbbell_bench_press"
        ])
        XCTAssertEqual(Array(matchingKeys("pec deck").prefix(2)), [
            "chest_fly_machine", "rear_delt_fly"
        ])
    }

    func testExerciseSearchSupportsTyposTransliterationCategoriesAndReasons() throws {
        func builtIn(_ key: String) throws -> Exercise {
            let definition = try XCTUnwrap(BuiltInExerciseCatalog.definition(forKey: key))
            return Exercise(name: definition.englishName, catalogKey: key)
        }

        let keys = [
            "assisted_pull_up", "assisted_dip", "chest_fly_machine", "rear_delt_fly",
            "romanian_deadlift", "lateral_raise", "incline_bench_press",
            "incline_dumbbell_press", "bench_press", "lat_pulldown", "seated_cable_row",
            "straight_arm_pulldown", "plate_loaded_row", "barbell_row",
            "overhead_dumbbell_triceps_extension", "dumbbell_bench_press", "biceps_curl",
            "triceps_pushdown", "dips"
        ]
        let exercises = try keys.map(builtIn)

        func matchingKeys(_ query: String) -> [String] {
            ExerciseFilterEngine.filtered(
                exercises: exercises,
                query: query,
                bodyFilter: .all,
                muscleFilter: nil,
                favoritesOnly: false,
                sortMode: .name,
                muscleMappings: [],
                sessionCounts: [:]
            ).compactMap(\.catalogKey)
        }

        XCTAssertEqual(Set(matchingKeys("граветрон")), ["assisted_pull_up", "assisted_dip"])
        XCTAssertEqual(matchingKeys("pecdek").first, "chest_fly_machine")
        XCTAssertEqual(matchingKeys("ruminka"), ["romanian_deadlift"])
        XCTAssertEqual(matchingKeys("mahi gantelyami"), ["lateral_raise"])
        XCTAssertEqual(matchingKeys("mahi s gantelyami"), ["lateral_raise"])
        XCTAssertEqual(Set(matchingKeys("zhim na verh grudi")), [
            "incline_bench_press", "incline_dumbbell_press"
        ])
        XCTAssertTrue(matchingKeys("spina na bloke").contains("lat_pulldown"))
        XCTAssertTrue(matchingKeys("dops").isEmpty, "Short tokens must not use fuzzy matching")

        XCTAssertEqual(matchingKeys("задняя дельта"), ["rear_delt_fly"])
        XCTAssertEqual(Set(matchingKeys("верх груди")), [
            "incline_bench_press", "incline_dumbbell_press"
        ])

        let backBlockMatches = Set(matchingKeys("спина блок"))
        XCTAssertTrue(backBlockMatches.contains("lat_pulldown"))
        XCTAssertTrue(backBlockMatches.contains("seated_cable_row"))
        XCTAssertTrue(backBlockMatches.contains("straight_arm_pulldown"))
        XCTAssertFalse(backBlockMatches.contains("plate_loaded_row"))
        XCTAssertFalse(backBlockMatches.contains("barbell_row"))

        let dumbbellTricepsMatches = Set(matchingKeys("гантели трицепс"))
        XCTAssertTrue(dumbbellTricepsMatches.contains("overhead_dumbbell_triceps_extension"))
        XCTAssertTrue(dumbbellTricepsMatches.contains("dumbbell_bench_press"))
        XCTAssertFalse(dumbbellTricepsMatches.contains("biceps_curl"))
        XCTAssertFalse(dumbbellTricepsMatches.contains("triceps_pushdown"))

        let chestFly = try XCTUnwrap(exercises.first { $0.catalogKey == "chest_fly_machine" })
        XCTAssertNil(
            ExerciseFilterEngine.localizedMatchReason(
                for: chestFly,
                query: "Machine Chest Fly",
                muscleMappings: [],
                languageCode: "ru"
            )
        )
        XCTAssertTrue(
            try XCTUnwrap(
                ExerciseFilterEngine.localizedMatchReason(
                    for: chestFly,
                    query: "pecdek",
                    muscleMappings: [],
                    languageCode: "ru"
                )
            ).hasPrefix("Также ищут как")
        )

        let overheadTriceps = try XCTUnwrap(
            exercises.first { $0.catalogKey == "overhead_dumbbell_triceps_extension" }
        )
        let ukrainianReason = try XCTUnwrap(
            ExerciseFilterEngine.localizedMatchReason(
                for: overheadTriceps,
                query: "гантели трицепс",
                muscleMappings: [],
                languageCode: "uk"
            )
        )
        XCTAssertTrue(
            ukrainianReason.hasPrefix("Збіг за") ||
                ukrainianReason.hasPrefix("Також шукають як")
        )

        for searchOnlyName in ["граветрон", "pecdek", "ruminka", "mahi gantelyami"] {
            XCTAssertNil(BuiltInExerciseCatalog.canonicalKey(forName: searchOnlyName))
        }
    }

    func testExerciseSearchKeepsSemanticCategoriesSeparateAndBoundsInputs() {
        let definitions = BuiltInExerciseCatalog.definitions
        XCTAssertEqual(definitions.count, 53)
        let allBuiltIns = definitions.map { definition in
            Exercise(name: definition.englishName, catalogKey: definition.key)
        }

        func matchingKeys(_ query: String) -> [String] {
            ExerciseFilterEngine.filtered(
                exercises: allBuiltIns,
                query: query,
                bodyFilter: .all,
                muscleFilter: nil,
                favoritesOnly: false,
                sortMode: .name,
                muscleMappings: [],
                sessionCounts: [:]
            ).compactMap(\.catalogKey)
        }

        // A full-body exercise must not combine "задняя" from hamstrings with
        // "дельта" from shoulders. The explicit colloquial alias is the sole match.
        XCTAssertEqual(matchingKeys("задняя дельта"), ["rear_delt_fly"])
        // Shared generic words must stay within the specific multi-word muscle concept.
        XCTAssertTrue(matchingKeys("upper back").contains("barbell_row"))
        XCTAssertTrue(matchingKeys("верх спины").contains("barbell_row"))
        XCTAssertNil(BuiltInExerciseCatalog.canonicalKey(forName: "upper back"))
        XCTAssertNil(BuiltInExerciseCatalog.canonicalKey(forName: "верх спины"))
        // Distinct muscle concepts must not be combined just because one exercise trains both.
        XCTAssertTrue(matchingKeys("трапеции широчайшие").isEmpty)
        // Multiple equipment concepts must not be assembled into one semantic match.
        XCTAssertTrue(matchingKeys("гантели штанга").isEmpty)

        // Short tokens search from the first letter: "db"/"bb" return exactly the
        // exercises with a name or alias word that starts with the abbreviation.
        let dbKeys = matchingKeys("db")
        XCTAssertFalse(dbKeys.isEmpty)
        XCTAssertTrue(dbKeys.contains("biceps_curl"))
        XCTAssertTrue(dbKeys.contains("dumbbell_bench_press"))
        XCTAssertFalse(dbKeys.contains("barbell_row"))
        XCTAssertEqual(matchingKeys("db db"), dbKeys)
        let bbKeys = matchingKeys("bb")
        XCTAssertTrue(bbKeys.contains("barbell_row"))
        XCTAssertTrue(bbKeys.contains("barbell_curl"))
        XCTAssertFalse(bbKeys.contains("biceps_curl"))
        // Cyrillic abbreviations have no alias word that starts with them; they must
        // simply not crash or match mid-word.
        _ = matchingKeys("дб")
        _ = matchingKeys("бб")
        XCTAssertEqual(matchingKeys("DB curl").first, "biceps_curl")
        XCTAssertEqual(matchingKeys("BB row").first, "barbell_row")

        let maximumCandidate = Exercise(name: String(repeating: "x", count: 128))
        let overlongCandidate = Exercise(name: String(repeating: "y", count: 129))
        func matchingCustomIDs(_ exercises: [Exercise], query: String) -> [UUID] {
            ExerciseFilterEngine.filtered(
                exercises: exercises,
                query: query,
                bodyFilter: .all,
                muscleFilter: nil,
                favoritesOnly: false,
                sortMode: .name,
                muscleMappings: [],
                sessionCounts: [:]
            ).map(\.id)
        }

        XCTAssertEqual(
            matchingCustomIDs(
                [maximumCandidate],
                query: String(repeating: "x", count: 256)
            ),
            [maximumCandidate.id]
        )
        XCTAssertTrue(
            matchingCustomIDs(
                [maximumCandidate],
                query: String(repeating: "x", count: 257)
            ).isEmpty
        )
        XCTAssertTrue(
            matchingCustomIDs(
                [overlongCandidate],
                query: String(repeating: "y", count: 129)
            ).isEmpty
        )
    }

    func testExerciseSearchMatchesShortQueriesByWordPrefixAndRanksPrefixAboveSubstring() {
        let allBuiltIns = BuiltInExerciseCatalog.definitions.map { definition in
            Exercise(name: definition.englishName, catalogKey: definition.key)
        }

        func matchingKeys(_ query: String) -> [String] {
            ExerciseFilterEngine.filtered(
                exercises: allBuiltIns,
                query: query,
                bodyFilter: .all,
                muscleFilter: nil,
                favoritesOnly: false,
                sortMode: .name,
                muscleMappings: [],
                sessionCounts: [:]
            ).compactMap(\.catalogKey)
        }

        // A single Cyrillic letter lists word-prefix hits ("Жим ...") and skips an
        // exercise that only has the letter mid-word ("От-ж-имания").
        let zhKeys = matchingKeys("ж")
        XCTAssertTrue(zhKeys.contains("bench_press"))
        XCTAssertTrue(zhKeys.contains("leg_press"))
        XCTAssertTrue(zhKeys.contains("shoulder_press"))
        XCTAssertFalse(zhKeys.contains("push_up"))
        // Case is ignored.
        XCTAssertEqual(matchingKeys("Ж"), zhKeys)

        // Connector-only queries fall back to the raw tokens instead of returning nothing.
        XCTAssertFalse(matchingKeys("в").isEmpty)
        XCTAssertFalse(matchingKeys("a").isEmpty)

        // Short tokens never match muscle vocabulary ("quads" trains squat, leg press, ...);
        // only the "quad extension" alias word starts with "qu".
        XCTAssertEqual(matchingKeys("qu"), ["leg_extension"])

        // Three-letter query: the word-start hit (Lat Pulldown, Lateral Raise) must
        // outrank the mid-word hit (Plate Loaded Row).
        let latKeys = matchingKeys("lat")
        let pulldownIndex = latKeys.firstIndex(of: "lat_pulldown")
        let lateralIndex = latKeys.firstIndex(of: "lateral_raise")
        let plateIndex = latKeys.firstIndex(of: "plate_loaded_row")
        XCTAssertNotNil(pulldownIndex)
        XCTAssertNotNil(lateralIndex)
        XCTAssertNotNil(plateIndex)
        if let pulldownIndex, let lateralIndex, let plateIndex {
            XCTAssertLessThan(pulldownIndex, plateIndex)
            XCTAssertLessThan(lateralIndex, plateIndex)
        }
    }

    func testGarminWorkoutDetailCopyIdentifiesChronologicalWatchSetOrderInEveryLanguage() {
        XCTAssertEqual(
            GarminWorkoutDetailCopy.intervalsTitle(languageCode: "en"),
            "Chronological watch sets"
        )
        XCTAssertEqual(
            GarminWorkoutDetailCopy.intervalsTitle(languageCode: "uk"),
            "Хронологічні підходи з годинника"
        )
        XCTAssertEqual(
            GarminWorkoutDetailCopy.intervalsTitle(languageCode: "ru"),
            "Хронологические подходы с часов"
        )
        XCTAssertTrue(
            GarminWorkoutDetailCopy.intervalsSupporting(languageCode: "en")
                .contains("may differ from exercise-grouped set order")
        )
        XCTAssertTrue(
            GarminWorkoutDetailCopy.intervalsSupporting(languageCode: "uk")
                .contains("може відрізнятися")
        )
        XCTAssertTrue(
            GarminWorkoutDetailCopy.intervalsSupporting(languageCode: "ru")
                .contains("может отличаться")
        )
        XCTAssertEqual(
            GarminWorkoutDetailCopy.originalPartial(
                completed: 0,
                planned: 3,
                languageCode: "ru"
            ),
            "Исходный результат Garmin: выполнено 0 из 3 запланированных подходов."
        )
        XCTAssertEqual(
            GarminWorkoutDetailCopy.originalPartial(completed: 0, planned: 1, languageCode: "ru"),
            "Исходный результат Garmin: выполнено 0 из 1 запланированного подхода."
        )
        XCTAssertEqual(
            GarminWorkoutDetailCopy.originalPartial(completed: 0, planned: 1, languageCode: "en"),
            "Original Garmin result: completed 0 of 1 planned set."
        )
        XCTAssertEqual(
            GarminWorkoutDetailCopy.intervalLabel(
                setIndex: 2,
                startSeconds: 42,
                endSeconds: 50,
                languageCode: "ru"
            ),
            "Подход с часов S2 · 42–50с"
        )
        XCTAssertEqual(
            GarminWorkoutDetailCopy.intervalLabel(
                setIndex: 2,
                startSeconds: 42,
                endSeconds: 50,
                languageCode: "en"
            ),
            "Watch set S2 · 42–50s"
        )
        XCTAssertEqual(
            GarminWorkoutDetailCopy.intervalLabel(
                setIndex: 2,
                startSeconds: 42,
                endSeconds: 50,
                languageCode: "uk"
            ),
            "Підхід з годинника S2 · 42–50с"
        )
        XCTAssertEqual(
            GarminWorkoutDetailCopy.noTimedHeartRateZone(languageCode: "ru"),
            "Нет зафиксированного времени в пульсовых зонах"
        )
        XCTAssertEqual(GarminWorkoutDetailCopy.calorieUnit(languageCode: "ru"), "ккал")
        XCTAssertEqual(GarminWorkoutDetailCopy.secondsUnit(languageCode: "ru"), "с")
    }

    func testGarminPhoneRequestTypeAndAccountCleanupAreBounded() {
        XCTAssertEqual(
            GarminPhoneWorkoutParser.messageType(["type": "request_sync"]),
            "request_sync"
        )

        let defaults = temporaryDefaults(named: "garmin-phone-cleanup")
        let storageKey = "cloud_00000000-0000-0000-0000-000000000001"
        let digest = SHA256.hash(data: Data(storageKey.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
        let indexKey = "garmin-phone-state-index.v1.\(digest)"
        let deviceKey = "garmin-phone-devices.v1.\(digest)"
        let ownedStateKey = "garmin-phone-receipts.v1.owned"
        let unrelatedKey = "unrelated-setting"
        defaults.set([ownedStateKey, unrelatedKey], forKey: indexKey)
        defaults.set(Data([1, 2, 3]), forKey: deviceKey)
        defaults.set(Data([4, 5, 6]), forKey: ownedStateKey)
        defaults.set("keep", forKey: unrelatedKey)

        GarminPhoneSyncService.clearStoredData(
            defaults: defaults,
            storageKey: storageKey
        )

        XCTAssertNil(defaults.object(forKey: indexKey))
        XCTAssertNil(defaults.object(forKey: deviceKey))
        XCTAssertNil(defaults.object(forKey: ownedStateKey))
        XCTAssertEqual(defaults.string(forKey: unrelatedKey), "keep")
    }

    func testGarminPhoneAuthTransitionPayloadAndAcknowledgementAreExactlyFenced() throws {
        let binding = GarminPhoneBinding(
            account: String(repeating: "a", count: 64),
            device: "11111111-2222-3333-4444-555555555555",
            pairingGeneration: String(repeating: "b", count: 64)
        )
        let pending = GarminPhonePendingAuthTransition(
            binding: binding,
            syncID: "sync-11111111-2222-3333-4444-555555555555",
            revision: 1_750_000_000_001,
            language: "en",
            exercises: [],
            handshake: .reset
        )
        let reset = try XCTUnwrap(
            GarminPhoneSyncProtocol.syncPayload(
                binding: binding,
                syncID: pending.syncID,
                revision: pending.revision,
                language: "en",
                exercises: ["Bench Press"],
                resetWorkout: true
            )
        )
        XCTAssertEqual(reset["resetWorkout"] as? Bool, true)
        XCTAssertEqual(reset["planNames"] as? [String], [])
        XCTAssertEqual(reset["planWeights"] as? [Double], [])
        XCTAssertEqual(reset["planReps"] as? [Int], [])
        XCTAssertEqual(reset["exercises"] as? [String], [])
        XCTAssertEqual(reset["bindingSource"] as? String, "phone")
        XCTAssertEqual(reset["syncRevision"] as? Int64, pending.revision)

        let ordinary = try XCTUnwrap(
            GarminPhoneSyncProtocol.syncPayload(
                binding: binding,
                syncID: "sync-ordinary-1234567890",
                revision: pending.revision + 1,
                language: "uk",
                exercises: ["Bench Press"],
                resetWorkout: false
            )
        )
        XCTAssertEqual(ordinary["resetWorkout"] as? Bool, false)
        XCTAssertEqual(ordinary["exercises"] as? [String], ["Bench Press"])

        let longExercise = String(repeating: "Ж", count: 160)
        let boundedCatalog = GarminPhoneSyncProtocol.boundedExerciseCatalog(
            Array(repeating: longExercise, count: 60)
        )
        XCTAssertEqual(boundedCatalog.count, 37)
        XCTAssertLessThanOrEqual(
            boundedCatalog.reduce(0) { $0 + $1.utf8.count },
            GarminPhoneWorkoutParser.maximumTotalExerciseBytes
        )
        XCTAssertEqual(
            GarminPhoneSyncProtocol.boundedExerciseCatalog([
                "  Bench Press  ",
                "Bad\u{0000}Name",
                String(repeating: "x", count: 161)
            ]),
            ["Bench Press"]
        )

        let acknowledgement: [String: Any] = [
            "type": "sync_ack",
            "bindingVersion": GarminPhoneWorkoutParser.bindingVersion,
            "syncId": pending.syncID,
            "requestId": pending.syncID,
            "syncRevision": pending.revision,
            "accountBinding": binding.account,
            "deviceBinding": binding.device,
            "pairingGeneration": binding.pairingGeneration,
            "applied": true
        ]
        XCTAssertTrue(
            GarminPhoneSyncProtocol.acknowledgementMatches(
                acknowledgement,
                expected: pending,
                sourceDeviceBinding: binding.device
            )
        )

        for mutation in [
            ("accountBinding", String(repeating: "c", count: 64) as Any),
            ("deviceBinding", "99999999-2222-3333-4444-555555555555" as Any),
            ("pairingGeneration", String(repeating: "d", count: 64) as Any),
            ("syncRevision", pending.revision + 1 as Any),
            ("syncId", "sync-stale-1234567890" as Any),
            ("requestId", "sync-stale-1234567890" as Any),
            ("applied", false as Any)
        ] {
            var changed = acknowledgement
            changed[mutation.0] = mutation.1
            XCTAssertFalse(
                GarminPhoneSyncProtocol.acknowledgementMatches(
                    changed,
                    expected: pending,
                    sourceDeviceBinding: binding.device
                ),
                "Accepted mismatched \(mutation.0)"
            )
        }
        XCTAssertFalse(
            GarminPhoneSyncProtocol.acknowledgementMatches(
                acknowledgement,
                expected: pending,
                sourceDeviceBinding: "99999999-2222-3333-4444-555555555555"
            )
        )

        let request: [String: Any] = [
            "type": "request_sync",
            "bindingVersion": GarminPhoneWorkoutParser.bindingVersion,
            "requestId": "request-11111111-2222-3333-4444-555555555555",
            "accountBinding": binding.account,
            "deviceBinding": binding.device,
            "pairingGeneration": binding.pairingGeneration,
            "pairingGenerationSupported": true,
            "watchVersion": "2026.08.01.1232",
            "status": "SYNC REQ"
        ]
        XCTAssertEqual(
            GarminPhoneSyncProtocol.syncRequestClaim(
                request,
                sourceDeviceBinding: binding.device
            ),
            GarminPhoneSyncRequestClaim(
                account: binding.account,
                device: binding.device,
                pairingGeneration: binding.pairingGeneration
            )
        )
        XCTAssertNil(
            GarminPhoneSyncProtocol.syncRequestClaim(
                request,
                sourceDeviceBinding: "99999999-2222-3333-4444-555555555555"
            )
        )
        var malformedRequest = request
        malformedRequest["unknown"] = "mutate-nothing"
        XCTAssertNil(
            GarminPhoneSyncProtocol.syncRequestClaim(
                malformedRequest,
                sourceDeviceBinding: binding.device
            )
        )

        XCTAssertEqual(
            GarminPhoneSyncProtocol.nextRevision(
                lastRevision: 1_750_000_000_010,
                nowMilliseconds: 1_750_000_000_000
            ),
            1_750_000_000_011
        )
        XCTAssertEqual(
            GarminPhoneSyncProtocol.nextRevision(
                lastRevision: 10,
                nowMilliseconds: 1_750_000_000_000
            ),
            1_750_000_000_000
        )
        XCTAssertNil(
            GarminPhoneSyncProtocol.nextRevision(
                lastRevision: GarminPhoneSyncProtocol.maximumSyncRevision,
                nowMilliseconds: 1_750_000_000_000
            )
        )
    }

    func testGarminPhoneTargetClaimCannotConsumePendingResetWithoutExactAcknowledgement() async throws {
        let defaults = temporaryDefaults(named: "garmin-phone-target-claim-reset")
        let auth = AuthService(keychain: InMemoryKeychainStore(), defaults: defaults)
        let account = AppAccountSession.local(
            id: "00000000-0000-4000-8000-000000000101",
            displayName: "Target"
        )
        try auth.installSessionForTesting(account)
        let store = try WorkoutStore(
            accountStorageKey: account.storageKey,
            directoryURL: try temporaryDirectory(named: "garmin-reset-target")
        )
        let transport = FakeGarminPhoneConnectIQTransport()
        let deviceID = UUID(uuidString: "10101010-2020-3030-4040-505050505050")!
        let device = try XCTUnwrap(
            IQDevice(id: deviceID, modelName: "Venu 3", friendlyName: "Reset Watch")
        )
        transport.selectionResponse = [device]
        transport.statuses[deviceID] = .connected
        let service = GarminPhoneSyncService(
            auth: auth,
            defaults: defaults,
            connectIQ: transport
        )
        service.bind(workoutStore: store)
        service.selectDevices()
        XCTAssertTrue(
            service.handleOpenURL(URL(string: "com.setforge.gymapp.ios://devices")!)
        )
        let initialProofSent = await waitUntil { transport.sent.count == 1 }
        XCTAssertTrue(initialProofSent)
        let proof = transport.sent[0]
        XCTAssertEqual(proof.message["resetWorkout"] as? Bool, false)

        // The watch claims another account. The claim is untrusted: nothing
        // destructive is sent, the row only offers the user-confirmed relink.
        var foreignClaim = syncRequest(claiming: proof.message)
        foreignClaim["accountBinding"] = String(repeating: "f", count: 64)
        foreignClaim["pairingGeneration"] = String(repeating: "e", count: 64)
        service.receivedMessage(foreignClaim, from: proof.app)
        let relinkOffered = await waitUntil {
            service.devices.first?.linkedToAnotherAccount == true
        }
        XCTAssertTrue(relinkOffered)
        try? await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(transport.sent.count, 1)
        XCTAssertFalse(service.isConnecting)
        XCTAssertEqual(service.devices.first?.paired, false)

        service.confirmReset(deviceID: deviceID.uuidString.lowercased())
        let stagedResetSent = await waitUntil { transport.sent.count == 2 }
        XCTAssertTrue(stagedResetSent)
        let stagedReset = transport.sent[1]
        XCTAssertEqual(stagedReset.message["resetWorkout"] as? Bool, true)
        XCTAssertEqual(stagedReset.message["planNames"] as? [String], [])
        XCTAssertEqual(stagedReset.message["exercises"] as? [String], [])
        XCTAssertEqual(
            stagedReset.message["accountBinding"] as? String,
            proof.message["accountBinding"] as? String
        )
        XCTAssertGreaterThan(
            try XCTUnwrap(stagedReset.message["syncRevision"] as? Int64),
            try XCTUnwrap(proof.message["syncRevision"] as? Int64)
        )
        XCTAssertEqual(service.devices.first?.linkedToAnotherAccount, false)

        // request_sync has no reset transaction correlation. Even when its
        // account/device/generation look like the target, it cannot consume the
        // staged reset or substitute for its exact applied acknowledgement.
        service.receivedMessage(
            syncRequest(claiming: stagedReset.message),
            from: stagedReset.app
        )
        let targetClaimRetrySent = await waitUntil { transport.sent.count == 3 }
        XCTAssertTrue(targetClaimRetrySent)
        let targetClaimRetry = transport.sent[2].message
        XCTAssertEqual(targetClaimRetry["resetWorkout"] as? Bool, true)
        XCTAssertEqual(
            targetClaimRetry["syncId"] as? String,
            stagedReset.message["syncId"] as? String
        )
        XCTAssertEqual(
            targetClaimRetry["syncRevision"] as? Int64,
            stagedReset.message["syncRevision"] as? Int64
        )

        service.deviceCharacteristicsDiscovered(device)
        let reconnectRetrySent = await waitUntil { transport.sent.count == 4 }
        XCTAssertTrue(reconnectRetrySent)
        XCTAssertEqual(
            transport.sent[3].message["syncId"] as? String,
            stagedReset.message["syncId"] as? String
        )
        XCTAssertEqual(transport.sent[3].message["resetWorkout"] as? Bool, true)

        service.receivedMessage(
            syncAcknowledgement(for: stagedReset.message),
            from: stagedReset.app
        )
        let ordinarySyncSent = await waitUntil { transport.sent.count == 5 }
        XCTAssertTrue(ordinarySyncSent)
        XCTAssertEqual(transport.sent[4].message["resetWorkout"] as? Bool, false)
        XCTAssertNotEqual(
            transport.sent[4].message["syncId"] as? String,
            stagedReset.message["syncId"] as? String
        )
        XCTAssertEqual(service.devices.first?.paired, true)
    }

    private struct GarminPhoneConnectFixture {
        let service: GarminPhoneSyncService
        let transport: FakeGarminPhoneConnectIQTransport
        let device: IQDevice
        let store: WorkoutStore
    }

    /// One account, one reachable watch, empty defaults: a first connect.
    private func garminPhoneFirstConnect(
        named name: String,
        accountID: String,
        deviceID: UUID
    ) throws -> GarminPhoneConnectFixture {
        let defaults = temporaryDefaults(named: name)
        let auth = AuthService(keychain: InMemoryKeychainStore(), defaults: defaults)
        let account = AppAccountSession.local(id: accountID, displayName: "First connect")
        try auth.installSessionForTesting(account)
        let store = try WorkoutStore(
            accountStorageKey: account.storageKey,
            directoryURL: try temporaryDirectory(named: name)
        )
        _ = try store.addExercise(name: "First connect exercise")
        let transport = FakeGarminPhoneConnectIQTransport()
        let device = try XCTUnwrap(
            IQDevice(id: deviceID, modelName: "Venu 3", friendlyName: "First Watch")
        )
        transport.selectionResponse = [device]
        transport.statuses[deviceID] = .connected
        let service = GarminPhoneSyncService(auth: auth, defaults: defaults, connectIQ: transport)
        service.bind(workoutStore: store)
        service.selectDevices()
        XCTAssertTrue(
            service.handleOpenURL(URL(string: "com.setforge.gymapp.ios://devices")!)
        )
        return GarminPhoneConnectFixture(
            service: service, transport: transport, device: device, store: store
        )
    }

    func testGarminFirstConnectSendsPreservingProofAndBrandNewWatchAdoptsIt() async throws {
        let deviceID = UUID(uuidString: "21212121-3030-4040-5050-606060606061")!
        let fixture = try garminPhoneFirstConnect(
            named: "garmin-first-connect-proof",
            accountID: "00000000-0000-4000-8000-000000000501",
            deviceID: deviceID
        )
        defer { withExtendedLifetime(fixture.store) {} }
        let transport = fixture.transport
        let proofSent = await waitUntil { transport.sent.count == 1 }
        XCTAssertTrue(proofSent)
        let proof = transport.sent[0]
        // No marker, no legacy counter, no confirmed binding: still no reset.
        XCTAssertEqual(proof.message["resetWorkout"] as? Bool, false)
        XCTAssertNotEqual(proof.message["repairPairing"] as? Bool, true)
        XCTAssertEqual(proof.message["planNames"] as? [String], [])
        XCTAssertEqual(proof.message["exercises"] as? [String], ["First connect exercise"])
        XCTAssertEqual(fixture.service.devices.first?.paired, false)
        XCTAssertEqual(fixture.service.devices.first?.linkedToAnotherAccount, false)
        XCTAssertTrue(fixture.service.isConnecting)

        // A brand-new (unbound) watch adopts the proof and answers with the
        // exact acknowledgement: paired without any reset ever being sent.
        fixture.service.receivedMessage(syncAcknowledgement(for: proof.message), from: proof.app)
        let paired = await waitUntil { fixture.service.devices.first?.paired == true }
        XCTAssertTrue(paired)
        XCTAssertFalse(fixture.service.isConnecting)
        XCTAssertFalse(transport.sent.contains { $0.message["resetWorkout"] as? Bool == true })
    }

    func testGarminFirstConnectSameOwnerWatchRequestsNeverReset() async throws {
        let deviceID = UUID(uuidString: "21212121-3030-4040-5050-606060606062")!
        let fixture = try garminPhoneFirstConnect(
            named: "garmin-first-connect-same-owner",
            accountID: "00000000-0000-4000-8000-000000000502",
            deviceID: deviceID
        )
        defer { withExtendedLifetime(fixture.store) {} }
        let transport = fixture.transport
        let proofSent = await waitUntil { transport.sent.count == 1 }
        XCTAssertTrue(proofSent)
        let proof = transport.sent[0]

        // Same account and device, no generation yet (legacy or cloud-linked
        // watch): the very same proof is sent again.
        var legacyRequest = syncRequest(claiming: proof.message)
        legacyRequest.removeValue(forKey: "pairingGeneration")
        fixture.service.receivedMessage(legacyRequest, from: proof.app)
        let proofResent = await waitUntil { transport.sent.count == 2 }
        XCTAssertTrue(proofResent)
        XCTAssertEqual(transport.sent[1].message["syncId"] as? String, proof.message["syncId"] as? String)
        XCTAssertEqual(transport.sent[1].message["resetWorkout"] as? Bool, false)

        // Same account and device, another generation (reinstalled iPhone app):
        // the pairing is repaired in place.
        var otherGeneration = syncRequest(claiming: proof.message)
        otherGeneration["pairingGeneration"] = String(repeating: "9", count: 64)
        fixture.service.receivedMessage(otherGeneration, from: proof.app)
        let repairSent = await waitUntil { transport.sent.count == 3 }
        XCTAssertTrue(repairSent)
        XCTAssertEqual(transport.sent[2].message["repairPairing"] as? Bool, true)
        // A repair payload carries no resetWorkout key at all.
        XCTAssertNotEqual(transport.sent[2].message["resetWorkout"] as? Bool, true)
        XCTAssertEqual(fixture.service.devices.first?.linkedToAnotherAccount, false)
        XCTAssertFalse(transport.sent.contains { $0.message["resetWorkout"] as? Bool == true })
    }

    func testGarminForeignClaimForAnotherDeviceBindingOffersNoRelinkAndUnofferedConfirmIsIgnored() async throws {
        let deviceID = UUID(uuidString: "21212121-3030-4040-5050-606060606063")!
        let fixture = try garminPhoneFirstConnect(
            named: "garmin-first-connect-foreign-device",
            accountID: "00000000-0000-4000-8000-000000000503",
            deviceID: deviceID
        )
        defer { withExtendedLifetime(fixture.store) {} }
        let transport = fixture.transport
        let proofSent = await waitUntil { transport.sent.count == 1 }
        XCTAssertTrue(proofSent)
        let proof = transport.sent[0]

        // A watch bound to another phone names another device binding.
        var otherPhoneClaim = syncRequest(claiming: proof.message)
        otherPhoneClaim["accountBinding"] = String(repeating: "f", count: 64)
        otherPhoneClaim["deviceBinding"] = "99999999-2222-3333-4444-555555555555"
        fixture.service.receivedMessage(otherPhoneClaim, from: proof.app)
        try? await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(fixture.service.devices.first?.linkedToAnotherAccount, false)

        // Without the published state the destructive action does nothing.
        fixture.service.confirmReset(deviceID: deviceID.uuidString.lowercased())
        fixture.service.confirmReset(deviceID: "not-a-device")
        try? await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(transport.sent.count, 1)
        XCTAssertFalse(transport.sent.contains { $0.message["resetWorkout"] as? Bool == true })
    }

    func testGarminCreateWorkoutFromUnconfirmedPairingIsNackedUntilConfirmed() async throws {
        let deviceID = UUID(uuidString: "21212121-3030-4040-5050-606060606064")!
        let fixture = try garminPhoneFirstConnect(
            named: "garmin-unconfirmed-create-workout",
            accountID: "00000000-0000-4000-8000-000000000504",
            deviceID: deviceID
        )
        defer { withExtendedLifetime(fixture.store) {} }
        let transport = fixture.transport
        let proofSent = await waitUntil { transport.sent.count == 1 }
        XCTAssertTrue(proofSent)
        let proof = transport.sent[0]
        XCTAssertEqual(fixture.service.devices.first?.paired, false)
        let workout: [String: Any] = [
            "type": "create_workout", "bindingVersion": 2, "workoutMode": "planned",
            "requestId": "workout-unconfirmed-001",
            "accountBinding": proof.message["accountBinding"] as Any,
            "deviceBinding": proof.message["deviceBinding"] as Any,
            "pairingGeneration": proof.message["pairingGeneration"] as Any,
            "startedAtSeconds": Int64(Date().timeIntervalSince1970) - 3600,
            "durationSeconds": 3600, "gymCalories": 60.0,
            "sets": [["exerciseName": "First connect exercise", "weight": 50.0, "reps": 8]]
        ]

        // Unconfirmed pairing: a nack, nothing stored, never an ack.
        fixture.service.receivedMessage(workout, from: proof.app)
        let nackSent = await waitUntil { transport.sent.count == 2 }
        XCTAssertTrue(nackSent)
        XCTAssertEqual(transport.sent[1].message["type"] as? String, "nack")
        XCTAssertEqual(transport.sent[1].message["reason"] as? String, "rejected")
        XCTAssertEqual(transport.sent[1].message["requestId"] as? String, "workout-unconfirmed-001")
        XCTAssertTrue(fixture.store.workouts.isEmpty)

        // Once the watch confirms the pairing the same workout is accepted.
        fixture.service.receivedMessage(syncAcknowledgement(for: proof.message), from: proof.app)
        let paired = await waitUntil { fixture.service.devices.first?.paired == true }
        XCTAssertTrue(paired)
        let before = transport.sent.count
        fixture.service.receivedMessage(workout, from: proof.app)
        let ackSent = await waitUntil {
            transport.sent.dropFirst(before).contains { $0.message["type"] as? String == "ack" }
        }
        XCTAssertTrue(ackSent)
        XCTAssertFalse(transport.sent.dropFirst(before).contains { $0.message["type"] as? String == "nack" })
        XCTAssertEqual(fixture.store.workouts.count, 1)
    }

    func testGarminPhoneDuplicateDeviceUUIDsInSelectionResponseAreRejected() throws {
        let defaults = temporaryDefaults(named: "garmin-phone-duplicate-uuid")
        let auth = AuthService(keychain: InMemoryKeychainStore(), defaults: defaults)
        let account = AppAccountSession.local(
            id: "00000000-0000-4000-8000-000000000301",
            displayName: "Duplicate UUID"
        )
        try auth.installSessionForTesting(account)
        let transport = FakeGarminPhoneConnectIQTransport()
        let deviceID = UUID(uuidString: "11111111-2222-3333-4444-555555555556")!
        let first = try XCTUnwrap(IQDevice(id: deviceID, modelName: "Venu 3", friendlyName: "Watch A"))
        let second = try XCTUnwrap(IQDevice(id: deviceID, modelName: "Venu 3", friendlyName: "Watch B"))
        transport.selectionResponse = [first, second]
        let service = GarminPhoneSyncService(auth: auth, defaults: defaults, connectIQ: transport)
        service.selectDevices()
        XCTAssertTrue(
            service.handleOpenURL(URL(string: "com.setforge.gymapp.ios://devices")!)
        )
        XCTAssertTrue(service.statusIsError)
        XCTAssertTrue(service.devices.isEmpty)
        XCTAssertTrue(transport.sent.isEmpty)
    }

    func testGymClampedSecondsNeverTrapsOnCorruptIntervals() {
        XCTAssertEqual(gymClampedSeconds(1e300, max: 1_800), 1_800)
        XCTAssertEqual(gymClampedSeconds(-5, max: 1_800), 0)
        XCTAssertEqual(gymClampedSeconds(.nan, max: 1_800), 0)
        XCTAssertEqual(gymClampedSeconds(.infinity, max: 1_800), 0)
        XCTAssertEqual(gymClampedSeconds(-.infinity, max: 1_800), 0)
        XCTAssertEqual(gymClampedSeconds(90.2, max: 1_800), 91)
        XCTAssertEqual(gymClampedSeconds(1_800.0, max: 1_800), 1_800)
        XCTAssertEqual(gymElapsedWholeSeconds(from: Date(timeIntervalSince1970: 0), to: Date(timeIntervalSince1970: 90.9)), 90)
        XCTAssertEqual(gymElapsedWholeSeconds(from: Date(timeIntervalSince1970: 0), to: Date(timeIntervalSince1970: -10)), 0)
        XCTAssertEqual(gymElapsedWholeSeconds(from: .distantPast, to: .distantFuture), 604_800)
    }

    func testGarminPhoneSelectionConnectionAndAccountChangeSynchronizeProactively() async throws {
        let defaults = temporaryDefaults(named: "garmin-phone-proactive-sync")
        let auth = AuthService(keychain: InMemoryKeychainStore(), defaults: defaults)
        let accountA = AppAccountSession.local(
            id: "00000000-0000-4000-8000-000000000201",
            displayName: "Account A"
        )
        try auth.installSessionForTesting(accountA)
        let storeA = try WorkoutStore(
            accountStorageKey: accountA.storageKey,
            directoryURL: try temporaryDirectory(named: "garmin-account-a")
        )
        _ = try storeA.addExercise(name: "Garmin bootstrap exercise")
        let transport = FakeGarminPhoneConnectIQTransport()
        let deviceID = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!
        let device = try XCTUnwrap(
            IQDevice(id: deviceID, modelName: "Venu 3", friendlyName: "Gym Watch")
        )
        transport.selectionResponse = [device]
        transport.statuses[deviceID] = .connected

        let service = GarminPhoneSyncService(
            auth: auth,
            defaults: defaults,
            connectIQ: transport
        )
        service.bind(workoutStore: storeA)
        service.selectDevices()
        XCTAssertTrue(
            service.handleOpenURL(URL(string: "com.setforge.gymapp.ios://devices")!)
        )
        let selectedSyncSent = await waitUntil { transport.sent.count == 1 }
        XCTAssertTrue(selectedSyncSent)

        let firstTransition = transport.sent[0]
        // A first connect is the preserving proof with the real catalog.
        XCTAssertEqual(firstTransition.message["resetWorkout"] as? Bool, false)
        XCTAssertEqual(firstTransition.message["planNames"] as? [String], [])
        XCTAssertEqual(
            firstTransition.message["exercises"] as? [String],
            ["Garmin bootstrap exercise"]
        )
        let firstRevision = try XCTUnwrap(firstTransition.message["syncRevision"] as? Int64)
        let firstAccountBinding = try XCTUnwrap(
            firstTransition.message["accountBinding"] as? String
        )

        // A lost acknowledgement must retry the exact staged proof; a first
        // connect never asks the watch to reset.
        defaults.set(AppLanguage.russian.rawValue, forKey: "app-language")
        try? await Task.sleep(for: .milliseconds(20))
        service.deviceCharacteristicsDiscovered(device)
        let lostAckRetrySent = await waitUntil { transport.sent.count >= 2 }
        XCTAssertTrue(lostAckRetrySent)
        let lostAckRetry = transport.sent[1]
        XCTAssertEqual(lostAckRetry.message["resetWorkout"] as? Bool, false)
        XCTAssertEqual(
            lostAckRetry.message["syncId"] as? String,
            firstTransition.message["syncId"] as? String
        )
        XCTAssertEqual(
            lostAckRetry.message["syncRevision"] as? Int64,
            firstRevision
        )
        XCTAssertEqual(
            lostAckRetry.message["language"] as? String,
            firstTransition.message["language"] as? String
        )

        let callbackDevice = try XCTUnwrap(
            IQDevice(id: deviceID, modelName: "Venu 3", friendlyName: "Callback Watch")
        )
        let wrongCallbackApp = try XCTUnwrap(
            IQApp(
                uuid: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
                store: UUID(uuidString: "fe82a300-4d9f-4588-8b10-365d75280b8f")!,
                device: callbackDevice
            )
        )
        service.receivedMessage(
            syncAcknowledgement(for: lostAckRetry.message),
            from: wrongCallbackApp
        )
        try? await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(transport.sent.count, 2)

        let equivalentCallbackApp = try XCTUnwrap(
            IQApp(
                uuid: UUID(uuidString: "A72A5B9F-4E3D-4E5A-8B72-C1D9F6123E40")!,
                store: UUID(uuidString: "fe82a300-4d9f-4588-8b10-365d75280b8f")!,
                device: callbackDevice
            )
        )
        XCTAssertFalse(equivalentCallbackApp === lostAckRetry.app)
        service.receivedMessage(
            syncAcknowledgement(for: lostAckRetry.message),
            from: equivalentCallbackApp
        )
        let postBindingSyncSent = await waitUntil { transport.sent.count >= 3 }
        XCTAssertTrue(postBindingSyncSent)
        let firstOrdinary = transport.sent[2].message
        XCTAssertEqual(firstOrdinary["resetWorkout"] as? Bool, false)
        // The watch always gets English, whatever the app language is.
        XCTAssertEqual(firstOrdinary["language"] as? String, "en")
        XCTAssertFalse((firstOrdinary["exercises"] as? [String] ?? []).isEmpty)

        let beforeReconnect = transport.sent.count
        transport.statuses[deviceID] = .connected
        service.deviceStatusChanged(device, status: .connected)
        let reconnectSyncSent = await waitUntil { transport.sent.count > beforeReconnect }
        XCTAssertTrue(reconnectSyncSent)
        XCTAssertEqual(transport.sent.last?.message["resetWorkout"] as? Bool, false)

        let accountB = AppAccountSession.local(
            id: "00000000-0000-4000-8000-000000000202",
            displayName: "Account B"
        )
        try auth.installSessionForTesting(accountB)
        let accountActivated = await waitUntil { service.devices.isEmpty }
        XCTAssertTrue(accountActivated)
        let storeB = try WorkoutStore(
            accountStorageKey: accountB.storageKey,
            directoryURL: try temporaryDirectory(named: "garmin-account-b")
        )
        service.bind(workoutStore: storeB)
        transport.selectionResponse = [device]
        let beforeAccountBSelection = transport.sent.count
        service.selectDevices()
        XCTAssertTrue(
            service.handleOpenURL(URL(string: "com.setforge.gymapp.ios://devices")!)
        )
        let accountTransitionSent = await waitUntil {
            transport.sent.count > beforeAccountBSelection
        }
        XCTAssertTrue(accountTransitionSent)

        // Account switch on one iPhone: the connect itself is only the
        // preserving proof. Account A's data stays on the watch until the
        // user confirms the relink.
        let accountProof = try XCTUnwrap(transport.sent.last)
        XCTAssertEqual(accountProof.message["resetWorkout"] as? Bool, false)
        XCTAssertNotEqual(accountProof.message["accountBinding"] as? String, firstAccountBinding)
        XCTAssertEqual(service.devices.first?.linkedToAnotherAccount, true)
        XCTAssertEqual(service.devices.first?.paired, false)
        XCTAssertFalse(service.isConnecting)
        service.deviceCharacteristicsDiscovered(device)
        try? await Task.sleep(for: .milliseconds(50))
        XCTAssertFalse(transport.sent.contains { sent in
            sent.message["accountBinding"] as? String != firstAccountBinding &&
                sent.message["resetWorkout"] as? Bool == true
        })

        let beforeConfirmedRelink = transport.sent.count
        service.confirmReset(deviceID: deviceID.uuidString.lowercased())
        let confirmedRelinkSent = await waitUntil {
            transport.sent.count > beforeConfirmedRelink
        }
        XCTAssertTrue(confirmedRelinkSent)
        XCTAssertEqual(service.devices.first?.linkedToAnotherAccount, false)

        let accountTransition = try XCTUnwrap(transport.sent.last)
        XCTAssertEqual(accountTransition.message["resetWorkout"] as? Bool, true)
        XCTAssertEqual(accountTransition.message["planNames"] as? [String], [])
        XCTAssertEqual(accountTransition.message["exercises"] as? [String], [])
        XCTAssertNotEqual(
            accountTransition.message["accountBinding"] as? String,
            firstAccountBinding
        )
        XCTAssertEqual(
            accountTransition.message["deviceBinding"] as? String,
            deviceID.uuidString.lowercased()
        )
        XCTAssertGreaterThan(
            try XCTUnwrap(accountTransition.message["syncRevision"] as? Int64),
            try XCTUnwrap(accountProof.message["syncRevision"] as? Int64)
        )

        let countBeforeStaleAck = transport.sent.count
        service.receivedMessage(
            syncAcknowledgement(for: firstTransition.message),
            from: firstTransition.app
        )
        try? await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(transport.sent.count, countBeforeStaleAck)

        service.receivedMessage(
            syncAcknowledgement(for: accountTransition.message),
            from: accountTransition.app
        )
        let accountBOrdinarySyncSent = await waitUntil {
            transport.sent.count > countBeforeStaleAck
        }
        XCTAssertTrue(accountBOrdinarySyncSent)
        XCTAssertEqual(transport.sent.last?.message["resetWorkout"] as? Bool, false)

        // A historically confirmed account is not assumed to still own the
        // physical watch after another account was confirmed in between.
        try auth.installSessionForTesting(accountA)
        try? await Task.sleep(for: .milliseconds(50))
        let beforeReturningToAccountA = transport.sent.count
        service.bind(workoutStore: storeA)
        let returnTransitionSent = await waitUntil {
            transport.sent.count > beforeReturningToAccountA
        }
        XCTAssertTrue(returnTransitionSent)
        // Returning to A is an account switch too: proof first, relink offered.
        XCTAssertEqual(transport.sent.last?.message["resetWorkout"] as? Bool, false)
        XCTAssertEqual(service.devices.first?.linkedToAnotherAccount, true)
        XCTAssertEqual(
            transport.sent.last?.message["accountBinding"] as? String,
            firstAccountBinding
        )
    }

    func testGarminPhoneLegacyCountersAndLostAccountAckUsePreservingProof() async throws {
        let defaults = temporaryDefaults(named: "garmin-phone-legacy-proof")
        let auth = AuthService(keychain: InMemoryKeychainStore(), defaults: defaults)
        let accountA = AppAccountSession.local(
            id: "00000000-0000-4000-8000-000000000301",
            displayName: "Account A"
        )
        let accountB = AppAccountSession.local(
            id: "00000000-0000-4000-8000-000000000302",
            displayName: "Account B"
        )
        let deviceID = UUID(uuidString: "12121212-3434-5656-7878-909090909090")!
        let deviceBinding = deviceID.uuidString.lowercased()
        let bindingA = String(repeating: "a", count: 64)
        let bindingB = String(repeating: "b", count: 64)
        let generationA = String(repeating: "c", count: 64)
        let generationB = String(repeating: "d", count: 64)
        seedLegacyGarminAttempt(
            defaults: defaults,
            session: accountA,
            accountBinding: bindingA,
            deviceBinding: deviceBinding,
            pairingGeneration: generationA,
            revision: 41
        )
        seedLegacyGarminAttempt(
            defaults: defaults,
            session: accountB,
            accountBinding: bindingB,
            deviceBinding: deviceBinding,
            pairingGeneration: generationB,
            revision: 42
        )
        try auth.installSessionForTesting(accountA)
        let storeA = try WorkoutStore(
            accountStorageKey: accountA.storageKey,
            directoryURL: try temporaryDirectory(named: "garmin-legacy-a")
        )
        _ = try storeA.addExercise(name: "Legacy proof exercise")
        let transport = FakeGarminPhoneConnectIQTransport()
        let device = try XCTUnwrap(
            IQDevice(id: deviceID, modelName: "Venu 3", friendlyName: "Legacy Watch")
        )
        transport.selectionResponse = [device]
        transport.statuses[deviceID] = .connected
        let service = GarminPhoneSyncService(
            auth: auth,
            defaults: defaults,
            connectIQ: transport
        )
        service.bind(workoutStore: storeA)
        service.selectDevices()
        XCTAssertTrue(
            service.handleOpenURL(URL(string: "com.setforge.gymapp.ios://devices")!)
        )
        let proofASent = await waitUntil { transport.sent.count == 1 }
        XCTAssertTrue(proofASent)
        let proofA = transport.sent[0]
        XCTAssertEqual(proofA.message["accountBinding"] as? String, bindingA)
        XCTAssertEqual(proofA.message["resetWorkout"] as? Bool, false)
        XCTAssertEqual(
            proofA.message["exercises"] as? [String],
            ["Legacy proof exercise"]
        )

        defaults.set(AppLanguage.ukrainian.rawValue, forKey: "app-language")
        service.deviceCharacteristicsDiscovered(device)
        let proofRetrySent = await waitUntil { transport.sent.count == 2 }
        XCTAssertTrue(proofRetrySent)
        let proofRetry = transport.sent[1]
        XCTAssertEqual(proofRetry.message["syncId"] as? String, proofA.message["syncId"] as? String)
        XCTAssertEqual(
            proofRetry.message["syncRevision"] as? Int64,
            proofA.message["syncRevision"] as? Int64
        )
        XCTAssertEqual(proofRetry.message["language"] as? String, proofA.message["language"] as? String)
        XCTAssertEqual(
            proofRetry.message["exercises"] as? [String],
            proofA.message["exercises"] as? [String]
        )

        // A cross-device claim is rejected before any binding marker changes.
        var crossDeviceRequest = syncRequest(claiming: [
            "bindingVersion": GarminPhoneWorkoutParser.bindingVersion,
            "accountBinding": bindingB,
            "deviceBinding": deviceBinding,
            "pairingGeneration": generationB
        ])
        crossDeviceRequest["deviceBinding"] = "99999999-2222-3333-4444-555555555555"
        service.receivedMessage(crossDeviceRequest, from: proofRetry.app)
        try? await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(transport.sent.count, 2)
        XCTAssertEqual(service.devices.first?.linkedToAnotherAccount, false)

        // A same-device foreign claim is untrusted: it sends nothing and only
        // offers the user-confirmed relink.
        service.receivedMessage(
            syncRequest(claiming: [
                "bindingVersion": GarminPhoneWorkoutParser.bindingVersion,
                "accountBinding": bindingB,
                "deviceBinding": deviceBinding,
                "pairingGeneration": generationB
            ]),
            from: proofRetry.app
        )
        try? await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(transport.sent.count, 2)
        XCTAssertEqual(transport.sent.last?.message["resetWorkout"] as? Bool, false)
        XCTAssertEqual(service.devices.first?.linkedToAnotherAccount, true)

        // The exact acknowledgement of the proof still wins: the watch is ours.
        service.receivedMessage(
            syncAcknowledgement(for: proofRetry.message),
            from: proofRetry.app
        )
        let ordinaryASent = await waitUntil { transport.sent.count == 3 }
        XCTAssertTrue(ordinaryASent)
        XCTAssertEqual(service.devices.first?.linkedToAnotherAccount, false)
        XCTAssertEqual(transport.sent[2].message["resetWorkout"] as? Bool, false)
        XCTAssertNotEqual(
            transport.sent[2].message["syncId"] as? String,
            proofA.message["syncId"] as? String
        )

        // B connects with a proof, confirms the relink, and the ACK of that
        // explicit reset is lost after the watch may already have applied it.
        try auth.installSessionForTesting(accountB)
        let accountBActivated = await waitUntil { service.devices.isEmpty }
        XCTAssertTrue(accountBActivated)
        let storeB = try WorkoutStore(
            accountStorageKey: accountB.storageKey,
            directoryURL: try temporaryDirectory(named: "garmin-legacy-b")
        )
        service.bind(workoutStore: storeB)
        transport.selectionResponse = [device]
        service.selectDevices()
        XCTAssertTrue(
            service.handleOpenURL(URL(string: "com.setforge.gymapp.ios://devices")!)
        )
        let proofBSent = await waitUntil { transport.sent.count == 4 }
        XCTAssertTrue(proofBSent)
        XCTAssertEqual(transport.sent[3].message["accountBinding"] as? String, bindingB)
        XCTAssertEqual(transport.sent[3].message["resetWorkout"] as? Bool, false)
        XCTAssertEqual(service.devices.first?.linkedToAnotherAccount, true)
        service.confirmReset(deviceID: deviceBinding)
        let resetBSent = await waitUntil { transport.sent.count == 5 }
        XCTAssertTrue(resetBSent)
        let resetB = transport.sent[4]
        XCTAssertEqual(resetB.message["accountBinding"] as? String, bindingB)
        XCTAssertEqual(resetB.message["resetWorkout"] as? Bool, true)

        // Returning to A cannot assume either that B applied or that it did not.
        // It sends a preserving proof first; a B claim from this physical watch
        // only offers the relink, and the user's confirmation stages the reset.
        try auth.installSessionForTesting(accountA)
        try? await Task.sleep(for: .milliseconds(50))
        service.bind(workoutStore: storeA)
        let ambiguousAProofSent = await waitUntil { transport.sent.count >= 6 }
        guard ambiguousAProofSent, let ambiguousAProof = transport.sent.last else {
            XCTFail("Returning to A did not send a preserving ownership proof")
            return
        }
        XCTAssertEqual(ambiguousAProof.message["accountBinding"] as? String, bindingA)
        XCTAssertEqual(ambiguousAProof.message["resetWorkout"] as? Bool, false)
        let proofScope = Data(
            "\(bindingA)\u{0}\(deviceBinding)\u{0}\(generationA)".utf8
        ).garminTestSHA256Hex
        let resetAuthorizationKey = "garmin-phone-reset-authorization.v1.\(proofScope)"
        XCTAssertNotNil(defaults.data(forKey: resetAuthorizationKey))

        var staleBClaim = syncRequest(claiming: resetB.message)
        staleBClaim["pairingGeneration"] = String(repeating: "e", count: 64)
        let beforeStaleBClaim = transport.sent.count
        service.receivedMessage(staleBClaim, from: ambiguousAProof.app)
        try? await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(transport.sent.count, beforeStaleBClaim)
        XCTAssertEqual(transport.sent.last?.message["resetWorkout"] as? Bool, false)
        XCTAssertNotNil(defaults.data(forKey: resetAuthorizationKey))

        service.receivedMessage(
            syncRequest(claiming: resetB.message),
            from: ambiguousAProof.app
        )
        let relinkToAOffered = await waitUntil {
            service.devices.first?.linkedToAnotherAccount == true
        }
        XCTAssertTrue(relinkToAOffered)
        try? await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(transport.sent.count, beforeStaleBClaim)
        service.confirmReset(deviceID: deviceBinding)
        let explicitResetASent = await waitUntil { transport.sent.count > beforeStaleBClaim }
        guard explicitResetASent, let explicitResetA = transport.sent.last?.message else {
            XCTFail("The confirmed relink did not stage an explicit reset to A")
            return
        }
        XCTAssertEqual(explicitResetA["accountBinding"] as? String, bindingA)
        XCTAssertEqual(explicitResetA["resetWorkout"] as? Bool, true)
        XCTAssertNil(defaults.data(forKey: resetAuthorizationKey))
        XCTAssertGreaterThan(
            try XCTUnwrap(explicitResetA["syncRevision"] as? Int64),
            try XCTUnwrap(resetB.message["syncRevision"] as? Int64)
        )
    }

    func testGarminPhoneMissingCompletionTimesOutAndAccountReactivationUnblocksDevice() async throws {
        let defaults = temporaryDefaults(named: "garmin-phone-timeout")
        let auth = AuthService(keychain: InMemoryKeychainStore(), defaults: defaults)
        let accountA = AppAccountSession.local(
            id: "00000000-0000-4000-8000-000000000401",
            displayName: "Account A"
        )
        try auth.installSessionForTesting(accountA)
        let storeA = try WorkoutStore(
            accountStorageKey: accountA.storageKey,
            directoryURL: try temporaryDirectory(named: "garmin-timeout-a")
        )
        let transport = FakeGarminPhoneConnectIQTransport()
        transport.sendCompletionResult = nil
        let deviceID = UUID(uuidString: "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee")!
        let device = try XCTUnwrap(
            IQDevice(id: deviceID, modelName: "Venu 3", friendlyName: "Timeout Watch")
        )
        transport.selectionResponse = [device]
        transport.statuses[deviceID] = .connected
        let service = GarminPhoneSyncService(
            auth: auth,
            defaults: defaults,
            connectIQ: transport,
            syncDeliveryTimeout: .milliseconds(20)
        )
        service.bind(workoutStore: storeA)
        service.selectDevices()
        XCTAssertTrue(
            service.handleOpenURL(URL(string: "com.setforge.gymapp.ios://devices")!)
        )
        let initialSend = await waitUntil { transport.sent.count == 1 }
        XCTAssertTrue(initialSend)
        let first = transport.sent[0].message

        try? await Task.sleep(for: .milliseconds(50))
        service.deviceStatusChanged(device, status: .connected)
        let retryAfterTimeout = await waitUntil { transport.sent.count == 2 }
        XCTAssertTrue(retryAfterTimeout)
        XCTAssertEqual(transport.sent[1].message["syncId"] as? String, first["syncId"] as? String)
        XCTAssertEqual(
            transport.sent[1].message["syncRevision"] as? Int64,
            first["syncRevision"] as? Int64
        )

        // Reactivation must also cancel an in-flight attempt whose SDK callback
        // never arrives, so the same physical device is not wedged for the next account.
        let accountB = AppAccountSession.local(
            id: "00000000-0000-4000-8000-000000000402",
            displayName: "Account B"
        )
        try auth.installSessionForTesting(accountB)
        let accountActivated = await waitUntil { service.devices.isEmpty }
        XCTAssertTrue(accountActivated)
        let storeB = try WorkoutStore(
            accountStorageKey: accountB.storageKey,
            directoryURL: try temporaryDirectory(named: "garmin-timeout-b")
        )
        service.bind(workoutStore: storeB)
        transport.sendCompletionResult = true
        transport.selectionResponse = [device]
        service.selectDevices()
        XCTAssertTrue(
            service.handleOpenURL(URL(string: "com.setforge.gymapp.ios://devices")!)
        )
        let accountBTransitionSent = await waitUntil { transport.sent.count == 3 }
        XCTAssertTrue(accountBTransitionSent)
        // The missing A completion makes the physical owner ambiguous. B first
        // sends a preserving proof; a request claiming A then only offers the
        // relink, and the user's confirmation stages the explicit reset for B.
        XCTAssertEqual(transport.sent[2].message["resetWorkout"] as? Bool, false)
        XCTAssertNotEqual(
            transport.sent[2].message["accountBinding"] as? String,
            first["accountBinding"] as? String
        )
        service.receivedMessage(
            syncRequest(claiming: first),
            from: transport.sent[2].app
        )
        let relinkOffered = await waitUntil {
            service.devices.first?.linkedToAnotherAccount == true
        }
        XCTAssertTrue(relinkOffered)
        try? await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(transport.sent.count, 3)
        service.confirmReset(deviceID: deviceID.uuidString.lowercased())
        let explicitBTransitionSent = await waitUntil { transport.sent.count == 4 }
        XCTAssertTrue(explicitBTransitionSent)
        XCTAssertEqual(transport.sent[3].message["resetWorkout"] as? Bool, true)
        XCTAssertEqual(
            transport.sent[3].message["accountBinding"] as? String,
            transport.sent[2].message["accountBinding"] as? String
        )
    }

    func testGarminPhonePlanSurvivesOfflineHandshakeRetryAndAcknowledgement() async throws {
        let defaults = temporaryDefaults(named: "garmin-phone-plan")
        let auth = AuthService(keychain: InMemoryKeychainStore(), defaults: defaults)
        let account = AppAccountSession.local(id: "00000000-0000-4000-8000-000000000211", displayName: "Plan test")
        try auth.installSessionForTesting(account)
        let store = try WorkoutStore(accountStorageKey: account.storageKey,
            directoryURL: try temporaryDirectory(named: "phone-plan-workouts"))
        _ = try store.addExercise(name: "Catalog exercise")
        let directory = try temporaryDirectory(named: "phone-plan-deliveries")
        let planStore = GarminPhonePlanStore(root: directory)
        let transport = FakeGarminPhoneConnectIQTransport()
        let id = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!
        let device = try XCTUnwrap(IQDevice(id: id, modelName: "Forerunner 55", friendlyName: "Plan watch"))
        transport.selectionResponse = [device]
        transport.statuses[id] = .notConnected
        let service = GarminPhoneSyncService(auth: auth, defaults: defaults, connectIQ: transport, planStore: planStore)
        service.bind(workoutStore: store)
        service.selectDevices()
        XCTAssertTrue(service.handleOpenURL(URL(string: "com.setforge.gymapp.ios://devices")!))
        let plan = GarminWorkoutPlan(source: "gymapp-ios", version: 1, title: "Plan test",
            createdAt: "2026-09-08T10:00:00.000Z", startedAt: "2026-09-08T10:00:00.000Z", note: "",
            exercises: [.init(name: "Жим штанги", sets: [.init(weight: 52.5, reps: 9, orderIndex: 0),
                .init(weight: 55, reps: 8, orderIndex: 1)]),
                .init(name: "Тяга блока", sets: [.init(weight: 40, reps: 12, orderIndex: 0)])])
        try service.queuePlan(plan, deviceID: id.uuidString)
        XCTAssertTrue(transport.sent.isEmpty)
        transport.statuses[id] = .connected
        service.deviceStatusChanged(device, status: .connected)
        let handshakeSent = await waitUntil { transport.sent.count == 1 }
        XCTAssertTrue(handshakeSent)
        let handshake = try XCTUnwrap(transport.sent.first)
        XCTAssertEqual(handshake.message["resetWorkout"] as? Bool, false)
        XCTAssertEqual(handshake.message["planNames"] as? [String], [])
        service.receivedMessage(syncAcknowledgement(for: handshake.message), from: handshake.app)
        let planSent = await waitUntil { transport.sent.count == 2 }
        XCTAssertTrue(planSent)
        let delivery = try XCTUnwrap(transport.sent.last)
        XCTAssertEqual(delivery.message["planNames"] as? [String], ["Zhym shtangy", "Zhym shtangy", "Tyaga bloka"])
        XCTAssertEqual(delivery.message["planWeights"] as? [Double], [52.5, 55, 40])
        XCTAssertEqual(delivery.message["planReps"] as? [Int], [9, 8, 12])
        XCTAssertGreaterThan(try XCTUnwrap(delivery.message["syncRevision"] as? Int64),
            try XCTUnwrap(handshake.message["syncRevision"] as? Int64))
        let binding = GarminPhoneBinding(account: try XCTUnwrap(delivery.message["accountBinding"] as? String),
            device: try XCTUnwrap(delivery.message["deviceBinding"] as? String),
            pairingGeneration: try XCTUnwrap(delivery.message["pairingGeneration"] as? String))
        let freshStore = GarminPhonePlanStore(root: directory)
        XCTAssertEqual(try freshStore.load(account: account.storageKey, binding: binding)?.acknowledged, false)
        // SDK delivery alone is not a watch acknowledgement; an unrelated ACK is ignored.
        var wrongAck = syncAcknowledgement(for: delivery.message)
        wrongAck["syncId"] = "wrong-plan"
        service.receivedMessage(wrongAck, from: delivery.app)
        try? await Task.sleep(for: .milliseconds(30))
        XCTAssertEqual(try freshStore.load(account: account.storageKey, binding: binding)?.acknowledged, false)
        service.deviceStatusChanged(device, status: .connected)
        let retrySent = await waitUntil { transport.sent.count == 3 }
        XCTAssertTrue(retrySent)
        XCTAssertEqual(transport.sent.last?.message["syncId"] as? String, delivery.message["syncId"] as? String)
        XCTAssertEqual(transport.sent.last?.message["syncRevision"] as? Int64, delivery.message["syncRevision"] as? Int64)
        service.receivedMessage(syncAcknowledgement(for: delivery.message), from: delivery.app)
        let acknowledged = await waitUntil { (try? freshStore.load(account: account.storageKey, binding: binding)?.acknowledged) == true }
        XCTAssertTrue(acknowledged)
        service.deviceStatusChanged(device, status: .connected)
        let reconnectSent = await waitUntil { transport.sent.count == 4 }
        XCTAssertTrue(reconnectSent)
        XCTAssertEqual(transport.sent.last?.message["planNames"] as? [String], ["Zhym shtangy", "Zhym shtangy", "Tyaga bloka"])
        let anotherGeneration = GarminPhoneBinding(account: binding.account, device: binding.device,
            pairingGeneration: String(repeating: "c", count: 64))
        XCTAssertNil(try freshStore.load(account: account.storageKey, binding: anotherGeneration))
        XCTAssertNil(try freshStore.load(account: "another-account", binding: binding))
        service.clearLocalData(storageKey: account.storageKey)
        XCTAssertNil(try freshStore.load(account: account.storageKey, binding: binding))
    }

    func testGarminConnectSendsPairingSyncImmediatelyAndShowsPairedOnlyAfterAcknowledgement() async throws {
        let defaults = temporaryDefaults(named: "garmin-phone-connect-flow")
        let auth = AuthService(keychain: InMemoryKeychainStore(), defaults: defaults)
        let account = AppAccountSession.local(id: "00000000-0000-4000-8000-000000000221", displayName: "Connect flow")
        try auth.installSessionForTesting(account)
        let store = try WorkoutStore(accountStorageKey: account.storageKey,
            directoryURL: try temporaryDirectory(named: "connect-flow-workouts"))
        _ = try store.addExercise(name: "Connect exercise")
        let planStore = GarminPhonePlanStore(root: try temporaryDirectory(named: "connect-flow-deliveries"))
        let transport = FakeGarminPhoneConnectIQTransport()
        let id = UUID(uuidString: "11111111-2222-3333-4444-555555555577")!
        let device = try XCTUnwrap(IQDevice(id: id, modelName: "Venu 3", friendlyName: "Flow watch"))
        transport.selectionResponse = [device]
        transport.statuses[id] = .connected
        let service = GarminPhoneSyncService(auth: auth, defaults: defaults, connectIQ: transport, planStore: planStore)
        service.bind(workoutStore: store)
        XCTAssertFalse(service.isConnecting)

        service.selectDevices()
        XCTAssertTrue(service.handleOpenURL(URL(string: "com.setforge.gymapp.ios://devices")!))
        // The pairing sync goes out right away, without syncing a plan first.
        let handshakeSent = await waitUntil { transport.sent.count == 1 }
        XCTAssertTrue(handshakeSent)
        XCTAssertTrue(service.isConnecting)
        XCTAssertEqual(service.devices.map(\.paired), [false])
        let handshake = try XCTUnwrap(transport.sent.first)
        XCTAssertEqual(handshake.message["type"] as? String, "sync")
        XCTAssertEqual(handshake.message["planNames"] as? [String], [])

        service.receivedMessage(syncAcknowledgement(for: handshake.message), from: handshake.app)
        let ordinarySent = await waitUntil { transport.sent.count == 2 }
        XCTAssertTrue(ordinarySent)
        XCTAssertEqual(transport.sent.last?.message["resetWorkout"] as? Bool, false)
        XCTAssertEqual(service.devices.map(\.paired), [true])
        XCTAssertFalse(service.isConnecting)
        XCTAssertFalse(service.statusIsError)
    }

    func testGarminReconnectOfPairedWatchSendsCachedPlanWithoutReset() async throws {
        let defaults = temporaryDefaults(named: "garmin-phone-reconnect-plan")
        let auth = AuthService(keychain: InMemoryKeychainStore(), defaults: defaults)
        let account = AppAccountSession.local(id: "00000000-0000-4000-8000-000000000222", displayName: "Reconnect")
        try auth.installSessionForTesting(account)
        let store = try WorkoutStore(accountStorageKey: account.storageKey,
            directoryURL: try temporaryDirectory(named: "reconnect-workouts"))
        _ = try store.addExercise(name: "Reconnect exercise")
        let planStore = GarminPhonePlanStore(root: try temporaryDirectory(named: "reconnect-deliveries"))
        let transport = FakeGarminPhoneConnectIQTransport()
        let id = UUID(uuidString: "11111111-2222-3333-4444-555555555578")!
        let device = try XCTUnwrap(IQDevice(id: id, modelName: "Venu 3", friendlyName: "Reconnect watch"))
        transport.selectionResponse = [device]
        transport.statuses[id] = .connected
        let service = GarminPhoneSyncService(auth: auth, defaults: defaults, connectIQ: transport, planStore: planStore)
        service.bind(workoutStore: store)
        service.selectDevices()
        XCTAssertTrue(service.handleOpenURL(URL(string: "com.setforge.gymapp.ios://devices")!))
        let handshakeSent = await waitUntil { transport.sent.count == 1 }
        XCTAssertTrue(handshakeSent)
        service.receivedMessage(syncAcknowledgement(for: transport.sent[0].message), from: transport.sent[0].app)
        let ordinarySent = await waitUntil { transport.sent.count == 2 }
        XCTAssertTrue(ordinarySent)
        let plan = GarminWorkoutPlan(source: "gymapp-ios", version: 1, title: "Plan",
            createdAt: "2026-09-08T10:00:00.000Z", startedAt: "2026-09-08T10:00:00.000Z", note: "",
            exercises: [.init(name: "Bench press", sets: [.init(weight: 60, reps: 8, orderIndex: 0)])])
        try service.queuePlan(plan, deviceID: id.uuidString)
        let planSent = await waitUntil { transport.sent.count == 3 }
        XCTAssertTrue(planSent)
        XCTAssertEqual(transport.sent.last?.message["planNames"] as? [String], ["Bench Press"])
        // Let the plan send's completion settle before connecting again.
        try? await Task.sleep(for: .milliseconds(80))

        // Connecting again keeps the confirmed binding: the next pairing sync
        // carries the cached plan and never resets the watch.
        let beforeReconnect = transport.sent.count
        service.selectDevices()
        XCTAssertTrue(service.handleOpenURL(URL(string: "com.setforge.gymapp.ios://devices")!))
        let reconnectSent = await waitUntil { transport.sent.count > beforeReconnect }
        XCTAssertTrue(reconnectSent)
        let reconnect = try XCTUnwrap(transport.sent.last)
        XCTAssertEqual(reconnect.message["resetWorkout"] as? Bool, false)
        XCTAssertEqual(reconnect.message["planNames"] as? [String], ["Bench Press"])
        XCTAssertEqual(service.devices.map(\.paired), [true])
        XCTAssertFalse(service.isConnecting)
    }

    func testGarminConnectToUnreachableWatchFailsWithRetryGuidanceInEveryLanguage() async throws {
        let defaults = temporaryDefaults(named: "garmin-phone-connect-timeout")
        let auth = AuthService(keychain: InMemoryKeychainStore(), defaults: defaults)
        let account = AppAccountSession.local(id: "00000000-0000-4000-8000-000000000223", displayName: "Timeout")
        try auth.installSessionForTesting(account)
        let store = try WorkoutStore(accountStorageKey: account.storageKey,
            directoryURL: try temporaryDirectory(named: "connect-timeout-workouts"))
        _ = try store.addExercise(name: "Timeout exercise")
        let transport = FakeGarminPhoneConnectIQTransport()
        let id = UUID(uuidString: "11111111-2222-3333-4444-555555555579")!
        let device = try XCTUnwrap(IQDevice(id: id, modelName: "Venu 3", friendlyName: "Silent watch"))
        transport.selectionResponse = [device]
        transport.statuses[id] = .notConnected
        defaults.set(AppLanguage.ukrainian.rawValue, forKey: "app-language")
        let service = GarminPhoneSyncService(
            auth: auth, defaults: defaults, connectIQ: transport,
            connectingTimeout: .milliseconds(60)
        )
        // Let the initial session activation settle before connecting.
        try? await Task.sleep(for: .milliseconds(30))
        service.bind(workoutStore: store)
        service.selectDevices()
        XCTAssertTrue(service.handleOpenURL(URL(string: "com.setforge.gymapp.ios://devices")!))
        XCTAssertTrue(service.isConnecting)
        let failed = await waitUntil { !service.isConnecting }
        XCTAssertTrue(failed)
        XCTAssertTrue(service.statusIsError)
        XCTAssertEqual(
            service.statusMessage,
            "Не вдалося підключити. Відкрийте застосунок на годиннику й повторіть."
        )
        XCTAssertEqual(service.devices.map(\.paired), [false])
    }

    func testGarminCyrillicCustomExerciseRoundTripsThroughLatinWatchNames() async throws {
        let defaults = temporaryDefaults(named: "garmin-latin-round-trip")
        let auth = AuthService(keychain: InMemoryKeychainStore(), defaults: defaults)
        let account = AppAccountSession.local(id: "00000000-0000-4000-8000-000000000212", displayName: "Latin test")
        try auth.installSessionForTesting(account)
        let store = try WorkoutStore(accountStorageKey: account.storageKey,
            directoryURL: try temporaryDirectory(named: "latin-round-trip-workouts"))
        let custom = try store.addExercise(name: "Жим лёжа")
        let transport = FakeGarminPhoneConnectIQTransport()
        let id = UUID(uuidString: "11111111-2222-3333-4444-555555555556")!
        let device = try XCTUnwrap(IQDevice(id: id, modelName: "Forerunner 55", friendlyName: "Latin watch"))
        transport.selectionResponse = [device]
        transport.statuses[id] = .notConnected
        let service = GarminPhoneSyncService(auth: auth, defaults: defaults, connectIQ: transport,
            planStore: GarminPhonePlanStore(root: try temporaryDirectory(named: "latin-round-trip-plans")))
        service.bind(workoutStore: store)
        service.selectDevices()
        XCTAssertTrue(service.handleOpenURL(URL(string: "com.setforge.gymapp.ios://devices")!))
        let plan = GarminWorkoutPlan(source: "gymapp-ios", version: 1, title: "Latin",
            createdAt: "2026-09-08T10:00:00.000Z", startedAt: "2026-09-08T10:00:00.000Z", note: "",
            exercises: [.init(name: "Жим лёжа", sets: [.init(weight: 80, reps: 8, orderIndex: 0)])])
        try service.queuePlan(plan, deviceID: id.uuidString)
        transport.statuses[id] = .connected
        service.deviceStatusChanged(device, status: .connected)
        let handshakeSent = await waitUntil { transport.sent.count == 1 }
        XCTAssertTrue(handshakeSent)
        let handshake = try XCTUnwrap(transport.sent.first)
        XCTAssertEqual(handshake.message["language"] as? String, "en")
        service.receivedMessage(syncAcknowledgement(for: handshake.message), from: handshake.app)
        let planSent = await waitUntil { transport.sent.count == 2 }
        XCTAssertTrue(planSent)
        let delivery = try XCTUnwrap(transport.sent.last)
        XCTAssertEqual(delivery.message["language"] as? String, "en")
        XCTAssertEqual(delivery.message["planNames"] as? [String], ["Zhym lyozha"])
        XCTAssertEqual(delivery.message["exercises"] as? [String], ["Zhym lyozha"])

        // The watch echoes the Latin name; the import must land on the same Cyrillic exercise.
        let workout: [String: Any] = [
            "type": "create_workout",
            "bindingVersion": 2,
            "accountBinding": try XCTUnwrap(delivery.message["accountBinding"] as? String),
            "deviceBinding": try XCTUnwrap(delivery.message["deviceBinding"] as? String),
            "pairingGeneration": try XCTUnwrap(delivery.message["pairingGeneration"] as? String),
            "requestId": "latin-round-trip-1234567890",
            "startedAtSeconds": Int(Date().timeIntervalSince1970) - 60,
            "sets": [["exerciseName": "Zhym lyozha", "weight": 80.0, "reps": 8]]
        ]
        service.receivedMessage(workout, from: delivery.app)
        let imported = await waitUntil { !store.workouts.isEmpty }
        XCTAssertTrue(imported)
        XCTAssertEqual(store.workouts.first?.exercises.map(\.exerciseID), [custom.id])
        XCTAssertEqual(store.exercises.map(\.name), ["Жим лёжа"])
    }

    func testGarminLateFreeActivityCoveredByAPhoneWorkoutIsAckedWithoutBeingStored() async throws {
        let defaults = temporaryDefaults(named: "garmin-late-covered")
        let auth = AuthService(keychain: InMemoryKeychainStore(), defaults: defaults)
        let account = AppAccountSession.local(id: "00000000-0000-4000-8000-000000000214", displayName: "Late")
        try auth.installSessionForTesting(account)
        let store = try WorkoutStore(accountStorageKey: account.storageKey,
            directoryURL: try temporaryDirectory(named: "garmin-late-covered-workouts"))
        _ = try store.addExercise(name: "Squat")
        let transport = FakeGarminPhoneConnectIQTransport()
        let id = UUID(uuidString: "11111111-2222-3333-4444-555555555558")!
        let device = try XCTUnwrap(IQDevice(id: id, modelName: "Forerunner 55", friendlyName: "Late watch"))
        transport.selectionResponse = [device]
        transport.statuses[id] = .notConnected
        let service = GarminPhoneSyncService(auth: auth, defaults: defaults, connectIQ: transport,
            planStore: GarminPhonePlanStore(root: try temporaryDirectory(named: "garmin-late-covered-plans")))
        service.bind(workoutStore: store)
        service.selectDevices()
        XCTAssertTrue(service.handleOpenURL(URL(string: "com.setforge.gymapp.ios://devices")!))
        let plan = GarminWorkoutPlan(source: "gymapp-ios", version: 1, title: "Late",
            createdAt: "2026-09-08T10:00:00.000Z", startedAt: "2026-09-08T10:00:00.000Z", note: "",
            exercises: [.init(name: "Squat", sets: [.init(weight: 100, reps: 5, orderIndex: 0)])])
        try service.queuePlan(plan, deviceID: id.uuidString)
        transport.statuses[id] = .connected
        service.deviceStatusChanged(device, status: .connected)
        let handshakeSent = await waitUntil { transport.sent.count == 1 }
        XCTAssertTrue(handshakeSent)
        let handshake = try XCTUnwrap(transport.sent.first)
        service.receivedMessage(syncAcknowledgement(for: handshake.message), from: handshake.app)
        let planSent = await waitUntil { transport.sent.count == 2 }
        XCTAssertTrue(planSent)
        let delivery = try XCTUnwrap(transport.sent.last)

        // The phone workout with sets was saved first; the watch's free activity covers it.
        let start = Int(Date().timeIntervalSince1970) - 3_600
        let phone = try XCTUnwrap(store.createWorkout(
            date: Date(timeIntervalSince1970: TimeInterval(start + 60)),
            namedSets: [NamedWorkoutSetDraft(exerciseName: "Squat", weight: 100, reps: 5)],
            durationSeconds: 1_500
        ))
        let free: [String: Any] = [
            "type": "create_workout",
            "bindingVersion": 2,
            "workoutMode": "free",
            "accountBinding": try XCTUnwrap(delivery.message["accountBinding"] as? String),
            "deviceBinding": try XCTUnwrap(delivery.message["deviceBinding"] as? String),
            "pairingGeneration": try XCTUnwrap(delivery.message["pairingGeneration"] as? String),
            "requestId": "late-covered-free-1234567890",
            "startedAtSeconds": start,
            "durationSeconds": 1_800,
            "gymCalories": 150.0,
            "sets": [] as [Any]
        ]
        func acks() -> Int {
            transport.sent.filter {
                $0.message["type"] as? String == "ack" &&
                    $0.message["requestId"] as? String == "late-covered-free-1234567890"
            }.count
        }
        service.receivedMessage(free, from: delivery.app)
        let acked = await waitUntil { acks() == 1 }
        XCTAssertTrue(acked, "the watch gets the normal positive ack")
        XCTAssertEqual(store.workouts.map(\.id), [phone.id])
        XCTAssertTrue(store.activityOnlyCloudItems.isEmpty)

        // Replay: the committed receipt answers again, still nothing stored.
        service.receivedMessage(free, from: delivery.app)
        let reacked = await waitUntil { acks() == 2 }
        XCTAssertTrue(reacked)
        XCTAssertEqual(store.workouts.map(\.id), [phone.id])

        // A sets workout that differs from the phone workout is kept.
        var different = free
        different["workoutMode"] = "planned"
        different["requestId"] = "late-different-sets-1234567890"
        different["sets"] = [["exerciseName": "Squat", "weight": 100.0, "reps": 6]]
        service.receivedMessage(different, from: delivery.app)
        let stored = await waitUntil { store.workouts.count == 2 }
        XCTAssertTrue(stored, "a workout that differs is never dropped")
    }

    func testGarminStoredCyrillicDeliveryIsResentOnceAsLatinAfterUpgrade() async throws {
        let defaults = temporaryDefaults(named: "garmin-latin-upgrade-resend")
        let auth = AuthService(keychain: InMemoryKeychainStore(), defaults: defaults)
        let account = AppAccountSession.local(id: "00000000-0000-4000-8000-000000000213", displayName: "Latin upgrade")
        try auth.installSessionForTesting(account)
        let store = try WorkoutStore(accountStorageKey: account.storageKey,
            directoryURL: try temporaryDirectory(named: "latin-upgrade-workouts"))
        _ = try store.addExercise(name: "Жим лёжа")
        let transport = FakeGarminPhoneConnectIQTransport()
        let id = UUID(uuidString: "11111111-2222-3333-4444-555555555557")!
        let device = try XCTUnwrap(IQDevice(id: id, modelName: "Forerunner 55", friendlyName: "Upgrade watch"))
        transport.selectionResponse = [device]
        transport.statuses[id] = .notConnected
        let planStore = GarminPhonePlanStore(root: try temporaryDirectory(named: "latin-upgrade-plans"))
        let service = GarminPhoneSyncService(auth: auth, defaults: defaults, connectIQ: transport, planStore: planStore)
        service.bind(workoutStore: store)
        service.selectDevices()
        XCTAssertTrue(service.handleOpenURL(URL(string: "com.setforge.gymapp.ios://devices")!))
        let plan = GarminWorkoutPlan(source: "gymapp-ios", version: 1, title: "Latin",
            createdAt: "2026-09-08T10:00:00.000Z", startedAt: "2026-09-08T10:00:00.000Z", note: "",
            exercises: [.init(name: "Жим лёжа", sets: [.init(weight: 80, reps: 8, orderIndex: 0)])])
        try service.queuePlan(plan, deviceID: id.uuidString)
        transport.statuses[id] = .connected
        service.deviceStatusChanged(device, status: .connected)
        let handshakeSent = await waitUntil { transport.sent.count == 1 }
        XCTAssertTrue(handshakeSent)
        let handshake = try XCTUnwrap(transport.sent.first)
        service.receivedMessage(syncAcknowledgement(for: handshake.message), from: handshake.app)
        let planSent = await waitUntil { transport.sent.count == 2 }
        XCTAssertTrue(planSent)
        let sent = try XCTUnwrap(transport.sent.last)
        service.receivedMessage(syncAcknowledgement(for: sent.message), from: sent.app)
        let binding = GarminPhoneBinding(
            account: try XCTUnwrap(sent.message["accountBinding"] as? String),
            device: try XCTUnwrap(sent.message["deviceBinding"] as? String),
            pairingGeneration: try XCTUnwrap(sent.message["pairingGeneration"] as? String))
        let acknowledged = try XCTUnwrap(try planStore.load(account: account.storageKey, binding: binding))
        XCTAssertEqual(acknowledged.sets.map(\.exerciseName), ["Zhym lyozha"])

        // What an older app version left on disk: an acknowledged Cyrillic delivery in the app language.
        let legacy = GarminPhonePlanDelivery(version: 1, binding: binding, syncID: UUID().uuidString.lowercased(),
            revision: acknowledged.revision, language: "ru",
            sets: [NamedWorkoutSetDraft(exerciseName: "Жим лёжа", weight: 80, reps: 8)],
            exercises: ["Жим лёжа"], acknowledged: true)
        try planStore.save(legacy, account: account.storageKey)
        XCTAssertEqual(try planStore.load(account: account.storageKey, binding: binding)?.language, "ru")

        // The watch asks for a sync again after the update: the stored plan must go out once as English/Latin.
        let before = transport.sent.count
        let request: [String: Any] = [
            "type": "request_sync",
            "bindingVersion": GarminPhoneWorkoutParser.bindingVersion,
            "requestId": "request-11111111-2222-3333-4444-555555555557",
            "accountBinding": binding.account,
            "deviceBinding": binding.device,
            "pairingGeneration": binding.pairingGeneration,
            "status": "SYNC REQ"
        ]
        service.receivedMessage(request, from: sent.app)
        let resent = await waitUntil { transport.sent.count == before + 1 }
        XCTAssertTrue(resent)
        let resend = try XCTUnwrap(transport.sent.last)
        XCTAssertEqual(resend.message["language"] as? String, "en")
        XCTAssertEqual(resend.message["planNames"] as? [String], ["Zhym lyozha"])
        XCTAssertEqual(resend.message["exercises"] as? [String], ["Zhym lyozha"])
        XCTAssertGreaterThan((resend.message["syncRevision"] as? NSNumber)?.int64Value ?? 0, legacy.revision)
        let stored = try XCTUnwrap(try planStore.load(account: account.storageKey, binding: binding))
        XCTAssertEqual(stored.language, "en")
        XCTAssertEqual(stored.sets.map(\.exerciseName), ["Zhym lyozha"])
        XCTAssertFalse(stored.acknowledged)
    }

    func testGarminLiteWatchMarkersBindingOnlyPayloadAndNonLiteUnchanged() throws {
        let binding = GarminPhoneBinding(
            account: String(repeating: "a", count: 64),
            device: "11111111-2222-3333-4444-555555555555",
            pairingGeneration: String(repeating: "b", count: 64)
        )
        func request(version: String?) -> [String: Any] {
            var message: [String: Any] = [
                "type": "request_sync",
                "bindingVersion": GarminPhoneWorkoutParser.bindingVersion,
                "requestId": "request-11111111-2222-3333-4444-555555555555",
                "accountBinding": binding.account,
                "deviceBinding": binding.device,
                "pairingGeneration": binding.pairingGeneration,
                "status": "SYNC REQ"
            ]
            if let version { message["watchVersion"] = version }
            return message
        }
        let liteClaim = try XCTUnwrap(GarminPhoneSyncProtocol.syncRequestClaim(
            request(version: "2026.09.01.1200-lite"), sourceDeviceBinding: binding.device))
        XCTAssertTrue(liteClaim.lite)
        for version in [String?.none, "2026.08.01.1232", "lite", "2026-lite.1"] {
            let claim = try XCTUnwrap(GarminPhoneSyncProtocol.syncRequestClaim(
                request(version: version), sourceDeviceBinding: binding.device))
            XCTAssertFalse(claim.lite, "version \(version ?? "nil") must not be lite")
        }

        let plan = [NamedWorkoutSetDraft(exerciseName: "Squat", weight: 100, reps: 5)]
        let full = try XCTUnwrap(GarminPhoneSyncProtocol.syncPayload(
            binding: binding, syncID: "sync-11111111-2222-3333", revision: 7, language: "en",
            exercises: ["Squat", "Bench"], resetWorkout: false, plan: plan))
        XCTAssertEqual(full["planNames"] as? [String], ["Squat"])
        XCTAssertEqual(full["exercises"] as? [String], ["Squat", "Bench"])

        let lite = try XCTUnwrap(GarminPhoneSyncProtocol.syncPayload(
            binding: binding, syncID: "sync-11111111-2222-3333", revision: 7, language: "en",
            exercises: ["Squat", "Bench"], resetWorkout: false, plan: plan, bindingOnly: true))
        XCTAssertEqual(lite["planNames"] as? [String], [])
        XCTAssertEqual(lite["planWeights"] as? [Double], [])
        XCTAssertEqual(lite["planReps"] as? [Int], [])
        XCTAssertNil(lite["exercises"])
        // Everything except the plan columns and the catalog is identical.
        var comparableFull = full
        for key in ["planNames", "planWeights", "planReps", "exercises"] { comparableFull[key] = nil }
        var comparableLite = lite
        for key in ["planNames", "planWeights", "planReps"] { comparableLite[key] = nil }
        XCTAssertEqual(NSDictionary(dictionary: comparableLite), NSDictionary(dictionary: comparableFull))
        XCTAssertEqual(lite["type"] as? String, "sync")
        XCTAssertEqual(lite["accountBinding"] as? String, binding.account)
        XCTAssertEqual(lite["resetWorkout"] as? Bool, false)

        let liteReset = try XCTUnwrap(GarminPhoneSyncProtocol.syncPayload(
            binding: binding, syncID: "sync-11111111-2222-3333", revision: 8, language: "uk",
            exercises: [], resetWorkout: true, bindingOnly: true))
        XCTAssertEqual(liteReset["resetWorkout"] as? Bool, true)
        XCTAssertNil(liteReset["exercises"])

        let ack: [String: Any] = [
            "type": "sync_ack", "lite": 1, "applied": true
        ]
        XCTAssertTrue(GarminPhoneSyncProtocol.acknowledgementIsLite(ack))
        XCTAssertFalse(GarminPhoneSyncProtocol.acknowledgementIsLite(ack.merging(["lite": 0]) { _, v in v }))
        XCTAssertFalse(GarminPhoneSyncProtocol.acknowledgementIsLite(ack.merging(["lite": true]) { _, v in v }))
        XCTAssertFalse(GarminPhoneSyncProtocol.acknowledgementIsLite(ack.merging(["lite": "1"]) { _, v in v }))
        XCTAssertFalse(GarminPhoneSyncProtocol.acknowledgementIsLite(["type": "sync_ack", "applied": true]))
    }

    func testGarminLiteWatchFromRequestSyncGetsBindingOnlySyncAndNoPlan() async throws {
        let defaults = temporaryDefaults(named: "garmin-phone-lite-request")
        let auth = AuthService(keychain: InMemoryKeychainStore(), defaults: defaults)
        let account = AppAccountSession.local(id: "00000000-0000-4000-8000-000000000212", displayName: "Lite request")
        try auth.installSessionForTesting(account)
        let store = try WorkoutStore(accountStorageKey: account.storageKey,
            directoryURL: try temporaryDirectory(named: "phone-lite-request-workouts"))
        _ = try store.addExercise(name: "Catalog exercise")
        let directory = try temporaryDirectory(named: "phone-lite-request-deliveries")
        let planStore = GarminPhonePlanStore(root: directory)
        let transport = FakeGarminPhoneConnectIQTransport()
        let id = UUID(uuidString: "11111111-2222-3333-4444-555555555556")!
        let device = try XCTUnwrap(IQDevice(id: id, modelName: "Instinct 2", friendlyName: "Lite watch"))
        transport.selectionResponse = [device]
        transport.statuses[id] = .notConnected
        let service = GarminPhoneSyncService(auth: auth, defaults: defaults, connectIQ: transport, planStore: planStore)
        service.bind(workoutStore: store)
        service.selectDevices()
        XCTAssertTrue(service.handleOpenURL(URL(string: "com.setforge.gymapp.ios://devices")!))
        XCTAssertEqual(service.devices.first?.lite, false)
        // A plan saved before the watch identified itself must not be sent to it afterwards.
        let plan = GarminWorkoutPlan(source: "gymapp-ios", version: 1, title: "Plan test",
            createdAt: "2026-09-08T10:00:00.000Z", startedAt: "2026-09-08T10:00:00.000Z", note: "",
            exercises: [.init(name: "Squat", sets: [.init(weight: 52.5, reps: 9, orderIndex: 0)])])
        try service.queuePlan(plan, deviceID: id.uuidString)
        transport.statuses[id] = .connected
        service.deviceStatusChanged(device, status: .connected)
        let handshakeSent = await waitUntil { transport.sent.count == 1 }
        XCTAssertTrue(handshakeSent)
        var request = syncRequest(claiming: transport.sent[0].message)
        request["watchVersion"] = "2026.09.01.1200-lite"
        service.receivedMessage(request, from: transport.sent[0].app)
        let resent = await waitUntil { transport.sent.count == 2 }
        XCTAssertTrue(resent)
        XCTAssertEqual(service.devices.first?.lite, true)
        // The matching request confirms the preserving proof, so the next
        // message is already the ordinary binding-only sync: no reset, no plan.
        let binding = transport.sent[1].message
        XCTAssertEqual(binding["resetWorkout"] as? Bool, false)
        XCTAssertEqual(binding["planNames"] as? [String], [])
        XCTAssertEqual(binding["planWeights"] as? [Double], [])
        XCTAssertEqual(binding["planReps"] as? [Int], [])
        XCTAssertNil(binding["exercises"])
        XCTAssertEqual(
            binding["accountBinding"] as? String,
            transport.sent[0].message["accountBinding"] as? String
        )
        XCTAssertEqual(
            binding["pairingGeneration"] as? String,
            transport.sent[0].message["pairingGeneration"] as? String
        )
        XCTAssertEqual(service.devices.first?.paired, true)
        // Its acknowledgement must not release the saved plan either.
        service.receivedMessage(syncAcknowledgement(for: binding), from: transport.sent[1].app)
        try? await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(transport.sent.count, 2)
        // The lite mark is not shown as a delivered plan.
        XCTAssertNotEqual(service.planDeliveryMessages[id.uuidString.lowercased()],
            gymText("Plan received by the watch.", "Годинник отримав план.", "Часы получили план.",
                languageCode: gymCurrentLanguageCode()))
    }

    func testGarminLiteAcknowledgementMarksWatchAndPlanDeliveryIsRefused() async throws {
        let defaults = temporaryDefaults(named: "garmin-phone-lite-ack")
        let auth = AuthService(keychain: InMemoryKeychainStore(), defaults: defaults)
        let account = AppAccountSession.local(id: "00000000-0000-4000-8000-000000000213", displayName: "Lite ack")
        try auth.installSessionForTesting(account)
        let store = try WorkoutStore(accountStorageKey: account.storageKey,
            directoryURL: try temporaryDirectory(named: "phone-lite-ack-workouts"))
        _ = try store.addExercise(name: "Catalog exercise")
        let directory = try temporaryDirectory(named: "phone-lite-ack-deliveries")
        let planStore = GarminPhonePlanStore(root: directory)
        let transport = FakeGarminPhoneConnectIQTransport()
        let id = UUID(uuidString: "11111111-2222-3333-4444-555555555557")!
        let device = try XCTUnwrap(IQDevice(id: id, modelName: "Instinct 2S", friendlyName: "Lite ack watch"))
        transport.selectionResponse = [device]
        transport.statuses[id] = .connected
        let service = GarminPhoneSyncService(auth: auth, defaults: defaults, connectIQ: transport, planStore: planStore)
        service.bind(workoutStore: store)
        service.selectDevices()
        XCTAssertTrue(service.handleOpenURL(URL(string: "com.setforge.gymapp.ios://devices")!))
        let handshakeSent = await waitUntil { transport.sent.count == 1 }
        XCTAssertTrue(handshakeSent)
        XCTAssertEqual(service.devices.first?.lite, false)
        var ack = syncAcknowledgement(for: transport.sent[0].message)
        ack["lite"] = 1
        service.receivedMessage(ack, from: transport.sent[0].app)
        let followUp = await waitUntil { transport.sent.count == 2 }
        XCTAssertTrue(followUp)
        XCTAssertEqual(service.devices.first?.lite, true)
        XCTAssertNil(transport.sent[1].message["exercises"])
        XCTAssertEqual(transport.sent[1].message["planNames"] as? [String], [])

        let plan = GarminWorkoutPlan(source: "gymapp-ios", version: 1, title: "Plan test",
            createdAt: "2026-09-08T10:00:00.000Z", startedAt: "2026-09-08T10:00:00.000Z", note: "",
            exercises: [.init(name: "Squat", sets: [.init(weight: 52.5, reps: 9, orderIndex: 0)])])
        try service.queuePlan(plan, deviceID: id.uuidString)
        try? await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(transport.sent.count, 2, "no plan may be sent to a lite watch")
        XCTAssertEqual(service.planDeliveryMessages[id.uuidString.lowercased()],
            GarminPhoneSyncProtocol.liteWatchMessage(languageCode: gymCurrentLanguageCode()))
        let binding = GarminPhoneBinding(
            account: try XCTUnwrap(transport.sent[1].message["accountBinding"] as? String),
            device: try XCTUnwrap(transport.sent[1].message["deviceBinding"] as? String),
            pairingGeneration: try XCTUnwrap(transport.sent[1].message["pairingGeneration"] as? String))
        XCTAssertNil(try planStore.load(account: account.storageKey, binding: binding))
        XCTAssertTrue(GarminPhoneSyncProtocol.liteWatchMessage(languageCode: "uk").contains("вільні тренування"))
        XCTAssertTrue(GarminPhoneSyncProtocol.liteWatchMessage(languageCode: "ru").contains("свободные тренировки"))
        XCTAssertEqual(GarminPhoneSyncProtocol.liteWatchMessage(languageCode: "en"),
            "This watch supports free workouts only. Plans stay on your phone.")
    }

    func testGarminPlanTooLargeRefusalRequiresExactCorrelationAndExactReason() {
        let binding = GarminPhoneBinding(
            account: String(repeating: "a", count: 64),
            device: "11111111-2222-3333-4444-555555555555",
            pairingGeneration: String(repeating: "b", count: 64)
        )
        let syncID = "sync-11111111-2222-3333"
        let revision: Int64 = 12
        let refusal: [String: Any] = [
            "type": "sync_ack",
            "bindingVersion": GarminPhoneWorkoutParser.bindingVersion,
            "syncId": syncID, "requestId": syncID, "syncRevision": revision,
            "accountBinding": binding.account, "deviceBinding": binding.device,
            "pairingGeneration": binding.pairingGeneration,
            "language": "en", "planCount": 0, "exerciseCount": 0,
            "applied": false, "reason": "plan_too_large"
        ]
        func refuses(_ message: [String: Any], device: String? = nil) -> Bool {
            GarminPhoneSyncProtocol.acknowledgementRefusesPlanTooLarge(message, binding: binding,
                syncID: syncID, revision: revision, sourceDeviceBinding: device ?? binding.device)
        }
        func applied(_ message: [String: Any]) -> Bool {
            GarminPhoneSyncProtocol.acknowledgementMatches(message, binding: binding,
                syncID: syncID, revision: revision, sourceDeviceBinding: binding.device)
        }
        XCTAssertTrue(refuses(refusal))
        // A refusal is never an applied acknowledgement.
        XCTAssertFalse(applied(refusal))
        func changed(_ key: String, _ value: Any?) -> [String: Any] {
            var message = refusal
            message[key] = value
            return message
        }
        XCTAssertFalse(refuses(changed("syncId", "other-sync")))
        XCTAssertFalse(refuses(changed("requestId", "other-sync")))
        XCTAssertFalse(refuses(changed("syncRevision", revision + 1)))
        XCTAssertFalse(refuses(changed("accountBinding", String(repeating: "c", count: 64))))
        XCTAssertFalse(refuses(changed("deviceBinding", "99999999-2222-3333-4444-555555555555")))
        XCTAssertFalse(refuses(changed("pairingGeneration", String(repeating: "c", count: 64))))
        XCTAssertFalse(refuses(changed("pairingGeneration", nil)))
        XCTAssertFalse(refuses(changed("bindingVersion", 1)))
        XCTAssertFalse(refuses(changed("type", "request_sync")))
        XCTAssertFalse(refuses(refusal, device: "99999999-2222-3333-4444-555555555555"))
        XCTAssertFalse(refuses(changed("reason", nil)))
        XCTAssertFalse(refuses(changed("reason", "PLAN_TOO_LARGE")))
        XCTAssertFalse(refuses(changed("reason", "plan_too_large ")))
        XCTAssertFalse(refuses(changed("reason", "unknown")))
        XCTAssertFalse(refuses(changed("reason", String(repeating: "x", count: 33))))
        XCTAssertFalse(refuses(changed("reason", 1)))
        XCTAssertFalse(refuses(changed("applied", true)))
        XCTAssertFalse(refuses(changed("applied", nil)))
        XCTAssertFalse(refuses(changed("applied", "false")))
        var oversized = refusal
        for index in 0 ..< GarminPhoneSyncProtocol.maximumMessageEntries { oversized["extra\(index)"] = index }
        XCTAssertFalse(refuses(oversized))
        // The applied path is unchanged.
        var ack = refusal
        ack["applied"] = true
        ack["reason"] = nil
        XCTAssertTrue(applied(ack))
        XCTAssertFalse(refuses(ack))
        XCTAssertFalse(applied(changed("applied", false)))
        XCTAssertTrue(GarminPhoneSyncProtocol.planTooLargeMessage(languageCode: "uk").contains("Скоротіть його"))
        XCTAssertTrue(GarminPhoneSyncProtocol.planTooLargeMessage(languageCode: "ru").contains("Сократите его"))
        XCTAssertEqual(GarminPhoneSyncProtocol.planTooLargeMessage(languageCode: "en"),
            "This plan is too large for this watch. Shorten it and sync again.")
    }

    func testGarminPlanTooLargeRefusalStopsWaitingKeepsPlanUndeliveredAndShowsStatus() async throws {
        let defaults = temporaryDefaults(named: "garmin-phone-too-large")
        let auth = AuthService(keychain: InMemoryKeychainStore(), defaults: defaults)
        let account = AppAccountSession.local(id: "00000000-0000-4000-8000-000000000214", displayName: "Too large")
        try auth.installSessionForTesting(account)
        let store = try WorkoutStore(accountStorageKey: account.storageKey,
            directoryURL: try temporaryDirectory(named: "phone-too-large-workouts"))
        _ = try store.addExercise(name: "Catalog exercise")
        let directory = try temporaryDirectory(named: "phone-too-large-deliveries")
        let planStore = GarminPhonePlanStore(root: directory)
        let transport = FakeGarminPhoneConnectIQTransport()
        let id = UUID(uuidString: "11111111-2222-3333-4444-555555555558")!
        let device = try XCTUnwrap(IQDevice(id: id, modelName: "Forerunner 55", friendlyName: "Small watch"))
        transport.selectionResponse = [device]
        transport.statuses[id] = .notConnected
        let service = GarminPhoneSyncService(auth: auth, defaults: defaults, connectIQ: transport,
            syncDeliveryTimeout: .milliseconds(600), planStore: planStore)
        service.bind(workoutStore: store)
        service.selectDevices()
        XCTAssertTrue(service.handleOpenURL(URL(string: "com.setforge.gymapp.ios://devices")!))
        let plan = GarminWorkoutPlan(source: "gymapp-ios", version: 1, title: "Plan test",
            createdAt: "2026-09-08T10:00:00.000Z", startedAt: "2026-09-08T10:00:00.000Z", note: "",
            exercises: [.init(name: "Squat", sets: [.init(weight: 52.5, reps: 9, orderIndex: 0)])])
        try service.queuePlan(plan, deviceID: id.uuidString)
        transport.statuses[id] = .connected
        service.deviceStatusChanged(device, status: .connected)
        let handshakeSent = await waitUntil { transport.sent.count == 1 }
        XCTAssertTrue(handshakeSent)
        service.receivedMessage(syncAcknowledgement(for: transport.sent[0].message), from: transport.sent[0].app)
        let planSent = await waitUntil { transport.sent.count == 2 }
        XCTAssertTrue(planSent)
        let delivery = try XCTUnwrap(transport.sent.last)
        let binding = GarminPhoneBinding(account: try XCTUnwrap(delivery.message["accountBinding"] as? String),
            device: try XCTUnwrap(delivery.message["deviceBinding"] as? String),
            pairingGeneration: try XCTUnwrap(delivery.message["pairingGeneration"] as? String))
        func refusal(_ overrides: [String: Any] = [:]) -> [String: Any] {
            var message = syncAcknowledgement(for: delivery.message)
            message["language"] = "en"
            message["planCount"] = 0
            message["exerciseCount"] = 0
            message["applied"] = false
            message["reason"] = "plan_too_large"
            for (key, value) in overrides { message[key] = value }
            return message
        }
        let expected = GarminPhoneSyncProtocol.planTooLargeMessage(languageCode: gymCurrentLanguageCode())
        // Wrong correlation or reason is ignored.
        service.receivedMessage(refusal(["syncId": "wrong-plan"]), from: delivery.app)
        service.receivedMessage(refusal(["reason": "other"]), from: delivery.app)
        service.receivedMessage(refusal(["accountBinding": String(repeating: "c", count: 64)]), from: delivery.app)
        try? await Task.sleep(for: .milliseconds(50))
        XCTAssertNotEqual(service.statusMessage, expected)
        XCTAssertNil(service.planDeliveryMessages[binding.device])
        // The exact refusal stops the wait and reports the problem.
        service.receivedMessage(refusal(), from: delivery.app)
        let shown = await waitUntil { service.statusMessage == expected }
        XCTAssertTrue(shown)
        XCTAssertTrue(service.statusIsError)
        XCTAssertEqual(service.planDeliveryMessages[binding.device], expected)
        XCTAssertEqual(try planStore.load(account: account.storageKey, binding: binding)?.acknowledged, false)
        // No timeout message replaces it and nothing is resent on its own.
        try? await Task.sleep(for: .milliseconds(900))
        XCTAssertEqual(service.statusMessage, expected)
        XCTAssertEqual(transport.sent.count, 2)
        XCTAssertEqual(try planStore.load(account: account.storageKey, binding: binding)?.acknowledged, false)
    }

    private func syncAcknowledgement(for message: [String: Any]) -> [String: Any] {
        [
            "type": "sync_ack",
            "bindingVersion": message["bindingVersion"] as Any,
            "syncId": message["syncId"] as Any,
            "requestId": message["requestId"] as Any,
            "syncRevision": message["syncRevision"] as Any,
            "accountBinding": message["accountBinding"] as Any,
            "deviceBinding": message["deviceBinding"] as Any,
            "pairingGeneration": message["pairingGeneration"] as Any,
            "applied": true
        ]
    }

    private func syncRequest(claiming message: [String: Any]) -> [String: Any] {
        [
            "type": "request_sync",
            "bindingVersion": message["bindingVersion"] as Any,
            "requestId": "request-\(UUID().uuidString.lowercased())",
            "accountBinding": message["accountBinding"] as Any,
            "deviceBinding": message["deviceBinding"] as Any,
            "pairingGeneration": message["pairingGeneration"] as Any,
            "pairingGenerationSupported": true,
            "watchVersion": "2026.08.01.1232",
            "status": "SYNC REQ"
        ]
    }

    private func seedLegacyGarminAttempt(
        defaults: UserDefaults,
        session: AppAccountSession,
        accountBinding: String,
        deviceBinding: String,
        pairingGeneration: String,
        revision: Int64
    ) {
        let storageScope = Data(session.storageKey.utf8).garminTestSHA256Hex
        defaults.set(
            accountBinding,
            forKey: "garmin-phone-local-account.v1.\(storageScope)"
        )
        let generationScope = Data(
            "\(accountBinding)\u{0}\(deviceBinding)".utf8
        ).garminTestSHA256Hex
        defaults.set(
            pairingGeneration,
            forKey: "garmin-phone-generation.v1.\(generationScope)"
        )
        let bindingScope = Data(
            "\(accountBinding)\u{0}\(deviceBinding)\u{0}\(pairingGeneration)".utf8
        ).garminTestSHA256Hex
        defaults.set(
            revision,
            forKey: "garmin-phone-sync-revision.v1.\(bindingScope)"
        )
    }

    private func temporaryDefaults(named name: String) -> UserDefaults {
        let suiteName = "GymAppTests.\(name).\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        addTeardownBlock { defaults.removePersistentDomain(forName: suiteName) }
        return defaults
    }

    private func waitUntil(
        _ condition: @escaping @MainActor () -> Bool
    ) async -> Bool {
        for _ in 0 ..< 300 {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return condition()
    }

    func testMissionCalibrationUsesTypicalHistoryAndConservativeFallbacks() {
        XCTAssertEqual(
            MissionTargetCalibration.target([8, 10, 12, 80], fallback: 10, range: 8 ... 22),
            10
        )
        XCTAssertEqual(
            MissionTargetCalibration.target([], fallback: 24, range: 16 ... 48),
            24
        )
        XCTAssertEqual(
            MissionTargetCalibration.target([200], fallback: 24, range: 16 ... 48),
            24
        )
    }

    func testMissionBoardHasOneThreeThreeTwoLocalizedContract() throws {
        let calendar = utcCalendar()
        let now = try utcDate(year: 2026, month: 8, day: 15, calendar: calendar)
            .addingTimeInterval(12 * 60 * 60)
        let board = GamificationEngine.buildSnapshot(
            sessions: [],
            now: now,
            calendar: calendar
        ).missions

        XCTAssertEqual(board.daily.count, 3)
        XCTAssertEqual(board.weekly.count, 3)
        XCTAssertEqual(board.monthly.count, 2)
        XCTAssertEqual(board.all, board.daily + board.weekly + board.monthly)
        XCTAssertEqual(board.missions(for: .daily), board.daily)
        XCTAssertEqual(board.missions(for: .weekly), board.weekly)
        XCTAssertEqual(board.missions(for: .monthly), board.monthly)
        XCTAssertEqual(Set(board.all.map(\.id)).count, 8)

        for mission in board.all {
            XCTAssertTrue(mission.id.hasPrefix(mission.cadence.rawValue + "_"), mission.id)
            let titles = ["en", "uk", "ru"].map { mission.title.resolved(languageCode: $0) }
            let descriptions = ["en", "uk", "ru"].map { mission.description.resolved(languageCode: $0) }
            XCTAssertTrue(titles.allSatisfy { !$0.isEmpty }, mission.id)
            XCTAssertTrue(descriptions.allSatisfy { !$0.isEmpty }, mission.id)
            XCTAssertEqual(Set(titles).count, 3, mission.id)
            XCTAssertEqual(Set(descriptions).count, 3, mission.id)
        }
    }

    func testMissionBoardLoneHighOutlierCannotRaiseFallbackTargets() throws {
        let calendar = utcCalendar()
        let now = try utcDate(year: 2026, month: 8, day: 15, calendar: calendar)
            .addingTimeInterval(12 * 60 * 60)
        let outlierDate = try utcDate(year: 2026, month: 7, day: 20, calendar: calendar)
            .addingTimeInterval(12 * 60 * 60)
        let snapshot = GamificationEngine.buildSnapshot(
            sessions: [missionSummary(date: outlierDate, exerciseCount: 100, setCount: 1_000)],
            now: now,
            calendar: calendar
        )

        XCTAssertEqual(try mission("daily_sets", in: snapshot).target, 8)
        XCTAssertEqual(try mission("daily_exercises", in: snapshot).target, 3)
        XCTAssertEqual(try mission("weekly_workouts", in: snapshot).target, 3)
        XCTAssertEqual(try mission("weekly_days", in: snapshot).target, 2)
        XCTAssertEqual(try mission("weekly_sets", in: snapshot).target, 24)
        XCTAssertEqual(try mission("monthly_workouts", in: snapshot).target, 8)
        XCTAssertEqual(try mission("monthly_sets", in: snapshot).target, 64)
    }

    func testMissionBoardStaleHistoryUsesFallbackTargets() throws {
        let calendar = utcCalendar()
        let now = try utcDate(year: 2026, month: 8, day: 15, calendar: calendar)
            .addingTimeInterval(12 * 60 * 60)
        let staleDate = try utcDate(year: 2026, month: 1, day: 1, calendar: calendar)
            .addingTimeInterval(12 * 60 * 60)
        let snapshot = GamificationEngine.buildSnapshot(
            sessions: [
                missionSummary(date: staleDate, exerciseCount: 100, setCount: 1_000),
                missionSummary(date: staleDate.addingTimeInterval(24 * 60 * 60), exerciseCount: 100, setCount: 1_000)
            ],
            now: now,
            calendar: calendar
        )

        XCTAssertEqual(try mission("daily_sets", in: snapshot).target, 8)
        XCTAssertEqual(try mission("weekly_sets", in: snapshot).target, 24)
        XCTAssertEqual(try mission("monthly_sets", in: snapshot).target, 64)
    }

    func testMissionBoardCurrentIncompletePeriodsAffectProgressNotCalibration() throws {
        let calendar = utcCalendar()
        let now = try utcDate(year: 2026, month: 8, day: 15, calendar: calendar)
            .addingTimeInterval(12 * 60 * 60)
        let snapshot = GamificationEngine.buildSnapshot(
            sessions: [
                missionSummary(
                    date: now.addingTimeInterval(-60 * 60),
                    exerciseCount: 100,
                    setCount: 500
                )
            ],
            now: now,
            calendar: calendar
        )

        let dailySets = try mission("daily_sets", in: snapshot)
        let weeklySets = try mission("weekly_sets", in: snapshot)
        let monthlySets = try mission("monthly_sets", in: snapshot)
        XCTAssertEqual(dailySets.target, 8)
        XCTAssertEqual(weeklySets.target, 24)
        XCTAssertEqual(monthlySets.target, 64)
        XCTAssertEqual(dailySets.progress, 500)
        XCTAssertEqual(weeklySets.progress, 500)
        XCTAssertEqual(monthlySets.progress, 500)
    }

    func testMissionViewsShareBoardAndDoNotClaimCalendarMissionRewards() throws {
        let missionsSource = try iosSource("GymApp/UI/Screens/MissionsView.swift")
        let summarySource = try iosSource("GymApp/UI/Screens/PostWorkoutSummaryView.swift")
        let stringsSource = try iosSource("GymApp/Resources/Localizable.xcstrings")

        XCTAssertTrue(missionsSource.contains("snapshot.missions.missions(for: period)"))
        XCTAssertFalse(missionsSource.contains("MissionCardModel"))
        XCTAssertTrue(summarySource.contains("after.missions.all.filter"))
        XCTAssertTrue(summarySource.contains("before.missions.all.lazy.filter"))
        XCTAssertTrue(summarySource.contains("let sessionsThroughCurrent = sessions"))
        XCTAssertTrue(summarySource.contains("now: current.date"))
        XCTAssertFalse(summarySource.contains("gamification.unlockedBadges.suffix"))
        XCTAssertFalse(missionsSource.contains("rewardXP"))
        XCTAssertFalse(summarySource.contains("mission.rewardXP"))
        XCTAssertFalse(summarySource.contains("Completed mission rewards"))
        XCTAssertFalse(stringsSource.contains("Completed mission rewards"))
        XCTAssertTrue(summarySource.contains("GamificationEngine.xpForSession"))
        XCTAssertTrue(summarySource.contains("gymText(\"How did it feel?\", \"Як було?\", \"Как было?\""))
        XCTAssertTrue(summarySource.contains("gymText(\"Right\", \"Нормально\", \"Нормально\""))

        let calendar = utcCalendar()
        let now = try utcDate(year: 2026, month: 8, day: 15, calendar: calendar)
        let missions = GamificationEngine.buildSnapshot(
            sessions: [],
            now: now,
            calendar: calendar
        ).missions.all
        let encoded = try JSONEncoder().encode(missions)
        let contract = try XCTUnwrap(String(data: encoded, encoding: .utf8))
        XCTAssertFalse(contract.contains("rewardXP"))
    }

    func testPostWorkoutSummaryDoesNotReannounceOldRewards() throws {
        let calendar = utcCalendar()
        let now = try utcDate(year: 2026, month: 8, day: 15, calendar: calendar)
            .addingTimeInterval(12 * 60 * 60)
        let previous = missionSummary(
            date: now.addingTimeInterval(-2 * 60 * 60),
            exerciseCount: 3,
            setCount: 8
        )
        let current = missionSummary(
            date: now.addingTimeInterval(-60 * 60),
            exerciseCount: 1,
            setCount: 1
        )
        let before = GamificationEngine.buildSnapshot(
            sessions: [previous],
            targetTrainingDays: 4,
            now: now,
            calendar: calendar
        )
        XCTAssertTrue(before.missions.all.contains(where: \.completed))
        XCTAssertEqual(before.unlockedBadges.map(\.id), ["first_workout"])

        let firstWorkoutDelta = postWorkoutRewardDelta(
            sessions: [previous],
            workoutID: previous.workoutID,
            targetTrainingDays: 4,
            calendar: calendar
        )
        XCTAssertEqual(
            Set(firstWorkoutDelta.completedMissions.map(\.id)),
            Set(["daily_workout", "daily_sets", "daily_exercises"])
        )
        XCTAssertEqual(firstWorkoutDelta.unlockedBadges.map(\.id), ["first_workout"])

        let delta = postWorkoutRewardDelta(
            sessions: [previous, current],
            workoutID: current.workoutID,
            targetTrainingDays: 4,
            calendar: calendar
        )

        XCTAssertTrue(delta.completedMissions.isEmpty)
        XCTAssertTrue(delta.unlockedBadges.isEmpty)
    }

    func testPostWorkoutSummaryAnchorsOldRewardsBeforeLaterSessions() throws {
        let calendar = utcCalendar()
        let oldDate = try utcDate(year: 2026, month: 7, day: 1, calendar: calendar)
            .addingTimeInterval(12 * 60 * 60)
        let oldWorkoutID = try XCTUnwrap(
            UUID(uuidString: "10000000-0000-4000-8000-000000000002")
        )
        let laterSameDateID = try XCTUnwrap(
            UUID(uuidString: "10000000-0000-4000-8000-000000000003")
        )
        let futureWorkoutID = try XCTUnwrap(
            UUID(uuidString: "20000000-0000-4000-8000-000000000001")
        )
        let oldWorkout = missionSummary(
            workoutID: oldWorkoutID,
            date: oldDate,
            exerciseCount: 1,
            setCount: 1
        )
        let laterSameDateWorkout = missionSummary(
            workoutID: laterSameDateID,
            date: oldDate,
            exerciseCount: 3,
            setCount: 8
        )
        let futureWorkout = missionSummary(
            workoutID: futureWorkoutID,
            date: oldDate.addingTimeInterval(14 * 24 * 60 * 60),
            exerciseCount: 3,
            setCount: 8
        )

        let delta = postWorkoutRewardDelta(
            sessions: [futureWorkout, laterSameDateWorkout, oldWorkout],
            workoutID: oldWorkoutID,
            targetTrainingDays: 4,
            calendar: calendar
        )

        XCTAssertEqual(delta.unlockedBadges.map(\.id), ["first_workout"])
        XCTAssertEqual(
            Set(delta.completedMissions.map(\.id)),
            Set(["daily_workout"])
        )
    }

    func testPostWorkoutLevelUpShowsFromToOnlyWhenLevelRises() {
        XCTAssertNil(postWorkoutLevelUp(previousLevel: 3, currentLevel: 3))
        XCTAssertNil(postWorkoutLevelUp(previousLevel: 4, currentLevel: 3))
        let one = postWorkoutLevelUp(previousLevel: 3, currentLevel: 4)
        XCTAssertEqual(one?.from, 3)
        XCTAssertEqual(one?.to, 4)
        let two = postWorkoutLevelUp(previousLevel: 3, currentLevel: 5)
        XCTAssertEqual(two?.from, 3)
        XCTAssertEqual(two?.to, 5)
    }

    func testPostWorkoutAttributionExcludesFutureProgressStreakAndRecords() throws {
        let calendar = utcCalendar()
        let firstMonday = try utcDate(year: 2026, month: 8, day: 3, calendar: calendar)
            .addingTimeInterval(12 * 60 * 60)
        let previousID = try XCTUnwrap(
            UUID(uuidString: "10000000-0000-4000-8000-000000000001")
        )
        let currentID = try XCTUnwrap(
            UUID(uuidString: "10000000-0000-4000-8000-000000000002")
        )
        let sameDateLaterID = try XCTUnwrap(
            UUID(uuidString: "10000000-0000-4000-8000-000000000003")
        )
        let futureMondayID = try XCTUnwrap(
            UUID(uuidString: "20000000-0000-4000-8000-000000000001")
        )
        let futureWednesdayID = try XCTUnwrap(
            UUID(uuidString: "20000000-0000-4000-8000-000000000002")
        )
        let currentDate = firstMonday.addingTimeInterval(2 * 24 * 60 * 60)
        let previous = missionSummary(
            workoutID: previousID,
            date: firstMonday,
            exerciseCount: 1,
            setCount: 3
        )
        let current = missionSummary(
            workoutID: currentID,
            date: currentDate,
            exerciseCount: 1,
            setCount: 3
        )
        let sameDateLater = missionSummary(
            workoutID: sameDateLaterID,
            date: currentDate,
            exerciseCount: 8,
            setCount: 24
        )
        let futureMonday = missionSummary(
            workoutID: futureMondayID,
            date: firstMonday.addingTimeInterval(7 * 24 * 60 * 60),
            exerciseCount: 8,
            setCount: 24
        )
        let futureWednesday = missionSummary(
            workoutID: futureWednesdayID,
            date: firstMonday.addingTimeInterval(9 * 24 * 60 * 60),
            exerciseCount: 8,
            setCount: 24
        )
        let allSessions = [futureWednesday, sameDateLater, current, futureMonday, previous]

        let attribution = try XCTUnwrap(postWorkoutAttribution(
            sessions: allSessions,
            workoutID: currentID,
            targetTrainingDays: 2,
            calendar: calendar
        ))

        XCTAssertEqual(
            attribution.sessionsThroughCurrent.map(\.workoutID),
            [previousID, currentID]
        )
        XCTAssertEqual(attribution.previousSessions.map(\.workoutID), [previousID])
        XCTAssertEqual(attribution.weeklyStreakWeeks, 1)
        XCTAssertEqual(
            attribution.afterSnapshot.progression.totalXP,
            GamificationEngine.xpForSession(previous) + GamificationEngine.xpForSession(current)
        )
        XCTAssertGreaterThan(
            allSessions.reduce(0) { $0 + GamificationEngine.xpForSession($1) },
            attribution.afterSnapshot.progression.totalXP
        )

        let exerciseID = try XCTUnwrap(
            UUID(uuidString: "30000000-0000-4000-8000-000000000001")
        )
        func history(
            workoutID: UUID,
            date: Date,
            weight: Double
        ) -> ExerciseHistoryEntry {
            ExerciseHistoryEntry(
                setID: UUID(),
                workoutID: workoutID,
                sessionDate: date,
                exerciseID: exerciseID,
                exerciseName: "Bench Press",
                exerciseCatalogKey: "bench_press",
                weight: weight,
                reps: 8,
                setOrderIndex: 0
            )
        }
        let previousHistory = postWorkoutPreviousHistory(
            [
                history(workoutID: futureMondayID, date: futureMonday.date, weight: 160),
                history(workoutID: sameDateLaterID, date: currentDate, weight: 140),
                history(workoutID: currentID, date: currentDate, weight: 90),
                history(workoutID: previousID, date: firstMonday, weight: 80)
            ],
            current: current
        )
        XCTAssertEqual(previousHistory.map(\.workoutID), [previousID])
        XCTAssertEqual(previousHistory.map(\.weight).max(), 80)
    }

    func testLiveWorkoutExerciseLanesKeepStablePlanOrderForBothParticipants() {
        let snapshot = LiveWorkoutSnapshot(
            room: LiveWorkoutRoom(
                roomID: "lw_11111111111111111111111111111111",
                status: .active,
                roomRevision: 4,
                closeReason: nil,
                createdAt: "2026-08-11T10:00:00Z",
                inviteExpiresAt: "2026-08-11T10:15:00Z",
                startedAt: "2026-08-11T10:02:00Z",
                activeExpiresAt: "2026-08-11T14:02:00Z",
                endedAt: nil,
                summary: LiveWorkoutSummary(
                    exerciseCount: 2,
                    setCount: 3,
                    exerciseNames: ["Bench Press", "Straight Arm Pulldown"]
                )
            ),
            plan: LiveWorkoutPlan(exercises: [
                LiveWorkoutPlanExercise(
                    exerciseID: "exercise-1",
                    catalogKey: "bench_press",
                    name: "Bench Press",
                    sets: [
                        LiveWorkoutPlanSet(setID: "set-1", weight: 80, reps: 8),
                        LiveWorkoutPlanSet(setID: "set-2", weight: 80, reps: 8)
                    ]
                ),
                LiveWorkoutPlanExercise(
                    exerciseID: "exercise-2",
                    catalogKey: "straight_arm_pulldown",
                    name: "Straight Arm Pulldown",
                    sets: [LiveWorkoutPlanSet(setID: "set-3", weight: 25, reps: 12)]
                )
            ]),
            participants: [
                LiveWorkoutParticipant(
                    isSelf: true,
                    profile: LiveWorkoutProfile(
                        profileID: "p_11111111111111111111111111111111",
                        displayName: "Owner"
                    ),
                    role: .owner,
                    state: .joined,
                    membershipRevision: 2,
                    joinedAt: "2026-08-11T10:00:00Z",
                    finishedAt: nil,
                    departedAt: nil,
                    progress: LiveWorkoutProgress(
                        revision: 2,
                        completedSets: [
                            LiveWorkoutCompletedSet(
                                setID: "set-1",
                                weight: 80,
                                reps: 8,
                                completedAt: "2026-08-11T10:05:00Z"
                            ),
                            LiveWorkoutCompletedSet(
                                setID: "set-3",
                                weight: 25,
                                reps: 12,
                                completedAt: "2026-08-11T10:07:00Z"
                            )
                        ],
                        undoableSetID: "set-3",
                        finishedAt: nil
                    )
                ),
                LiveWorkoutParticipant(
                    isSelf: false,
                    profile: LiveWorkoutProfile(
                        profileID: "p_22222222222222222222222222222222",
                        displayName: "Friend"
                    ),
                    role: .participant,
                    state: .joined,
                    membershipRevision: 2,
                    joinedAt: "2026-08-11T10:01:00Z",
                    finishedAt: nil,
                    departedAt: nil,
                    progress: LiveWorkoutProgress(
                        revision: 1,
                        completedSets: [
                            LiveWorkoutCompletedSet(
                                setID: "set-2",
                                weight: 80,
                                reps: 8,
                                completedAt: "2026-08-11T10:06:00Z"
                            )
                        ],
                        undoableSetID: "set-2",
                        finishedAt: nil
                    )
                )
            ]
        )

        XCTAssertEqual(snapshot.exerciseLaneSummaries.map(\.exerciseID), ["exercise-1", "exercise-2"])
        XCTAssertEqual(snapshot.exerciseLaneSummaries[0].selfCompleted, [true, false])
        XCTAssertEqual(snapshot.exerciseLaneSummaries[0].peerCompleted, [false, true])
        XCTAssertEqual(snapshot.exerciseLaneSummaries[1].selfCompleted, [true])
        XCTAssertEqual(snapshot.exerciseLaneSummaries[1].peerCompleted, [false])
    }

    func testIOSPolishFixesWorkoutVoiceOverFeedbackAndTouchTargets() throws {
        let workouts = try iosSource("GymApp/UI/Screens/WorkoutsView.swift")
        XCTAssertTrue(workouts.contains("let duration = compactHistoryDuration"))
        XCTAssertTrue(workouts.contains(#""Garmin free workout, \(duration), no exercises or sets""#))
        XCTAssertFalse(workouts.contains("Garmin free workout, (compactHistoryDuration"))

        let summary = try iosSource("GymApp/UI/Screens/PostWorkoutSummaryView.swift")
        XCTAssertFalse(summary.contains("try? store.setWorkoutFeedback"))
        XCTAssertTrue(summary.contains("GymStatusBanner(message: feedbackErrorMessage, isError: true)"))
        XCTAssertTrue(summary.contains("saveFeedback(failedFeedback)"))
        XCTAssertTrue(summary.contains("if dynamicTypeSize.isAccessibilitySize"))
        XCTAssertTrue(summary.contains("minHeight: 44"))

        let auth = try iosSource("GymApp/UI/Screens/AuthView.swift")
        XCTAssertTrue(auth.contains(".frame(width: 44, height: 44)"))

        let dashboard = try iosSource("GymApp/UI/Components/WorkoutDashboardComponents.swift")
        XCTAssertEqual(dashboard.components(separatedBy: ".frame(width: 44, height: 44)").count - 1, 4)
    }

    func testIOSPolishUsesAdaptiveControlsAndSelectedFilterSemantics() throws {
        let progress = try iosSource("GymApp/UI/Screens/ProgressView.swift")
        let missions = try iosSource("GymApp/UI/Screens/MissionsView.swift")
        let activeWorkout = try iosSource("GymApp/UI/Screens/ActiveWorkoutView.swift")
        let exercises = try iosSource("GymApp/UI/Screens/ExercisesView.swift")

        XCTAssertTrue(progress.contains("if dynamicTypeSize >= .xxLarge"))
        XCTAssertTrue(progress.contains("private var progressSectionControl"))
        XCTAssertTrue(missions.contains("if dynamicTypeSize.isAccessibilitySize"))
        XCTAssertTrue(missions.contains("private var missionPeriodControl"))
        XCTAssertTrue(activeWorkout.contains("if dynamicTypeSize.isAccessibilitySize"))
        XCTAssertTrue(activeWorkout.contains("private func liveSetIndicators"))
        // Package D: one filter button + one removable token instead of a chip row; the filter
        // button still reports its selected state.
        XCTAssertFalse(exercises.contains("private func filterChip("))
        XCTAssertTrue(exercises.contains("private func filterToken(_ title: String) -> some View"))
        XCTAssertTrue(exercises.contains(".accessibilityAddTraits(isFilterCustomized ? .isSelected : [])"))
    }

    func testIOSExercisesListOpensDetailAndMovesRowActionsToSwipeAndContextMenu() throws {
        let exercises = try iosSource("GymApp/UI/Screens/ExercisesView.swift")
        // Rows push a detail screen that keeps the shell banner inset.
        XCTAssertTrue(exercises.contains("NavigationLink(value: exercise.id)"))
        XCTAssertTrue(exercises.contains(".navigationDestination(for: UUID.self)"))
        XCTAssertTrue(exercises.contains("private struct ExerciseDetailView: View"))
        XCTAssertTrue(exercises.contains(".gymTopBannerInset()"))
        // Favourite is a swipe action; the old overflow items live in a context menu.
        XCTAssertTrue(exercises.contains(".swipeActions(edge: .trailing, allowsFullSwipe: true)"))
        XCTAssertTrue(exercises.contains(".contextMenu {"))
        XCTAssertFalse(exercises.contains("ellipsis.circle"))
        XCTAssertFalse(exercises.contains("private func favoriteButton("))
        // 44pt preview with radius 10, names through the no-break helper.
        XCTAssertTrue(exercises.contains("width: 44,\n            height: 44,"))
        XCTAssertTrue(exercises.contains("cornerRadius: 10,"))
        XCTAssertTrue(exercises.contains("gymExerciseDisplayName(displayName)"))
        // Copy: "Machine weights" is now "Weight steps"; the history count is "Times done".
        XCTAssertFalse(exercises.contains("\"Machine weights\""))
        XCTAssertTrue(exercises.contains("\"Weight steps\""))
        XCTAssertTrue(exercises.contains("\"Выполнено раз\""))
        XCTAssertEqual(gymLocalized("Weight steps", languageCode: "ru"), "Шаг веса")
        XCTAssertEqual(gymLocalized("Weight steps", languageCode: "uk"), "Крок ваги")
    }

    func testIOSWorkoutFeedbackIsANativeSegmentedControlWithAccessibleFallback() throws {
        let summary = try iosSource("GymApp/UI/Screens/PostWorkoutSummaryView.swift")
        // Native segmented picker bound to the stored feedback value (no data model change).
        XCTAssertTrue(summary.contains(".pickerStyle(.segmented)"))
        XCTAssertTrue(summary.contains("Text(feedbackTitle(feedback)).tag(Optional(feedback))"))
        XCTAssertTrue(summary.contains("get: { store.feedback(for: workoutID) }"))
        // At accessibility sizes the segments become one checkmark row per answer.
        XCTAssertTrue(summary.contains("if dynamicTypeSize.isAccessibilitySize {"))
        XCTAssertTrue(summary.contains(".accessibilityAddTraits(selected ? .isSelected : [])"))
        // The old custom chip row is gone.
        XCTAssertFalse(summary.contains("EqualWidthHStack"))
        XCTAssertFalse(summary.contains("WorkoutFeedbackButtonStyle"))
        XCTAssertFalse(summary.contains("minimumScaleFactor(0.8)\n                .frame(maxWidth: .infinity, minHeight: 44)"))
        // Copy: ru Легко / Нормально / Тяжело, uk Легко / Нормально / Важко, en Easy / Right / Hard.
        XCTAssertTrue(summary.contains("gymText(\"Easy\", \"Легко\", \"Легко\""))
        XCTAssertTrue(summary.contains("gymText(\"Hard\", \"Важко\", \"Тяжело\""))
    }

    func testPostWorkoutSummaryStructureIsHeroThenGroupedSectionsWithDoneInTheToolbar() throws {
        let summary = try iosSource("GymApp/UI/Screens/PostWorkoutSummaryView.swift")
        // Done is a trailing toolbar action, not a button at the end of the scroll.
        XCTAssertTrue(summary.contains("ToolbarItem(placement: .confirmationAction)"))
        XCTAssertFalse(summary.contains("GymPrimaryButtonStyle"))
        // Inset-grouped list; no hero card, no metric tiles, no XP/level hero.
        XCTAssertTrue(summary.contains(".listStyle(.insetGrouped)"))
        XCTAssertFalse(summary.contains("GymHeroPanel"))
        XCTAssertFalse(summary.contains("GymMetricTile"))
        XCTAssertFalse(summary.contains("Training metrics"))
        XCTAssertFalse(summary.contains("Top muscle"))
        XCTAssertFalse(summary.contains("GymBadgeRingTile"))
        XCTAssertFalse(summary.contains("Session XP"))
        // The comparison is gated by the comparable-workout rule and never red.
        XCTAssertTrue(summary.contains("postWorkoutComparisonIsShown(\n                currentSetCount:"))
        XCTAssertFalse(summary.contains("GymTheme.error"))
        // Section order: hero, feedback, exercises (with the comparison delta), muscles, records, achievements, details.
        XCTAssertFalse(summary.contains("arrow.up"))
        XCTAssertFalse(summary.contains("arrow.down"))
        let order = [
            "heroSection(workout)", "feedbackRows", "exerciseRow(row)", "muscleRow(item)",
            "personalRecordRow(record)", "missionRow(mission)", "badgeRow(badge)",
            "detailsRow.summaryRowBackground()"
        ]
        var cursor = summary.startIndex
        for marker in order {
            let range = try XCTUnwrap(summary.range(of: marker, range: cursor..<summary.endIndex), marker)
            cursor = range.upperBound
        }
    }

    func testPostWorkoutComparisonGateMatchesSharedAndroidFixture() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("shared/vs-last-comparable-v1.json")
        let contract = try XCTUnwrap(
            JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        )
        let cases = try XCTUnwrap(contract["cases"] as? [[String: Any]])
        XCTAssertEqual(cases.count, 10)
        for item in cases {
            let id = try XCTUnwrap(item["id"] as? String)
            XCTAssertEqual(
                postWorkoutComparisonIsShown(
                    currentSetCount: try XCTUnwrap(item["currentSetCount"] as? Int),
                    previousSetCount: try XCTUnwrap(item["previousSetCount"] as? Int)
                ),
                try XCTUnwrap(item["shown"] as? Bool),
                id
            )
        }
    }

    func testPostWorkoutPreviousSetCountIsTheLatestEarlierWorkoutSharingAnExercise() {
        let exerciseA = UUID(), exerciseB = UUID()
        let old = UUID(), shared = UUID(), unrelated = UUID(), current = UUID()
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        func day(_ offset: Double) -> Date { base.addingTimeInterval(offset * 86_400) }
        func entry(_ workout: UUID, _ date: Date, _ exercise: UUID, reps: Int = 5) -> ExerciseHistoryEntry {
            ExerciseHistoryEntry(
                setID: UUID(), workoutID: workout, sessionDate: date, exerciseID: exercise,
                exerciseName: "X", exerciseCatalogKey: nil, weight: 50, reps: reps,
                setOrderIndex: 0, blockOrderIndex: 0, workoutOrderIndex: 0
            )
        }
        let history = [
            entry(old, day(-10), exerciseA), entry(old, day(-10), exerciseA),
            entry(shared, day(-3), exerciseA), entry(shared, day(-3), exerciseA, reps: 0),
            entry(shared, day(-3), exerciseB), entry(unrelated, day(-1), exerciseB),
            entry(current, day(0), exerciseA)
        ]
        // Latest earlier workout with a shared exercise; sets without reps are not counted.
        XCTAssertEqual(postWorkoutPreviousSetCount(history: history, workoutID: current, currentDate: day(0)), 2)
        XCTAssertEqual(postWorkoutLoggedSetCount(history: history, workoutID: current), 1)
        XCTAssertEqual(
            postWorkoutPreviousSetCount(history: [entry(current, day(0), exerciseA)], workoutID: current, currentDate: day(0)),
            0
        )
    }

    func testPostWorkoutExerciseRowsMergeBlocksAndPickTheBestSet() {
        let bench = UUID(), squat = UUID()
        let blocks = [
            WorkoutExercise(exerciseID: bench, sets: [WorkoutSet(weight: 60, reps: 8), WorkoutSet(weight: 60, reps: 10)]),
            WorkoutExercise(exerciseID: squat, sets: [WorkoutSet(weight: 0, reps: 12)]),
            WorkoutExercise(exerciseID: bench, sets: [WorkoutSet(weight: 50, reps: 12)])
        ]
        let rows = postWorkoutExerciseRows(blocks: blocks) { $0 == bench ? "Bench" : "Squat" }
        XCTAssertEqual(rows.map(\.title), ["Bench", "Squat"])
        XCTAssertEqual(rows[0].setCount, 3)
        XCTAssertEqual(rows[0].best, VsLastSet(weight: 60, reps: 10))
        XCTAssertEqual(rows[1].setCount, 1)
        XCTAssertEqual(rows[1].best, VsLastSet(weight: 0, reps: 12))
    }

    /// The weight field commits only on focus loss and Log does not blur it, so
    /// recording must end editing first and re-read the set from the draft.
    /// Past-workout and plan editors dock a keyboard Done toolbar.
    func testIOSLogCommitsTypedWeightAndEditorsDockKeyboardDone() throws {
        let active = try iosSource("GymApp/UI/Screens/ActiveWorkoutView.swift")
        let start = try XCTUnwrap(active.range(of: "    private func recordSet(\n"))
        let end = try XCTUnwrap(active.range(of: "    private func performRecordSet(", range: start.upperBound..<active.endIndex))
        let body = String(active[start.lowerBound..<end.lowerBound])
        let blur = try XCTUnwrap(body.range(of: "focusedSetField = nil"))
        let reread = try XCTUnwrap(body.range(of: "liveDraft.exercises.first(where: { $0.id == exerciseID })"))
        let record = try XCTUnwrap(body.range(of: "performRecordSet(liveSet,"))
        XCTAssertLessThan(blur.lowerBound, reread.lowerBound)
        XCTAssertLessThan(reread.lowerBound, record.lowerBound)
        XCTAssertTrue(body.contains("gymResignFirstResponder()"))
        XCTAssertTrue(body.contains("!liveSet.isCompleted"))
        // A second Log tap before the deferred record runs must be ignored (it would
        // take the synchronous path with the stale render-time weight), and the
        // pending marker must clear on every exit of the deferred task.
        let guardTap = try XCTUnwrap(body.range(of: "guard pendingRecordSetID != set.id else { return }"))
        let markPending = try XCTUnwrap(body.range(of: "pendingRecordSetID = setID"))
        let clearPending = try XCTUnwrap(body.range(of: "defer { pendingRecordSetID = nil }"))
        XCTAssertLessThan(guardTap.lowerBound, blur.lowerBound)
        XCTAssertLessThan(blur.lowerBound, markPending.lowerBound)
        XCTAssertLessThan(markPending.lowerBound, clearPending.lowerBound)
        XCTAssertLessThan(clearPending.lowerBound, reread.lowerBound)
        for screen in ["WorkoutDetailView", "AddWorkoutView"] {
            let source = try iosSource("GymApp/UI/Screens/\(screen).swift")
            XCTAssertTrue(source.contains(".gymKeyboardDoneToolbar()"), screen)
        }
        let components = try iosSource("GymApp/UI/Components/GymComponents.swift")
        XCTAssertTrue(components.contains("ToolbarItemGroup(placement: .keyboard)"))
        XCTAssertTrue(components.contains("Button(gymLocalized(\"Done\"))"))
    }

    /// Rest lives compactly on the latest completed row (no standing rest
    /// panel or full-width "Undo" button any more): a countdown plus
    /// "−15"/"+15"/"Стоп" capsules calling the same `adjustManualRest`/
    /// `stopManualRest` actions, and undo reachable via long-press +
    /// accessibility action instead of a standing button.
    func testIOSActiveWorkoutExposesRecordRestAndUndoLifecycle() throws {
        let source = try iosSource("GymApp/UI/Screens/ActiveWorkoutView.swift")

        for reachableAction in [
            "recordSet(set, exercise: exercise, exerciseName: exerciseName, draft: draft)",
            "compactRestControls(\n                            draft: draft,\n                            remainingSeconds: remainingRestSeconds ?? 0,",
            "adjustManualRest(-15)",
            "adjustManualRest(15)",
            "stopManualRest()",
            "undoLatestSet(set, draft: draft)",
            "stop.fill"
        ] {
            XCTAssertTrue(source.contains(reachableAction), reachableAction)
        }
        // The countdown must never compress/wrap character-by-character:
        // fixedSize + lineLimit(1) force ViewThatFits to measure its real
        // width and correctly fall back to the two-line layout instead of
        // everything silently shrinking to "fit".
        XCTAssertTrue(source.contains(
            "Text(WorkoutRestTimerControls.clock(max(0, remainingSeconds)))\n"
                + "                .font(.caption.weight(.semibold).monospacedDigit())\n"
                + "                .foregroundStyle(GymTheme.primary)\n"
                + "                .lineLimit(1)\n"
                + "                .fixedSize()"
        ))
        XCTAssertTrue(source.contains("let isCurrent = currentSetID(in: draft) == set.id"))
        XCTAssertTrue(source.contains("let isLatestCompleted = draft.undoableSetID == set.id"))
        XCTAssertTrue(source.contains(".disabled(draft.commitIntent != nil)"))
        XCTAssertTrue(source.contains("if dynamicTypeSize.isAccessibilitySize"))
        XCTAssertGreaterThanOrEqual(
            source.components(separatedBy: "activeWorkoutValueEditorsAreDisabled(").count - 1,
            3
        )
        XCTAssertGreaterThanOrEqual(
            source.components(separatedBy: "activeWorkoutStructuralActionsAreDisabled(").count - 1,
            3
        )
        XCTAssertTrue(source.contains("let undoableExerciseID = draft.undoableSetID.flatMap"))
        // The compact rest capsules and the weight/reps step capsules each
        // guarantee an explicit >=44pt tap target even where their visual
        // pill is smaller.
        let stepCapsuleSource = try iosSource("GymApp/UI/Components/WorkoutExerciseCardComponents.swift")
        XCTAssertGreaterThanOrEqual(
            (source + stepCapsuleSource).components(separatedBy: "minWidth: 44, minHeight: 44").count - 1,
            3
        )
        // Undo is reachable without a standing button: a long-press context
        // menu and an equivalent VoiceOver accessibility action, both named
        // the same, on the latest completed row (`canUndo`) and on older recorded
        // rows (`canUndoOlder`, hidden in a live room until the server gate is on).
        XCTAssertTrue(source.contains("Button(undoActionName) { undoLatestSet(set, draft: draft) }"))
        XCTAssertTrue(source.contains(".contextMenu {"))
        XCTAssertTrue(source.contains("let canUndoAny = canUndo || canUndoOlder"))
        XCTAssertTrue(source.contains("liveWorkoutCoordinator.undoIsAllowed(isLatest: false)"))
        XCTAssertFalse(source.contains("Undo latest set"), "the old standing full-width undo button text must be gone")

        for localizedCopy in [
            "Log set \\(position + 1)",
            "Записати підхід \\(position + 1)",
            "Записать подход \\(position + 1)",
            "rest \\(mmss)",
            "відпочинок \\(mmss)",
            "отдых \\(mmss)",
            "Decrease rest by 15 seconds",
            "Зменшити відпочинок на 15 секунд",
            "Уменьшить отдых на 15 секунд",
            "Increase rest by 15 seconds",
            "Збільшити відпочинок на 15 секунд",
            "Увеличить отдых на 15 секунд",
            "Skip rest",
            "Пропустити відпочинок",
            "Пропустить отдых",
            "\"Skip\", \"Пропустити\", \"Пропустить\"",
            "Undo set",
            "Скасувати підхід",
            "Отменить подход"
        ] {
            XCTAssertTrue(source.contains(localizedCopy), localizedCopy)
        }
        XCTAssertTrue(source.contains(".accessibilityValue(Self.clock(TimeInterval(remainingSeconds)))"))

        // Exactly one confirmation banner for both the button and voice log
        // paths, wired to the same undo action, with no duplicate generic
        // "set recorded" status text alongside it.
        XCTAssertTrue(source.contains(
            "recordedSetConfirmation = (\n"
                + "                message: recordedSetConfirmationMessage(weight: set.weight, reps: set.reps),\n"
                + "                setID: set.id\n"
                + "            )"
        ))
        XCTAssertTrue(source.contains("statusMessage = nil"))
        XCTAssertFalse(
            source.contains("voiceConfirmation ="),
            "the voice path must not set a second, separate confirmation banner any more"
        )
        // The banner itself is short — no rest suffix, one line, shrinkable
        // rather than wrapping — but the VoiceOver announcement keeps the
        // rest duration the banner no longer shows.
        XCTAssertTrue(source.contains(
            "private func recordedSetConfirmationMessage(weight: Double, reps: Int) -> String {"
        ))
        XCTAssertFalse(
            source.contains("private func recordedSetConfirmationMessage(weight: Double, reps: Int, restSeconds: Int)"),
            "the confirmation banner message must no longer take a rest duration"
        )
        XCTAssertTrue(source.contains(
            "private func recordedSetAnnouncement(weight: Double, reps: Int, restSeconds: Int) -> String {"
        ))
        XCTAssertTrue(source.contains("announce(recordedSetAnnouncement("))
        // The banner keeps its message on one line (shrinking a little) and only wraps it in full,
        // with Undo on its own line, at accessibility text sizes.
        XCTAssertTrue(source.contains("undoBanner(message: confirmation.message)"))
        XCTAssertTrue(source.contains(
            "text\n"
                + "                        .lineLimit(1)\n"
                + "                        .minimumScaleFactor(0.85)"
        ))

        // The log button's visible text is single line; the fuller phrasing
        // stays only in its accessibility label.
        XCTAssertTrue(source.contains("gymText(\"Log\", \"Записати\", \"Записать\", languageCode: gymCurrentLanguageCode())"))
        XCTAssertTrue(source.contains("logButtonText(restSeconds: restSeconds)\n                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)"))
    }

    func testIOSLiveWorkoutLocksStructureButNotPendingSetValues() {
        XCTAssertFalse(activeWorkoutValueEditorsAreDisabled(
            isCompleted: false,
            hasCommitIntent: false,
            isLivePlanFrozen: true
        ))
        XCTAssertTrue(activeWorkoutValueEditorsAreDisabled(
            isCompleted: true,
            hasCommitIntent: false,
            isLivePlanFrozen: true
        ))
        XCTAssertTrue(activeWorkoutValueEditorsAreDisabled(
            isCompleted: false,
            hasCommitIntent: true,
            isLivePlanFrozen: true
        ))

        XCTAssertTrue(activeWorkoutStructuralActionsAreDisabled(
            hasStoredExercise: true,
            hasCommitIntent: false,
            isLivePlanFrozen: true
        ))
        XCTAssertFalse(activeWorkoutStructuralActionsAreDisabled(
            hasStoredExercise: true,
            hasCommitIntent: false,
            isLivePlanFrozen: false
        ))
        XCTAssertTrue(activeWorkoutStructuralActionsAreDisabled(
            hasStoredExercise: false,
            hasCommitIntent: false,
            isLivePlanFrozen: false
        ))
    }

    func testIOSActiveWorkoutLiveQueueFailureOutranksRestAndSuccess() throws {
        XCTAssertEqual(
            activeWorkoutActionStatus(
                liveQueueFailure: "live queue failed",
                restProjectionWarning: "rest projection failed",
                success: "saved"
            ),
            ActiveWorkoutActionStatus(message: "live queue failed", isError: true)
        )
        XCTAssertEqual(
            activeWorkoutActionStatus(
                liveQueueFailure: nil,
                restProjectionWarning: "rest projection failed",
                success: "saved"
            ),
            ActiveWorkoutActionStatus(message: "rest projection failed", isError: true)
        )
        XCTAssertEqual(
            activeWorkoutActionStatus(
                liveQueueFailure: nil,
                restProjectionWarning: nil,
                success: "saved"
            ),
            ActiveWorkoutActionStatus(message: "saved", isError: false)
        )

        let source = try iosSource("GymApp/UI/Screens/ActiveWorkoutView.swift")
        func section(from startMarker: String, to endMarker: String) throws -> String {
            let start = try XCTUnwrap(source.range(of: startMarker), startMarker)
            let tail = source[start.lowerBound...]
            let end = try XCTUnwrap(tail.range(of: endMarker), endMarker)
            return String(tail[..<end.lowerBound])
        }
        let actions = [
            (
                try section(from: "private func recordSet(", to: "private func recordAllSets("),
                "let updated = try activeWorkoutStore.recordSet(",
                "try liveWorkoutCoordinator.localSetWasCompleted("
            ),
            (
                try section(from: "private func recordAllSets(", to: "private func undoLatestSet("),
                "let updated = try activeWorkoutStore.recordAllSets(",
                "try liveWorkoutCoordinator.localSetsWereCompleted("
            ),
            (
                try section(from: "private func undoLatestSet(", to: "private func startManualRest("),
                "let updated = try activeWorkoutStore.undoRecordedSet(",
                "try liveWorkoutCoordinator.localSetWasUndone("
            )
        ]

        for (action, localMutation, liveQueueMutation) in actions {
            let localIndex = try XCTUnwrap(action.range(of: localMutation)?.lowerBound)
            let liveIndex = try XCTUnwrap(action.range(of: liveQueueMutation)?.lowerBound)
            XCTAssertLessThan(localIndex, liveIndex, localMutation)
            XCTAssertTrue(action.contains("var liveQueueFailureMessage: String?"))
            XCTAssertTrue(action.contains("liveQueueFailureMessage = message"))
            XCTAssertTrue(action.contains(
                "liveQueueFailure: liveQueueFailureMessage"
            ))
            XCTAssertTrue(action.contains(
                "showActionFailure(error, liveQueueFailure: liveQueueFailureMessage)"
            ))
        }
    }

    func testIOSPolishMuscleMappingSecondaryLanguageIsIntentional() {
        XCTAssertEqual(
            exerciseMuscleMappingSecondaryTitle(
                english: "Chest",
                ukrainian: "Груди",
                languageCode: "en"
            ),
            "Груди"
        )
        for languageCode in ["uk", "ru"] {
            XCTAssertEqual(
                exerciseMuscleMappingSecondaryTitle(
                    english: "Chest",
                    ukrainian: "Груди",
                    languageCode: languageCode
                ),
                "Chest"
            )
        }
    }

    func testIOSPolishPasswordUpdateCopyIsLocalized() throws {
        XCTAssertEqual(
            PasswordUpdateMode.signedIn.title(languageCode: "uk"),
            "Змінити пароль"
        )
        XCTAssertEqual(
            PasswordUpdateMode.signedIn.title(languageCode: "ru"),
            "Изменить пароль"
        )
        XCTAssertEqual(
            PasswordUpdateMode.signedIn.navigationTitle(languageCode: "uk"),
            "Змінити пароль"
        )
        XCTAssertEqual(
            PasswordUpdateMode.signedIn.supportingText(languageCode: "ru"),
            "Введите текущий пароль, а затем выберите новый пароль для этого аккаунта."
        )

        let validationCopy: [(String, String, String)] = [
            (
                "Passwords do not match.",
                "Паролі не збігаються.",
                "Пароли не совпадают."
            ),
            (
                GymPasswordPolicy.errorMessage,
                "Пароль має містити щонайменше 6 символів і займати не більше 72 байтів у UTF-8.",
                "Пароль должен содержать не менее 6 символов и занимать не более 72 байт в UTF-8."
            ),
            (
                PasswordReauthenticationNoncePolicy.errorMessage,
                "Введіть 6–8-значний код підтвердження з листа.",
                "Введите 6–8-значный код подтверждения из письма."
            )
        ]
        for (english, ukrainian, russian) in validationCopy {
            XCTAssertEqual(gymLocalized(english, languageCode: "uk"), ukrainian, english)
            XCTAssertEqual(gymLocalized(english, languageCode: "ru"), russian, english)
        }

        let source = try iosSource("GymApp/UI/Screens/PasswordUpdateView.swift")
        XCTAssertFalse(source.contains("localError = \"Passwords do not match.\""))
        XCTAssertTrue(source.contains("localError = gymLocalized(\n                \"Passwords do not match.\""))
        XCTAssertTrue(source.contains("localError = gymLocalized(\n                GymPasswordPolicy.errorMessage"))
        XCTAssertTrue(source.contains("localError = gymLocalized(\n                    PasswordReauthenticationNoncePolicy.errorMessage"))
        XCTAssertTrue(source.contains("message: gymLocalized(message, languageCode: languageCode)"))
    }

    func testIOSPolishConfirmedRuntimeCatalogHasUkrainianCopy() throws {
        let catalogData = Data(try iosSource("GymApp/Resources/Localizable.xcstrings").utf8)
        let root = try XCTUnwrap(
            JSONSerialization.jsonObject(with: catalogData) as? [String: Any]
        )
        let strings = try XCTUnwrap(root["strings"] as? [String: Any])
        let expected: [String: String] = [
            "A damaged local data file was preserved for recovery. Cloud data will restore after sign-in; offline profiles should contact support before deleting the app.":
                "Пошкоджений локальний файл збережено для відновлення. Хмарні дані відновляться після входу; для офлайн-профілю зверніться до підтримки перед видаленням застосунку.",
            "Built-in": "Вбудована",
            "By name": "За назвою",
            "Change password": "Змінити пароль",
            "Connected": "Підключено",
            "Core": "Кор",
            "Current": "Поточний",
            "Current password": "Поточний пароль",
            "Daily": "Щоденні",
            "Double tap to dismiss": "Торкніться двічі, щоб закрити",
            "GymApp could not open its protected local storage. Your data was not changed.":
                "GymApp не вдалося відкрити захищене локальне сховище. Дані не змінено.",
            "GymApp workout": "Тренування GymApp",
            "Least frequent": "Найрідші",
            "Locked": "Заблоковано",
            "Lower body": "Низ тіла",
            "Mission period": "Період місій",
            "Monthly": "Щомісячні",
            "Most frequent": "Найчастіші",
            "No results": "Немає результатів",
            "No results for “%@”.": "Немає результатів для «%@».",
            "OK": "Гаразд",
            "Opening this account's protected workout data.":
                "Відкриваємо захищені дані тренувань цього акаунта.",
            "Opens a form that requires the current password":
                "Відкриває форму, для якої потрібен поточний пароль",
            "Preparing account": "Підготовка акаунта",
            "Ranks": "Ранги",
            "Rating": "Рейтинг",
            "Storage unavailable": "Сховище недоступне",
            "Try again": "Спробувати ще раз",
            "Try a different filter.": "Спробуйте інший фільтр.",
            "Upper body": "Верх тіла",
            "Weekly": "Щотижневі"
        ]

        for (key, expectedValue) in expected {
            let entry = try XCTUnwrap(strings[key] as? [String: Any], key)
            let localizations = try XCTUnwrap(entry["localizations"] as? [String: Any], key)
            let ukrainian = try XCTUnwrap(localizations["uk"] as? [String: Any], key)
            let unit = try XCTUnwrap(ukrainian["stringUnit"] as? [String: Any], key)
            XCTAssertEqual(unit["value"] as? String, expectedValue, key)
        }
    }

    func testIOSPolishUkrainianCatalogHasOnlyIntentionalFallbacks() throws {
        let catalogData = Data(try iosSource("GymApp/Resources/Localizable.xcstrings").utf8)
        let root = try XCTUnwrap(
            JSONSerialization.jsonObject(with: catalogData) as? [String: Any]
        )
        let strings = try XCTUnwrap(root["strings"] as? [String: Any])
        let missingUkrainianKeys = Set(strings.compactMap { key, rawEntry -> String? in
            guard let entry = rawEntry as? [String: Any],
                  let localizations = entry["localizations"] as? [String: Any],
                  localizations["uk"] != nil else {
                return key
            }
            return nil
        })

        // Locale-neutral templates (placeholders, numbers, compact S/Z notation) and
        // identity literals (GymApp, language self-names, the email example) now carry
        // explicit Ukrainian values. The only intentional fallback is DELETE: the typed
        // server confirmation token, marked shouldTranslate:false.
        let deleteEntry = try XCTUnwrap(strings["DELETE"] as? [String: Any])
        XCTAssertEqual(deleteEntry["shouldTranslate"] as? Bool, false)
        // Built-in exercise labels use stable catalog identity plus the reviewed
        // Ukrainian names below, instead of Localizable.xcstrings lookup.
        for definition in BuiltInExerciseCatalog.definitions {
            XCTAssertFalse(definition.ukrainianName.trimmingCharacters(in: .whitespaces).isEmpty)
            XCTAssertNotEqual(definition.ukrainianName, definition.englishName)
        }

        XCTAssertEqual(missingUkrainianKeys, ["DELETE"])
    }

    private func missionSummary(
        workoutID: UUID = UUID(),
        date: Date,
        exerciseCount: Int,
        setCount: Int
    ) -> WorkoutSessionSummary {
        WorkoutSessionSummary(
            workoutID: workoutID,
            date: date,
            note: nil,
            exerciseCount: exerciseCount,
            setCount: setCount,
            totalVolume: 0
        )
    }

    private func mission(
        _ id: String,
        in snapshot: GamificationSnapshot
    ) throws -> MissionSnapshot {
        try XCTUnwrap(snapshot.missions.all.first { $0.id == id })
    }

    func testExerciseEditorSheetAsksBeforeDroppingUnsavedEdits() throws {
        let source = try iosSource("GymApp/UI/Screens/ExercisesView.swift")
        XCTAssertTrue(source.contains(".interactiveDismissDisabled(hasUnsavedChanges)"))
        XCTAssertTrue(source.contains("showingDiscardConfirmation = true"))
        XCTAssertTrue(source.contains("static func hasUnsavedChanges("))
        for copy in [
            "Discard exercise changes?", "Відкинути зміни вправи?", "Отменить изменения упражнения?",
            "Discard changes", "Відкинути зміни", "Отменить изменения",
            "Keep editing", "Продовжити редагування", "Продолжить редактирование",
            "Your edits will be lost.", "Зміни буде втрачено.", "Изменения будут потеряны."
        ] {
            XCTAssertTrue(source.contains("\"\(copy)\""), copy)
        }
    }

    private func iosSource(_ relativePath: String) throws -> String {
        let projectRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: projectRoot.appendingPathComponent(relativePath),
            encoding: .utf8
        )
    }

    private func customExerciseNames(in store: WorkoutStore) -> [String] {
        store.exercises.filter { exercise in
            BuiltInExerciseCatalog.resolvedKey(
                catalogKey: exercise.catalogKey,
                name: exercise.name
            ) == nil
        }.map(\.name)
    }

    func testSetValueCapsuleStepWidthClampsBetween28And36() {
        typealias M = GymSetValueCapsuleMetrics
        // Wide capsule, short value: buttons stay at 36.
        XCTAssertEqual(M.stepWidth(capsuleWidth: 160, contentWidth: 40), 36)
        // Tight: 100pt capsule with a 32pt value leaves 34pt per button.
        XCTAssertEqual(M.stepWidth(capsuleWidth: 100, contentWidth: 32), 34)
        // Very tight: value needs nearly everything -> 28.
        XCTAssertEqual(M.stepWidth(capsuleWidth: 92, contentWidth: 60), 28)
        XCTAssertEqual(M.stepWidth(capsuleWidth: 92, contentWidth: 200), 28)
        // Content may use everything but two minimum buttons.
        XCTAssertEqual(M.maxContentWidth(capsuleWidth: 92), 36)
        XCTAssertEqual(M.maxContentWidth(capsuleWidth: 40), 0)
    }

    func testProgressPeakWeightUsesWholeMonthNotChartWindow() {
        let exerciseID = UUID()
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        // 10 sessions; the heaviest is the first, outside the last-8 chart window.
        let weights: [Double] = [120, 80, 82, 84, 86, 88, 90, 92, 94, 96]
        let history = weights.enumerated().map { index, weight in
            ExerciseHistoryEntry(
                setID: UUID(),
                workoutID: UUID(),
                sessionDate: start.addingTimeInterval(Double(index) * 86_400),
                exerciseID: exerciseID,
                exerciseName: "Bench Press",
                weight: weight,
                reps: 5,
                setOrderIndex: 0
            )
        }
        let points = ExerciseProgressPoint.make(from: history)
        XCTAssertEqual(points.count, 10)
        XCTAssertEqual(ExerciseProgressPoint.peakWeight(in: points), 120)
        XCTAssertEqual(ExerciseProgressPoint.peakWeight(in: Array(points.suffix(8))), 96)
        XCTAssertEqual(ExerciseProgressPoint.peakWeight(in: []), 0)
    }
}

private final class FakeGarminPhoneConnectIQTransport: GarminPhoneConnectIQTransport {
    struct SentMessage {
        let message: [String: Any]
        let app: IQApp
    }

    var selectionResponse: [IQDevice]?
    var statuses: [UUID: IQDeviceStatus] = [:]
    var sendCompletionResult: Bool? = true
    private(set) var sent: [SentMessage] = []
    private(set) var initializedURLScheme: String?
    private var deviceDelegates: [UUID: IQDeviceEventDelegate] = [:]
    private var appDelegates: [UUID: IQAppMessageDelegate] = [:]

    func initialize(urlScheme: String) {
        initializedURLScheme = urlScheme
    }

    func showDeviceSelection() {}

    func parseDeviceSelectionResponse(from _: URL) -> [IQDevice]? {
        selectionResponse
    }

    func registerDeviceEvents(_ device: IQDevice, delegate: IQDeviceEventDelegate) {
        deviceDelegates[device.uuid as UUID] = delegate
    }

    func unregisterAllDeviceEvents(delegate _: IQDeviceEventDelegate) {
        deviceDelegates.removeAll()
    }

    func deviceStatus(_ device: IQDevice) -> IQDeviceStatus {
        statuses[device.uuid as UUID] ?? .notConnected
    }

    func registerAppMessages(_ app: IQApp, delegate: IQAppMessageDelegate) {
        appDelegates[app.device.uuid as UUID] = delegate
    }

    func unregisterAllAppMessages(delegate _: IQAppMessageDelegate) {
        appDelegates.removeAll()
    }

    func send(
        _ message: [String: Any],
        to app: IQApp,
        completion: @escaping (Bool) -> Void
    ) {
        sent.append(SentMessage(message: message, app: app))
        if let sendCompletionResult {
            completion(sendCompletionResult)
        }
    }
}

private struct ProgressionSessionInput {
    let exerciseCount: Int
    let setCount: Int
    let volume: Double
}

private struct ProgressionGoldenRow {
    let id: String
    let sessions: [ProgressionSessionInput]
    let totalXP: Int
    let level: Int
    let levelStartXP: Int
    let nextLevelXP: Int
}

private final class InMemoryKeychainStore: KeychainStoring {
    private let lock = NSLock()
    private var values: [String: Data] = [:]
    var accountsThatFailSave = Set<String>()
    var accountsThatFailDeletion = Set<String>()

    var allData: [Data] {
        lock.withLock { Array(values.values) }
    }

    func save(_ data: Data, account: String) throws {
        try lock.withLock {
            if accountsThatFailSave.contains(account) {
                throw NSError(domain: "GymAppTests.KeychainSave", code: 1)
            }
            values[account] = data
        }
    }

    func read(account: String) throws -> Data? {
        lock.withLock { values[account] }
    }

    func delete(account: String) throws {
        try lock.withLock {
            if accountsThatFailDeletion.contains(account) {
                throw NSError(domain: "GymAppTests.KeychainDelete", code: 1)
            }
            _ = values.removeValue(forKey: account)
        }
    }
}

@MainActor
private final class RemoteStateGate {
    private let values: [String: Data]
    private let expectations: [String: XCTestExpectation]
    private var continuations: [String: CheckedContinuation<Data?, Error>] = [:]

    init(values: [String: Data], expectations: [String: XCTestExpectation]) {
        self.values = values
        self.expectations = expectations
    }

    func expectation(for userID: String) -> XCTestExpectation {
        expectations[userID]!
    }

    func load(userID: String) async throws -> Data? {
        guard values[userID] != nil else {
            throw NSError(domain: "GymAppTests.RemoteState", code: 1)
        }
        expectations[userID]?.fulfill()
        return try await withCheckedThrowingContinuation { continuation in
            continuations[userID] = continuation
        }
    }

    func release(userID: String) {
        guard let continuation = continuations.removeValue(forKey: userID) else { return }
        continuation.resume(returning: values[userID])
    }
}

private func garminRequestBody(_ request: URLRequest) throws -> [String: Any] {
    try XCTUnwrap(
        JSONSerialization.jsonObject(with: try XCTUnwrap(request.httpBody)) as? [String: Any]
    )
}

private func accountDeletionPrerequisiteResponse(
    for request: URLRequest,
    cloud: CloudAccountSession,
    allowRefresh: Bool = false
) throws -> (HTTPURLResponse, Data)? {
    let body = try request.httpBody.flatMap {
        try XCTUnwrap(JSONSerialization.jsonObject(with: $0) as? [String: Any])
    } ?? [:]
    let components = request.url.flatMap {
        URLComponents(url: $0, resolvingAgainstBaseURL: false)
    }
    let grantType = components?.queryItems?.first(where: { $0.name == "grant_type" })?.value

    if request.url?.path == "/auth/v1/token", grantType == "password" {
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(body["email"] as? String, cloud.email)
        XCTAssertEqual(body["password"] as? String, "CurrentPassword123!")
        let refreshToken = try XCTUnwrap(cloud.refreshToken)
        let object: [String: Any] = [
            "access_token": cloud.accessToken,
            "refresh_token": refreshToken,
            "expires_in": 3_600,
            "user": [
                "id": cloud.userID,
                "email": cloud.email,
                "user_metadata": ["display_name": cloud.displayName]
            ]
        ]
        let data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
        return try AuthURLProtocolStub.response(
            for: request,
            json: try XCTUnwrap(String(data: data, encoding: .utf8))
        )
    }

    if allowRefresh,
       request.url?.path == "/auth/v1/token", grantType == "refresh_token" {
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(body["refresh_token"] as? String, cloud.refreshToken)
        let refreshToken = try XCTUnwrap(cloud.refreshToken)
        let object: [String: Any] = [
            "access_token": cloud.accessToken,
            "refresh_token": refreshToken,
            "expires_in": 3_600,
            "user": [
                "id": cloud.userID,
                "email": cloud.email,
                "user_metadata": ["display_name": cloud.displayName]
            ]
        ]
        let data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
        return try AuthURLProtocolStub.response(
            for: request,
            json: try XCTUnwrap(String(data: data, encoding: .utf8))
        )
    }

    if request.url?.path == "/functions/v1/delete-account",
       body["action"] as? String == "prepare" {
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertNil(request.value(forHTTPHeaderField: "X-GymApp-Delete"))
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let object: [String: Any] = [
            "grant": "11111111-2222-4333-8444-555555555555",
            "expiresAt": formatter.string(from: Date().addingTimeInterval(300))
        ]
        let data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
        return try AuthURLProtocolStub.response(
            for: request,
            json: try XCTUnwrap(String(data: data, encoding: .utf8))
        )
    }

    return nil
}

private func workoutDurationSyncResponse(
    for request: URLRequest
) throws -> (HTTPURLResponse, Data) {
    let body = try XCTUnwrap(
        JSONSerialization.jsonObject(with: try XCTUnwrap(request.httpBody)) as? [String: Any]
    )
    let items = try XCTUnwrap(body["p_items"] as? [[String: Any]])
    let response = try JSONSerialization.data(withJSONObject: [
        "version": 2,
        "syncedCount": items.count,
        "changedCount": items.count
    ])
    return try AuthURLProtocolStub.response(
        for: request,
        json: try XCTUnwrap(String(data: response, encoding: .utf8))
    )
}

private func garminTestUUIDv4(_ value: String) -> Bool {
    value.range(
        of: "^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$",
        options: .regularExpression
    ) != nil
}

private func garminTestV3Capability(
    deviceID: String,
    nonce: String,
    accountBinding: String? = nil,
    tag: String = String(repeating: "b", count: 64)
) -> String {
    let owner = "00000000-0000-4000-8000-0000000000a1"
    let resolvedBinding = accountBinding ?? SHA256.hash(data: Data(owner.utf8))
        .map { String(format: "%02x", $0) }
        .joined()
    return "g3.\(resolvedBinding).\(deviceID).\(nonce).\(tag)"
}

private func garminIdempotentCreateResponse(
    for request: URLRequest,
    status: String
) throws -> (HTTPURLResponse, Data) {
    let body = try garminRequestBody(request)
    XCTAssertEqual(body["action"] as? String, "createDeviceIdempotent")
    XCTAssertEqual(body["capabilityVersion"] as? Int, 3)
    let requestID = try XCTUnwrap(body["requestId"] as? String)
    let deviceID = try XCTUnwrap(body["deviceId"] as? String)
    let deviceNonce = try XCTUnwrap(body["deviceNonce"] as? String)
    let displayName = try XCTUnwrap(body["displayName"] as? String)
    let response: [String: Any] = [
        "status": status,
        "requestId": requestID,
        "device": [
            "id": deviceID,
            "device_token": garminTestV3Capability(deviceID: deviceID, nonce: deviceNonce),
            "display_name": displayName,
            "created_at": "2026-08-10T12:00:00Z",
            "last_seen_at": NSNull(),
            "binding_version": 2,
            "token_revision": 1
        ],
        "capabilityVersion": 3
    ]
    let data = try JSONSerialization.data(withJSONObject: response, options: [.sortedKeys])
    return try AuthURLProtocolStub.response(
        for: request,
        json: try XCTUnwrap(String(data: data, encoding: .utf8))
    )
}

/// Holds one stubbed auth response until the test has changed the session.
private final class AuthResponseGate: @unchecked Sendable {
    private let arrived = DispatchSemaphore(value: 0)
    private let released = DispatchSemaphore(value: 0)

    func arriveAndWait() {
        arrived.signal()
        _ = released.wait(timeout: .now() + 10)
    }

    func release() {
        released.signal()
    }

    func waitForArrival() async -> Bool {
        let arrived = self.arrived
        return await Task.detached {
            arrived.wait(timeout: .now() + 10) == .success
        }.value
    }
}

private final class AuthRequestRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var storedRequests: [URLRequest] = []

    var requests: [URLRequest] {
        lock.withLock { storedRequests }
    }

    func append(_ request: URLRequest) {
        lock.withLock { storedRequests.append(request) }
    }
}

private final class BlockingPatchConcurrencyProbe: @unchecked Sendable {
    private let lock = NSLock()
    private let firstRequestRelease = DispatchSemaphore(value: 0)
    private var storedRequestCount = 0
    private var inFlightRequestCount = 0
    private var storedMaximumConcurrentRequestCount = 0
    private var firstRequestWasReleased = false

    var requestCount: Int {
        lock.withLock { storedRequestCount }
    }

    var maximumConcurrentRequestCount: Int {
        lock.withLock { storedMaximumConcurrentRequestCount }
    }

    func beginRequest() -> Int {
        lock.withLock {
            storedRequestCount += 1
            inFlightRequestCount += 1
            storedMaximumConcurrentRequestCount = max(
                storedMaximumConcurrentRequestCount,
                inFlightRequestCount
            )
            return storedRequestCount
        }
    }

    func finishRequest() {
        lock.withLock {
            inFlightRequestCount -= 1
        }
    }

    func waitForFirstRequestRelease() -> Bool {
        firstRequestRelease.wait(timeout: .now() + 10) == .success
    }

    func releaseFirstRequest() {
        let shouldSignal = lock.withLock {
            guard !firstRequestWasReleased else { return false }
            firstRequestWasReleased = true
            return true
        }
        if shouldSignal {
            firstRequestRelease.signal()
        }
    }
}

private final class AuthURLProtocolStub: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host == "owrcbsrectdgaotndtxy.supabase.co"
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        do {
            let materializedRequest = try Self.materializedRequest(request)
            let responseAndData: (HTTPURLResponse, Data)
            if materializedRequest.url?.path == "/rest/v1/rpc/garmin_read_activity_only_workouts"
                || materializedRequest.url?.path == "/rest/v1/rpc/garmin_sync_activity_only_workouts" {
                responseAndData = try Self.response(
                    for: materializedRequest,
                    statusCode: 404,
                    json: #"{"code":"PGRST202","message":"function unavailable"}"#
                )
            } else {
                responseAndData = try handler(materializedRequest)
            }
            let (response, data) = responseAndData
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}

    private static func materializedRequest(_ request: URLRequest) throws -> URLRequest {
        guard request.httpBody == nil, let stream = request.httpBodyStream else { return request }
        stream.open()
        defer { stream.close() }

        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4_096)
        while true {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count < 0 { throw stream.streamError ?? URLError(.cannotDecodeContentData) }
            if count == 0 { break }
            data.append(buffer, count: count)
        }

        var result = request
        result.httpBodyStream = nil
        result.httpBody = data
        return result
    }

    static func response(
        for request: URLRequest,
        statusCode: Int = 200,
        json: String
    ) throws -> (HTTPURLResponse, Data) {
        let url = try XCTUnwrap(request.url)
        let response = try XCTUnwrap(
            HTTPURLResponse(
                url: url,
                statusCode: statusCode,
                httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "application/json"]
            )
        )
        return (response, Data(json.utf8))
    }
}

private final class RemovalFailingFileManager: FileManager, @unchecked Sendable {
    var failRemoval = true

    override func removeItem(at URL: URL) throws {
        if failRemoval {
            throw NSError(domain: "GymAppTests.ForcedRemovalFailure", code: 1)
        }
        try super.removeItem(at: URL)
    }
}

private extension Data {
    var garminTestSHA256Hex: String {
        SHA256.hash(data: self).map { String(format: "%02x", $0) }.joined()
    }
}
