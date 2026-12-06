package com.example.thermohammer

/** Debug and bench builds (adb-installed test copies, never on the board): the report-only probes run. */
object TestBuild {
    const val PROBES = true

    /** Test copies never send a run by themselves: nothing they do may reach the real rankings without a tap. */
    const val AUTO_SEND = false
}
