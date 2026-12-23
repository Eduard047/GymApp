import XCTest
@testable import GymApp

/// The Profile "Devices" row statuses: "Watches" joins connected watches with " · " in the
/// Android order Garmin · Apple Watch (Wear OS there); "Apple Health" has its own status.
final class WatchesStatusTests: XCTestCase {
    func testNothingConnectedReadsNotConnectedInEveryLanguage() {
        for (language, expected) in [("en", "Not connected"), ("uk", "Не підключено"), ("ru", "Не подключено")] {
            XCTAssertEqual(
                WatchesStatus.summary(garminPaired: false, appleWatchLinked: false, languageCode: language),
                expected
            )
        }
    }

    func testSingleWatchReadsItsNameInEveryLanguage() {
        for language in ["en", "uk", "ru"] {
            XCTAssertEqual(WatchesStatus.summary(garminPaired: true, languageCode: language), "Garmin")
            XCTAssertEqual(
                WatchesStatus.summary(garminPaired: false, appleWatchLinked: true, languageCode: language),
                "Apple Watch"
            )
        }
    }

    func testBothWatchesAreJoinedWithMiddleDotGarminFirst() {
        for language in ["en", "uk", "ru"] {
            XCTAssertEqual(
                WatchesStatus.summary(garminPaired: true, appleWatchLinked: true, languageCode: language),
                "Garmin · Apple Watch"
            )
        }
    }

    func testAppleHealthRowStatusInEveryLanguage() {
        for (language, connected, disconnected) in [
            ("en", "Connected", "Not connected"),
            ("uk", "Підключено", "Не підключено"),
            ("ru", "Подключено", "Не подключено")
        ] {
            XCTAssertEqual(WatchesStatus.health(connected: true, languageCode: language), connected)
            XCTAssertEqual(WatchesStatus.health(connected: false, languageCode: language), disconnected)
        }
    }
}
