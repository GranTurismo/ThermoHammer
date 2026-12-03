package com.example.thermohammer.ui.overlays

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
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
import com.example.thermohammer.ui.theme.*

// ── Every test of a finished run — the result screen's "Every test" list ─────

/** The per-test cards of a finished run, in run order: CPU, MEM, GPU, UX, then AI. */
@Composable
internal fun BenchmarkTestDetails(result: BenchmarkResult) {
    Column {
        result.cpu?.let { cpu ->
            for (t in com.example.thermohammer.engine.cpu.CpuTest.entries) {
                CpuCard(t, cpu)
                Spacer(Modifier.height(10.dp))
            }
        }
        result.mem?.let { mem ->
            RamCard(mem)
            Spacer(Modifier.height(10.dp))
            StorageCard(mem)
            Spacer(Modifier.height(10.dp))
            DatabaseCard(mem)
            Spacer(Modifier.height(10.dp))
        }
        for (t in result.tests) {
            TestCard(t)
            Spacer(Modifier.height(10.dp))
        }
        result.ux?.let { ux ->
            WebCard(ux)
            Spacer(Modifier.height(10.dp))
            ScrollCard(ux)
            Spacer(Modifier.height(10.dp))
            GalleryCard(ux)
            Spacer(Modifier.height(10.dp))
            PhotoCard(ux)
            Spacer(Modifier.height(10.dp))
            VideoCard(ux)
            Spacer(Modifier.height(10.dp))
            ExportCard(ux)
            Spacer(Modifier.height(10.dp))
            QrCard(ux)
            Spacer(Modifier.height(10.dp))
            result.ai?.let { ai ->
                AiSummaryCard(ai)
                Spacer(Modifier.height(10.dp))
                for (t in AiTest.entries) {
                    AiCard(t, ai)
                    Spacer(Modifier.height(10.dp))
                }
            }
            ux.error?.let {
                Text(it, style = ThermoType.annotation(9f, Ramp.at(0.85f)), modifier = Modifier.padding(bottom = 10.dp))
            }
        }
    }
}

@Composable
private fun TestCard(t: BenchmarkTestResult) {
    val accent = benchmarkColor(t.test)
    Column(
        Modifier.fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(Forge.surface)
            .border(1.dp, accent.copy(alpha = 0.3f), RoundedCornerShape(14.dp))
            .padding(horizontal = 14.dp, vertical = 12.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text("GPU TEST ${t.test.number}", style = ThermoType.label(9f).copy(color = accent))
                Text(t.test.title, style = ThermoType.data(13f, Forge.ink0, FontWeight.Black))
            }
            Column(horizontalAlignment = Alignment.End) {
                Text("%,d".format(t.points), style = ThermoType.data(16f, Forge.ink0, FontWeight.Black))
                Text("POINTS", style = ThermoType.annotation(7f, Forge.ink2))
            }
        }
        Spacer(Modifier.height(8.dp))
        if (!t.supported) {
            Text("This phone's GPU has no Vulkan ray tracing — the test can't run and scores 0.",
                style = ThermoType.annotation(9f, Forge.ink1))
            return@Column
        }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            Metric("AVG FPS", "%.1f".format(t.avgFps), Forge.ink0)
            Metric("1% LOW", "%.1f".format(t.lowFps), Forge.ink1)
            Metric("STABILITY", "%.0f%%".format(t.stabilityPct), Ramp.forCapacity(t.stabilityPct))
            Metric("TEMP", tempSpan(t.startTempC, t.endTempC), Forge.ink1)
        }
    }
}

@Composable
private fun UxCard(test: UxTest, points: Int, content: @Composable ColumnScope.() -> Unit) {
    val accent = uxColor(test)
    Column(
        Modifier.fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(Forge.surface)
            .border(1.dp, accent.copy(alpha = 0.3f), RoundedCornerShape(14.dp))
            .padding(horizontal = 14.dp, vertical = 12.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text("UX TEST ${test.number}", style = ThermoType.label(9f).copy(color = accent))
                Text(test.title, style = ThermoType.data(13f, Forge.ink0, FontWeight.Black))
            }
            Column(horizontalAlignment = Alignment.End) {
                Text("%,d".format(points), style = ThermoType.data(16f, Forge.ink0, FontWeight.Black))
                Text("POINTS", style = ThermoType.annotation(7f, Forge.ink2))
            }
        }
        Spacer(Modifier.height(8.dp))
        content()
    }
}

@Composable
private fun CpuCard(test: com.example.thermohammer.engine.cpu.CpuTest, cpu: com.example.thermohammer.engine.CpuResult) {
    val accent = cpuColor()
    val run = cpu.runs.firstOrNull { it.test == test }
    Column(
        Modifier.fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(Forge.surface)
            .border(1.dp, accent.copy(alpha = 0.3f), RoundedCornerShape(14.dp))
            .padding(horizontal = 14.dp, vertical = 12.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text("CPU TEST ${test.number}" + if (test.multiCore) " · ALL CORES" else "",
                    style = ThermoType.label(9f).copy(color = accent))
                Text(test.title, style = ThermoType.data(13f, Forge.ink0, FontWeight.Black))
            }
            Column(horizontalAlignment = Alignment.End) {
                Text("%,d".format(cpu.points(test)), style = ThermoType.data(16f, Forge.ink0, FontWeight.Black))
                Text("POINTS", style = ThermoType.annotation(7f, Forge.ink2))
            }
        }
        if (run != null) {
            Spacer(Modifier.height(6.dp))
            Text(run.rates.entries.joinToString("  ·  ") { (k, v) -> "$k " + if (v < 100) "%.1f".format(v) else "%,.0f".format(v) } + "  ops/s",
                style = ThermoType.annotation(8f, Forge.ink1))
        }
    }
}

@Composable
private fun MemCard(test: MemTest, points: Int, content: @Composable ColumnScope.() -> Unit) {
    val accent = memColor()
    Column(
        Modifier.fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(Forge.surface)
            .border(1.dp, accent.copy(alpha = 0.3f), RoundedCornerShape(14.dp))
            .padding(horizontal = 14.dp, vertical = 12.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text("MEM TEST ${test.number}", style = ThermoType.label(9f).copy(color = accent))
                Text(test.title, style = ThermoType.data(13f, Forge.ink0, FontWeight.Black))
            }
            Column(horizontalAlignment = Alignment.End) {
                Text("%,d".format(points), style = ThermoType.data(16f, Forge.ink0, FontWeight.Black))
                Text("POINTS", style = ThermoType.annotation(7f, Forge.ink2))
            }
        }
        Spacer(Modifier.height(8.dp))
        content()
    }
}

@Composable
private fun RamCard(mem: MemResult) = MemCard(MemTest.RAM, mem.ramPoints) {
    val r = mem.ram
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
        Metric("READ GB/S", "%.1f".format(r.read), Forge.ink0)
        Metric("WRITE GB/S", "%.1f".format(r.write), Forge.ink0)
        Metric("COPY GB/S", "%.1f".format(r.copy), Forge.ink0)
        Metric("LATENCY NS", "%.0f".format(r.latencyNs), Forge.ink0)
    }
    Spacer(Modifier.height(4.dp))
    Text("Every core streaming a buffer far bigger than the caches; latency is one random access.",
        style = ThermoType.annotation(8f, Forge.ink2))
}

@Composable
private fun StorageCard(mem: MemResult) = MemCard(MemTest.STORAGE, mem.storagePoints) {
    val r = mem.storage
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
        Metric("SEQ READ MB/S", "%,.0f".format(r.seqRead), Forge.ink0)
        Metric("SEQ WRITE MB/S", "%,.0f".format(r.seqWrite), Forge.ink0)
    }
    Spacer(Modifier.height(6.dp))
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
        Metric("RANDOM READ IOPS", "%,.0f".format(r.randomRead), Forge.ink0)
        Metric("RANDOM WRITE IOPS", "%,.0f".format(r.randomWrite), Forge.ink0)
    }
    Spacer(Modifier.height(4.dp))
    Text("%d MB test file, deleted afterwards. 4 MB sequential blocks; random 4 KB blocks from 4 threads. %s".format(
        r.fileMb, if (r.direct) "Direct I/O." else "This phone's file system caches even direct I/O, so each block was dropped from RAM after use."),
        style = ThermoType.annotation(8f, Forge.ink2))
}

@Composable
private fun DatabaseCard(mem: MemResult) = MemCard(MemTest.DATABASE, mem.dbPoints) {
    val r = mem.db
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
        Metric("MESSAGES SAVED/S", "%,.0f".format(r.insert), Forge.ink0)
        Metric("MARKED READ/S", "%,.0f".format(r.update), Forge.ink0)
        Metric("CHATS OPENED/S", "%,.0f".format(r.query), Forge.ink0)
    }
    Spacer(Modifier.height(4.dp))
    Text("SQLite like a messaging app, with Android's own settings: 20,000 messages, each save its own transaction, each chat its latest 30 messages.",
        style = ThermoType.annotation(8f, Forge.ink2))
}

@Composable
private fun WebCard(ux: UxResult) = UxCard(UxTest.WEB, ux.webPoints) {
    val w = ux.web
    if (w == null) {
        Text("The WebView test didn't finish on this phone.", style = ThermoType.annotation(9f, Forge.ink1))
        return@UxCard
    }
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
        Metric("LAYOUT", "%.0f".format(w.layout), Forge.ink0)
        Metric("CANVAS", "%.0f".format(w.canvas), Forge.ink0)
        Metric("CSS", "%.0f".format(w.css), Forge.ink0)
        Metric("SVG", "%.0f".format(w.svg), Forge.ink0)
        Metric("JS OPS/S", "%.0f".format(w.js), Forge.ink1)
    }
}

@Composable
private fun ScrollCard(ux: UxResult) = UxCard(UxTest.SCROLL, ux.scrollPoints) {
    val r = ux.scroll
    if (r == null) {
        Text("The scrolling test didn't finish on this phone.", style = ThermoType.annotation(9f, Forge.ink1))
        return@UxCard
    }
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
        Metric("SPEED HELD PX/S", "%,.0f".format(r.speed), Forge.ink0)
        Metric("DROPPED FRAMES", "%.1f%%".format(r.droppedPct), Forge.ink1)
    }
}

@Composable
private fun GalleryCard(ux: UxResult) = UxCard(UxTest.GALLERY, ux.galleryPoints) {
    val r = ux.gallery
    if (r == null) {
        Text("The gallery test didn't finish on this phone.", style = ThermoType.annotation(9f, Forge.ink1))
        return@UxCard
    }
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
        Metric("JPEG MP/S", "%.1f".format(r.jpeg), Forge.ink0)
        Metric("WEBP MP/S", "%.1f".format(r.webp), Forge.ink0)
        Metric("AVIF MP/S", if (r.avif > 0) "%.1f".format(r.avif) else "—", if (r.avif > 0) Forge.ink0 else Ramp.at(0.85f))
    }
}

@Composable
private fun PhotoCard(ux: UxResult) = UxCard(UxTest.PHOTO, ux.photoPoints) {
    Metric("MEGAPIXELS EDITED PER SECOND", "%.1f".format(ux.photoMps), Forge.ink0)
    Spacer(Modifier.height(4.dp))
    Text("Fisheye lens, blur, portrait bokeh, sharpening and a colour grade on a 12 MP photo, on the GPU.",
        style = ThermoType.annotation(8f, Forge.ink2))
}

@Composable
private fun VideoCard(ux: UxResult) = UxCard(UxTest.VIDEO, ux.videoPoints) {
    val v = ux.video ?: return@UxCard
    for (k8 in listOf(false, true)) {
        Row(Modifier.fillMaxWidth()) {
            for (c in v.codecs.filter { it.clip.k8 == k8 }) {
                CodecMetric(if (c.fps > 0) "%.0f".format(c.fps) else "—", "${c.clip.res} ${c.codec.short}",
                    if (c.fps > 0) (if (c.hardware) "HW" else "SW") else "N/A", c.fps > 0, Modifier.weight(1f))
            }
            if (k8) Spacer(Modifier.weight(2f))                  // 8K: two clips under the four 4K ones
        }
        Spacer(Modifier.height(6.dp))
    }
    VideoGridTable(VideoCodec.entries.map { it.short to VideoGrid.playback(v, it) }, uxColor(UxTest.VIDEO))
    Spacer(Modifier.height(6.dp))
    Text("Frames per second decoding each clip flat out (an unsupported one 0); 4K counts three quarters, 8K one. " +
        "The grid: what plays in real time with 10 % to spare.", style = ThermoType.annotation(8f, Forge.ink2))
}

@Composable
private fun ExportCard(ux: UxResult) = UxCard(UxTest.EXPORT, ux.exportPoints) {
    val e = ux.export ?: return@UxCard
    Row(Modifier.fillMaxWidth()) {
        for (r in e.jobs) {
            val ok = r.fps > 0 && r.psnr >= VideoGrid.MIN_PSNR
            CodecMetric(if (r.fps > 0) "%.0f".format(r.fps) else "—", "${r.job.res} ${r.job.label}",
                if (r.fps <= 0) "N/A" else (if (r.hardware) "HW · " else "SW · ") + (if (ok) "%.1f dB".format(r.psnr) else "LOW %.1f dB".format(r.psnr)),
                ok, Modifier.weight(1f))
        }
    }
    Spacer(Modifier.height(6.dp))
    VideoGridTable(listOf(VideoCodec.AVC, VideoCodec.HEVC, VideoCodec.AV1).map { it.short to VideoGrid.export(e, it) },
        uxColor(UxTest.EXPORT))
    Spacer(Modifier.height(6.dp))
    Text("Frames per second exporting a graded edit; each export is decoded again and compared with what went in — " +
        "below %.0f dB it doesn't count.".format(VideoGrid.MIN_PSNR), style = ThermoType.annotation(8f, Forge.ink2))
}

/** One clip or export: its rate, what it is, and how it ran (HW / SW, quality) — a column of a fixed width. */
@Composable
private fun CodecMetric(value: String, name: String, how: String, ok: Boolean, modifier: Modifier) {
    Column(modifier) {
        Text(value, style = ThermoType.data(12f, if (ok) Forge.ink0 else Ramp.at(0.85f), FontWeight.Bold), maxLines = 1)
        Text(name, style = ThermoType.annotation(7f, Forge.ink2), maxLines = 1)
        Text(how, style = ThermoType.annotation(7f, if (ok) Forge.ink1 else Ramp.at(0.85f)), maxLines = 1)
    }
}

/** Codec rows × 4K30 … 8K240: ✓ real time with 10 % to spare, – too slow, ✗ can't, · not tested. */
@Composable
private fun VideoGridTable(rows: List<Pair<String, List<VideoGrid.Cell>>>, accent: Color) {
    Column(Modifier.fillMaxWidth()) {
        Row {
            Spacer(Modifier.width(40.dp))
            for (t in VideoGrid.TIERS) Text(t.label, style = ThermoType.annotation(7f, Forge.ink2), textAlign = TextAlign.Center,
                modifier = Modifier.weight(1f), maxLines = 1, softWrap = false)
        }
        for ((name, cells) in rows) Row(verticalAlignment = Alignment.CenterVertically) {
            Text(name, style = ThermoType.data(9f, Forge.ink1, FontWeight.Bold), modifier = Modifier.width(40.dp), maxLines = 1)
            for (c in cells) Text(c.symbol, textAlign = TextAlign.Center, modifier = Modifier.weight(1f),
                style = ThermoType.data(11f, when (c) {
                    VideoGrid.Cell.YES -> accent
                    VideoGrid.Cell.NO -> Forge.ink2
                    VideoGrid.Cell.UNSUPPORTED -> Ramp.at(0.85f)
                    VideoGrid.Cell.NOT_TESTED -> Forge.ink2.copy(alpha = 0.4f)
                }, FontWeight.Black))
        }
    }
}

@Composable
private fun QrCard(ux: UxResult) = UxCard(UxTest.QR, ux.qrPoints) {
    val q = ux.qr ?: return@UxCard
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
        Metric("ZXING SCANS/S", "%.1f".format(q.zxingRate), Forge.ink0)
        Metric("MISSED", "${q.zxingMissed}", if (q.zxingMissed > 0) Ramp.at(0.85f) else Forge.ink1)
        Metric("ML KIT SCANS/S", q.mlkitRate?.let { "%.1f".format(it) } ?: "—", Forge.ink1)
    }
    Spacer(Modifier.height(4.dp))
    Text("ML Kit (Google's scanner) is shown for reference and not scored.", style = ThermoType.annotation(8f, Forge.ink2))
}

@Composable
private fun AiSummaryCard(ai: AiResult) {
    val accent = aiColor()
    Column(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(Forge.surface)
            .border(1.dp, accent.copy(alpha = 0.3f), RoundedCornerShape(14.dp)).padding(horizontal = 14.dp, vertical = 12.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text("AI · 6 MODELS · INT8", style = ThermoType.label(9f).copy(color = accent))
                Text(ai.shown.joinToString(" · ") { it.label }, style = ThermoType.data(13f, Forge.ink0, FontWeight.Black))
            }
            Column(horizontalAlignment = Alignment.End) {
                Text("%,d".format(ai.score), style = ThermoType.data(16f, Forge.ink0, FontWeight.Black))
                Text("POINTS", style = ThermoType.annotation(7f, Forge.ink2))
            }
        }
        Spacer(Modifier.height(8.dp))
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            for (a in ai.shown) {
                val pts = ai.accelScore(a)
                Metric("${a.label} POINTS", if (pts > 0) "%,d".format(pts) else "—", if (pts > 0) Forge.ink0 else Ramp.at(0.85f))
            }
        }
        Spacer(Modifier.height(4.dp))
        Text("The CPU and the GPU count half each." + if (AiAccel.NPU in ai.shown)
            " NPU: ${ai.npuRuntime ?: ai.npuProblem ?: "not available"} — report only, not scored." else "",
            style = ThermoType.annotation(8f, Forge.ink2))
    }
}

@Composable
private fun AiCard(test: AiTest, ai: AiResult) {
    val accent = aiColor()
    Column(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(Forge.surface)
            .border(1.dp, accent.copy(alpha = 0.3f), RoundedCornerShape(14.dp)).padding(horizontal = 14.dp, vertical = 12.dp)
    ) {
        Text("AI TEST ${test.number}", style = ThermoType.label(9f).copy(color = accent))
        Text(test.title, style = ThermoType.data(13f, Forge.ink0, FontWeight.Black))
        Text(test.model, style = ThermoType.annotation(8f, Forge.ink2))
        Spacer(Modifier.height(8.dp))
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            for (a in ai.shown) {
                val ips = ai.ips(test, a)
                Metric("${a.label} INF/S", if (ips > 0) (if (ips < 100) "%.1f" else "%,.0f").format(ips) else "—",
                    if (ips > 0) Forge.ink0 else Ramp.at(0.85f))
            }
        }
        // why an accelerator has no number here. A phone without an NPU says so once, on the summary card above, and
        // not on every model; any other reason — a wrong answer, a failure, a crash last time — belongs to its model
        ai.runs.filter { it.test == test && it.error != null && !(it.accel == AiAccel.NPU && it.error == ai.npuProblem) }.forEach {
            Text("${it.accel.label}: ${it.error}", style = ThermoType.annotation(8f, Ramp.at(0.85f)))
        }
    }
}


@Composable
private fun Metric(label: String, value: String, color: Color) {
    Column {
        Text(value, style = ThermoType.data(12f, color, FontWeight.Bold))
        Text(label, style = ThermoType.annotation(7f, Forge.ink2))
    }
}

private fun tempSpan(a: Float?, b: Float?): String =
    if (a == null || b == null) "--" else "%.0f→%.0f°".format(a, b)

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
