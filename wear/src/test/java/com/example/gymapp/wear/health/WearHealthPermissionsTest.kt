package com.example.gymapp.wear.health

import org.junit.Assert.assertEquals
import org.junit.Test

class WearHealthPermissionsTest {
    private val notifications = "android.permission.POST_NOTIFICATIONS"
    private val heartRate = WearHealthPermissions.READ_HEART_RATE

    private fun request(missing: List<String>, sdk: Int, granted: Boolean = false, asked: Boolean = false) =
        WearHealthPermissions.startRequest(missing, granted, asked, sdk)

    @Test
    fun notificationsJoinTheHealthRequestFromApi33() {
        assertEquals(listOf(heartRate, notifications), request(listOf(heartRate), sdk = 36))
        assertEquals(listOf(notifications), request(emptyList(), sdk = 33))
        assertEquals(listOf(heartRate), request(listOf(heartRate), sdk = 32))
    }

    @Test
    fun grantedOrAlreadyAskedNotificationsAreNotRequestedAgain() {
        assertEquals(emptyList<String>(), request(emptyList(), sdk = 36, granted = true))
        assertEquals(emptyList<String>(), request(emptyList(), sdk = 36, asked = true))
        assertEquals(listOf(heartRate), request(listOf(heartRate), sdk = 36, asked = true))
    }
}
