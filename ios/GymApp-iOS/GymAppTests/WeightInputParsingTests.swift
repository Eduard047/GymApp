import XCTest
@testable import GymApp

final class WeightInputParsingTests: XCTestCase {
    func testAcceptsBothDecimalSeparators() {
        XCTAssertEqual(GymWeightFieldFormat.parse("2,5"), 2.5)
        XCTAssertEqual(GymWeightFieldFormat.parse("2.5"), 2.5)
        XCTAssertEqual(GymWeightFieldFormat.parse("1,25"), 1.25)
        XCTAssertEqual(GymWeightFieldFormat.parse(" 82,5 "), 82.5)
        XCTAssertEqual(GymWeightFieldFormat.parse(" 80 "), 80)
    }

    func testZeroIsValidBodyweightValue() {
        XCTAssertEqual(GymWeightFieldFormat.parse("0"), 0)
    }

    func testRejectsBlankAndGarbage() {
        XCTAssertNil(GymWeightFieldFormat.parse(""))
        XCTAssertNil(GymWeightFieldFormat.parse("   "))
        XCTAssertNil(GymWeightFieldFormat.parse("abc"))
        XCTAssertNil(GymWeightFieldFormat.parse("2,5,0"))
        XCTAssertNil(GymWeightFieldFormat.parse("2.5.0"))
    }

    func testRejectsNonFiniteNegativeAndOutOfRange() {
        XCTAssertNil(GymWeightFieldFormat.parse("NaN"))
        XCTAssertNil(GymWeightFieldFormat.parse("Infinity"))
        XCTAssertNil(GymWeightFieldFormat.parse("-Infinity"))
        XCTAssertNil(GymWeightFieldFormat.parse("-5"))
        XCTAssertNil(GymWeightFieldFormat.parse("-0.01"))
        XCTAssertEqual(GymWeightFieldFormat.parse("1000000"), 1_000_000)
        XCTAssertNil(GymWeightFieldFormat.parse("1000000.01"))
        XCTAssertNil(GymWeightFieldFormat.parse(String(repeating: "1", count: 65)))
    }

    func testFormatStyleParseThrowsOnInvalid() throws {
        let style = GymWeightFieldFormat(languageCode: "ru")
        XCTAssertEqual(try style.parseStrategy.parse("2,5"), 2.5)
        XCTAssertThrowsError(try style.parseStrategy.parse("abc"))
    }

    func testTypedNumberCommitsOnlyWhenItParses() {
        let weight = GymWeightFieldFormat.parse
        XCTAssertEqual(GymNumberFieldCommit.value(typed: "6", current: 40.0, parse: weight), 6)
        XCTAssertEqual(GymNumberFieldCommit.value(typed: "62,5", current: 6.0, parse: weight), 62.5)
        XCTAssertNil(GymNumberFieldCommit.value(typed: "", current: 40.0, parse: weight))
        XCTAssertNil(GymNumberFieldCommit.value(typed: "2,5,0", current: 40.0, parse: weight))
        XCTAssertNil(GymNumberFieldCommit.value(typed: "0", current: 8, parse: GymRepsFieldFormat.parse))
    }

    /// Feeds each text through the commit rule the way the field does during one edit.
    private func committed<Value: Equatable>(
        _ typed: [String], from initial: Value, parse: (String) -> Value?
    ) -> Value {
        typed.reduce(initial) { current, text in
            GymNumberFieldCommit.value(typed: text, current: current, initial: initial, parse: parse)
                ?? current
        }
    }

    func testClearedNumberReturnsToTheValueFromBeforeTheEdit() {
        let weight = GymWeightFieldFormat.parse
        XCTAssertEqual(committed(["6", ""], from: 60.0, parse: weight), 60)
        XCTAssertEqual(committed(["6", "", "8"], from: 60.0, parse: weight), 8)
        XCTAssertEqual(committed(["6", "."], from: 60.0, parse: weight), 60)
        XCTAssertEqual(committed(["6", "0"], from: 60.0, parse: weight), 0)
        XCTAssertEqual(committed(["1", "0"], from: 8, parse: GymRepsFieldFormat.parse), 8)
    }

    func testTypedTextIsNotReformattedWhileItMeansTheValue() {
        let weight = GymWeightFieldFormat.parse
        XCTAssertFalse(GymNumberFieldCommit.needsRewrite("2,", for: 2.0, parse: weight))
        XCTAssertFalse(GymNumberFieldCommit.needsRewrite("2.50", for: 2.5, parse: weight))
        XCTAssertTrue(GymNumberFieldCommit.needsRewrite("40", for: 42.5, parse: weight))
        XCTAssertTrue(GymNumberFieldCommit.needsRewrite("", for: 40.0, parse: weight))
    }
}
