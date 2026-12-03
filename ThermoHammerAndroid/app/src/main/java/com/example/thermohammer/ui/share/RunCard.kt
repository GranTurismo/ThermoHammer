package com.example.thermohammer.ui.share

import com.example.thermohammer.data.RunFacts
import com.example.thermohammer.data.ShareLinks
import com.example.thermohammer.data.StressCurve
import com.example.thermohammer.data.Verdict
import com.example.thermohammer.data.deviceDisplayName
import com.example.thermohammer.engine.BenchmarkResult
import com.example.thermohammer.engine.BenchmarkScore
import com.example.thermohammer.engine.StampV2
import com.example.thermohammer.network.BenchmarkDetailDto
import com.example.thermohammer.network.BenchmarkDto
import com.example.thermohammer.network.DeviceHammerStamp
import com.example.thermohammer.network.HammerDto
import com.example.thermohammer.ui.kit.sectionLabel
import kotlin.math.roundToInt

/**
 * One run as the share image and the Present screen show it — the user's own or one from the leaderboard.
 * [os] "Android 16", [date] "12 Nov 2026", [chip] the SoC when the app knows it; [url] where the link points.
 */
sealed interface RunCard {
    val device: String
    val os: String
    val date: String?
    val chip: String?
    val verified: Boolean
    val url: String
    val mine: Boolean

    /** "Android 16 · 12 Nov 2026 · SM8750" — the line under the name on the image. */
    val subLine: String get() = listOfNotNull(os, date, chip?.takeIf { it.isNotBlank() }).joinToString(" · ")

    /** The run facts, small mono on Present: "Android 16 · 12 Nov 2026 · Verified · Scoring v5". */
    val facts: String

    /** On the leaderboard: its link is the run's own page, not the site's front page. */
    val onBoard: Boolean get() = url != "${ShareLinks.SITE}/"

    /** The text that goes with the image through the share sheet. */
    val shareText: String

    /** One of the five sections: [name] is the code (CPU, MEM, GPU, UX or AI), the key of its colour. */
    data class Section(val name: String, val points: Int) {
        /** "Processor", "Memory", "Graphics", "Everyday", "AI". */
        val label: String get() = sectionLabel(name)
    }

    /** A stat tile of a stress run (as on its result screen): eyebrow, value, caption; [heat] tints the value. */
    data class Tile(val label: String, val value: String, val caption: String?, val heat: Boolean = false)

    data class Benchmark(
        override val device: String, override val os: String, override val date: String?, override val chip: String?,
        override val verified: Boolean, override val url: String, override val mine: Boolean,
        val total: Int,
        val sections: List<Section>,
        val rank: Int? = null,            // its place on the leaderboard, when it was just submitted
        val highlight: String? = null,    // the server's first highlight for it ("inline"), when it was just submitted
        val pill: String? = null,         // the verdict pill (Verdict.Answer.pill), when the caller has the model's stats
        val pillTone: Verdict.Tone? = null,
        val scoring: Int = BenchmarkScore.VERSION
    ) : RunCard {
        override val facts: String
            get() = listOfNotNull(os, date, if (verified) "Verified" else "Not verified", "Scoring v$scoring").joinToString(" · ")
        override val shareText: String get() = ShareLinks.benchmarkText(device, total, url, mine, rank = rank, highlight = highlight)
        /** A bar's full length: the largest section, but never under [BAR_FLOOR] (twice the reference phone's section). */
        val barMax: Int get() = maxOf(BAR_FLOOR, sections.maxOfOrNull { it.points } ?: 0)
        /** What the image shows under the name: the verdict pill, else the first highlight as a sentence. */
        val badge: String?
            get() = pill ?: highlight?.trim()?.takeIf { it.isNotEmpty() }?.replaceFirstChar { it.titlecase() }
    }

    data class Stress(
        override val device: String, override val os: String, override val date: String?, override val chip: String?,
        override val verified: Boolean, override val url: String, override val mine: Boolean,
        val capacity: Double,
        val minutes: Int,
        val load: String,                 // CPU · GPU · CPU+GPU
        val threads: String?,             // "MULTI THREAD" / "1 THREAD"; null for a GPU-only run
        val curve: List<Double>,          // % of baseline, evenly spaced over the run
        val onsetSec: Int?,               // the engine's throttle onset (null = never); the tiles use [slowdown]
        val slowdown: RunFacts.Slowdown? = null,  // the result screen's "First slowdown"; null = the samples can't tell
        val hottestC: Double? = null,     // the warmest reading, when the run kept temperatures (own runs)
        val hottestSource: String? = null,   // "battery sensor" / "CPU sensor"
        val lengthSec: Int? = null        // how far the samples reach — the curve spans this
    ) : RunCard {
        /** "15-min CPU load, all cores". */
        val loadText: String
            get() = "$minutes-min $load load" + (threads?.let { if (it.startsWith("1")) ", one core" else ", all cores" } ?: "")
        /** "Keeps 83% of its speed over 15 minutes". */
        val headline: String get() = "Keeps ${capacity.roundToInt()}% of its speed over $minutes minutes"
        override val facts: String
            get() = listOfNotNull(os, date, if (verified) "Verified" else "Not verified", loadText).joinToString(" · ")
        override val shareText: String get() = ShareLinks.stressText(device, capacity, minutes, url, mine)
        /** The curve's top: 110 %, or higher when the run went above it. */
        val yMax: Double get() = maxOf(110.0, curve.maxOrNull() ?: 0.0)
        /** The time axis' end: the test's minutes, or where the samples stop when they cover less of it. */
        val endLabel: String
            get() = lengthSec?.takeIf { it < minutes * 60 * 0.95 }?.let { RunFacts.clock(it) } ?: "$minutes min"
        /** Where the first slowdown sits on the curve, 0…1 along it; null without one. */
        val slowdownAt: Float?
            get() = slowdown?.sec?.let { (it / (lengthSec ?: (minutes * 60)).coerceAtLeast(1).toFloat()).coerceIn(0f, 1f) }

        /** Stability, the first slowdown when the samples tell it, then the hottest reading — or the run's length without one. */
        val tiles: List<Tile>
            get() = buildList {
                add(Tile("Stability", "${capacity.roundToInt()}%", "average ÷ starting speed"))
                slowdown?.let { add(Tile("First slowdown", it.sec?.let(RunFacts::clock) ?: "None",
                    if (it.sec != null) "min:sec in" else "stayed above 90%")) }
                if (hottestC != null) add(Tile("Hottest", "${hottestC.roundToInt()} °C", hottestSource, heat = true))
                else lengthSec?.let { add(Tile("Length", RunFacts.clock(it), "of a $minutes-min test")) }
            }
    }

    companion object {
        const val BAR_FLOOR = 2 * BenchmarkScore.REF_POINTS   // 18,000
        val SECTION_ORDER = listOf("CPU", "MEM", "GPU", "UX", "AI")

        /** The five sections in their order, without the ones the run doesn't have (0 points). */
        fun sections(cpu: Int, mem: Int, gpu: Int, ux: Int, ai: Int): List<Section> =
            SECTION_ORDER.zip(listOf(cpu, mem, gpu, ux, ai)).filter { it.second > 0 }.map { Section(it.first, it.second) }

        fun ownBenchmark(result: BenchmarkResult, device: String, osVersion: String, chip: String?, timestamp: Long,
                         serverId: Int?, rank: Int? = null, highlight: String? = null,
                         pill: String? = null, pillTone: Verdict.Tone? = null): Benchmark = Benchmark(
            device = device, os = "Android $osVersion", date = ShareLinks.date(timestamp), chip = chip,
            verified = result.isVerified, url = ShareLinks.runUrl(serverId), mine = true, total = result.total,
            sections = sections(result.cpuScore, result.memScore, result.gpuScore, result.uxScore, result.aiScore),
            rank = rank.takeIf { serverId != null }, highlight = highlight.takeIf { serverId != null },
            pill = pill, pillTone = pillTone.takeIf { pill != null })

        /** A saved run of this phone (My phone, Home's last check): the numbers its history keeps. */
        fun ownRecord(record: com.example.thermohammer.data.BenchmarkRecord, device: String, osVersion: String, chip: String?,
                      rank: Int? = null, highlight: String? = null,
                      pill: String? = null, pillTone: Verdict.Tone? = null): Benchmark = Benchmark(
            device = device, os = "Android ${record.osVersion ?: osVersion}", date = ShareLinks.date(record.timestamp), chip = chip,
            verified = record.validityFlags == 0, url = ShareLinks.runUrl(record.serverId), mine = true, total = record.score,
            sections = sections(record.cpuScore, record.memScore, record.gpuScore, record.uxScore, record.aiScore),
            rank = rank.takeIf { record.serverId != null }, highlight = highlight.takeIf { record.serverId != null },
            pill = pill, pillTone = pillTone.takeIf { pill != null }, scoring = record.version)

        /** A leaderboard run: only verified runs are on the board. [detail] adds the date when it has loaded. */
        fun leaderboardBenchmark(entry: BenchmarkDto, detail: BenchmarkDetailDto?,
                                 pill: String? = null, pillTone: Verdict.Tone? = null): Benchmark = Benchmark(
            // the server's first highlight shows on the image when there's no pill (another phone's run never has one);
            // the share text of a board run doesn't use it
            highlight = detail?.highlights?.firstOrNull()?.inlineText,
            device = deviceDisplayName(entry.deviceManufacturer, entry.deviceModel),
            os = "${ShareLinks.osName(entry.os)} ${entry.osVersion}", date = ShareLinks.serverDate(detail?.createdAt),
            chip = entry.socModel, verified = true, url = ShareLinks.runUrl(entry.id), mine = false,
            total = detail?.totalScore ?: entry.totalScore,
            sections = sections(entry.cpuScore, entry.memScore, entry.score, entry.uxScore, entry.aiScore),
            pill = pill, pillTone = pillTone.takeIf { pill != null })

        /** The user's own finished stress run: [stamps] and [baselineIps] as the verdict has them. */
        fun ownStress(device: String, osVersion: String, chip: String?, timestamp: Long, serverId: Int?, verified: Boolean,
                      capacity: Double, durationType: Int, stressMode: Int, threadingType: Int, stamps: List<StampV2>,
                      baselineIps: Double, onsetSec: Int?): Stress {
            val ms = stamps.map { it.elapsedMs }
            // the result screen's tiles: the same slowdown rule, the battery sensor before the CPU's
            val batt = stamps.map { it.battTempMilliC / 1000.0 }.filter { it > 0 }
            val cpu = stamps.map { it.cpuTempMilliC / 1000.0 }.filter { it > 0 }
            return Stress(
                device = device, os = "Android $osVersion", date = ShareLinks.date(timestamp), chip = chip, verified = verified,
                url = ShareLinks.stressUrl(serverId), mine = true, capacity = capacity, minutes = ShareLinks.minutes(durationType),
                load = ShareLinks.load(stressMode), threads = threads(stressMode, threadingType),
                curve = StressCurve.downsample(StressCurve.percentOf(stamps.map { it.ipsTotal }, baselineIps)), onsetSec = onsetSec,
                slowdown = RunFacts.firstSlowdown(ms, stamps.map { it.ipsTotal.toDouble() }),
                hottestC = batt.ifEmpty { cpu }.maxOrNull(),
                hottestSource = if (batt.isNotEmpty()) "battery sensor" else if (cpu.isNotEmpty()) "CPU sensor" else null,
                lengthSec = ms.lastOrNull()?.let { it / 1000 })
        }

        /** A leaderboard stress run, its curve from `/stamps/{id}` (% of its first-5-s median). The server keeps no temperatures. */
        fun leaderboardStress(entry: HammerDto, stamps: List<DeviceHammerStamp>): Stress {
            val ms = stamps.map { it.elapsedMs }
            val percent = StressCurve.fromScores(ms, stamps.map { it.score })
            return Stress(
                device = deviceDisplayName(entry.deviceManufacturer, entry.deviceModel),
                os = "${ShareLinks.osName(entry.os)} ${entry.osVersion}", date = ShareLinks.serverDate(entry.createdAt),
                chip = entry.socModel, verified = true, url = ShareLinks.stressUrl(entry.id), mine = false,
                capacity = entry.stabilityPercentage, minutes = ShareLinks.minutes(entry.type), load = ShareLinks.load(entry.stressMode),
                threads = threads(entry.stressMode ?: 0, entry.testThreadingType ?: 1),
                curve = StressCurve.downsample(percent), onsetSec = StressCurve.onsetSec(ms, percent),
                slowdown = RunFacts.firstSlowdown(ms, stamps.map { it.score.toDouble() }),
                lengthSec = ms.lastOrNull()?.let { it / 1000 })
        }

        private fun threads(stressMode: Int, threadingType: Int): String? =
            if (stressMode == 1) null else if (threadingType == 0) "1 THREAD" else "MULTI THREAD"
    }
}
