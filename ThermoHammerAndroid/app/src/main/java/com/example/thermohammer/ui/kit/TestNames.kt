package com.example.thermohammer.ui.kit

import com.example.thermohammer.engine.AiTest
import com.example.thermohammer.engine.BenchmarkTest
import com.example.thermohammer.engine.MemTest
import com.example.thermohammer.engine.UxTest
import com.example.thermohammer.engine.cpu.CpuTest

// ─────────────────────────────────────────────────────────────────────────────
// The benchmark's tests and sections in sentence case, with acronyms and scene names kept (the engine's titles are
// upper-case constants). The same words as the server's run page groups ("JSON & XML", "Lake Valley", "Web browsing").
// ─────────────────────────────────────────────────────────────────────────────

internal fun testName(t: CpuTest): String = when (t) {
    CpuTest.MATH -> "Math"
    CpuTest.DATA -> "JSON & XML"
    CpuTest.CRYPTO -> "Compression & crypto"
    CpuTest.MULTI -> "Multi-core"
}

internal fun testName(t: MemTest): String = when (t) {
    MemTest.RAM -> "RAM"
    MemTest.STORAGE -> "Storage"
    MemTest.DATABASE -> "Database"
}

internal fun testName(t: BenchmarkTest): String = when (t) {
    BenchmarkTest.LAKE_VALLEY -> "Lake Valley"
    BenchmarkTest.NEON_CITY -> "Neon City"
    BenchmarkTest.NEON_CITY_RT -> "Neon City RT"
}

/** "WEB BROWSING" → "Web browsing", "QR SCANNING" → "QR scanning". */
internal fun testName(t: UxTest): String = sentenceCase(t.title).replace("Qr ", "QR ")

/** "IMAGE CLASSIFICATION" → "Image classification". */
internal fun testName(t: AiTest): String = sentenceCase(t.title)

/** A section by its key (cpu, mem, gpu, ux, ai), as the What-the-benchmark-runs list names it; null for an unknown key. */
internal fun sectionName(key: String): String? = when (key.lowercase()) {
    "cpu" -> "CPU · Processor"
    "mem" -> "MEM · Memory and storage"
    "gpu" -> "GPU · Graphics"
    "ux" -> "UX · Everyday apps"
    "ai" -> "AI"
    else -> null
}

private fun sentenceCase(s: String) = s.lowercase().replaceFirstChar { it.uppercase() }
