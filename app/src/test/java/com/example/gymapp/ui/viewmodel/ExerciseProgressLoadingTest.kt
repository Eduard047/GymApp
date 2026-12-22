package com.example.gymapp.ui.viewmodel

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ExerciseProgressLoadingTest {
    private fun loading(
        exerciseCount: Int = 3,
        selectedId: Long? = 2L,
        monthHistoryId: Long? = 2L,
        fullHistoryId: Long? = 2L,
        staleEmptyMonth: Boolean = false
    ) = isProgressHistoryLoading(exerciseCount, selectedId, monthHistoryId, fullHistoryId, staleEmptyMonth)

    @Test
    fun loadedResultForTheSelectionEndsLoading() {
        assertFalse(loading())
    }

    @Test
    fun pendingDefaultSelectionIsLoading() {
        assertTrue(loading(selectedId = null, monthHistoryId = null, fullHistoryId = null))
    }

    @Test
    fun noExercisesIsAnEmptyStateNotLoading() {
        assertFalse(loading(exerciseCount = 0, selectedId = null, monthHistoryId = null, fullHistoryId = null))
    }

    @Test
    fun resultOfThePreviousExerciseIsStillLoading() {
        assertTrue(loading(monthHistoryId = 1L))
        assertTrue(loading(fullHistoryId = 1L))
        assertTrue(loading(monthHistoryId = null, fullHistoryId = null))
    }

    @Test
    fun staleEmptyMonthIsStillLoading() {
        assertTrue(loading(staleEmptyMonth = true))
    }
}
