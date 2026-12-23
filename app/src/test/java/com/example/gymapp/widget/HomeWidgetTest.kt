package com.example.gymapp.widget

import com.example.gymapp.data.repository.SmartWorkoutFocus
import com.example.gymapp.data.repository.WeeklyTrainingDecision
import com.example.gymapp.ui.viewmodel.TodayCardTitle
import com.example.gymapp.ui.viewmodel.todayCardTitle
import com.example.gymapp.util.trainingProfileAccountKey
import java.io.File
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class HomeWidgetTest {
    private class MemoryPersistence : HomeWidgetPersistence {
        val values = mutableMapOf<String, String>()
        override fun read(key: String): String? = values[key]
        override fun write(values: Map<String, String?>): Boolean {
            values.forEach { (key, value) ->
                if (value == null) this.values.remove(key) else this.values[key] = value
            }
            return true
        }
    }

    private val persistence = MemoryPersistence()
    private val store = HomeWidgetStore(persistence)
    private val owner = trainingProfileAccountKey("local_one")
    private val other = trainingProfileAccountKey("local_two")
    private val week = HomeWidgetWeek(listOf(20808L, 20809L), 4, active = false, language = "en")

    @Test
    fun sharedCases() {
        val direct = File("shared/home-widget-v1.json")
        val file = if (direct.isFile) direct else File("../shared/home-widget-v1.json")
        val root = JSONObject(file.readText())
        assertEquals(
            HOME_WIDGET_NEXT_TITLE_MAXIMUM_AGE_DAYS,
            root.getLong("nextWorkoutMaximumAgeDays")
        )
        val cases = root.getJSONArray("cases")
        assertTrue(cases.length() > 0)
        for (index in 0 until cases.length()) {
            val case = cases.getJSONObject(index)
            val name = case.getString("name")
            val snapshot = case.optJSONObject("snapshot")?.let { json ->
                val days = json.getJSONArray("trainedEpochDays")
                HomeWidgetSnapshot(
                    trainedEpochDays = (0 until days.length()).map(days::getLong),
                    weeklyTarget = json.getInt("weeklyTarget"),
                    nextTitle = json.stringOrNull("nextTitle"),
                    active = json.getBoolean("active"),
                    savedEpochDay = json.getLong("savedEpochDay"),
                    titleTodayOnly = json.optBoolean("titleTodayOnly", false)
                )
            }
            val state = homeWidgetState(snapshot, case.getLong("todayEpochDay"))
            val expected = case.getJSONObject("expected")
            if (expected.getString("state") == "signedOut") {
                assertEquals(name, HomeWidgetState.SignedOut, state)
                continue
            }
            val days = expected.getJSONArray("trainedWeekdays")
            assertEquals(
                name,
                HomeWidgetState.Week(
                    active = expected.getString("state") == "active",
                    trainedWeekdays = (0 until days.length()).map(days::getInt),
                    target = expected.getInt("target"),
                    nextTitle = expected.stringOrNull("nextTitle"),
                    doneToday = expected.getBoolean("doneToday"),
                    titleTodayOnly = expected.stringOrNull("nextTitle") != null &&
                        snapshot?.titleTodayOnly == true
                ),
                state
            )
            assertEquals(name, expected.getInt("trained"), (state as HomeWidgetState.Week).trainedWeekdays.size)
        }
    }

    @Test
    fun snapshotRoundTripsThroughTheStore() {
        store.bind(owner)
        assertNull(store.read())
        assertTrue(store.writeWeek(owner, week))
        assertFalse("same content is not written again", store.writeWeek(owner, week))
        assertTrue(store.writeTitle(owner, HomeWidgetTitle("Upper", 20810L)))
        assertEquals(
            HomeWidgetSnapshot(listOf(20808L, 20809L), 4, "Upper", false, 20810L),
            store.read()
        )
        assertTrue(store.writeTitle(owner, HomeWidgetTitle("Rest", 20810L, todayOnly = true)))
        assertEquals(true, store.read()?.titleTodayOnly)
        assertTrue(store.writeTitle(owner, HomeWidgetTitle(null, 20810L)))
        assertNull(store.read()?.nextTitle)
    }

    @Test
    fun ownerChangeErasesBeforeTheNextOwnerAndRefusesLateWrites() {
        store.bind(owner)
        store.writeWeek(owner, week)
        store.writeTitle(owner, HomeWidgetTitle("Legs", 20810L))
        assertFalse(store.bind(owner))

        assertTrue(store.bind(other))
        assertNull(store.read())
        assertFalse(store.writeWeek(owner, week))
        assertFalse(store.writeTitle(owner, HomeWidgetTitle("Legs", 20810L)))
        store.writeWeek(other, week)
        assertNull("the previous owner's title is gone", store.read()?.nextTitle)

        assertTrue(store.bind(null))
        assertNull(store.read())
        assertTrue(persistence.values.isEmpty())
        assertFalse(store.bind(null))
        assertFalse(store.writeWeek(owner, week))
    }

    @Test
    fun deletionErasesOnlyThatOwner() {
        store.bind(owner)
        store.writeWeek(owner, week)
        assertTrue(store.eraseOwner("local_two"))
        assertNotNull(store.read())
        assertTrue(store.eraseOwner("local_one"))
        assertNull(store.read())
        assertTrue(persistence.values.isEmpty())
    }

    @Test
    fun damagedOrOutOfBoundsDataReadsAsSignedOut() {
        val valid = HomeWidgetCodec.encode(week)
        assertEquals(week, HomeWidgetCodec.decodeWeek(valid))
        fun damaged(change: (JSONObject) -> Unit) =
            HomeWidgetCodec.decodeWeek(JSONObject(valid).also(change).toString())
        assertNull(HomeWidgetCodec.decodeWeek(""))
        assertNull(HomeWidgetCodec.decodeWeek("{"))
        assertNull(HomeWidgetCodec.decodeWeek(valid + " ".repeat(2_000)))
        assertNull(damaged { it.put("v", 2) })
        assertNull(damaged { it.put("target", 0) })
        assertNull(damaged { it.put("target", "4") })
        assertNull(damaged { it.put("active", "false") })
        assertNull(damaged { it.put("days", "20808") })
        assertNull(damaged { it.put("days", org.json.JSONArray(List(8) { 20808L })) })
        assertNull(damaged { it.put("days", org.json.JSONArray(listOf(-1))) })
        assertNull(damaged { it.put("days", org.json.JSONArray(listOf(1.5))) })
        assertNull(damaged { it.remove("language") })

        val title = HomeWidgetTitle("x".repeat(200), 20810L)
        assertEquals(80, HomeWidgetCodec.decodeTitle(HomeWidgetCodec.encode(title))?.key?.length)
        assertNull(HomeWidgetCodec.decodeTitle("""{"v":1,"key":7,"day":20810}"""))
        assertNull(HomeWidgetCodec.decodeTitle("""{"v":1,"key":null,"day":-5}"""))
        assertNull(HomeWidgetCodec.decodeTitle("""{"v":1,"key":"Rest","day":1,"todayOnly":"yes"}"""))

        store.bind(owner)
        store.writeWeek(owner, week)
        persistence.values["title"] = "broken"
        assertNull(store.read())
        persistence.values.remove("title")
        persistence.values["week"] = "broken"
        assertNull(store.read())
        assertEquals(HomeWidgetState.SignedOut, homeWidgetState(store.read(), 20810L))
    }

    @Test
    fun todayTitleChoice() {
        val train = WeeklyTrainingDecision.Train
        val rest = WeeklyTrainingDecision.Rest
        val recovery = WeeklyTrainingDecision.Recovery
        val legs = SmartWorkoutFocus.Legs
        assertEquals(TodayCardTitle.Completed, todayCardTitle(true, rest, legs, true))
        assertEquals(TodayCardTitle.Rest, todayCardTitle(false, rest, legs, true))
        assertEquals(TodayCardTitle.Recovery, todayCardTitle(false, recovery, legs, false))
        assertEquals(TodayCardTitle.Focus(legs), todayCardTitle(false, train, legs, true))
        assertEquals(TodayCardTitle.SavedPlan, todayCardTitle(false, null, null, true))
        assertEquals(TodayCardTitle.Start, todayCardTitle(false, null, null, false))

        assertEquals("Legs", homeWidgetTitleKey(false, train, legs, false))
        assertEquals(HOME_WIDGET_TITLE_REST, homeWidgetTitleKey(false, rest, legs, false))
        assertEquals(HOME_WIDGET_TITLE_RECOVERY, homeWidgetTitleKey(false, recovery, legs, false))
        assertEquals(HOME_WIDGET_TITLE_SAVED_PLAN, homeWidgetTitleKey(false, null, null, true))
        assertNull(homeWidgetTitleKey(false, null, null, false))
        assertNull("a finished day names no workout", homeWidgetTitleKey(true, train, legs, true))

        assertTrue(homeWidgetTitleIsTodayOnly(HOME_WIDGET_TITLE_REST))
        assertTrue(homeWidgetTitleIsTodayOnly(HOME_WIDGET_TITLE_RECOVERY))
        assertFalse(homeWidgetTitleIsTodayOnly("Legs"))
        assertFalse(homeWidgetTitleIsTodayOnly(null))
    }

    @Test
    fun largeTextDropsWholeLinesInsteadOfCuttingThem() {
        val normal = { sp: Float -> sp }
        val doubled = { sp: Float -> sp * 2 }
        fun small(height: Int, active: Boolean = false, sp: (Float) -> Float = normal) =
            homeWidgetLines(medium = false, active = active, heightDp = height, spToDp = sp)

        val roomy = small(180)
        assertTrue(roomy.showLabel && roomy.showCount && roomy.showDots && roomy.showNextLabel)
        assertFalse(roomy.compactPadding)
        assertEquals(2, roomy.titleLines)

        // The "Next" caption goes first, then the second title line.
        val shorter = small(130)
        assertFalse(shorter.showNextLabel)
        assertEquals(2, shorter.titleLines)
        val shortest = small(110)
        assertFalse(shortest.showNextLabel)
        assertEquals(1, shortest.titleLines)
        assertTrue(shortest.showLabel && shortest.showCount && shortest.showDots)

        val large = small(110, sp = doubled)
        assertTrue(large.compactPadding)
        assertTrue("the dots still show the week", large.showDots)
        assertFalse("a line that does not fit is dropped whole", large.showCount)

        val active = small(110, active = true)
        assertTrue(active.showContinue)
        assertEquals(2, active.titleLines)

        val medium = homeWidgetLines(medium = true, active = false, heightDp = 120, spToDp = normal)
        assertTrue(medium.showLabel && medium.showCount && medium.showDots && medium.showDayNames)
        assertTrue(medium.showNextLabel)
        assertEquals(2, medium.titleLines)

        val done = homeWidgetLines(
            medium = true, active = false, status = true, heightDp = 120, spToDp = normal
        )
        assertFalse(done.showNextLabel)
        assertEquals(2, done.titleLines)
    }

    private fun JSONObject.stringOrNull(key: String): String? =
        if (isNull(key)) null else getString(key)
}
