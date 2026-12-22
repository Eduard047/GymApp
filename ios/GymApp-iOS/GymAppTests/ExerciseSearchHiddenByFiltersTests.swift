import XCTest
@testable import GymApp

final class ExerciseSearchHiddenByFiltersTests: XCTestCase {
    private let exercises = [
        Exercise(name: "Sled Drag"),
        Exercise(name: "Farmer Walk", isFavorite: true)
    ]

    private func matches(_ query: String) -> Bool {
        exerciseSearchMatchesIgnoringFilters(
            exercises: exercises,
            query: query,
            muscleMappings: []
        )
    }

    func testMatchThatFiltersCanHideIsFound() {
        // Not a favorite, so a Favorites filter would hide it.
        XCTAssertTrue(matches("sled"))
        XCTAssertTrue(matches("  Sled Drag "))
    }

    func testNoMatchOrBlankQueryOffersNoReveal() {
        XCTAssertFalse(matches("zzzzzz"))
        XCTAssertFalse(matches("   "))
        XCTAssertFalse(matches(""))
    }
}
