package com.example.gymapp.wear.ui

import com.example.gymapp.wear.sync.SyncPaths

/**
 * Wall-clock bookkeeping of one workout: when it started, how long it has been paused in total
 * and whether a pause is open right now. Immutable and persisted with the draft, so a process
 * death neither loses the start time nor counts paused time as training.
 */
data class WorkoutClock(
    val startedAt: Long,
    val pausedTotalMs: Long = 0L,
    val pausedAtMs: Long? = null
) {
    val isPaused: Boolean get() = pausedAtMs != null

    fun pause(nowMs: Long): WorkoutClock = if (isPaused) this else copy(pausedAtMs = nowMs)

    fun resume(nowMs: Long): WorkoutClock {
        val pausedAt = pausedAtMs ?: return this
        return copy(
            pausedTotalMs = pausedTotalMs + (nowMs - pausedAt).coerceAtLeast(0L),
            pausedAtMs = null
        )
    }

    /** Training time so far, without pauses, clamped to the protocol's duration bounds. */
    fun elapsedSeconds(nowMs: Long): Long = activeMillis(nowMs) / 1_000L

    /** The same training time on the elapsedRealtime base of the system's stopwatch. */
    fun stopwatch(nowMs: Long, nowElapsedRealtimeMs: Long): StopwatchTimes = StopwatchTimes(
        timeZeroMs = nowElapsedRealtimeMs - activeMillis(nowMs),
        pausedAtMs = nowElapsedRealtimeMs.takeIf { isPaused }
    )

    private fun activeMillis(nowMs: Long): Long {
        val openPause = pausedAtMs?.let { (nowMs - it).coerceAtLeast(0L) } ?: 0L
        return (nowMs - startedAt - pausedTotalMs.coerceAtLeast(0L) - openPause)
            .coerceIn(0L, SyncPaths.MAX_DURATION_SECONDS * 1_000L)
    }
}

/** A stopwatch on the elapsedRealtime base: counts from [timeZeroMs], frozen at [pausedAtMs]. */
data class StopwatchTimes(val timeZeroMs: Long, val pausedAtMs: Long?)
