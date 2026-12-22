package com.example.gymapp.util

import com.example.gymapp.data.repository.WorkoutDataLimits

/**
 * Parses weight input allowing both comma and dot as decimal separators.
 * Returns null for blank or invalid values. Bodyweight/no-added-load sets use the explicit text
 * value `0`, so clearing the field cannot silently change a workout.
 */
fun parseWeightInputOrNull(input: String): Double? {
    val normalized = input
        .trim()
        .replace(',', '.')

    if (normalized.isBlank()) return null
    if (normalized.length > MAX_WEIGHT_INPUT_LENGTH) {
        return null
    }

    return normalized.toDoubleOrNull()?.takeIf(WorkoutDataLimits::isValidWeight)
}

/**
 * Text a weight field should show once editing ends. Blank or unparseable text reverts to the
 * last valid text (like iPhone's number field), so clearing the field never silently writes 0 kg;
 * an explicit "0" is valid and stays. With no earlier valid text the input is kept unchanged.
 */
fun resolveWeightFieldCommit(text: String, lastValid: String?): String =
    if (parseWeightInputOrNull(text) != null) text else lastValid ?: text

/**
 * Drops leading zeros that sit in front of another digit while a weight is typed: "006" -> "6",
 * "0060" -> "60", "00.5" -> "0.5". A lone "0", "0.5", "0,5", blank text and anything without a
 * leading zero are returned unchanged; the decimal-separator rules stay with [parseWeightInputOrNull].
 */
fun normalizeWeightInput(input: String): String = LEADING_ZEROS.replaceFirst(input, "")

/** [normalizeWeightInput] applied to an edit, with the selection moved by the zeros that were dropped. */
data class NormalizedWeightEdit(val text: String, val selectionStart: Int, val selectionEnd: Int)

fun normalizeWeightEdit(text: String, selectionStart: Int, selectionEnd: Int): NormalizedWeightEdit {
    val normalized = normalizeWeightInput(text)
    val removed = text.length - normalized.length
    return NormalizedWeightEdit(
        text = normalized,
        selectionStart = (selectionStart - removed).coerceIn(0, normalized.length),
        selectionEnd = (selectionEnd - removed).coerceIn(0, normalized.length)
    )
}

/** Whole repetitions from 1 to [WorkoutDataLimits.MAX_REPS]; null for anything else. */
internal fun parseRepsInputOrNull(input: String): Int? =
    input.trim().toIntOrNull()?.takeIf(WorkoutDataLimits::isValidReps)

/** [resolveWeightFieldCommit] for reps: blank, "0" or unparseable text reverts to the last valid text. */
internal fun resolveRepsFieldCommit(text: String, lastValid: String?): String =
    if (parseRepsInputOrNull(text) != null) text else lastValid ?: text

/**
 * [normalizeWeightEdit] for reps: an edit that adds anything but digits, or goes past
 * [WorkoutDataLimits.MAX_REPS], is refused and [previous] stays.
 */
internal fun normalizeRepsEdit(
    previous: String,
    text: String,
    selectionStart: Int,
    selectionEnd: Int
): NormalizedWeightEdit {
    val normalized = normalizeWeightEdit(text, selectionStart, selectionEnd)
    val accepted = normalized.text.isEmpty() || (
        normalized.text.all { it in '0'..'9' } &&
            normalized.text.toLongOrNull()?.let { it <= WorkoutDataLimits.MAX_REPS } == true
        )
    return if (accepted) normalized else NormalizedWeightEdit(previous, previous.length, previous.length)
}

/**
 * One focus of a number field: [restoreTo] is what the field returns to (through
 * [resolveWeightFieldCommit] / [resolveRepsFieldCommit]) when it is left blank or invalid. It is the
 * value at focus gain, or a later one set from outside (stepper, voice, 'previous' caption); the
 * field's own edits never move it.
 */
internal data class NumberFieldFocus(
    val restoreTo: String,
    private val seen: String = restoreTo,
    private val typed: List<String> = emptyList()
) {
    /** The field itself sent [text] as the new value. */
    fun typed(text: String): NumberFieldFocus = copy(typed = typed + text)

    /** [value] is what the field shows now; one it did not send itself was set from outside. */
    fun observed(value: String): NumberFieldFocus {
        if (value == seen) return this
        val own = typed.indexOf(value)
        return if (own >= 0) copy(seen = value, typed = typed.drop(own + 1)) else NumberFieldFocus(value)
    }
}

private val LEADING_ZEROS = Regex("^0+(?=[0-9])")

private const val MAX_WEIGHT_INPUT_LENGTH = 64
