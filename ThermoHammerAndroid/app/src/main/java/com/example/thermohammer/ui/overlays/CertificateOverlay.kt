package com.example.thermohammer.ui.overlays

import android.graphics.Bitmap
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.example.thermohammer.data.ShareLinks
import com.example.thermohammer.engine.ux.QrModules
import com.example.thermohammer.engine.ux.QrNative
import com.example.thermohammer.ui.theme.*
import kotlin.math.floor

// ─────────────────────────────────────────────────────────────────────────────
// VERIFIED HEALTH CERTIFICATE — for selling a used phone
//
//   The certificate is a page on the website (SITE/cert/{id}/), built from the
//   run as the server verified it. The phone being sold shows it as a QR code,
//   so the buyer scans it from the device itself. A run that isn't on the
//   leaderboard yet gets the submit button first.
// ─────────────────────────────────────────────────────────────────────────────

/**
 * The phone check with what the caller has at hand: [healthLine] the Phone Health sentence ("98% of the median HONOR
 * 600 Pro (14 runs)") stands in for the verdict when no model statistics are passed. [serverId]: null until submitted.
 */
@Composable
fun HealthCertificateOverlay(
    device: String,
    osVersion: String,
    date: String,
    total: Int,
    healthLine: String?,
    serverId: Int?,
    isNetworkConnected: Boolean,
    isSubmitting: Boolean,
    submitError: String?,
    onSubmit: () -> Unit,
    onShareLink: (String) -> Unit,
    onDismiss: () -> Unit,
    facts: PhoneCheckFacts? = null,
    stats: com.example.thermohammer.network.ModelStatsDto? = null,
    statsLoading: Boolean = false
) = PhoneCheckScreen(device, osVersion, date, total, serverId, facts, stats, statsLoading, healthLine, isNetworkConnected,
    isSubmitting, submitError, onSubmit, onShareLink, onDismiss)

/**
 * [text] as a QR code: dark modules on white with the 4-module quiet zone, each module a whole number of pixels so the
 * code stays crisp at any size.
 */
@Composable
fun QrCode(text: String, modifier: Modifier = Modifier) {
    val qr = remember(text) { runCatching { QrNative.qr(text) }.getOrNull() }
    if (qr == null) {
        Box(modifier.clip(RoundedCornerShape(8.dp)).background(Forge.surface), contentAlignment = Alignment.Center) {
            Text("QR code unavailable", style = ThermoType.annotation(9f, Ramp.at(0.85f)))
        }
        return
    }
    val image = remember(qr) { qrBitmap(qr).asImageBitmap() }
    Canvas(modifier.clip(RoundedCornerShape(6.dp)).background(androidx.compose.ui.graphics.Color.White)
        .border(1.dp, Forge.hairline, RoundedCornerShape(6.dp))) {
        val n = image.width
        val cell = floor(size.minDimension / n).coerceAtLeast(1f).toInt()
        val dim = cell * n
        drawImage(image, srcOffset = IntOffset.Zero, srcSize = IntSize(n, n),
            dstOffset = IntOffset(((size.width - dim) / 2).toInt(), ((size.height - dim) / 2).toInt()), dstSize = IntSize(dim, dim),
            filterQuality = FilterQuality.None)
    }
}

/** One pixel per module, the quiet zone included. */
fun qrBitmap(qr: QrModules, quiet: Int = 4): Bitmap {
    val n = qr.side + 2 * quiet
    val px = IntArray(n * n) { android.graphics.Color.WHITE }
    for (y in 0 until qr.side) for (x in 0 until qr.side)
        if (qr.dark(x, y)) px[(y + quiet) * n + x + quiet] = android.graphics.Color.BLACK
    return Bitmap.createBitmap(px, n, n, Bitmap.Config.ARGB_8888)
}
