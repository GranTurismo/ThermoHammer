package com.example.thermohammer

/** The Play build: no report-only probes, the benchmark runs exactly its scored tests. */
object TestBuild {
    const val PROBES = false

    /** Only this build sends a finished run to the rankings by itself (AutoSend), unless My phone's switch is off. */
    const val AUTO_SEND = true
}
