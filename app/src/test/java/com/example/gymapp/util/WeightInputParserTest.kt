package com.example.gymapp.util

import com.example.gymapp.data.repository.WorkoutDataLimits
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class WeightInputParserTest {
    @Test
    fun parserAcceptsLocalizedFiniteWeights() {
        assertEquals(0.0, parseWeightInputOrNull("0"))
        assertEquals(82.5, parseWeightInputOrNull(" 82,5 "))
    }

    @Test
    fun parserRejectsNonFiniteNumbers() {
        assertNull(parseWeightInputOrNull(""))
        assertNull(parseWeightInputOrNull("   "))
        assertNull(parseWeightInputOrNull("NaN"))
        assertNull(parseWeightInputOrNull("Infinity"))
        assertNull(parseWeightInputOrNull("-Infinity"))
        assertNull(parseWeightInputOrNull("-0.01"))
        assertNull(parseWeightInputOrNull((WorkoutDataLimits.MAX_WEIGHT + 0.01).toString()))
        assertNull(parseWeightInputOrNull("1".repeat(65)))
    }

    @Test
    fun blankOrInvalidFieldRevertsToPreviousValue() {
        assertEquals("80", resolveWeightFieldCommit("", "80"))
        assertEquals("80", resolveWeightFieldCommit("   ", "80"))
        assertEquals("80", resolveWeightFieldCommit("2.5.0", "80"))
        assertEquals("", resolveWeightFieldCommit("", null))
    }

    @Test
    fun explicitZeroAndDecimalsAreKept() {
        assertEquals("0", resolveWeightFieldCommit("0", "80"))
        assertEquals("12,5", resolveWeightFieldCommit("12,5", "80"))
        assertEquals(0.0, parseWeightInputOrNull(resolveWeightFieldCommit("0", "80")))
        assertEquals(12.5, parseWeightInputOrNull(resolveWeightFieldCommit("12,5", "80")))
    }

    @Test
    fun leadingZerosBeforeADigitAreStripped() {
        assertEquals("6", normalizeWeightInput("006"))
        assertEquals("60", normalizeWeightInput("0060"))
        assertEquals("60", normalizeWeightInput("060"))
        assertEquals("0.5", normalizeWeightInput("00.5"))
        assertEquals("0,5", normalizeWeightInput("00,5"))
        assertEquals("100", normalizeWeightInput("0100"))
    }

    @Test
    fun zeroAndDecimalsAreKept() {
        assertEquals("0", normalizeWeightInput("0"))
        assertEquals("0", normalizeWeightInput("00"))
        assertEquals("", normalizeWeightInput(""))
        assertEquals("0.5", normalizeWeightInput("0.5"))
        assertEquals("0,5", normalizeWeightInput("0,5"))
        assertEquals("60", normalizeWeightInput("60"))
        assertEquals("100.5", normalizeWeightInput("100.5"))
        assertEquals("60.", normalizeWeightInput("60."))
    }

    @Test
    fun typingOverASelectedZeroGivesTheTypedValue() {
        // "0" fully selected, then "6" then "0": the field never shows "006".
        assertEquals(NormalizedWeightEdit("6", 1, 1), normalizeWeightEdit("6", 1, 1))
        assertEquals(NormalizedWeightEdit("60", 2, 2), normalizeWeightEdit("60", 2, 2))
    }

    @Test
    fun typingAtTheEndOfAZeroWithoutSelectionDropsTheZeros() {
        // Caret after "0", the user types "60": "060" then caret moves with the dropped zero.
        assertEquals(NormalizedWeightEdit("60", 2, 2), normalizeWeightEdit("060", 3, 3))
        assertEquals(NormalizedWeightEdit("6", 1, 1), normalizeWeightEdit("006", 3, 3))
        assertEquals(NormalizedWeightEdit("0.5", 3, 3), normalizeWeightEdit("00.5", 4, 4))
    }

    @Test
    fun selectionNeverEscapesTheNormalizedText() {
        assertEquals(NormalizedWeightEdit("6", 0, 1), normalizeWeightEdit("006", 0, 3))
        assertEquals(NormalizedWeightEdit("5", 0, 0), normalizeWeightEdit("005", 1, 1))
    }

    @Test
    fun repsCommitRevertsBlankZeroAndOutOfRangeText() {
        assertEquals("8", resolveRepsFieldCommit("", "8"))
        assertEquals("8", resolveRepsFieldCommit("0", "8"))
        assertEquals("8", resolveRepsFieldCommit("10001", "8"))
        assertEquals("20", resolveRepsFieldCommit("20", "8"))
        assertEquals("", resolveRepsFieldCommit("", null))
    }

    @Test
    fun repsEditKeepsDigitsStripsLeadingZerosAndRefusesPastTheLimit() {
        assertEquals(NormalizedWeightEdit("", 0, 0), normalizeRepsEdit("8", "", 0, 0))
        assertEquals(NormalizedWeightEdit("0", 1, 1), normalizeRepsEdit("", "0", 1, 1))
        assertEquals(NormalizedWeightEdit("20", 2, 2), normalizeRepsEdit("0", "020", 3, 3))
        assertEquals(NormalizedWeightEdit("10000", 5, 5), normalizeRepsEdit("1000", "10000", 5, 5))
        assertEquals(NormalizedWeightEdit("1000", 4, 4), normalizeRepsEdit("1000", "10001", 5, 5))
        assertEquals(NormalizedWeightEdit("8", 1, 1), normalizeRepsEdit("8", "8.", 2, 2))
        assertEquals(NormalizedWeightEdit("8", 1, 1), normalizeRepsEdit("8", "-8", 1, 1))
        assertEquals(NormalizedWeightEdit("8", 1, 1), normalizeRepsEdit("8", "99999999999999999999", 20, 20))
    }

    @Test
    fun clearedFieldReturnsToTheValueItHadOnFocus() {
        val weight = NumberFieldFocus("60").typed("6").observed("6").typed("").observed("")
        assertEquals("60", resolveWeightFieldCommit("", weight.restoreTo))
        assertEquals("8", resolveWeightFieldCommit("8", NumberFieldFocus("60").typed("").typed("8").restoreTo))
        val reps = NumberFieldFocus("8").typed("0").observed("0")
        assertEquals("8", resolveRepsFieldCommit("0", reps.restoreTo))
    }

    @Test
    fun valueSetFromOutsideBecomesTheOneToReturnTo() {
        val stepped = NumberFieldFocus("60").observed("62.5").typed("").observed("")
        assertEquals("62.5", resolveWeightFieldCommit("", stepped.restoreTo))
        // Own edits that reach the screen late are still not taken for outside changes.
        val late = NumberFieldFocus("60").typed("6").typed("").observed("6").observed("")
        assertEquals("60", late.restoreTo)
    }
}
