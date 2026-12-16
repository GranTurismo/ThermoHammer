package com.example.thermohammer.data

import kotlin.math.ceil

/**
 * The RAM a phone was sold with ("12 GB"), from the kernel's total. Pure: no Android.
 *
 * Android's total leaves out memory the kernel never sees (set aside for the modem, GPU, camera, NPU and security):
 * over 1 GB on some phones, so a 12 GB HONOR 600 Pro reports about 10.9 GB and plain rounding up showed "11 GB". The reported
 * size therefore goes up to the next size phones are sold with.
 *
 * Android 14's MemoryInfo.advertisedMem is NOT used. Phones fill it in with the memory their software adds from storage
 * ("RAM Plus", "memory extension", "RAM Turbo"): the live board has a Galaxy S25 (12 GB) at 16, a Xiaomi 12 Pro (12 GB at most) at
 * 16, a Xiaomi 13T Pro (16 GB at most) at 32 and the HONOR 600 Pro at 16. That memory isn't RAM, and no ratio tells a few GB of it
 * from a phone that really has more.
 */
object RamSize {
    /** Sizes phones, tablets and PCs are sold with, in GB. */
    private val SOLD = intArrayOf(1, 2, 3, 4, 6, 8, 10, 12, 16, 18, 20, 24, 32, 36, 48, 64, 96, 128, 192, 256)
    private const val GIB = 1073741824.0

    /** [totalBytes]: what the system reports (MemoryInfo.totalMem). Null when nothing is known. */
    fun soldGb(totalBytes: Long): Int? {
        if (totalBytes <= 0) return null
        val gb = totalBytes / GIB
        return SOLD.firstOrNull { it >= gb - 0.01 } ?: ceil(gb).toInt()
    }
}
