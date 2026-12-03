package com.example.thermohammer.ui.screens

import androidx.compose.foundation.layout.*
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.example.thermohammer.engine.AiTest
import com.example.thermohammer.engine.BenchmarkTest
import com.example.thermohammer.engine.MemTest
import com.example.thermohammer.engine.UxTest
import com.example.thermohammer.engine.cpu.CpuTest
import com.example.thermohammer.ui.kit.*
import com.example.thermohammer.ui.share.sectionColor
import com.example.thermohammer.ui.theme.Forge

// ─────────────────────────────────────────────────────────────────────────────
// WHAT THE BENCHMARK RUNS — every test, section by section, with what it does
// and how long it measures (Home › More › What the benchmark runs).
// ─────────────────────────────────────────────────────────────────────────────

private fun cpuWhat(t: CpuTest) = when (t) {
    CpuTest.MATH -> "Matrix multiply · FFT · Mandelbrot · prime sieve · RSA-1024 · n-body"
    CpuTest.DATA -> "Reading and writing JSON and XML"
    CpuTest.CRYPTO -> "zlib · AES-256-GCM · SHA-256"
    CpuTest.MULTI -> "Matrix multiply · FFT · Mandelbrot · JSON · zlib · SHA-256, on every core"
}

@Composable
private fun SectionHead(key: String, name: String, count: Int) {
    Row(Modifier.fillMaxWidth().padding(top = 4.dp), verticalAlignment = Alignment.CenterVertically) {
        SectionDot(sectionColor(key))
        Spacer(Modifier.width(8.dp))
        Text("$key · $name", style = Kit.title(15f), modifier = Modifier.weight(1f))
        Text(if (count == 1) "1 test" else "$count tests", style = Kit.mono(11f, Forge.ink2))
    }
}

@Composable
private fun TestRow(title: String, what: String, seconds: String, muted: Boolean = false, attention: Boolean = false) {
    Row(Modifier.fillMaxWidth().padding(start = 16.dp), verticalAlignment = Alignment.Top) {
        Column(Modifier.weight(1f)) {
            Text(title, style = Kit.title(14f, if (muted) Forge.ink2 else Forge.ink0))
            Text(what, style = Kit.body(13f, if (attention) Forge.amber else Forge.ink1))
        }
        Spacer(Modifier.width(10.dp))
        Text(seconds, style = Kit.mono(12f, Forge.ink1))
    }
}

/** Every test of the benchmark with what it does and how long it measures. */
@Composable
internal fun BenchmarkTestRows(rayTracingProblem: String?, rayTracingChecked: Boolean) {
    SectionHead("CPU", "Processor", CpuTest.entries.size)
    for (t in CpuTest.entries) TestRow(testName(t), cpuWhat(t), "${t.seconds} s")
    RowDivider()
    SectionHead("MEM", "Memory and storage", MemTest.entries.size)
    for (t in MemTest.entries) TestRow(testName(t), when (t) {
        MemTest.RAM -> "Read, write and copy on every core · random-access latency"
        MemTest.STORAGE -> "Sequential and random 4 KB reads and writes · a temporary file, deleted after"
        MemTest.DATABASE -> "SQLite like a messaging app · save, mark read, open chats"
    }, "${t.seconds} s")
    RowDivider()
    SectionHead("GPU", "Graphics", BenchmarkTest.entries.size)
    for (t in BenchmarkTest.entries) {
        val skipped = t.rayTracing && rayTracingChecked && rayTracingProblem != null
        TestRow(testName(t), when (t) {
            BenchmarkTest.LAKE_VALLEY -> "Forest lake in daylight · sun shadows, water reflections"
            BenchmarkTest.NEON_CITY -> "Rainy neon city at night · 800+ lights, fog, wet streets"
            BenchmarkTest.NEON_CITY_RT -> if (skipped) (if (rayTracingProblem?.startsWith("Skipped") == true)
                    "It crashed here last time, so it's skipped (0 points) until the app updates"
                else "Needs Vulkan ray tracing, which this phone doesn't have (0 points)")
                else "Neon City with ray-traced reflections and shadows · Vulkan"
        }, if (skipped) "—" else "${t.seconds} s", muted = skipped, attention = skipped)
    }
    RowDivider()
    SectionHead("UX", "Everyday apps", UxTest.entries.size)
    for (t in UxTest.entries) TestRow(testName(t), when (t) {
        UxTest.WEB -> "WebView · page layout, Canvas, CSS and SVG animation, JavaScript"
        UxTest.SCROLL -> "An endless social feed built as it scrolls ever faster · no dropped frames"
        UxTest.GALLERY -> "12 MP JPEG, WebP and AVIF photos decoded and shown in a web page"
        UxTest.PHOTO -> "GPU edits of a 12 MP photo · fisheye, blur, bokeh, sharpen, colour grade"
        UxTest.VIDEO -> "4K60 H.264, HEVC 10-bit, VP9, AV1 and 8K30 HEVC, AV1 · decoded flat out"
        UxTest.EXPORT -> "A 4K edit exported to H.264, HEVC, AV1 (+ 8K HEVC) · quality checked"
        UxTest.QR -> "32 camera frames · ZXing scored, Google ML Kit reported"
    }, "${t.seconds} s")
    RowDivider()
    SectionHead("AI", "AI", AiTest.entries.size)
    for (t in AiTest.entries) TestRow(testName(t), "${t.model} · CPU and GPU", "${t.seconds} s")
    Text("AI runs open 8-bit models through LiteRT on the CPU and the GPU, half each. The NPU isn't scored: no NPU " +
        "runtime reaches every phone.", style = Kit.body(12f, Forge.ink2))
}
