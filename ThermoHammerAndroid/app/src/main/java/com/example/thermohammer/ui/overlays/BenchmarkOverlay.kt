package com.example.thermohammer.ui.overlays

import com.example.thermohammer.data.fmt
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.example.thermohammer.engine.AiAccel
import com.example.thermohammer.engine.AiResult
import com.example.thermohammer.engine.AiTest
import com.example.thermohammer.engine.BenchmarkResult
import com.example.thermohammer.engine.BenchmarkTestResult
import com.example.thermohammer.engine.MemResult
import com.example.thermohammer.engine.MemTest
import com.example.thermohammer.engine.UxResult
import com.example.thermohammer.engine.UxTest
import com.example.thermohammer.engine.ValidityFlag
import com.example.thermohammer.engine.VideoCodec
import com.example.thermohammer.engine.VideoGrid
import com.example.thermohammer.ui.kit.Kit
import com.example.thermohammer.ui.kit.KitCard
import com.example.thermohammer.ui.kit.SectionDot
import com.example.thermohammer.ui.kit.sectionLabel
import com.example.thermohammer.ui.kit.testName
import com.example.thermohammer.ui.theme.Forge

// ── Every test of a finished run — the result screen's "Every test" list ─────
// Each test is a kit card: the section's dot and plain name, the test's name, its points, then what it measured in
// plain words (units after the label, never ALL-CAPS jargon).

/** The per-test cards of a finished run, in run order: Processor, Memory, Graphics, Everyday, then AI. */
@Composable
internal fun BenchmarkTestDetails(result: BenchmarkResult) {
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        result.cpu?.let { cpu -> for (t in com.example.thermohammer.engine.cpu.CpuTest.entries) CpuCard(t, cpu) }
        result.mem?.let { mem ->
            RamCard(mem)
            StorageCard(mem)
            DatabaseCard(mem)
        }
        for (t in result.tests) TestCard(t)
        result.ux?.let { ux ->
            WebCard(ux)
            ScrollCard(ux)
            GalleryCard(ux)
            PhotoCard(ux)
            VideoCard(ux)
            ExportCard(ux)
            QrCard(ux)
            result.ai?.let { ai ->
                AiSummaryCard(ai)
                for (t in AiTest.entries) AiCard(t, ai)
            }
            ux.error?.let { Note(it, Forge.amber) }
        }
    }
}

/** One test: the section ("Processor · test 2"), the test's name, its points, then [content]. */
@Composable
private fun DetailCard(section: String, label: String, title: String, points: Int?, sub: String? = null,
                       content: @Composable ColumnScope.() -> Unit) {
    KitCard(padding = 16.dp, gap = 10.dp) {
        Row(verticalAlignment = Alignment.Top) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    SectionDot(com.example.thermohammer.ui.share.sectionColor(section))
                    Spacer(Modifier.width(8.dp))
                    Text(label, style = Kit.mono(11f, Forge.ink2), maxLines = 1)
                }
                Text(title, style = Kit.title(16f))
                sub?.let { Text(it, style = Kit.mono(11f, Forge.ink2)) }
            }
            if (points != null) Row(verticalAlignment = Alignment.Bottom) {
                Text("%,d".fmt(points), style = Kit.mono(17f, Forge.ink0, FontWeight.Bold), maxLines = 1)
                Spacer(Modifier.width(4.dp))
                Text("pts", style = Kit.body(12f, Forge.ink2), modifier = Modifier.padding(bottom = 1.dp))
            }
        }
        content()
    }
}

private fun testLabel(section: String, number: Int, extra: String? = null) =
    listOfNotNull("${sectionLabel(section)} · test $number", extra).joinToString(" · ")

/** A row of numbers that wraps when the phone is narrow. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun Metrics(content: @Composable () -> Unit) =
    FlowRow(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(18.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        content()
    }

@Composable
private fun Note(text: String, color: Color = Forge.ink2) = Text(text, style = Kit.body(12f, color))

@Composable
private fun TestCard(t: BenchmarkTestResult) = DetailCard("GPU", testLabel("GPU", t.test.number), testName(t.test), t.points) {
    if (!t.supported) {
        Note("This phone's GPU has no Vulkan ray tracing, so the test can't run and scores 0.", Forge.ink1)
        return@DetailCard
    }
    Metrics {
        Metric("Average fps", "%.1f".format(t.avgFps))
        Metric("1% low fps", "%.1f".format(t.lowFps))
        Metric("Steadiness", "%.0f%%".format(t.stabilityPct))
        Metric("Temperature", tempSpan(t.startTempC, t.endTempC), Forge.ink1)
    }
}

@Composable
private fun UxCard(test: UxTest, points: Int, content: @Composable ColumnScope.() -> Unit) =
    DetailCard("UX", testLabel("UX", test.number), testName(test), points, content = content)

/** "MATRIX MULTIPLY" → "Matrix multiply"; FFT, RSA 1024, JSON, XML, AES-256-GCM, SHA-256 stay as they are. */
private fun kernelName(k: String): String =
    if (k.length <= 4 || k.any { it.isDigit() }) k else k.lowercase().replaceFirstChar { it.uppercase() }

@Composable
private fun CpuCard(test: com.example.thermohammer.engine.cpu.CpuTest, cpu: com.example.thermohammer.engine.CpuResult) {
    val run = cpu.runs.firstOrNull { it.test == test }
    DetailCard("CPU", testLabel("CPU", test.number, if (test.multiCore) "all cores" else null), testName(test), cpu.points(test)) {
        if (run != null) Metrics {
            for ((k, v) in run.rates) Metric("${kernelName(k)} ops/s", if (v < 100) "%.1f".format(v) else "%,.0f".fmt(v))
        }
    }
}

@Composable
private fun MemCard(test: MemTest, points: Int, content: @Composable ColumnScope.() -> Unit) =
    DetailCard("MEM", testLabel("MEM", test.number), testName(test), points, content = content)

@Composable
private fun RamCard(mem: MemResult) = MemCard(MemTest.RAM, mem.ramPoints) {
    val r = mem.ram
    Metrics {
        Metric("Read GB/s", "%.1f".format(r.read))
        Metric("Write GB/s", "%.1f".format(r.write))
        Metric("Copy GB/s", "%.1f".format(r.copy))
        Metric("Latency ns", "%.0f".format(r.latencyNs))
    }
    Note("Every core streaming a buffer far bigger than the caches; latency is one random access.")
}

@Composable
private fun StorageCard(mem: MemResult) = MemCard(MemTest.STORAGE, mem.storagePoints) {
    val r = mem.storage
    Metrics {
        Metric("Read MB/s", "%,.0f".fmt(r.seqRead))
        Metric("Write MB/s", "%,.0f".fmt(r.seqWrite))
        Metric("Random reads a second", "%,.0f".fmt(r.randomRead))
        Metric("Random writes a second", "%,.0f".fmt(r.randomWrite))
    }
    Note("%d MB test file, deleted afterwards. 4 MB blocks in a row; random 4 KB blocks from 4 threads. %s".format(
        r.fileMb, if (r.direct) "Direct I/O." else "This phone's file system caches even direct I/O, so each block was dropped from RAM after use."))
}

@Composable
private fun DatabaseCard(mem: MemResult) = MemCard(MemTest.DATABASE, mem.dbPoints) {
    val r = mem.db
    Metrics {
        Metric("Messages saved a second", "%,.0f".fmt(r.insert))
        Metric("Marked read a second", "%,.0f".fmt(r.update))
        Metric("Chats opened a second", "%,.0f".fmt(r.query))
    }
    Note("SQLite like a messaging app, with Android's own settings: ${"%,d".fmt(20000)} messages, each save its own transaction, each chat its latest 30 messages.")
}

@Composable
private fun WebCard(ux: UxResult) = UxCard(UxTest.WEB, ux.webPoints) {
    val w = ux.web
    if (w == null) {
        Note("The web test didn't finish on this phone.", Forge.ink1)
        return@UxCard
    }
    Metrics {
        Metric("Layout", "%.0f".format(w.layout))
        Metric("Canvas", "%.0f".format(w.canvas))
        Metric("CSS", "%.0f".format(w.css))
        Metric("SVG", "%.0f".format(w.svg))
        Metric("JavaScript ops/s", "%.0f".format(w.js), Forge.ink1)
    }
}

@Composable
private fun ScrollCard(ux: UxResult) = UxCard(UxTest.SCROLL, ux.scrollPoints) {
    val r = ux.scroll
    if (r == null) {
        Note("The scrolling test didn't finish on this phone.", Forge.ink1)
        return@UxCard
    }
    Metrics {
        Metric("Speed held, px/s", "%,.0f".fmt(r.speed))
        Metric("Dropped frames", "%.1f%%".format(r.droppedPct), Forge.ink1)
    }
}

@Composable
private fun GalleryCard(ux: UxResult) = UxCard(UxTest.GALLERY, ux.galleryPoints) {
    val r = ux.gallery
    if (r == null) {
        Note("The gallery test didn't finish on this phone.", Forge.ink1)
        return@UxCard
    }
    Metrics {
        Metric("JPEG MP/s", "%.1f".format(r.jpeg))
        Metric("WebP MP/s", "%.1f".format(r.webp))
        Metric("AVIF MP/s", if (r.avif > 0) "%.1f".format(r.avif) else "—", if (r.avif > 0) Forge.ink0 else Forge.amber)
    }
}

@Composable
private fun PhotoCard(ux: UxResult) = UxCard(UxTest.PHOTO, ux.photoPoints) {
    Metrics { Metric("Megapixels edited a second", "%.1f".format(ux.photoMps)) }
    Note("Fisheye lens, blur, portrait bokeh, sharpening and a colour grade on a 12 MP photo, on the GPU.")
}

@Composable
private fun VideoCard(ux: UxResult) = UxCard(UxTest.VIDEO, ux.videoPoints) {
    val v = ux.video ?: return@UxCard
    for (k8 in listOf(false, true)) {
        Row(Modifier.fillMaxWidth()) {
            for (c in v.codecs.filter { it.clip.k8 == k8 }) {
                CodecMetric(if (c.fps > 0) "%.0f".format(c.fps) else "—", "${c.clip.res} ${c.codec.short}",
                    if (c.fps > 0) (if (c.hardware) "hardware" else "software") else "can't", c.fps > 0, Modifier.weight(1f))
            }
            if (k8) Spacer(Modifier.weight(2f))                  // 8K: two clips under the four 4K ones
        }
    }
    VideoGridTable(VideoCodec.entries.map { it.short to VideoGrid.playback(v, it) }, com.example.thermohammer.ui.share.sectionColor("UX"))
    Note("Frames a second decoding each clip flat out (one it can't play counts 0); 4K counts three quarters, 8K one. " +
        "The grid: what plays in real time with 10% to spare.")
}

@Composable
private fun ExportCard(ux: UxResult) = UxCard(UxTest.EXPORT, ux.exportPoints) {
    val e = ux.export ?: return@UxCard
    Row(Modifier.fillMaxWidth()) {
        for (r in e.jobs) {
            val ok = r.fps > 0 && r.psnr >= VideoGrid.MIN_PSNR
            CodecMetric(if (r.fps > 0) "%.0f".format(r.fps) else "—", "${r.job.res} ${r.job.label}",
                if (r.fps <= 0) "can't" else (if (r.hardware) "hw · " else "sw · ") + (if (ok) "%.1f dB".format(r.psnr) else "low %.1f dB".format(r.psnr)),
                ok, Modifier.weight(1f))
        }
    }
    VideoGridTable(listOf(VideoCodec.AVC, VideoCodec.HEVC, VideoCodec.AV1).map { it.short to VideoGrid.export(e, it) },
        com.example.thermohammer.ui.share.sectionColor("UX"))
    Note("Frames a second exporting a graded edit; each export is decoded again and compared with what went in. " +
        "Below %.0f dB it doesn't count.".format(VideoGrid.MIN_PSNR))
}

/** One clip or export: its rate, what it is, and how it ran (hardware / software, quality), a column of a fixed width. */
@Composable
private fun CodecMetric(value: String, name: String, how: String, ok: Boolean, modifier: Modifier) {
    Column(modifier) {
        Text(value, style = Kit.mono(14f, if (ok) Forge.ink0 else Forge.amber, FontWeight.Bold), maxLines = 1)
        Text(name, style = Kit.mono(10f, Forge.ink2), maxLines = 1)
        Text(how, style = Kit.mono(10f, if (ok) Forge.ink1 else Forge.amber), maxLines = 1)
    }
}

/** Codec rows × 4K30 … 8K240: ✓ real time with 10% to spare, – too slow, ✗ can't, · not tested. */
@Composable
private fun VideoGridTable(rows: List<Pair<String, List<VideoGrid.Cell>>>, accent: Color) {
    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(Forge.bg).padding(horizontal = 10.dp, vertical = 8.dp)) {
        Row {
            Spacer(Modifier.width(40.dp))
            for (t in VideoGrid.TIERS) Text(t.label, style = Kit.mono(9f, Forge.ink2), textAlign = TextAlign.Center,
                modifier = Modifier.weight(1f), maxLines = 1, softWrap = false)
        }
        for ((name, cells) in rows) Row(Modifier.heightIn(min = 20.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(name, style = Kit.mono(10f, Forge.ink1, FontWeight.Bold), modifier = Modifier.width(40.dp), maxLines = 1)
            for (c in cells) Text(c.symbol, textAlign = TextAlign.Center, modifier = Modifier.weight(1f),
                style = Kit.mono(12f, when (c) {
                    VideoGrid.Cell.YES -> accent
                    VideoGrid.Cell.NO -> Forge.ink2
                    VideoGrid.Cell.UNSUPPORTED -> Forge.amber
                    VideoGrid.Cell.NOT_TESTED -> Forge.ink2.copy(alpha = 0.4f)
                }, FontWeight.Bold))
        }
    }
}

@Composable
private fun QrCard(ux: UxResult) = UxCard(UxTest.QR, ux.qrPoints) {
    val q = ux.qr ?: return@UxCard
    Metrics {
        Metric("ZXing scans a second", "%.1f".format(q.zxingRate))
        Metric("Missed", "${q.zxingMissed}", if (q.zxingMissed > 0) Forge.amber else Forge.ink1)
        Metric("ML Kit scans a second", q.mlkitRate?.let { "%.1f".format(it) } ?: "—", Forge.ink1)
    }
    Note("ML Kit (Google's scanner) is shown for reference and not scored.")
}

@Composable
private fun AiSummaryCard(ai: AiResult) = DetailCard("AI", "AI · 6 models · 8-bit", ai.shown.joinToString(" · ") { it.label }, ai.score) {
    Metrics {
        for (a in ai.shown) {
            val pts = ai.accelScore(a)
            Metric("${a.label} points", if (pts > 0) "%,d".fmt(pts) else "—", if (pts > 0) Forge.ink0 else Forge.amber)
        }
    }
    Note("The CPU and the GPU count half each." + if (AiAccel.NPU in ai.shown)
        " NPU: ${ai.npuRuntime ?: ai.npuProblem ?: "not available"}; shown for reference, not scored." else "")
}

@Composable
private fun AiCard(test: AiTest, ai: AiResult) = DetailCard("AI", testLabel("AI", test.number), testName(test), null, sub = test.model) {
    Metrics {
        for (a in ai.shown) {
            val ips = ai.ips(test, a)
            Metric("${a.label} answers a second", if (ips > 0) (if (ips < 100) "%.1f" else "%,.0f").fmt(ips) else "—",
                if (ips > 0) Forge.ink0 else Forge.amber)
        }
    }
    // why an accelerator has no number here. A phone without an NPU says so once, on the summary card above, and
    // not on every model; any other reason (a wrong answer, a failure, a crash last time) belongs to its model
    ai.runs.filter { it.test == test && it.error != null && !(it.accel == AiAccel.NPU && it.error == ai.npuProblem) }.forEach {
        Note("${it.accel.label}: ${it.error}", Forge.amber)
    }
}

@Composable
private fun Metric(label: String, value: String, color: Color = Forge.ink0) {
    Column {
        Text(value, style = Kit.mono(14f, color, FontWeight.Bold), maxLines = 1)
        Text(label, style = Kit.body(11f, Forge.ink2), maxLines = 1)
    }
}

private fun tempSpan(a: Float?, b: Float?): String =
    if (a == null || b == null) "—" else "%.0f→%.0f °C".format(a, b)

internal fun validityNote(flags: Int): String {
    val notes = buildList {
        if (flags and ValidityFlag.POWER_EVENT != 0) add("charger connected during the run")
        if (flags and ValidityFlag.ENV_CAPPED != 0) add("battery saver was on")
        if (flags and (ValidityFlag.COOLDOWN_TIMEOUT or ValidityFlag.WARM_STARTED) != 0) add("started warm")   // as PhoneHealth
        if (flags and ValidityFlag.INTERFERENCE != 0) add("the phone was busy with background work")
        if (flags and ValidityFlag.TEST_PROBES != 0) add("a test build (its runs never go to the leaderboard)")
    }
    return if (notes.isEmpty()) "Unverified." else "Unverified: " + notes.joinToString(", ") + "."
}
