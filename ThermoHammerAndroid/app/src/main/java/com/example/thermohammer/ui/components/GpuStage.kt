package com.example.thermohammer.ui.components

import android.text.format.DateFormat
import android.view.Surface
import android.view.SurfaceHolder
import android.view.SurfaceView
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import com.example.thermohammer.engine.AiTest
import com.example.thermohammer.engine.BenchmarkTest
import com.example.thermohammer.engine.GpuBench
import com.example.thermohammer.engine.MemTest
import com.example.thermohammer.engine.RunKind
import com.example.thermohammer.engine.RunPhase
import com.example.thermohammer.engine.StressEngine
import com.example.thermohammer.engine.StressState
import com.example.thermohammer.engine.UxTest
import com.example.thermohammer.ui.theme.*
import com.example.thermohammer.ui.theme.ForgeStage as Forge
import com.example.thermohammer.ui.theme.RampStage as Ramp
import java.util.Date
import kotlin.math.ceil

// ─────────────────────────────────────────────────────────────────────────────
// GPU STAGE — full-screen live render while the 3D benchmark runs.
//
//   The SurfaceView attaches directly to GpuBench's GL thread: the scene is
//   always rendered into the fixed 1920×1080 FBO (measurement stays uncapped
//   and resolution-independent) and blitted here at an adaptive stride. The
//   stage turns the phone to landscape and hides the system bars so the frame
//   fills the screen; both are restored when the run ends.
// ─────────────────────────────────────────────────────────────────────────────

@Composable
fun GpuStage(
    state: StressState,
    onSurfaceReady: (Surface) -> Unit,
    onSurfaceGone: () -> Unit,
    onStop: () -> Unit,
    onWebProgress: (String, Double, Int, Double, Int) -> Unit = { _, _, _, _, _ -> },
    onWebDone: (String) -> Unit = {},
    onWebFailed: (String) -> Unit = {}
) {
    val bench = state.runKind == RunKind.BENCHMARK
    val test = state.benchTest
    val ux = if (bench) state.uxTest else null
    val cpu = if (bench) state.cpuTest else null
    val ai = if (bench) state.aiTest else null
    val mem = if (bench) state.memTest else null
    val accent = if (ai != null) aiColor() else if (cpu != null) cpuColor() else if (mem != null) memColor() else if (ux != null) uxColor(ux)
        else if (bench) benchmarkColor(test) else Forge.phaseCalibration

    val activity = LocalContext.current as? android.app.Activity
    DisposableEffect(activity) {
        val window = activity?.window
        val previous = activity?.requestedOrientation
        activity?.requestedOrientation = android.content.pm.ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
        val bars = window?.let { androidx.core.view.WindowCompat.getInsetsController(it, it.decorView) }
        bars?.systemBarsBehavior = androidx.core.view.WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
        bars?.hide(androidx.core.view.WindowInsetsCompat.Type.systemBars())
        onDispose {
            bars?.show(androidx.core.view.WindowInsetsCompat.Type.systemBars())
            if (previous != null) activity.requestedOrientation = previous
        }
    }

    Box(Modifier.fillMaxSize().background(Color.Black)) {

        // ── live scene: GPU render, the web page, or the QR frame under the scanner ──
        when {
            ai != null -> AiBenchView(state.aiVisual, accent)
            cpu != null -> CpuBenchView(state)
            mem != null -> MemBenchView(state)
            ux?.page != null -> key(ux) { WebBenchView(ux.page, onWebProgress, onWebDone, onWebFailed) }
            ux == UxTest.QR -> QrBenchView(state.qrFrames, state.qrFrameIndex, state.qrFound, accent)
            ux == UxTest.PHOTO -> GpuSurface(onSurfaceReady, onSurfaceGone) { PhotoPanelLabels(accent) }
            else -> GpuSurface(onSurfaceReady, onSurfaceGone)
        }

        // ── vignette — thin readability bands top and bottom, the scene stays clear ──
        Box(Modifier.fillMaxSize().background(
            Brush.verticalGradient(
                0f to Forge.bg.copy(alpha = 0.5f), 0.2f to Color.Transparent,
                0.85f to Color.Transparent, 1f to Forge.bg.copy(alpha = 0.4f)
            )
        ))

        // ── UX 5: the player's bar, above the run progress · UX 6: the export dialog over the dimmed render ──
        if (ux == UxTest.VIDEO) state.videoOsd?.let { osd ->
            VideoOsdBar(osd, accent, Modifier.align(Alignment.BottomCenter).navigationBarsPadding().displayCutoutPadding()
                .padding(start = 20.dp, end = 20.dp, bottom = 24.dp))
        }
        if (ux == UxTest.EXPORT) state.exportStage?.let { st ->
            Box(Modifier.fillMaxSize().background(Forge.bg.copy(alpha = 0.55f)))
            ExportDialog(st, accent, Modifier.align(Alignment.Center).statusBarsPadding().navigationBarsPadding()
                .displayCutoutPadding().padding(horizontal = 24.dp, vertical = 64.dp))
        }

        // ── the testing strip: section, "{i} of 5", the five-segment bar, temperature and Stop (redesign) ──
        TestingStrip(state, onStop, Modifier.align(Alignment.TopCenter))
    }
}

/**
 * The GPU tests' display. The surface buffer is exactly the render size, so presenting is a 1:1 copy
 * that costs the same on every phone; the compositor scales it. The view is 16:9 — it covers a
 * landscape screen (cropping a little top and bottom) and fits a portrait one.
 */
@Composable
private fun GpuSurface(onSurfaceReady: (Surface) -> Unit, onSurfaceGone: () -> Unit,
                       overlay: @Composable BoxScope.() -> Unit = {}) {
    BoxWithConstraints(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        val aspect = GpuBench.RENDER_W.toFloat() / GpuBench.RENDER_H
        val cover = maxWidth > maxHeight
        val wide = maxWidth / maxHeight > aspect
        val w = if (wide == cover) maxWidth else maxHeight * aspect
        val h = if (wide == cover) maxWidth / aspect else maxHeight
        Box(Modifier.requiredSize(w, h)) {
        AndroidView(
            modifier = Modifier.fillMaxSize(),
            factory = { ctx ->
                SurfaceView(ctx).apply {
                    holder.setFormat(android.graphics.PixelFormat.RGBA_8888)
                    holder.setFixedSize(GpuBench.RENDER_W, GpuBench.RENDER_H)
                    holder.addCallback(object : SurfaceHolder.Callback {
                        override fun surfaceCreated(h: SurfaceHolder) = onSurfaceReady(h.surface)
                        override fun surfaceChanged(h: SurfaceHolder, f: Int, w: Int, ht: Int) {}
                        override fun surfaceDestroyed(h: SurfaceHolder) = onSurfaceGone()
                    })
                }
            }
        )
        overlay()
        }
    }
}

/**
 * Names the four panels PhotoEditScene draws: each 4:3 photo sits in a quadrant of the 16:9 frame.
 * The labels hug the middle line, clear of the HUD bars at the top and bottom.
 */
@Composable
private fun BoxScope.PhotoPanelLabels(accent: Color) {
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val inset = maxWidth * ((960f - com.example.thermohammer.engine.gpu.PhotoEditScene.PANEL_W) / 2f / 1920f)
        val photoH = maxHeight * (com.example.thermohammer.engine.gpu.PhotoEditScene.PANEL_H / 1080f)
        val gap = (maxHeight / 2 - photoH) / 2
        com.example.thermohammer.engine.gpu.PhotoEditScene.PANELS.forEachIndexed { i, label ->
            val col = i % 2; val top = i < 2
            Box(
                Modifier
                    .offset(x = maxWidth / 2 * col + inset + 8.dp,
                        y = if (top) maxHeight / 2 - gap - 30.dp else maxHeight / 2 + gap + 8.dp)
                    .clip(RoundedCornerShape(6.dp))
                    .background(Forge.bg.copy(alpha = 0.72f))
                    .padding(horizontal = 8.dp, vertical = 4.dp)
            ) {
                Text("${i + 1} · $label", style = TextStyle(color = accent, fontSize = 10.sp, fontFamily = InstrumentMono,
                    fontWeight = FontWeight.Black, letterSpacing = 1.sp))
            }
        }
    }
}

/** A player's chrome over the decoded clip — timecode, scrub bar, format, bitrate and how far past real time it runs. */
@Composable
private fun VideoOsdBar(osd: com.example.thermohammer.engine.VideoOsd, accent: Color, modifier: Modifier = Modifier) {
    fun tc(s: Double) = "%02d:%05.2f".format((s / 60).toInt(), s % 60)
    val chip = TextStyle(color = Forge.ink0, fontSize = 9.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Bold, letterSpacing = 1.sp)
    Column(modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(Forge.bg.copy(alpha = 0.62f))
        .padding(horizontal = 14.dp, vertical = 10.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("▶", style = chip.copy(color = accent))
            Spacer(Modifier.width(8.dp))
            Text("${tc(osd.positionS)} / ${tc(osd.durationS)}", style = chip)
            Spacer(Modifier.weight(1f))
            Text(osd.format, style = chip.copy(color = Forge.ink1), modifier = Modifier.padding(end = 10.dp))
            Text("${osd.mbps} MBPS", style = chip.copy(color = Forge.ink1), modifier = Modifier.padding(end = 10.dp))
            Text(if (osd.speed > 0) "×%.1f REAL TIME".format(osd.speed) else "×— REAL TIME",
                style = chip.copy(color = Forge.bg),
                modifier = Modifier.clip(RoundedCornerShape(6.dp)).background(accent).padding(horizontal = 7.dp, vertical = 3.dp))
        }
        Spacer(Modifier.height(8.dp))
        Canvas(Modifier.fillMaxWidth().height(10.dp)) {
            val y = size.height / 2
            val track = 3.dp.toPx()
            drawRoundRect(Forge.ink2.copy(alpha = 0.35f), Offset(0f, y - track / 2), Size(size.width, track), CornerRadius(track / 2))
            val f = if (osd.durationS > 0) (osd.positionS / osd.durationS).coerceIn(0.0, 1.0).toFloat() else 0f
            drawRoundRect(accent, Offset(0f, y - track / 2), Size(size.width * f, track), CornerRadius(track / 2))
            drawCircle(Forge.ink0, 5.dp.toPx(), Offset(size.width * f, y))
        }
    }
}

/**
 * An editor's export dialog: the file, its format and encoder, a progress bar of the frames written (the job is a
 * fixed timeline, so this is the export's real progress), time spent and left, the step, and the render queue.
 */
@Composable
internal fun ExportDialog(st: com.example.thermohammer.engine.ExportStage, accent: Color, modifier: Modifier = Modifier) {
    val j = st.job
    val label = TextStyle(color = Forge.ink2, fontSize = 8.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Bold, letterSpacing = 1.sp)
    val body = TextStyle(color = Forge.ink1, fontSize = 9.sp, fontFamily = InstrumentMono)
    val shown by animateFloatAsState(st.progress, tween(220), label = "export")
    val active = st.queue.indexOfFirst { it.job == j }
    Column(modifier.widthIn(max = 600.dp).fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(Forge.surface.copy(alpha = 0.94f))
        .border(1.dp, accent.copy(alpha = 0.35f), RoundedCornerShape(16.dp)).padding(horizontal = 18.dp, vertical = 14.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("⤓ EXPORTING  ${active + 1} OF ${st.queue.size}", style = label.copy(color = accent))
            Spacer(Modifier.weight(1f))
            Text(st.speedText,
                style = label.copy(color = Forge.bg),
                modifier = Modifier.clip(RoundedCornerShape(6.dp)).background(accent).padding(horizontal = 7.dp, vertical = 3.dp))
        }
        Spacer(Modifier.height(8.dp))
        Text(j.fileName, style = TextStyle(color = Forge.ink0, fontSize = 13.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Black),
            maxLines = 1)
        Text("${j.label} · ${j.width}×${j.height} · ${j.fps} FPS · ${j.mbps} MBPS · ${if (st.hardware) "HARDWARE" else "SOFTWARE"} ${st.encoder ?: ""}",
            style = body, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
        Spacer(Modifier.height(10.dp))
        Row(verticalAlignment = Alignment.CenterVertically) {
            Canvas(Modifier.weight(1f).height(12.dp)) {
                val r = CornerRadius(size.height / 2)
                drawRoundRect(Forge.ink2.copy(alpha = 0.3f), cornerRadius = r)
                drawRoundRect(Brush.horizontalGradient(listOf(accent.copy(alpha = 0.7f), accent)), size = Size(size.width * shown, size.height), cornerRadius = r)
            }
            Spacer(Modifier.width(10.dp))
            Text("%d%%".format((st.progress * 100).toInt()), style = TextStyle(color = Forge.ink0, fontSize = 16.sp,
                fontFamily = InstrumentMono, fontWeight = FontWeight.Black), modifier = Modifier.widthIn(min = 48.dp))
        }
        Spacer(Modifier.height(6.dp))
        Text("${st.framesDone} / ${j.frames} FRAMES · %.1f S · ".format(st.elapsedS) + st.timeLeftText + st.step,
            style = body.copy(color = if (st.step == "ENCODING" || st.step.startsWith("FINISHING") || st.step.startsWith("CHECKING")) Forge.ink1 else Ramp.at(0.85f)),
            maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
        Spacer(Modifier.height(10.dp))
        Box(Modifier.fillMaxWidth().height(1.dp).background(Forge.hairline))
        Spacer(Modifier.height(8.dp))
        Row(Modifier.fillMaxWidth()) {
            for (item in st.queue) {
                val (mark, color) = when (item.state) {
                    com.example.thermohammer.engine.ExportStage.State.DONE -> "✓" to accent
                    com.example.thermohammer.engine.ExportStage.State.ACTIVE -> "●" to Forge.ink0
                    com.example.thermohammer.engine.ExportStage.State.SKIPPED -> "✗" to Ramp.at(0.85f)
                    com.example.thermohammer.engine.ExportStage.State.PENDING -> "○" to Forge.ink2
                }
                Column(Modifier.weight(1f)) {
                    Text("$mark ${item.job.res} ${item.job.label}", style = label.copy(color = color), maxLines = 1)
                    Text(when (item.state) {
                        com.example.thermohammer.engine.ExportStage.State.DONE -> "%.0f FPS · %.1f dB".format(item.fps, item.psnr)
                        com.example.thermohammer.engine.ExportStage.State.ACTIVE -> if (st.fps > 0) "%.0f FPS".format(st.fps) else "…"
                        com.example.thermohammer.engine.ExportStage.State.SKIPPED -> "0 POINTS"
                        com.example.thermohammer.engine.ExportStage.State.PENDING -> "QUEUED"
                    }, style = body.copy(fontSize = 8.sp, color = Forge.ink2), maxLines = 1)
                }
            }
        }
    }
}
