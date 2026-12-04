package com.example.thermohammer.data

import kotlin.math.ceil

/**
 * The RAM a phone was sold with ("12 GB"), from what Android reports. Pure: no Android.
 *
 * Android's total leaves out memory the kernel never sees (set aside for the modem, GPU, camera, NPU and security):
 * over 1 GB on some phones, so a 12 GB HONOR 600 Pro reports about 10.9 GB and plain rounding up showed "11 GB".
 * Android 14's advertised size is used when the phone fills it in; otherwise the reported size goes up to the next
 * size phones are sold with.
 */
object RamSize {
    /** Sizes phones, tablets and PCs are sold with, in GB. */
    private val SOLD = intArrayOf(1, 2, 3, 4, 6, 8, 10, 12, 16, 18, 20, 24, 32, 36, 48, 64, 96, 128, 192, 256)
    private const val GIB = 1073741824.0

    /**
     * [totalBytes]: what the system reports (MemoryInfo.totalMem). [advertisedBytes]: Android 14's MemoryInfo.advertisedMem,
     * 0 or less when unknown; ignored unless it is at least the total and at most twice it. Null when nothing is known.
     */
    fun soldGb(totalBytes: Long, advertisedBytes: Long = 0): Int? {
        if (totalBytes <= 0) return null
        val bytes = if (advertisedBytes >= totalBytes && advertisedBytes <= totalBytes * 2) advertisedBytes else totalBytes
        val gb = bytes / GIB
        return SOLD.firstOrNull { it >= gb - 0.01 } ?: ceil(gb).toInt()
    }
}
