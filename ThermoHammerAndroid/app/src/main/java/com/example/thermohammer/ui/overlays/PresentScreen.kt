package com.example.thermohammer.ui.overlays

import android.graphics.RectF
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.window.DialogWindowProvider
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import com.example.thermohammer.R
import com.example.thermohammer.data.Fmt
import com.example.thermohammer.data.ShareLinks
import com.example.thermohammer.data.Verdict
import com.example.thermohammer.ui.kit.Eyebrow
import com.example.thermohammer.ui.kit.FittedH1
import com.example.thermohammer.ui.kit.IconAction
import com.example.thermohammer.ui.kit.Kit
import com.example.thermohammer.ui.kit.KitIcons
import com.example.thermohammer.ui.kit.SectionDot
import com.example.thermohammer.ui.share.CardFonts
import com.example.thermohammer.ui.share.RunCard
import com.example.thermohammer.ui.share.RunCardArt
import com.example.thermohammer.ui.share.RunQr
import com.example.thermohammer.ui.share.stageSectionColor
import com.example.thermohammer.ui.theme.DisplayFont
import com.example.thermohammer.ui.theme.ForgeStage as Forge   // a stage of its own: dark, for a camera
import kotlinx.coroutines.delay

// ─────────────────────────────────────────────────────────────────────────────
// PRESENT — a run at presentation size, for a camera or a reviewer
//
//   Full screen (its own window above the tab bar, system bars hidden), the
//   screen kept awake, portrait and landscape alike. No chrome but a close
//   button that fades after 3 s and comes back on a tap; Back / Esc close it.
//   Benchmark: the mark, the model, the verdict pill, the score, the five
//   sections, the run's facts and — when the run is on the board — its QR code.
//   Stress: the headline, the curve (the share image's own drawing) and tiles.
// ─────────────────────────────────────────────────────────────────────────────

@Composable
fun PresentDialog(card: RunCard, onClose: () -> Unit) {
    Dialog(
        onDismissRequest = onClose,                       // Back and Esc
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false,
            dismissOnClickOutside = false)
    ) {
        val view = LocalView.current
        DisposableEffect(view) {
            view.keepScreenOn = true
            (view.parent as? DialogWindowProvider)?.window?.let { w ->
                w.setLayout(android.view.ViewGroup.LayoutParams.MATCH_PARENT, android.view.ViewGroup.LayoutParams.MATCH_PARENT)
                WindowCompat.getInsetsController(w, view).apply {
                    systemBarsBehavior = WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
                    hide(WindowInsetsCompat.Type.systemBars())
                }
            }
            onDispose { view.keepScreenOn = false }
        }
        PresentContent(card, onClose)
    }
}

/** The presentation itself — also what the render test draws. */
@Composable
fun PresentContent(card: RunCard, onClose: () -> Unit) {
    var closeShown by remember { mutableStateOf(true) }
    var taps by remember { mutableIntStateOf(0) }
    LaunchedEffect(taps) {
        closeShown = true
        delay(3_000)
        closeShown = false
    }
    Box(
        Modifier.fillMaxSize().background(Forge.bg)
            .pointerInput(Unit) { detectTapGestures { taps++ } }
    ) {
        BoxWithConstraints(
            Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.displayCutout).padding(horizontal = 28.dp, vertical = 24.dp)
        ) {
            val landscape = maxWidth > maxHeight
            when (card) {
                is RunCard.Benchmark -> if (landscape) BenchmarkLandscape(card, maxHeight) else BenchmarkPortrait(card, maxHeight)
                is RunCard.Stress -> if (landscape) StressLandscape(card, maxHeight) else StressPortrait(card, maxHeight)
            }
        }
        AnimatedVisibility(closeShown, Modifier.align(Alignment.TopEnd).windowInsetsPadding(WindowInsets.displayCutout).padding(8.dp),
            enter = fadeIn(tween(200)), exit = fadeOut(tween(600))) {
            IconAction(KitIcons.close, "Close", onClose, Modifier.clip(CircleShape).background(Forge.ink0.copy(alpha = 0.10f)), tint = Forge.ink0)
        }
    }
}

// ── Benchmark ──

@Composable
private fun BenchmarkPortrait(card: RunCard.Benchmark, h: Dp) = Column(Modifier.fillMaxSize()) {
    Brand()
    Spacer(Modifier.height(24.dp))
    FittedH1(card.device, Modifier.semantics { heading() }, size = 44f, minSize = 30f, color = Forge.ink0)
    card.pill?.let { Spacer(Modifier.height(14.dp)); BigPill(it, card.pillTone) }
    Spacer(Modifier.weight(0.6f))
    Score(card.total, (h * 0.15f).coerceAtMost(150.dp))
    Spacer(Modifier.weight(0.6f))
    SectionRows(card, (h * 0.06f).coerceIn(36.dp, 56.dp), 20f)
    Spacer(Modifier.weight(1f))
    Facts(card)
    if (card.onBoard) { Spacer(Modifier.height(14.dp)); QrLink(card.url, (h * 0.10f).coerceIn(56.dp, 96.dp)) }
}

@Composable
private fun BenchmarkLandscape(card: RunCard.Benchmark, h: Dp) = Row(Modifier.fillMaxSize(), horizontalArrangement = Arrangement.spacedBy(32.dp)) {
    Column(Modifier.weight(0.46f).fillMaxHeight()) {
        Brand()
        Spacer(Modifier.height(14.dp))
        FittedH1(card.device, Modifier.semantics { heading() }, size = 34f, minSize = 24f, color = Forge.ink0)
        card.pill?.let { Spacer(Modifier.height(10.dp)); BigPill(it, card.pillTone) }
        Spacer(Modifier.weight(1f))
        Score(card.total, (h * 0.28f).coerceAtMost(130.dp))
        Spacer(Modifier.weight(1f))
        Facts(card)
    }
    val qr = if (card.onBoard) (h * 0.2f).coerceIn(48.dp, 80.dp) else 0.dp
    Column(Modifier.weight(0.54f).fillMaxHeight(), verticalArrangement = Arrangement.Center) {
        val rows = card.sections.size.coerceAtLeast(1)
        SectionRows(card, ((h - qr - 56.dp) / rows).coerceIn(30.dp, 52.dp), 18f)
        if (card.onBoard) { Spacer(Modifier.height(14.dp)); QrLink(card.url, qr) }
    }
}

/** The total, as wide as the column allows and at most [heightCap] tall, then "points". */
@Composable
private fun Score(total: Int, heightCap: Dp) = BoxWithConstraints(Modifier.fillMaxWidth()) {
    val text = Fmt.int(total)
    val measurer = rememberTextMeasurer()
    val density = LocalDensity.current
    val probe = scoreStyle(100f)
    val w100 = remember(text) { measurer.measure(text, probe, maxLines = 1, softWrap = false).size.width.toFloat() }
    // [w100] px wide at 100 sp, so the width allows 100 sp × width ÷ w100; the line (1.02 em) stays under [heightCap]
    val fromWidth = constraints.maxWidth * 0.98f / w100 * 100f
    val fromHeight = with(density) { heightCap.toSp().value } / 1.05f
    val size = minOf(fromWidth, fromHeight)
    Column(Modifier.semantics(mergeDescendants = true) {}) {
        Text(text, style = scoreStyle(size), maxLines = 1, softWrap = false)
        Text("points", style = Kit.title(20f, Forge.ink1))
    }
}

/** Geist 700 with tabular figures: the big scores (the thin group gap comes from [Fmt]). */
private fun scoreStyle(sizeSp: Float) = TextStyle(
    color = Forge.ink0, fontSize = sizeSp.sp,
    lineHeight = 1.02.em, fontFamily = DisplayFont, fontWeight = FontWeight.Bold, letterSpacing = (-0.02).em,
    fontFeatureSettings = "tnum")

/** The five sections: a dot, the plain name, a bar of points ÷ the card's bar length, the points. */
@Composable
private fun SectionRows(card: RunCard.Benchmark, rowH: Dp, textSize: Float) = Column {
    for (s in card.sections) Row(Modifier.fillMaxWidth().height(rowH), verticalAlignment = Alignment.CenterVertically) {
        SectionDot(stageSectionColor(s.name), 10.dp)
        Spacer(Modifier.width(10.dp))
        Text(s.label, style = Kit.title(textSize, Forge.ink0).copy(fontWeight = FontWeight.Medium), maxLines = 1,
            modifier = Modifier.width((textSize * 5.4f).dp))
        val color = stageSectionColor(s.name)
        val frac = (s.points.toFloat() / card.barMax).coerceIn(0.02f, 1f)
        Canvas(Modifier.weight(1f).height(10.dp)) {
            val r = CornerRadius(this.size.height / 2)
            drawRoundRect(Color.White.copy(alpha = 0.08f), Offset.Zero, Size(this.size.width, this.size.height), r)
            drawRoundRect(color, Offset.Zero, Size(this.size.width * frac, this.size.height), r)
        }
        Text(Fmt.int(s.points), style = Kit.mono(textSize, Forge.ink0, FontWeight.Bold), textAlign = TextAlign.End, maxLines = 1,
            modifier = Modifier.widthIn(min = (textSize * 4.4f).dp))
    }
}

// ── Stress ──

@Composable
private fun StressPortrait(card: RunCard.Stress, h: Dp) = Column(Modifier.fillMaxSize()) {
    Brand()
    Spacer(Modifier.height(24.dp))
    FittedH1(card.device, Modifier.semantics { heading() }, size = 30f, minSize = 24f, color = Forge.ink1)
    Spacer(Modifier.height(8.dp))
    Text(card.headline, style = Kit.h1(if (h < 640.dp) 34f else 42f, Forge.ink0))
    Spacer(Modifier.height(20.dp))
    Curve(card, Modifier.fillMaxWidth().weight(1f))
    Spacer(Modifier.height(8.dp))
    Legend(card)
    Spacer(Modifier.height(18.dp))
    Tiles(card, if (h < 640.dp) 20f else 24f)
    Spacer(Modifier.height(16.dp))
    Facts(card)
    if (card.onBoard) { Spacer(Modifier.height(12.dp)); QrLink(card.url, (h * 0.08f).coerceIn(52.dp, 80.dp)) }
}

@Composable
private fun StressLandscape(card: RunCard.Stress, h: Dp) = Row(Modifier.fillMaxSize(), horizontalArrangement = Arrangement.spacedBy(32.dp)) {
    Column(Modifier.weight(0.44f).fillMaxHeight()) {
        Brand()
        Spacer(Modifier.height(12.dp))
        FittedH1(card.device, Modifier.semantics { heading() }, size = 24f, minSize = 20f, color = Forge.ink1)
        Spacer(Modifier.height(6.dp))
        Text(card.headline, style = Kit.h1(if (h < 360.dp) 26f else 32f, Forge.ink0))
        Spacer(Modifier.weight(1f))
        Tiles(card, 20f, compact = true)
        Spacer(Modifier.height(12.dp))
        Facts(card)
    }
    Column(Modifier.weight(0.56f).fillMaxHeight()) {
        Spacer(Modifier.height(44.dp))                     // clear of the close button
        Curve(card, Modifier.fillMaxWidth().weight(1f))
        Spacer(Modifier.height(8.dp))
        Legend(card)                                       // its own line: beside the QR it wrapped word by word
        if (card.onBoard) { Spacer(Modifier.height(10.dp)); QrLink(card.url, (h * 0.18f).coerceIn(48.dp, 72.dp)) }
    }
}

/** The curve, drawn by the share image's own code at the screen's scale. */
@Composable
private fun Curve(card: RunCard.Stress, modifier: Modifier) {
    val context = LocalContext.current
    val fonts = remember { CardFonts(context) }
    val density = LocalDensity.current.density
    val description = "Speed over the run as a share of the starting speed, ending at %.0f%%".format(card.curve.lastOrNull() ?: 0.0)
    Canvas(modifier.semantics { contentDescription = description }) {
        drawIntoCanvas { c -> RunCardArt.drawCurve(c.nativeCanvas, RectF(0f, 0f, size.width, size.height), card, density, fonts) }
    }
}

@Composable
private fun Legend(card: RunCard.Stress) = Row(horizontalArrangement = Arrangement.spacedBy(16.dp), verticalAlignment = Alignment.CenterVertically) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        SectionDot(Forge.teal); Spacer(Modifier.width(6.dp)); Text("Speed, start = 100%", style = Kit.body(13f, Forge.ink1))
    }
    if (card.slowdownAt != null) Row(verticalAlignment = Alignment.CenterVertically) {
        SectionDot(Forge.amber); Spacer(Modifier.width(6.dp)); Text("First slowdown", style = Kit.body(13f, Forge.ink1))
    }
}

/**
 * The stress tiles side by side, as the kit's stat tile with a larger value. [compact] (landscape's narrow column):
 * tighter padding and a tighter eyebrow, so a one-word label ("Stability") never breaks inside the word.
 */
@Composable
private fun Tiles(card: RunCard.Stress, valueSize: Float, compact: Boolean = false) = Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min),
    horizontalArrangement = Arrangement.spacedBy(if (compact) 10.dp else 12.dp)) {
    for (t in card.tiles.take(3)) Column(
        Modifier.weight(1f).fillMaxHeight().clip(RoundedCornerShape(16.dp)).background(Forge.surface)
            .border(1.dp, Forge.hairline, RoundedCornerShape(16.dp)).padding(if (compact) 12.dp else 14.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        if (compact) Text(t.label.uppercase(java.util.Locale.getDefault()),
            style = Kit.eyebrow(Forge.ink2).copy(fontSize = 10.sp, letterSpacing = 0.06.em))
        else Eyebrow(t.label, color = Forge.ink2)
        Text(t.value, style = Kit.mono(valueSize, if (t.heat) Forge.emberText else Forge.ink0, FontWeight.Bold), maxLines = 1, softWrap = false)
        t.caption?.let { Text(it, style = Kit.body(12f, Forge.ink1), maxLines = 3) }
    }
}

// ── Shared ──

/** The app's mark (as on Home) and its name, small. */
@Composable
private fun Brand() = Row(Modifier.height(32.dp), verticalAlignment = Alignment.CenterVertically) {
    Box(Modifier.size(24.dp).clip(RoundedCornerShape(6.dp)).background(Color(0xFF0D0F14))) {
        Image(painterResource(R.mipmap.ic_launcher_foreground), contentDescription = null, contentScale = ContentScale.Crop,
            modifier = Modifier.fillMaxSize().graphicsLayer(scaleX = 1.5f, scaleY = 1.5f))
    }
    Spacer(Modifier.width(10.dp))
    Text("ThermoHammer", style = Kit.title(15f, Forge.ink1))
}

/** The verdict pill at presentation size. */
@Composable
private fun BigPill(text: String, tone: Verdict.Tone?) {
    val c = when (tone) { Verdict.Tone.TEAL -> Forge.teal; Verdict.Tone.AMBER -> Forge.amber; else -> Forge.ink1 }
    Row(
        Modifier.clip(RoundedCornerShape(50)).background(c.copy(alpha = 0.10f)).padding(horizontal = 16.dp, vertical = 9.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(Modifier.size(10.dp).clip(CircleShape).background(c))
        Spacer(Modifier.width(10.dp))
        Text(text, style = Kit.title(18f, c), maxLines = 1, softWrap = false)
    }
}

/** OS · date · Verified · Scoring v5 (or the stress run's load). */
@Composable
private fun Facts(card: RunCard) = Text(card.facts, style = Kit.mono(13f, Forge.ink2), maxLines = 2)

/** The run's page as a QR code (the certificate's generator) and its address; nothing when it can't be made. */
@Composable
private fun QrLink(url: String, size: Dp) {
    val bmp = remember(url) { RunQr.bitmap(url)?.asImageBitmap() } ?: return
    Row(verticalAlignment = Alignment.CenterVertically) {
        Image(bmp, contentDescription = "QR code for this run's page", filterQuality = FilterQuality.None,
            modifier = Modifier.size(size).clip(RoundedCornerShape(8.dp)))
        Spacer(Modifier.width(14.dp))
        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text("Scan for this run", style = Kit.body(13f, Forge.ink1))
            Text(ShareLinks.display(url), style = Kit.mono(12f, Forge.teal), maxLines = 2)
        }
    }
}
