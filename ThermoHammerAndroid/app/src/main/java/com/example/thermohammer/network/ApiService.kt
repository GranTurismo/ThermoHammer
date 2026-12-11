package com.example.thermohammer.network

import com.example.thermohammer.data.DeviceSpecs
import com.example.thermohammer.engine.StampV2
import com.google.gson.annotations.SerializedName
import okhttp3.OkHttpClient
import okhttp3.logging.HttpLoggingInterceptor
import retrofit2.HttpException
import retrofit2.Response
import retrofit2.Retrofit
import retrofit2.converter.gson.GsonConverterFactory
import retrofit2.http.Body
import retrofit2.http.GET
import retrofit2.http.POST
import retrofit2.http.Path
import retrofit2.http.Query

// ── Data Models ────────────────────────────────────────────────────────────────

data class DeviceHammerStamp(
    @SerializedName("elapsedMs") val elapsedMs: Int,
    @SerializedName("score") val score: Long,
    @SerializedName("thermalState") val thermalState: Int // 0=Nominal 1=Fair 2=Serious 3=Critical
)

data class HammerPayload(
    @SerializedName("stamps") val stamps: List<DeviceHammerStamp>,
    @SerializedName("type") val type: Int, // 0=5min 1=15min 2=30min
    @SerializedName("deviceManufacturer") val deviceManufacturer: String,
    @SerializedName("deviceModel") val deviceModel: String,
    @SerializedName("os") val os: Int, // 2 = Android
    @SerializedName("testThreadingType") val testThreadingType: Int = 1, // 0 = Single, 1 = Multi
    @SerializedName("osVersion") val osVersion: String,
    @SerializedName("sessionId") val sessionId: Int,
    @SerializedName("hash") val hash: String,
    // ── Schema v2 — additive optional fields; absent on legacy clients ──
    @SerializedName("schemaVersion") val schemaVersion: Int? = null,
    @SerializedName("baselineScore") val baselineScore: Long? = null,      // calibration p95 IPS
    @SerializedName("deliveredCapacity") val deliveredCapacity: Double? = null, // AUC % — leaderboard metric
    @SerializedName("sustainedRatio") val sustainedRatio: Double? = null,
    @SerializedName("throttleOnsetSec") val throttleOnsetSec: Int? = null,
    @SerializedName("confidence") val confidence: Int? = null,
    @SerializedName("validityFlags") val validityFlags: Int? = null,       // 0 = verified run
    @SerializedName("socModel") val socModel: String? = null,
    @SerializedName("clusterTopology") val clusterTopology: String? = null,
    @SerializedName("governor") val governor: String? = null,
    @SerializedName("hashV2") val hashV2: String? = null,                  // hash over stamps + metadata
    // ── GPU channel ──
    @SerializedName("stressMode") val stressMode: Int? = null,             // 0=CPU 1=GPU 2=COMBINED
    @SerializedName("gpuBaselineFps") val gpuBaselineFps: Double? = null,
    @SerializedName("gpuDeliveredCapacity") val gpuDeliveredCapacity: Double? = null,
    @SerializedName("gpuSustainedRatio") val gpuSustainedRatio: Double? = null,
    @SerializedName("gpuName") val gpuName: String? = null,
    // ── OS build identity — lets the server compare OS updates fairly ──
    @SerializedName("osBuild") val osBuild: String? = null,
    @SerializedName("securityPatch") val securityPatch: String? = null,
    // ── What the phone is made of — like osBuild it is not signed (not in the hashes); left out when nothing could be read ──
    @SerializedName("specs") val specs: DeviceSpecs? = null
)

/** Convert a StampV2 (recorded truth) to the wire stamp the server hashes/stores. */
fun StampV2.toWire(): DeviceHammerStamp =
    DeviceHammerStamp(elapsedMs = elapsedMs, score = score, thermalState = thermalState)

fun List<StampV2>.toWire(): List<DeviceHammerStamp> = map { it.toWire() }

/** Convert a fetched wire stamp back into a minimal StampV2 for analysis/comparison. */
fun DeviceHammerStamp.toStampV2(): StampV2 =
    StampV2(tNs = elapsedMs * 1_000_000L, ipsTotal = score, thermalStatus = thermalState)

data class SessionResponse(
    @SerializedName("id") val id: Int,
    @SerializedName("encryptionKey") val encryptionKey: String
)

data class HammerDto(
    @SerializedName("id") val id: Int,
    @SerializedName("stamps") val stamps: List<DeviceHammerStamp>?,
    @SerializedName("type") val type: Int,
    @SerializedName("deviceManufacturer") val deviceManufacturer: String,
    @SerializedName("deviceModel") val deviceModel: String,
    @SerializedName("os") val os: Int,
    @SerializedName("osVersion") val osVersion: String,
    @SerializedName("stabilityPercentage") val stabilityPercentage: Double,
    @SerializedName("testThreadingType") val testThreadingType: Int? = 1,
    // newer servers only — null otherwise
    @SerializedName("createdAt") val createdAt: String? = null,
    @SerializedName("osBuild") val osBuild: String? = null,
    @SerializedName("stressMode") val stressMode: Int? = null,         // 0=CPU 1=GPU 2=COMBINED; null = CPU
    @SerializedName("socModel") val socModel: String? = null
)

// ── GPU benchmark ──────────────────────────────────────────────────────────────

/** A benchmark run as submitted. The server recomputes points and score from the fps. */
data class BenchmarkPayload(
    @SerializedName("sessionId") val sessionId: Int,
    @SerializedName("hash") val hash: String,                 // HMAC over canonical() with the session key
    @SerializedName("benchmarkVersion") val benchmarkVersion: Int,
    @SerializedName("deviceManufacturer") val deviceManufacturer: String,
    @SerializedName("deviceModel") val deviceModel: String,
    @SerializedName("os") val os: Int = 2,
    @SerializedName("osVersion") val osVersion: String,
    @SerializedName("osBuild") val osBuild: String? = null,
    @SerializedName("socModel") val socModel: String? = null,
    @SerializedName("gpuName") val gpuName: String,
    @SerializedName("test1Fps") val test1Fps: Double,
    @SerializedName("test1LowFps") val test1LowFps: Double,
    @SerializedName("test2Fps") val test2Fps: Double,
    @SerializedName("test2LowFps") val test2LowFps: Double,
    @SerializedName("test3Fps") val test3Fps: Double,             // 0 when the phone has no ray tracing
    @SerializedName("test3LowFps") val test3LowFps: Double,
    @SerializedName("rayTracing") val rayTracing: Boolean,         // Test 3 ran
    // UX: WebView scene complexities at ≥ 28 fps, JavaScript ops/s, QR scans/s
    @SerializedName("webLayout") val webLayout: Double,
    @SerializedName("webCanvas") val webCanvas: Double,
    @SerializedName("webCss") val webCss: Double,
    @SerializedName("webSvg") val webSvg: Double,
    @SerializedName("webJs") val webJs: Double,
    @SerializedName("qrRate") val qrRate: Double,                  // ZXing (scored)
    @SerializedName("mlkitQrRate") val mlkitQrRate: Double?,       // ML Kit (reported)
    // CPU: geometric-mean kernel ops/s of each test
    @SerializedName("cpuMath") val cpuMath: Double,
    @SerializedName("cpuData") val cpuData: Double,
    @SerializedName("cpuCrypto") val cpuCrypto: Double,
    @SerializedName("cpuMulti") val cpuMulti: Double,
    // UX 2–5: scroll px/s held (+ % dropped), gallery MP/s per format, editing MP/s, 4K decode fps per codec
    @SerializedName("scrollSpeed") val scrollSpeed: Double,
    @SerializedName("scrollDropped") val scrollDropped: Double,
    @SerializedName("galleryJpeg") val galleryJpeg: Double,
    @SerializedName("galleryWebp") val galleryWebp: Double,
    @SerializedName("galleryAvif") val galleryAvif: Double,
    @SerializedName("photoEdit") val photoEdit: Double,
    @SerializedName("videoAvc") val videoAvc: Double,
    @SerializedName("videoHevc") val videoHevc: Double,
    @SerializedName("videoVp9") val videoVp9: Double,
    @SerializedName("videoAv1") val videoAv1: Double,
    @SerializedName("video8kHevc") val video8kHevc: Double,          // 8K30 decode fps
    @SerializedName("video8kAv1") val video8kAv1: Double,
    @SerializedName("videoHardware") val videoHardware: Int,        // bit per clip decoded in hardware
    // UX 6: export fps per encoder (4K60 H.264, HEVC, AV1; 8K30 HEVC) and each export's quality, dB
    @SerializedName("exportAvc") val exportAvc: Double,
    @SerializedName("exportHevc") val exportHevc: Double,
    @SerializedName("exportAv1") val exportAv1: Double,
    @SerializedName("export8kHevc") val export8kHevc: Double,
    @SerializedName("exportAvcPsnr") val exportAvcPsnr: Double,
    @SerializedName("exportHevcPsnr") val exportHevcPsnr: Double,
    @SerializedName("exportAv1Psnr") val exportAv1Psnr: Double,
    @SerializedName("export8kHevcPsnr") val export8kHevcPsnr: Double,
    @SerializedName("exportHardware") val exportHardware: Int,      // bit per encoder in hardware
    // AI: inferences/s per model (classify, detect, segment, upscale, depth, sound) × accelerator (CPU, GPU, NPU)
    @SerializedName("aiClassifyCpu") val aiClassifyCpu: Double,
    @SerializedName("aiClassifyGpu") val aiClassifyGpu: Double,
    @SerializedName("aiClassifyNpu") val aiClassifyNpu: Double,
    @SerializedName("aiDetectCpu") val aiDetectCpu: Double,
    @SerializedName("aiDetectGpu") val aiDetectGpu: Double,
    @SerializedName("aiDetectNpu") val aiDetectNpu: Double,
    @SerializedName("aiSegmentCpu") val aiSegmentCpu: Double,
    @SerializedName("aiSegmentGpu") val aiSegmentGpu: Double,
    @SerializedName("aiSegmentNpu") val aiSegmentNpu: Double,
    @SerializedName("aiUpscaleCpu") val aiUpscaleCpu: Double,
    @SerializedName("aiUpscaleGpu") val aiUpscaleGpu: Double,
    @SerializedName("aiUpscaleNpu") val aiUpscaleNpu: Double,
    @SerializedName("aiDepthCpu") val aiDepthCpu: Double,
    @SerializedName("aiDepthGpu") val aiDepthGpu: Double,
    @SerializedName("aiDepthNpu") val aiDepthNpu: Double,
    @SerializedName("aiSoundCpu") val aiSoundCpu: Double,
    @SerializedName("aiSoundGpu") val aiSoundGpu: Double,
    @SerializedName("aiSoundNpu") val aiSoundNpu: Double,
    @SerializedName("aiNpuRuntime") val aiNpuRuntime: String?,
    // MEM: RAM GB/s (read, write, copy) and latency ns; storage MB/s (sequential) and 4 KB IOPS (random); SQLite per second
    @SerializedName("memRead") val memRead: Double,
    @SerializedName("memWrite") val memWrite: Double,
    @SerializedName("memCopy") val memCopy: Double,
    @SerializedName("memLatency") val memLatency: Double,
    @SerializedName("storageSeqRead") val storageSeqRead: Double,
    @SerializedName("storageSeqWrite") val storageSeqWrite: Double,
    @SerializedName("storageRandomRead") val storageRandomRead: Double,
    @SerializedName("storageRandomWrite") val storageRandomWrite: Double,
    @SerializedName("storageDirect") val storageDirect: Boolean,  // reported
    @SerializedName("dbInsert") val dbInsert: Double,
    @SerializedName("dbUpdate") val dbUpdate: Double,
    @SerializedName("dbQuery") val dbQuery: Double,
    // The LLM test's fields: version 5 has no LLM test, so they're always 0 / empty. They stay so the signed text
    // (canonical) keeps the server's layout (BenchmarkScoring.Canonical).
    @SerializedName("llmPrefillCpu") val llmPrefillCpu: Double = 0.0,
    @SerializedName("llmDecodeCpu") val llmDecodeCpu: Double = 0.0,
    @SerializedName("llmPrefillGpu") val llmPrefillGpu: Double = 0.0,
    @SerializedName("llmDecodeGpu") val llmDecodeGpu: Double = 0.0,
    @SerializedName("llmGpu") val llmGpu: String = "",
    @SerializedName("llmFreeGb") val llmFreeGb: Double = 0.0,
    @SerializedName("llmPrefillNpu") val llmPrefillNpu: Double = 0.0,
    @SerializedName("llmDecodeNpu") val llmDecodeNpu: Double = 0.0,
    @SerializedName("llmNpu") val llmNpu: String = "",
    @SerializedName("validityFlags") val validityFlags: Int,
    @SerializedName("appVersion") val appVersion: String? = null,
    // The leaderboard run whose challenge this run answers. Like appVersion it is not signed (not in canonical()), and
    // Gson leaves a null out of the body, so it is sent only while a challenge is pending.
    @SerializedName("challengeOf") val challengeOf: Int? = null,
    // Cores, the top clock and the RAM, like appVersion not signed (not in canonical()); left out when nothing could be read.
    @SerializedName("specs") val specs: DeviceSpecs? = null
) {
    /** Exactly what the server re-derives and verifies: fps at 2 decimals, invariant format. */
    fun canonical(): String = listOf("bench", benchmarkVersion, deviceManufacturer, deviceModel, osVersion, gpuName,
        f2(test1Fps), f2(test1LowFps), f2(test2Fps), f2(test2LowFps), f2(test3Fps), f2(test3LowFps),
        if (rayTracing) 1 else 0, f2(webLayout), f2(webCanvas), f2(webCss), f2(webSvg), f2(webJs), f2(qrRate),
        f2(mlkitQrRate ?: 0.0), f2(cpuMath), f2(cpuData), f2(cpuCrypto), f2(cpuMulti), f2(scrollSpeed), f2(scrollDropped),
        f2(galleryJpeg), f2(galleryWebp), f2(galleryAvif), f2(photoEdit), f2(videoAvc), f2(videoHevc), f2(videoVp9),
        f2(videoAv1), f2(video8kHevc), f2(video8kAv1), videoHardware, f2(exportAvc), f2(exportHevc), f2(exportAv1),
        f2(export8kHevc), f2(exportAvcPsnr), f2(exportHevcPsnr), f2(exportAv1Psnr), f2(export8kHevcPsnr), exportHardware,
        f2(aiClassifyCpu), f2(aiClassifyGpu), f2(aiClassifyNpu), f2(aiDetectCpu), f2(aiDetectGpu), f2(aiDetectNpu), f2(aiSegmentCpu), f2(aiSegmentGpu), f2(aiSegmentNpu), f2(aiUpscaleCpu), f2(aiUpscaleGpu), f2(aiUpscaleNpu), f2(aiDepthCpu), f2(aiDepthGpu), f2(aiDepthNpu), f2(aiSoundCpu), f2(aiSoundGpu), f2(aiSoundNpu), aiNpuRuntime ?: "",
        f2(memRead), f2(memWrite), f2(memCopy), f2(memLatency), f2(storageSeqRead), f2(storageSeqWrite),
        f2(storageRandomRead), f2(storageRandomWrite), if (storageDirect) 1 else 0, f2(dbInsert), f2(dbUpdate), f2(dbQuery),
        f2(llmPrefillCpu), f2(llmDecodeCpu), f2(llmPrefillGpu), f2(llmDecodeGpu), llmGpu, f2(llmFreeGb),
        f2(llmPrefillNpu), f2(llmDecodeNpu), llmNpu,
        validityFlags).joinToString("|")

    companion object {
        fun f2(v: Double): String = "%.2f".format(java.util.Locale.US, v)
        /** Rounds to the 2 decimals that are hashed, so the JSON number and the hash agree. */
        fun round2(v: Double): Double = Math.round(v * 100.0) / 100.0
    }
}

/** GET /benchmark/model: one phone model's verified runs — what Phone Health compares a run with. */
data class ModelStatsDto(
    @SerializedName("deviceModel") val deviceModel: String,
    @SerializedName("runs") val runs: Int,
    @SerializedName("total") val total: ScoreSpreadDto?,
    @SerializedName("sections") val sections: Map<String, Int>?,
    @SerializedName("parts") val parts: Map<String, Int>?,
    @SerializedName("byOsVersion") val byOsVersion: List<OsVersionStatsDto>?
)

data class ScoreSpreadDto(
    @SerializedName("median") val median: Int,
    @SerializedName("p25") val p25: Int,
    @SerializedName("p75") val p75: Int,
    @SerializedName("best") val best: Int
)

data class OsVersionStatsDto(
    @SerializedName("osVersion") val osVersion: String,
    @SerializedName("runs") val runs: Int,
    @SerializedName("medianTotal") val medianTotal: Int
)

data class BenchmarkSubmitResponse(
    @SerializedName("id") val id: Int,
    @SerializedName("score") val score: Int,
    @SerializedName("rank") val rank: Int,
    // newer servers only — null otherwise (Gson skips Kotlin defaults, so every new field is nullable)
    @SerializedName("highlights") val highlights: List<HighlightDto>? = null,   // 0–3, best first
    @SerializedName("duel") val duel: DuelDto? = null                           // when the run answered a challenge
)

/**
 * A line worth telling about a run, worded by the server: [text] on its own ("The 3rd fastest Android phone tested"),
 * [inline] inside a sentence ("the 3rd fastest Android phone tested"). [kind] is informational. Shown as given.
 */
data class HighlightDto(
    @SerializedName("text") val text: String?,
    @SerializedName("inline") val inlineText: String?,
    @SerializedName("kind") val kind: String? = null
)

/** A run as a challenge names it: which device, and its score. [os]: 1 iOS, 2 Android, 3 macOS, 4 Windows. */
data class RunRefDto(
    @SerializedName("id") val id: Int,
    @SerializedName("deviceModel") val deviceModel: String?,
    @SerializedName("os") val os: Int,
    @SerializedName("totalScore") val totalScore: Int,
    @SerializedName("createdAt") val createdAt: String? = null
)

/** One section of a duel: [key] cpu, mem, gpu, ux or ai; [title] as the apps label it. */
data class DuelSectionDto(
    @SerializedName("key") val key: String?,
    @SerializedName("title") val title: String?,
    @SerializedName("mine") val mine: Int,
    @SerializedName("theirs") val theirs: Int
)

/**
 * A run that answered a challenge, against the run that set it, told to whoever answered. [won]: true this run won,
 * false the opponent did, null a tie (within 1 %). [margin] = this total / the opponent's − 1.
 */
data class DuelDto(
    @SerializedName("opponent") val opponent: RunRefDto?,
    @SerializedName("won") val won: Boolean?,
    @SerializedName("margin") val margin: Double,
    @SerializedName("sections") val sections: List<DuelSectionDto>?,
    @SerializedName("headline") val headline: String?,
    @SerializedName("detail") val detail: String?
)

/** Someone took one of this app's challenges: [answer] their run, [challenge] ours. [challengerWon] null = a tie. */
data class ChallengeAnswerDto(
    @SerializedName("answer") val answer: RunRefDto?,
    @SerializedName("challenge") val challenge: RunRefDto?,
    @SerializedName("challengerWon") val challengerWon: Boolean?,
    @SerializedName("text") val text: String?
)

data class BenchmarkDto(
    @SerializedName("id") val id: Int,
    @SerializedName("deviceManufacturer") val deviceManufacturer: String,
    @SerializedName("deviceModel") val deviceModel: String,
    @SerializedName("socModel") val socModel: String?,
    @SerializedName("gpuName") val gpuName: String?,
    @SerializedName("os") val os: Int,
    @SerializedName("osVersion") val osVersion: String,
    @SerializedName("score") val score: Int,                      // GPU
    @SerializedName("uxScore") val uxScore: Int,
    @SerializedName("cpuScore") val cpuScore: Int,
    @SerializedName("aiScore") val aiScore: Int = 0,
    @SerializedName("memScore") val memScore: Int = 0,
    @SerializedName("totalScore") val totalScore: Int,
    @SerializedName("test1Score") val test1Score: Int,
    @SerializedName("test2Score") val test2Score: Int,
    @SerializedName("test3Score") val test3Score: Int,
    @SerializedName("test1Fps") val test1Fps: Double,
    @SerializedName("test2Fps") val test2Fps: Double,
    @SerializedName("test3Fps") val test3Fps: Double,
    @SerializedName("rayTracing") val rayTracing: Boolean,
    @SerializedName("runs") val runs: Int
)

/** One run opened from the leaderboard: the server sends every section as ready-to-show text. */
data class BenchmarkDetailDto(
    @SerializedName("id") val id: Int,
    @SerializedName("createdAt") val createdAt: String,
    @SerializedName("deviceManufacturer") val deviceManufacturer: String,
    @SerializedName("deviceModel") val deviceModel: String,
    @SerializedName("socModel") val socModel: String?,
    @SerializedName("gpuName") val gpuName: String?,
    @SerializedName("os") val os: Int,
    @SerializedName("osVersion") val osVersion: String,
    @SerializedName("osBuild") val osBuild: String?,
    @SerializedName("appVersion") val appVersion: String?,
    @SerializedName("totalScore") val totalScore: Int,
    @SerializedName("sections") val sections: List<DetailSectionDto>,
    // newer servers only — null otherwise
    @SerializedName("highlights") val highlights: List<HighlightDto>? = null,
    @SerializedName("challenge") val challenge: DuelDto? = null,              // the challenge this run answered
    @SerializedName("answers") val answers: List<ChallengeAnswerDto>? = null,  // who took this run's own challenge
    @SerializedName("hardware") val hardware: List<DetailRowDto>? = null       // cores, clocks and RAM, worded by the server
) {
    /** The device's hardware rows as the server worded them; empty from a server (or a run) that has none. Gson leaves a missing list null. */
    val hardwareRows: List<DetailRowDto>
        get() = (hardware as List<DetailRowDto?>?).orEmpty().filterNotNull()
            .filter { (it.label as String?)?.isNotBlank() == true && (it.value as String?)?.isNotBlank() == true }

    /** What the app shows: every section but an LLM one (version 5 has no LLM test; a server may still send one). */
    val shownSections: List<DetailSectionDto> get() = (sections as List<DetailSectionDto>?).orEmpty().filter { it.key != "llm" }   // Gson leaves a missing list null
}

data class DetailSectionDto(
    @SerializedName("key") val key: String,
    @SerializedName("title") val title: String,
    @SerializedName("score") val score: Int,
    @SerializedName("groups") val groups: List<DetailGroupDto>
)

data class DetailGroupDto(
    @SerializedName("title") val title: String,
    @SerializedName("points") val points: Int?,
    @SerializedName("rows") val rows: List<DetailRowDto>
)

data class DetailRowDto(
    @SerializedName("label") val label: String,
    @SerializedName("value") val value: String,
    /** The measurement behind [value], for comparing two runs; null for text, or when the test didn't run. */
    @SerializedName("number") val number: Double? = null,
    /** "higher" or "lower": which way [number] is better; null when it's context rather than performance. */
    @SerializedName("better") val better: String? = null
)

// ── Retrofit Interface ─────────────────────────────────────────────────────────

interface ThermoApi {
    @POST("session")
    suspend fun createSession(): SessionResponse

    /** The body stays plain text; the new run's id comes in the X-Run-Id header (absent on older servers). */
    @POST("hammer")
    suspend fun submitScore(@Body payload: HammerPayload): Response<Unit>

    @GET("leaderboard")
    suspend fun fetchLeaderboard(): List<HammerDto>

    @GET("stamps/{id}")
    suspend fun fetchStamps(@Path("id") hammerId: Int): List<DeviceHammerStamp>

    @POST("benchmark")
    suspend fun submitBenchmark(@Body payload: BenchmarkPayload): BenchmarkSubmitResponse

    @GET("benchmark/leaderboard")
    suspend fun fetchBenchmarkLeaderboard(): List<BenchmarkDto>

    /** Every number of one leaderboard run; 404 once it is no longer a verified run. */
    @GET("benchmark/{id}")
    suspend fun fetchBenchmarkDetail(@Path("id") id: Int): BenchmarkDetailDto

    /** [os]: 1 iOS, 2 Android, 3 macOS — the server resolves [model] the way it stores submissions. */
    @GET("benchmark/model")
    suspend fun fetchModelStats(@Query("model") model: String, @Query("os") os: Int): ModelStatsDto

    /** Who took the challenges these runs set ([ids]: comma-separated, this app's own run ids), newest first; [] for none. */
    @GET("challenge/answers")
    suspend fun fetchChallengeAnswers(@Query("ids") ids: String): List<ChallengeAnswerDto>
}

/**
 * Submits a stress run: throws like the other calls on a non-2xx answer, and returns the leaderboard's id for it from
 * the X-Run-Id header — null from a server that doesn't send one yet.
 */
suspend fun ThermoApi.submitHammer(payload: HammerPayload): Int? {
    return try {
        val response = submitScore(payload)
        if (!response.isSuccessful) throw HttpException(response)
        com.example.thermohammer.telemetry.AppTelemetry.logResultUploaded("stress", true)
        runIdHeader(response.headers()["X-Run-Id"])          // OkHttp looks headers up case-insensitively
    } catch (e: Exception) {
        com.example.thermohammer.telemetry.AppTelemetry.logResultUploaded("stress", false)
        throw e
    }
}

/** The X-Run-Id header's value as an id: a positive integer, anything else null. */
fun runIdHeader(value: String?): Int? = value?.trim()?.toIntOrNull()?.takeIf { it > 0 }

// ── Singleton Client ───────────────────────────────────────────────────────────

object ApiClient {
    private const val BASE_URL = "https://thapi.gtgroup.dev/"

    val api: ThermoApi by lazy {
        val logging = HttpLoggingInterceptor().apply {
            level = HttpLoggingInterceptor.Level.BASIC
        }
        val client = OkHttpClient.Builder()
            .addInterceptor(logging)
            .build()

        Retrofit.Builder()
            .baseUrl(BASE_URL)
            .client(client)
            .addConverterFactory(GsonConverterFactory.create())
            .build()
            .create(ThermoApi::class.java)
    }
}
