import Foundation

/// The editable weight text in the app language's decimal separator (ru/uk comma, en dot), the same
/// number format as `gymWeightText` but without digit grouping. Typing accepts both '.' and ',' regardless of the phone's region.
/// Parsing mirrors Android's `parseWeightInputOrNull`.
struct GymWeightFieldFormat: ParseableFormatStyle {
    var languageCode: String

    /// Android `MAX_WEIGHT_INPUT_LENGTH`.
    private static let maximumInputLength = 64

    /// Trims, treats ',' as '.', and returns nil for blank, over-long, non-numeric, non-finite,
    /// negative, or above-maximum-weight text.
    nonisolated static func parse(_ text: String) -> Double? {
        let normalized = text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        guard !normalized.isEmpty, normalized.count <= maximumInputLength,
              let number = Double(normalized),
              number.isFinite, number >= 0, number <= ActiveWorkoutStore.maximumWeight else {
            return nil
        }
        return number
    }

    /// Never groups digits: "1,000" would read back as 1 and "1 000" would not parse at all, so a
    /// weight of 1000 kg or more must round-trip through the field as plain digits.
    func format(_ value: Double) -> String {
        value.formatted(
            .number
                .precision(.fractionLength(0 ... 2))
                .grouping(.never)
                .locale(gymAppLocale(languageCode: languageCode))
        )
    }

    var parseStrategy: Strategy { Strategy() }

    struct Strategy: ParseStrategy {
        func parse(_ value: String) throws -> Double {
            guard let number = GymWeightFieldFormat.parse(value) else {
                throw CocoaError(.formatting)
            }
            return number
        }
    }
}

/// The editable reps text: plain ASCII digits within the stepper's bounds (`GymRepsStep`).
/// Blank, zero, above-maximum and non-digit text does not parse, so the field keeps the previous value.
struct GymRepsFieldFormat: ParseableFormatStyle {
    var languageCode: String

    nonisolated static func parse(_ text: String) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.allSatisfy({ $0 >= "0" && $0 <= "9" }),
              let reps = Int(trimmed),
              reps >= GymRepsStep.minimum, reps <= GymRepsStep.maximum else {
            return nil
        }
        return reps
    }

    /// Text kept while typing: digits only, without leading zeros.
    static func sanitize(_ text: String) -> String {
        GymNumericInputNormalizer.normalize(text.filter { $0 >= "0" && $0 <= "9" })
    }

    /// Never groups digits, so the value round-trips through the field.
    func format(_ value: Int) -> String {
        value.formatted(.number.grouping(.never).locale(gymAppLocale(languageCode: languageCode)))
    }

    var parseStrategy: Strategy { Strategy() }

    struct Strategy: ParseStrategy {
        func parse(_ value: String) throws -> Int {
            guard let reps = GymRepsFieldFormat.parse(value) else {
                throw CocoaError(.formatting)
            }
            return reps
        }
    }
}

/// When typed text and the bound number follow each other. Text commits as soon as it parses;
/// blank or invalid text commits `initial`, the value from before the edit. The text is rewritten
/// only when it no longer means the value.
enum GymNumberFieldCommit {
    static func value<Value: Equatable>(
        typed: String, current: Value, initial: Value? = nil, parse: (String) -> Value?
    ) -> Value? {
        guard let next = parse(typed) ?? initial, next != current else { return nil }
        return next
    }

    static func needsRewrite<Value: Equatable>(
        _ text: String, for value: Value, parse: (String) -> Value?
    ) -> Bool {
        parse(text) != value
    }
}
