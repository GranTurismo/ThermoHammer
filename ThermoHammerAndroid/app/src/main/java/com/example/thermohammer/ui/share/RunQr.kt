package com.example.thermohammer.ui.share

import android.graphics.Bitmap
import com.example.thermohammer.engine.ux.QrNative

/** A run's link as a QR code — the certificate's generator (zxing-cpp in libbenchcore), for Present. */
object RunQr {
    /**
     * [text] as a bitmap of one pixel per module: dark on white with a [quiet]-module quiet zone. Draw it scaled with
     * nearest-neighbour filtering. Null when it can't be made (the native library missing, the text too long).
     */
    fun bitmap(text: String, quiet: Int = 4): Bitmap? {
        val qr = runCatching { QrNative.qr(text) }.getOrNull() ?: return null
        val n = qr.side + 2 * quiet
        val px = IntArray(n * n) { android.graphics.Color.WHITE }
        for (y in 0 until qr.side) for (x in 0 until qr.side)
            if (qr.dark(x, y)) px[(y + quiet) * n + x + quiet] = android.graphics.Color.BLACK
        return Bitmap.createBitmap(px, n, n, Bitmap.Config.ARGB_8888)
    }
}
