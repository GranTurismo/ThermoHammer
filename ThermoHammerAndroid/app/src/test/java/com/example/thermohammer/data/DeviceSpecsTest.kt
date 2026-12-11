package com.example.thermohammer.data

import com.example.thermohammer.network.BenchmarkDetailDto
import com.example.thermohammer.network.BenchmarkPayload
import com.example.thermohammer.network.DeviceHammerStamp
import com.example.thermohammer.network.HammerPayload
import com.google.gson.Gson
import com.google.gson.JsonParser
import com.google.gson.annotations.SerializedName
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.lang.reflect.Modifier

/**
 * The device specs (cores, top clock, RAM): what is read from the kernel's files, how it is worded, what goes in the two POST
 * bodies, that a result saved earlier still loads, and that the signed text never changes.
 */
class DeviceSpecsTest {

    private val gson = Gson()
    private fun gib(g: Double) = (g * 1073741824.0).toLong()

    /** One phone's cpufreq files: core number → cpuinfo_max_freq in kHz (a core missing from the map: not readable). */
    private fun phone(
        freqs: Map<Int, Long>, present: String? = "0-${freqs.size - 1}", possible: String? = present,
        capacity: Map<Int, Long> = emptyMap(), available: Int = freqs.size, totalGib: Double = 10.9, advertisedGib: Double = 12.0
    ) = DeviceSpecs.build(present, possible, available, { c -> freqs[c]?.let { "$it\n" } }, { c -> capacity[c]?.let { "$it\n" } },
        gib(totalGib), gib(advertisedGib))

    // Dimensity 9500 (Vivo X300 Pro): 4 C1-Pro, 3 C1-Premium, 1 C1-Ultra
    private val dimensity9500 = (0..3).associateWith { 2_700_000L } + (4..6).associateWith { 3_500_000L } + (7 to 4_210_000L)

    // Snapdragon 8 Elite (HONOR 600 Pro): 6 performance cores then 2 prime
    private val snapdragon8Elite = (0..5).associateWith { 3_532_800L } + (6..7).associateWith { 4_320_000L }

    // Snapdragon 8 Gen 3: 1 prime, 3 + 2 performance at different clocks, 2 efficiency
    private val snapdragon8Gen3 = mapOf(0 to 2_270_000L, 1 to 2_270_000L, 2 to 2_960_000L, 3 to 2_960_000L, 4 to 3_150_000L,
        5 to 3_150_000L, 6 to 3_150_000L, 7 to 3_300_000L)

    // ── the reading ──

    @Test fun `a Dimensity 9500 is 8 cores as 1 plus 3 plus 4 with a 4210 MHz top clock and 12 GB`() {
        assertEquals(DeviceSpecs(cpuCores = 8, cpuThreads = 8, cpuLayout = "1+3+4", cpuMaxMhz = 4210, ramGb = 12), phone(dimensity9500))
    }

    @Test fun `a Snapdragon 8 Elite is 2 plus 6 and its clock is the fastest core's rounded to MHz`() {
        val s = phone(snapdragon8Elite)!!
        assertEquals("2+6", s.cpuLayout)
        assertEquals(4320, s.cpuMaxMhz)
        // 3,532,800 kHz is 3533 MHz, not 3532
        assertEquals(3533, phone(snapdragon8Elite.mapValues { 3_532_800L })!!.cpuMaxMhz)
    }

    @Test fun `clusters come fastest first however the cores are numbered`() {
        // the prime core is the highest-numbered one here and the lowest-numbered one there
        assertEquals("1+3+2+2", phone(snapdragon8Gen3)!!.cpuLayout)
        assertEquals("1+3+2+2", phone(snapdragon8Gen3.mapKeys { 7 - it.key })!!.cpuLayout)
    }

    @Test fun `power saving that turns cores off does not shrink the count`() {
        // the kernel lists 8 present cores; Java's count says 4 because 4 are off at the moment
        assertEquals(8, phone(dimensity9500, available = 4)!!.cpuCores)
    }

    @Test fun `the possible list stands in when present can't be read`() {
        assertEquals(8, phone(dimensity9500, present = null, possible = "0-7")!!.cpuCores)
    }

    @Test fun `when neither kernel list is readable Java's count is used and no layout or clock is guessed`() {
        val s = phone(emptyMap(), present = null, possible = null, available = 6)!!
        assertEquals(6, s.cpuCores)
        assertEquals(6, s.cpuThreads)
        assertNull(s.cpuLayout)
        assertNull(s.cpuMaxMhz)
    }

    @Test fun `a phone whose clocks can't be read still tells its cores and RAM`() {
        // an emulator or an OEM build with no cpufreq files
        val s = phone(emptyMap(), present = "0-3", available = 4)!!
        assertEquals(DeviceSpecs(cpuCores = 4, cpuThreads = 4, cpuLayout = null, cpuMaxMhz = null, ramGb = 12), s)
    }

    @Test fun `a core that is off can't tell its clock so the layout comes from capacity and the top clock is not claimed`() {
        // core 7 (the fastest) is off: its cpufreq folder is gone, and the clock of the others would be the wrong top
        val offline = dimensity9500 - 7
        val capacity = (0..3).associateWith { 400L } + (4..6).associateWith { 800L } + (7 to 1024L)
        val s = phone(offline, present = "0-7", capacity = capacity, available = 7)!!
        assertEquals(8, s.cpuCores)
        assertEquals("1+3+4", s.cpuLayout)
        assertNull("the clock of the seven that are on is not the chip's top", s.cpuMaxMhz)
        // with no capacity either the layout is unknown too
        val none = phone(offline, present = "0-7", available = 7)!!
        assertEquals(8, none.cpuCores)
        assertNull(none.cpuLayout)
        assertNull(none.cpuMaxMhz)
    }

    @Test fun `a layout of more than four kinds is left out because the server takes four`() {
        val five = mapOf(0 to 1_000_000L, 1 to 1_500_000L, 2 to 2_000_000L, 3 to 2_500_000L, 4 to 3_000_000L, 5 to 3_000_000L)
        val s = phone(five)!!
        assertNull(s.cpuLayout)
        assertEquals(6, s.cpuCores)
        assertEquals(3000, s.cpuMaxMhz)
    }

    @Test fun `layoutOf takes sizes that add up to the cores and nothing else`() {
        assertEquals("1+3+4", DeviceSpecs.layoutOf(listOf(1, 3, 4), 8))
        assertEquals("8", DeviceSpecs.layoutOf(listOf(8), 8))
        assertEquals("1+3+4", DeviceSpecs.layoutOf(listOf(1, 3, 4), null))
        assertNull(DeviceSpecs.layoutOf(listOf(1, 3, 4), 12))
        assertNull(DeviceSpecs.layoutOf(emptyList(), 8))
        assertNull(DeviceSpecs.layoutOf(listOf(1, 1, 1, 1, 4), 8))
        assertNull(DeviceSpecs.layoutOf(listOf(0, 8), 8))
    }

    @Test fun `RAM is the size it was sold with`() {
        assertEquals(12, phone(dimensity9500, totalGib = 10.9, advertisedGib = 0.0)!!.ramGb)      // rounds up to a size phones are sold with
        assertEquals(8, phone(dimensity9500, totalGib = 7.3, advertisedGib = 0.0)!!.ramGb)
        assertEquals(16, phone(dimensity9500, totalGib = 14.9, advertisedGib = 16.0)!!.ramGb)
    }

    @Test fun `nothing readable at all is no specs rather than empty ones`() {
        assertNull(DeviceSpecs.build(null, null, 0, { null }, { null }, 0))
    }

    // ── the wording ──

    @Test fun `the rows read in plain words`() {
        val s = DeviceSpecs(cpuCores = 8, cpuThreads = 8, cpuLayout = "1+3+4", cpuMaxMhz = 3300, ramGb = 12)
        assertEquals(listOf("Cores" to "8 cores (1 + 3 + 4)", "Max clock" to "3.30 GHz", "RAM" to "12 GB"), s.rows())
    }

    @Test fun `one kind of core has no brackets and a single core is singular`() {
        assertEquals("4 cores", DeviceSpecs(cpuCores = 4, cpuLayout = "4").rows().single().second)
        assertEquals("1 core", DeviceSpecs(cpuCores = 1).rows().single().second)
    }

    @Test fun `threads are named only when they differ from the cores`() {
        assertEquals("8 cores (2 + 6)", DeviceSpecs(cpuCores = 8, cpuThreads = 8, cpuLayout = "2+6").rows().single().second)
        assertEquals("12 cores (8 + 4) · 20 threads", DeviceSpecs(cpuCores = 12, cpuThreads = 20, cpuLayout = "8+4").rows().single().second)
        assertEquals("6 cores · 12 threads", DeviceSpecs(cpuCores = 6, cpuThreads = 12).rows().single().second)
        assertEquals("8 cores", DeviceSpecs(cpuCores = 8, cpuThreads = 8).rows().single().second)
        assertEquals("1 core", DeviceSpecs(cpuCores = 1, cpuThreads = 1).rows().single().second)
    }

    @Test fun `threads alone are worded alone`() {
        assertEquals(listOf("Cores" to "16 threads"), DeviceSpecs(cpuThreads = 16).rows())
        assertEquals(listOf("Cores" to "1 thread"), DeviceSpecs(cpuThreads = 1).rows())
    }

    @Test fun `a row is left out when its value was not read`() {
        assertEquals(listOf("RAM" to "8 GB"), DeviceSpecs(ramGb = 8).rows())
        assertEquals(listOf("Max clock" to "2.85 GHz"), DeviceSpecs(cpuMaxMhz = 2850).rows())
        assertTrue(DeviceSpecs().rows().isEmpty())
    }

    @Test fun `GHz has two decimals from whole MHz`() {
        assertEquals("3.30 GHz", DeviceSpecs.ghz(3300))
        assertEquals("4.32 GHz", DeviceSpecs.ghz(4320))
        assertEquals("3.53 GHz", DeviceSpecs.ghz(3533))
        assertEquals("1.80 GHz", DeviceSpecs.ghz(1800))
        assertEquals("0.60 GHz", DeviceSpecs.ghz(600))
        assertEquals("10.00 GHz", DeviceSpecs.ghz(10000))
    }

    // ── what goes over the wire ──

    private fun hammer(specs: DeviceSpecs?) = HammerPayload(
        stamps = listOf(DeviceHammerStamp(1000, 5L, 0)), type = 0, deviceManufacturer = "Vivo", deviceModel = "Vivo X300 Pro", os = 2,
        osVersion = "16", sessionId = 1, hash = "h", hashV2 = "h2", specs = specs
    )

    private val known = DeviceSpecs(cpuCores = 8, cpuThreads = 8, cpuLayout = "1+3+4", cpuMaxMhz = 4210, ramGb = 12)

    @Test fun `the stress body carries specs under the server's names and only what was read`() {
        val specs = JsonParser.parseString(gson.toJson(hammer(known))).asJsonObject.getAsJsonObject("specs")
        assertEquals(8, specs.get("cpuCores").asInt)
        assertEquals(8, specs.get("cpuThreads").asInt)
        assertEquals("1+3+4", specs.get("cpuLayout").asString)
        assertEquals(4210, specs.get("cpuMaxMhz").asInt)
        assertEquals(12, specs.get("ramGb").asInt)
        // what Android can't read is not in the body
        for (name in listOf("cpuBaseMhz", "ramSpeedMts", "ramType", "ramModules")) assertFalse(name, specs.has(name))
        assertEquals(5, specs.size())
    }

    @Test fun `a value that was not read is left out of specs and no specs at all is no key`() {
        val part = JsonParser.parseString(gson.toJson(hammer(DeviceSpecs(cpuCores = 4, cpuThreads = 4)))).asJsonObject.getAsJsonObject("specs")
        assertEquals(setOf("cpuCores", "cpuThreads"), part.keySet())
        assertFalse(JsonParser.parseString(gson.toJson(hammer(null))).asJsonObject.has("specs"))
    }

    @Test fun `the benchmark body carries specs the same way`() {
        val json = JsonParser.parseString(gson.toJson(benchmark(known))).asJsonObject
        assertEquals(4210, json.getAsJsonObject("specs").get("cpuMaxMhz").asInt)
        assertEquals("1+3+4", json.getAsJsonObject("specs").get("cpuLayout").asString)
        assertFalse(JsonParser.parseString(gson.toJson(benchmark(null))).asJsonObject.has("specs"))
    }

    @Test fun `the classes that cross the wire name every field so R8 can't rename them`() {
        fun names(c: Class<*>) = c.declaredFields.filter { !Modifier.isStatic(it.modifiers) && !it.isSynthetic }
            .associate { it.name to it.getAnnotation(SerializedName::class.java)?.value }
        assertEquals(mapOf("cpuCores" to "cpuCores", "cpuThreads" to "cpuThreads", "cpuLayout" to "cpuLayout",
            "cpuMaxMhz" to "cpuMaxMhz", "ramGb" to "ramGb"), names(DeviceSpecs::class.java))
        assertEquals("specs", names(HammerPayload::class.java)["specs"])
        assertEquals("specs", names(BenchmarkPayload::class.java)["specs"])
        assertEquals("hardware", names(BenchmarkDetailDto::class.java)["hardware"])
    }

    // ── the signed text and hash do not move ──

    @Test fun `specs do not change what is signed`() {
        val a = benchmark(null)
        val b = benchmark(known)
        assertEquals(a.canonical(), b.canonical())
        // every other field the server reads stays as it was, the hash included
        assertEquals(a, b.copy(specs = null))
        assertEquals(a.hash, b.hash)
        assertFalse("specs are not in the signed text", a.canonical().contains("4210") || b.canonical().contains("1+3+4"))
        // the stress hashes are made from the stamps and the run's identity, never from the body object
        val h = hammer(null)
        val withSpecs = h.copy(specs = known)
        assertEquals(h.hash, withSpecs.hash)
        assertEquals(h.hashV2, withSpecs.hashV2)
        assertEquals(h.stamps, withSpecs.stamps)
        assertEquals(h, withSpecs.copy(specs = null))
    }

    // ── saved results ──

    @Test fun `a pending result saved before specs existed still loads, with no specs`() {
        // as written by an older app version (no "specs" key); read the way PendingResultStore reads it
        val legacy = """
            [{"id":"a1","timestamp":1,"durationSeconds":300,"testDurationType":0,"testThreadingType":1,
              "minStability":80.0,"finalStability":90.0,"worstThermalState":1,"stamps":[],
              "deviceModel":"Google Pixel 9 Pro","deviceManufacturer":"Google","osVersion":"15",
              "sessionId":0,"encryptionKey":"","schemaVersion":2,"validityFlags":0,"osBuild":"BP1A"}]
        """.trimIndent()
        val loaded = gson.fromJson(legacy, Array<PendingTestResult>::class.java).toList()
        assertEquals(1, loaded.size)
        assertEquals("15", loaded[0].osVersion)
        assertEquals("BP1A", loaded[0].osBuild)
        assertNull(loaded[0].specs)
    }

    @Test fun `a pending result keeps its specs through the store format`() {
        val saved = PendingTestResult(
            id = "x", timestamp = 1, durationSeconds = 300, testDurationType = 0,
            minStability = 0f, finalStability = 0f, worstThermalState = 0, stamps = emptyList(),
            deviceModel = "m", deviceManufacturer = "g", osVersion = "15", sessionId = 0, encryptionKey = "", specs = known
        )
        val back = gson.fromJson(gson.toJson(listOf(saved)), Array<PendingTestResult>::class.java).single()
        assertEquals(known, back.specs)
    }

    @Test fun `a benchmark record saved before specs existed still loads, with no specs`() {
        val legacy = """
            [{"id":"b1","timestamp":1,"version":5,"score":30000,"test1Fps":1.0,"test1LowFps":1.0,"test1Points":1,
              "test2Fps":1.0,"test2LowFps":1.0,"test2Points":1,"gpuName":"Adreno","validityFlags":0,
              "osVersion":"16","deviceModel":"Vivo X300 Pro"}]
        """.trimIndent()
        val loaded = gson.fromJson(legacy, Array<BenchmarkRecord>::class.java).single()
        assertEquals("b1", loaded.id)
        assertEquals(30000, loaded.score)
        assertNull(loaded.specs)
    }

    @Test fun `a benchmark record keeps its specs through the history format`() {
        val record = gson.fromJson("""{"id":"b2","timestamp":1,"version":5,"score":1,"test1Fps":1.0,"test1LowFps":1.0,
            "test1Points":1,"test2Fps":1.0,"test2LowFps":1.0,"test2Points":1,"gpuName":"Adreno","validityFlags":0}""",
            BenchmarkRecord::class.java).copy(specs = known)
        val back = gson.fromJson(gson.toJson(listOf(record)), Array<BenchmarkRecord>::class.java).single()
        assertEquals(known, back.specs)
        assertEquals("1+3+4", back.specs!!.cpuLayout)
    }

    // ── a leaderboard run's detail ──

    private fun detail(extra: String) = gson.fromJson("""{"id":7,"createdAt":"2026-12-10T10:00:00Z","deviceManufacturer":"Vivo",
        "deviceModel":"Vivo X300 Pro","os":2,"osVersion":"16","totalScore":50000,"sections":[]$extra}""", BenchmarkDetailDto::class.java)

    @Test fun `a run detail from a server that has hardware rows lists them as given`() {
        val d = detail(""","hardware":[{"label":"Cores","value":"8 cores (1 + 3 + 4) · 8 threads","number":8.0},
            {"label":"Max clock","value":"4.21 GHz","number":4.21,"better":"higher"},{"label":"RAM","value":"12 GB","number":12.0}]""")
        assertEquals(listOf("Cores", "Max clock", "RAM"), d.hardwareRows.map { it.label })
        assertEquals("8 cores (1 + 3 + 4) · 8 threads", d.hardwareRows[0].value)
        assertEquals("higher", d.hardwareRows[1].better)
        assertEquals(12.0, d.hardwareRows[2].number!!, 0.0)
    }

    @Test fun `a run detail without hardware, or with none, shows nothing`() {
        assertTrue("an older server sends no hardware key", detail("").hardwareRows.isEmpty())
        assertTrue("a run from an older app has an empty list", detail(""","hardware":[]""").hardwareRows.isEmpty())
        assertTrue("a null list", detail(""","hardware":null""").hardwareRows.isEmpty())
        // a row that arrived without its words is dropped, not drawn blank
        val d = detail(""","hardware":[{"label":"RAM","value":"12 GB"},{"label":"","value":"x"},{"value":"y"},null]""")
        assertEquals(listOf("RAM"), d.hardwareRows.map { it.label })
    }

    private fun benchmark(specs: DeviceSpecs?) = BenchmarkPayload(
        sessionId = 7, hash = "H", benchmarkVersion = 5, deviceManufacturer = "Vivo", deviceModel = "Vivo X300 Pro",
        osVersion = "16", gpuName = "Immortalis-G925", test1Fps = 123.46, test1LowFps = 98.0, test2Fps = 29.99, test2LowFps = 24.5,
        test3Fps = 21.5, test3LowFps = 17.25, rayTracing = true,
        webLayout = 180.0, webCanvas = 1400.5, webCss = 700.0, webSvg = 900.0, webJs = 912.34,
        qrRate = 75.2, mlkitQrRate = null, cpuMath = 61.5, cpuData = 40.25, cpuCrypto = 58.0, cpuMulti = 301.75,
        scrollSpeed = 9100.5, scrollDropped = 3.4, galleryJpeg = 61.2, galleryWebp = 38.75, galleryAvif = 0.0,
        photoEdit = 118.3, videoAvc = 241.5, videoHevc = 180.25, videoVp9 = 0.0, videoAv1 = 33.1,
        video8kHevc = 64.5, video8kAv1 = 0.0, videoHardware = 19,
        exportAvc = 150.25, exportHevc = 140.0, exportAv1 = 0.0, export8kHevc = 31.5,
        exportAvcPsnr = 39.87, exportHevcPsnr = 41.2, exportAv1Psnr = 0.0, export8kHevcPsnr = 40.05, exportHardware = 11,
        aiClassifyCpu = 301.5, aiClassifyGpu = 640.25, aiClassifyNpu = 0.0, aiDetectCpu = 0.0, aiDetectGpu = 0.0, aiDetectNpu = 0.0,
        aiSegmentCpu = 0.0, aiSegmentGpu = 0.0, aiSegmentNpu = 0.0, aiUpscaleCpu = 0.0, aiUpscaleGpu = 0.0, aiUpscaleNpu = 0.0,
        aiDepthCpu = 0.0, aiDepthGpu = 0.0, aiDepthNpu = 0.0, aiSoundCpu = 0.0, aiSoundGpu = 0.0, aiSoundNpu = 0.0, aiNpuRuntime = null,
        memRead = 52.31, memWrite = 41.0, memCopy = 26.5, memLatency = 142.75, storageSeqRead = 3120.4,
        storageSeqWrite = 2050.0, storageRandomRead = 61234.5, storageRandomWrite = 48000.0, storageDirect = true,
        dbInsert = 812.25, dbUpdate = 790.0, dbQuery = 5120.5,
        validityFlags = 0, appVersion = "2.3.2", specs = specs
    )
}
