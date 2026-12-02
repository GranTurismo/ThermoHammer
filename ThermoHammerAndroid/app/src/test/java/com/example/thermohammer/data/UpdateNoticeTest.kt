package com.example.thermohammer.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** The boot-time "Android updated" notification (highlights-challenges spec §4): when it is posted. */
class UpdateNoticeTest {

    private val phone = "HONOR VKP-NX9"
    private var clock = 0L

    private fun run(version: String, build: String?, model: String? = phone, flags: Int = 0, ai: Int = 6000) = BenchmarkRecord(
        id = "r${++clock}", timestamp = clock * 1000, version = 5, score = 30000, test1Fps = 1.0, test1LowFps = 1.0,
        test1Points = 1, test2Fps = 1.0, test2LowFps = 1.0, test2Points = 1, cpuScore = 6000, memScore = 6000,
        gpuScore = 6000, uxScore = 6000, aiScore = ai, gpuName = "Adreno", validityFlags = flags, osVersion = version,
        osBuild = build, deviceModel = model)

    private fun decide(history: List<BenchmarkRecord>, version: String = "16", build: String? = "B2",
                       last: String? = null, dismissed: Set<String> = emptySet()) =
        UpdateNotice.decide(history, phone, version, build, last, dismissed)

    @Test fun aRunOnTheOldOsAndNoneSinceNotifies() {
        val p = decide(listOf(run("15", "B1")))!!
        assertEquals("15|B1->16|B2", p.key)
        assertEquals("Android 15 → 16. Did the update change your phone's speed? Run the benchmark again to compare.",
            UpdateNotice.bigText(p))
    }

    @Test fun aMonthlyUpdateNamesTheBuilds() {
        val p = decide(listOf(run("16", "B1")))!!
        assertEquals("Android 16 (B1) → 16 (B2). Did the update change your phone's speed? Run the benchmark again to compare.",
            UpdateNotice.bigText(p))
    }

    @Test fun nothingWithoutAnEligibleRun() {
        assertNull(decide(emptyList()))
        assertNull(decide(listOf(run("15", "B1", flags = 4))))                       // unverified
        assertNull(decide(listOf(run("15", "B1", ai = 0))))                          // incomplete
        assertNull(decide(listOf(run("15", "B1", model = "Samsung SM-S931B"))))      // another phone (a restored backup)
    }

    @Test fun nothingWhenTheOsDidNotChange() {
        assertNull(decide(listOf(run("16", "B2"))))
        assertNull(decide(listOf(run("16", null))))                                  // no build saved: same version is the same OS
    }

    @Test fun nothingOnceTheNewOsHasARun() {
        assertNull(decide(listOf(run("15", "B1"), run("16", "B2"))))                 // the card shows the comparison instead
    }

    @Test fun eachTransitionIsNotifiedOnce() {
        val h = listOf(run("15", "B1"))
        val first = decide(h)!!
        assertNull(decide(h, last = first.key))
        // the next update is a new transition
        assertEquals("15|B1->17|B3", decide(h, "17", "B3", last = first.key)!!.key)
    }

    @Test fun notForATransitionDismissedOnTheCard() {
        val h = listOf(run("15", "B1"))
        assertNull(decide(h, dismissed = setOf("prompt:15|B1->16|B2")))
        // a dismissed comparison of an older transition doesn't silence this one
        assertEquals("15|B1->16|B2", decide(h, dismissed = setOf("result:14|B0->15|B1"))!!.key)
    }
}
