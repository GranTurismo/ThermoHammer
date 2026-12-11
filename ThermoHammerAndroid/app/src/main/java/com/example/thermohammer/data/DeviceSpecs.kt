package com.example.thermohammer.data

import android.app.ActivityManager
import android.content.Context
import android.os.Build
import com.example.thermohammer.engine.CpuTopologyParser
import com.example.thermohammer.engine.TopologyBasis
import com.google.gson.annotations.SerializedName
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File
import java.util.Locale

/**
 * What this phone is made of, as sent with a result ("specs" in POST /benchmark and POST /hammer; the server's DeviceSpecs)
 * and kept with the saved one: cores, the chip's top clock and the RAM it was sold with. Descriptive only: never signed,
 * never a reason for the server to refuse a run. Every field is optional; a value that can't be read is left out (null)
 * rather than guessed, and Gson leaves a null out of the body. The names are the wire's, fixed with @SerializedName so
 * R8 can't rename them in the Play build (this package is kept whole as well, see proguard-rules.pro).
 */
data class DeviceSpecs(
    /** Physical cores, every kind together (the kernel's present CPUs, not only the ones online right now). */
    @SerializedName("cpuCores") val cpuCores: Int? = null,
    /** Logical processors: phones have no hyper-threading, so the same number as [cpuCores]. */
    @SerializedName("cpuThreads") val cpuThreads: Int? = null,
    /** Cores per core type, fastest first, joined by "+": "1+3+4" (prime, big, little). Null when the clocks can't be read. */
    @SerializedName("cpuLayout") val cpuLayout: String? = null,
    /** The chip's top clock in MHz: the kernel's cpuinfo_max_freq of the fastest core. */
    @SerializedName("cpuMaxMhz") val cpuMaxMhz: Int? = null,
    /** RAM as sold (12, not the 10.9 Android reports): [RamSize]. */
    @SerializedName("ramGb") val ramGb: Int? = null
) {
    val isEmpty: Boolean get() = cpuCores == null && cpuThreads == null && cpuLayout == null && cpuMaxMhz == null && ramGb == null

    /**
     * Plain-words rows for My phone: "Cores" 8 cores (1 + 3 + 4), "Max clock" 3.30 GHz, "RAM" 12 GB. The same wording as the
     * server's rows for a run's page (DeviceSpecs.Rows): threads are named only when they differ from the cores
     * ("6 cores · 12 threads"), or alone when the cores aren't known ("16 threads").
     */
    fun rows(): List<Pair<String, String>> = buildList {
        val cores = cpuCores
        val threads = cpuThreads
        if (cores != null || threads != null) {
            val parts = ArrayList<String>()
            if (cores != null) parts += "$cores ${if (cores == 1) "core" else "cores"}" + kinds()
            if (threads != null && threads != cores) parts += "$threads ${if (threads == 1) "thread" else "threads"}"
            add("Cores" to parts.joinToString(" · "))
        }
        cpuMaxMhz?.let { add("Max clock" to ghz(it)) }
        ramGb?.let { add("RAM" to "$it GB") }
    }

    /** " (1 + 3 + 4)" when the cores come in more than one kind. */
    private fun kinds(): String = cpuLayout?.takeIf { '+' in it }?.let { " (${it.replace("+", " + ")})" }.orEmpty()

    companion object {
        /** The server's cap on the layout's parts (DeviceSpecs.Layout: one to four numbers). */
        private const val MAX_KINDS = 4

        /** "3.30 GHz" from MHz, rounded to hundredths in whole numbers (no float rounding at a tie). */
        fun ghz(mhz: Int): String {
            val hundredths = (mhz + 5) / 10
            return "%d.%02d GHz".format(Locale.US, hundredths / 100, hundredths % 100)
        }

        /**
         * "1+3+4" from the cores of each kind, fastest first. Null when there is nothing to say: no kinds, more than the four
         * the server takes, or sizes that don't add up to the [cores] counted (a layout the cores don't match is no layout).
         */
        fun layoutOf(sizes: List<Int>, cores: Int?): String? {
            if (sizes.isEmpty() || sizes.size > MAX_KINDS || sizes.any { it !in 1..999 }) return null
            if (cores != null && sizes.sum() != cores) return null
            return sizes.joinToString("+")
        }

        /**
         * The specs from what the kernel and Android say, all handed in so it runs on the JVM with any phone's files.
         * [present] / [possible]: the kernel's CPU lists ("0-7"; null: unreadable). [availableProcessors]: Java's count,
         * used only when neither list can be read (it drops cores a power-saving mode turned off). [maxKhz] and [capacity]:
         * the contents of cpu<i>/cpufreq/cpuinfo_max_freq and cpu<i>/cpu_capacity. [totalMemBytes] / [advertisedMemBytes]:
         * ActivityManager.MemoryInfo's totalMem and (Android 14) advertisedMem. Null when nothing could be read.
         */
        fun build(
            present: String?, possible: String?, availableProcessors: Int,
            maxKhz: (Int) -> String?, capacity: (Int) -> String?,
            totalMemBytes: Long, advertisedMemBytes: Long = 0
        ): DeviceSpecs? {
            // every core the kernel has, offline ones included: the same parser the stress test ranks its cores with
            val listText = if (CpuTopologyParser.parseList(present).isNotEmpty()) present else possible
            val listed = CpuTopologyParser.parseList(listText).size
            val cores = (if (listed > 0) listed else availableProcessors).takeIf { it in 1..512 }

            // clusters by frequency (or capacity): a core that is off can't tell its clock, and then the topology is unknown
            val topology = if (listed >= 2) CpuTopologyParser.parse(listText, null, maxKhz, capacity) else null
            val known = topology?.takeIf { it.known }
            val layout = known?.let { layoutOf(it.clusters.map { c -> c.cores.size }, cores) }
            // the top clock only when every core reported its own: one that didn't might be the fastest
            val maxMhz = known?.takeIf { it.basis == TopologyBasis.FREQUENCY }
                ?.let { ((it.clusters.first().value + 500) / 1000).toInt() }?.takeIf { it in 200..10000 }

            return DeviceSpecs(
                cpuCores = cores, cpuThreads = cores, cpuLayout = layout, cpuMaxMhz = maxMhz,
                ramGb = RamSize.soldGb(totalMemBytes, advertisedMemBytes)
            ).takeUnless { it.isEmpty }
        }
    }
}

/**
 * This phone's [DeviceSpecs], read once and kept. The first read touches /sys (a few small files), so it belongs off the
 * main thread: [load] hops to IO, [get] expects to be on it already, and [peek] never reads, it only returns what an
 * earlier read found (null before then) for code that can't wait, like the main-thread save of a finished benchmark.
 * MainScreen reads it at start, long before a test can finish.
 */
object DeviceSpecsReader {
    private const val ROOT = "/sys/devices/system/cpu"

    @Volatile private var specs: DeviceSpecs? = null
    @Volatile private var read = false

    private fun text(path: String): String? = try { File(path).readText() } catch (_: Exception) { null }

    /** The specs, reading them the first time; null when nothing could be read. Never throws. */
    fun get(context: Context): DeviceSpecs? {
        if (!read) synchronized(this) {
            if (!read) {
                specs = try { readNow(context.applicationContext) } catch (_: Exception) { null }
                read = true
            }
        }
        return specs
    }

    suspend fun load(context: Context): DeviceSpecs? = withContext(Dispatchers.IO) { get(context) }

    /** What the first read found; null until there was one (or when it found nothing). */
    fun peek(): DeviceSpecs? = specs

    /** The RAM the phone was sold with, in GB ([RamSize]): Android reports less than that. No /sys, so any thread. */
    fun ramGb(context: Context): Int? = try {
        memory(context).let { (total, advertised) -> RamSize.soldGb(total, advertised) }
    } catch (_: Exception) { null }

    private fun memory(context: Context): Pair<Long, Long> {
        val am = context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val info = ActivityManager.MemoryInfo().also { am.getMemoryInfo(it) }
        return info.totalMem to (if (Build.VERSION.SDK_INT >= 34) info.advertisedMem else 0L)
    }

    private fun readNow(context: Context): DeviceSpecs? {
        val (total, advertised) = try { memory(context) } catch (_: Exception) { 0L to 0L }
        return DeviceSpecs.build(
            present = text("$ROOT/present"), possible = text("$ROOT/possible"),
            availableProcessors = Runtime.getRuntime().availableProcessors(),
            maxKhz = { text("$ROOT/cpu$it/cpufreq/cpuinfo_max_freq") }, capacity = { text("$ROOT/cpu$it/cpu_capacity") },
            totalMemBytes = total, advertisedMemBytes = advertised
        )
    }
}
