package com.example.thermohammer.ui.kit

import com.example.thermohammer.data.fmt
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import com.example.thermohammer.data.Verdict
import com.example.thermohammer.ui.theme.DisplayFont
import com.example.thermohammer.ui.theme.Forge
import com.example.thermohammer.ui.theme.InstrumentMono
import com.example.thermohammer.ui.theme.UiFont
import java.util.Locale

// ─────────────────────────────────────────────────────────────────────────────
// THE KIT — the "simpler, clearer" design: sentence case, one job per screen, one mint accent. Tokens are Forge's; sizes
// follow the artboards (390×844): screen padding 20, cards radius 20 (tiles 18), buttons radius 18, touch targets ≥ 44.
// Space Grotesk (bundled) for headings and big numbers; the system UI font for everything else. Colour never stands
// alone: every coloured state carries a word too.
// ─────────────────────────────────────────────────────────────────────────────

object Kit {
    val screenPadding = 20.dp
    val cardShape = RoundedCornerShape(20.dp)
    val tileShape = RoundedCornerShape(18.dp)

    /** Space Grotesk: headings and big numbers, tight tracking. */
    fun display(size: Float, color: Color = Forge.ink0, tracking: Float = -0.02f, lineHeight: Float = 1.1f,
                weight: FontWeight = FontWeight.Bold) = TextStyle(
        color = color, fontSize = size.sp, lineHeight = (size * lineHeight).sp, fontFamily = DisplayFont,
        fontWeight = weight, letterSpacing = tracking.em)
    fun h1(size: Float = 30f, color: Color = Forge.ink0) = display(size, color, -0.02f, 1.12f)
    /** A row's or a card's heading: the system font, semibold. */
    fun title(size: Float = 15f, color: Color = Forge.ink0) = TextStyle(
        color = color, fontSize = size.sp, lineHeight = (size * 1.3f).sp, fontFamily = UiFont, fontWeight = FontWeight.SemiBold)
    fun body(size: Float = 15f, color: Color = Forge.ink1) = TextStyle(
        color = color, fontSize = size.sp, lineHeight = (size * 1.4f).sp, fontFamily = UiFont, fontWeight = FontWeight.Normal)
    /** A quiet label above or beside a value: 12 sp, medium, the quiet ink. */
    fun caption(size: Float = 12f, color: Color = Forge.ink2) = TextStyle(
        color = color, fontSize = size.sp, lineHeight = (size * 1.3f).sp, fontFamily = UiFont, fontWeight = FontWeight.Medium)
    /** Numbers in the detail cards (kept for the dense lists below the first screen). */
    fun mono(size: Float = 12f, color: Color = Forge.ink1, weight: FontWeight = FontWeight.Normal) = TextStyle(
        color = color, fontSize = size.sp, lineHeight = (size * 1.35f).sp, fontFamily = InstrumentMono, fontWeight = weight)
    fun eyebrow(color: Color = Forge.ink2) = caption(12f, color)

    /** The pill/verdict colours, by tone. */
    fun toneColor(tone: Verdict.Tone?): Color = when (tone) {
        Verdict.Tone.TEAL -> Forge.teal
        Verdict.Tone.AMBER -> Forge.amber
        else -> Forge.ink1
    }
}

// ── Icons: the artboards' 24-unit stroke icons, drawn from their SVG paths ──

object KitIcons {
    private fun circle(cx: Float, cy: Float, r: Float) = "M${cx - r} ${cy}a$r $r 0 1 0 ${2 * r} 0a$r $r 0 1 0 ${-2 * r} 0"
    private fun rect(x: Float, y: Float, w: Float, h: Float, r: Float) =
        "M${x + r} ${y}h${w - 2 * r}a$r $r 0 0 1 $r ${r}v${h - 2 * r}a$r $r 0 0 1 ${-r} ${r}h${-(w - 2 * r)}a$r $r 0 0 1 ${-r} ${-r}v${-(h - 2 * r)}a$r $r 0 0 1 $r ${-r}z"

    private fun icon(name: String, vararg paths: String, stroke: Float = 1.8f): ImageVector {
        val b = ImageVector.Builder(name, 24.dp, 24.dp, 24f, 24f)
        for (d in paths) b.addPath(
            pathData = PathParser().parsePathString(d).toNodes(),
            fill = null, stroke = SolidColor(Color.White), strokeLineWidth = stroke,
            strokeLineCap = StrokeCap.Round, strokeLineJoin = StrokeJoin.Round)
        return b.build()
    }

    val help = icon("help", circle(12f, 12f, 9f), "M9.6 9.2a2.5 2.5 0 1 1 3.4 2.3c-.6.3-1 .8-1 1.5v.6", "M12 16.8v.2")
    val chevron = icon("chevron", "M9 6l6 6-6 6", stroke = 2f)
    val back = icon("back", "M15 5l-7 7 7 7", stroke = 2f)
    val close = icon("close", "M6 6l12 12", "M18 6L6 18", stroke = 2f)
    val share = icon("share", "M12 3.5v12", "M8 7.5l4-4 4 4", "M5 13v6a1.5 1.5 0 0 0 1.5 1.5h11A1.5 1.5 0 0 0 19 19v-6")
    val download = icon("download", "M12 3.5v11", "M8 10.5l4 4 4-4", "M5 20h14")
    val arrow = icon("arrow", "M5 12h14", "M13 6l6 6-6 6")
    val star = icon("star", "M12 3.5l2.6 5.3 5.9.9-4.3 4.1 1 5.8-5.2-2.7-5.2 2.7 1-5.8L3.5 9.7l5.9-.9z")
    val check = icon("check", "M5 12.5l4.5 4.5L19 7", stroke = 2.2f)
    val alert = icon("alert", "M12 7v6", "M12 17v.2", stroke = 2.2f)
    val update = icon("update", "M20 11a8 8 0 0 0-14.6-4.5", "M4 3.5V7h3.5", "M4 13a8 8 0 0 0 14.6 4.5", "M20 20.5V17h-3.5")
    val flame = icon("flame", "M12 3c1 3 5 5.2 5 10.2a5 5 0 0 1-10 0c0-2.1 1-3.6 2-4.6.1 2 1 3.1 2.1 3.1 0-3.1-1.2-5.1.9-8.7z")
    val shield = icon("shield", "M12 3l7 3v5c0 4.5-3 8.4-7 10-4-1.6-7-5.5-7-10V6z", "M9 12l2.2 2.2L15.5 10")
    val thermometer = icon("thermometer", "M10 13.5V5a2 2 0 1 1 4 0v8.5a4 4 0 1 1-4 0z", "M12 9v6")
    val battery = icon("battery", rect(2.5f, 7f, 17f, 10f, 2f), "M22 11v2", "M6 12h4")
    val phone = icon("phone", rect(7f, 3f, 10f, 18f, 2.5f), "M11 18h2")
    val gauge = icon("gauge", "M4.5 16a8 8 0 1 1 15 0", "M12 14l3.5-4.5", "M4 19.5h16")
    val filter = icon("filter", "M4 7h10", "M18 7h2", "M4 17h2", "M10 17h10", circle(16f, 7f, 2f), circle(8f, 17f, 2f))
    val checkCircle = icon("checkCircle", circle(12f, 12f, 9f), "M8 12.5l3 3 5-6", stroke = 2.2f)
    /** The Start button's triangle, filled. */
    val play: ImageVector = ImageVector.Builder("play", 24.dp, 24.dp, 24f, 24f).addPath(
        pathData = PathParser().parsePathString("M8 5.2v13.6a.8.8 0 0 0 1.2.7l10.6-6.8a.8.8 0 0 0 0-1.4L9.2 4.5A.8.8 0 0 0 8 5.2z").toNodes(),
        fill = SolidColor(Color.White)).build()
    val home = icon("home", "M3.5 10.5 12 3.5l8.5 7V20a1 1 0 0 1-1 1H15v-6H9v6H4.5a1 1 0 0 1-1-1z")
    val rankings = icon("rankings", "M5 20V11", "M12 20V4", "M19 20v-6")
    val clock = icon("clock", circle(12f, 12f, 8.5f), "M12 7.5V12l3 2")
    val bolt = icon("bolt", "M13 3 5 13.5h6L10 21l8-10.5h-6z")
    val compare = icon("compare", "M7 7h12", "M15 3l4 4-4 4", "M17 17H5", "M9 13l-4 4 4 4")
    val list = icon("list", "M8 6h12", "M8 12h12", "M8 18h12", "M4 6h.01", "M4 12h.01", "M4 18h.01", stroke = 2f)
    val cloud = icon("cloud", "M7 18a4 4 0 0 1-.5-8 6 6 0 0 1 11.5 1.5A3.5 3.5 0 0 1 17.5 18z", "M12 11v5", "M9.5 13.5 12 11l2.5 2.5")
    val sensors = icon("sensors", rect(6f, 6f, 12f, 12f, 2f), "M10 3v3", "M14 3v3", "M10 18v3", "M14 18v3", "M3 10h3", "M3 14h3",
        "M18 10h3", "M18 14h3")
    val stop = icon("stop", rect(7f, 7f, 10f, 10f, 1.5f))
    val copy = icon("copy", rect(8f, 8f, 12f, 12f, 2f), "M16 8V5.5A1.5 1.5 0 0 0 14.5 4h-9A1.5 1.5 0 0 0 4 5.5v9A1.5 1.5 0 0 0 5.5 16H8")
    val present = icon("present", rect(3f, 5f, 18f, 12f, 2f), "M8 21h8", "M12 17v4")
}

@Composable
fun KitIcon(icon: ImageVector, tint: Color, size: Dp = 22.dp, modifier: Modifier = Modifier) =
    Icon(icon, contentDescription = null, tint = tint, modifier = modifier.size(size))

// ── Text ──

/** A quiet label (the design drops the small all-caps mono eyebrows): sentence case, 12 sp, the quiet ink. */
@Composable
fun Eyebrow(text: String, modifier: Modifier = Modifier, color: Color = Forge.ink2) =
    Text(text, style = Kit.caption(12f, color), modifier = modifier)

@Composable
fun H1(text: String, modifier: Modifier = Modifier, size: Float = 30f, color: Color = Forge.ink0) =
    Text(text, style = Kit.h1(size, color), modifier = modifier)

/**
 * An H1 for names of any length (polish A2): one line, shrinking from [size] down to [minSize]; past that it wraps at
 * words onto at most two lines (shrinking a little more only if two lines still don't hold it). Never an ellipsis.
 */
@Composable
fun FittedH1(text: String, modifier: Modifier = Modifier, size: Float = 30f, minSize: Float = 22f, color: Color = Forge.ink0) =
    BoxWithConstraints(modifier) {
        val measurer = androidx.compose.ui.text.rememberTextMeasurer()
        val maxPx = constraints.maxWidth
        val (fit, lines) = remember(text, maxPx) {
            fun fitsOne(sz: Float) = measurer.measure(text, Kit.h1(sz, color), maxLines = 1, softWrap = false).size.width <= maxPx
            fun fitsTwo(sz: Float) = !measurer.measure(text, Kit.h1(sz, color), maxLines = 2,
                constraints = androidx.compose.ui.unit.Constraints(maxWidth = maxPx)).hasVisualOverflow
            if (maxPx == androidx.compose.ui.unit.Constraints.Infinity) size to 1
            else generateSequence(size) { it - 1f }.takeWhile { it >= minSize }.firstOrNull { fitsOne(it) }?.let { it to 1 }
                ?: (generateSequence(minSize) { it - 1f }.takeWhile { it >= 16f }.firstOrNull { fitsTwo(it) } ?: 16f).let { it to 2 }
        }
        Text(text, style = Kit.h1(fit, color), maxLines = lines, softWrap = lines > 1)
    }

// ── Surfaces ──

@Composable
fun KitCard(
    modifier: Modifier = Modifier,
    border: Color = Forge.hairline,
    background: Color = Forge.surface,
    padding: Dp = 18.dp,
    gap: Dp = 12.dp,
    content: @Composable ColumnScope.() -> Unit
) {
    Column(
        modifier.fillMaxWidth().clip(Kit.cardShape).background(background).border(1.dp, border, Kit.cardShape).padding(padding),
        verticalArrangement = Arrangement.spacedBy(gap), content = content
    )
}

// ── Buttons ──

/** Mint fill, dark text, 17 bold, 56 tall (64 with a sub-line), radius 18. Grows with the font size instead of clipping. */
@Composable
fun PrimaryAction(text: String, onClick: () -> Unit, modifier: Modifier = Modifier, sub: String? = null,
                  enabled: Boolean = true, height: Dp = if (sub != null) 64.dp else 56.dp, color: Color = Forge.teal) {
    val shape = RoundedCornerShape(18.dp)
    Column(
        modifier.fillMaxWidth().heightIn(min = height).clip(shape)
            .background(if (enabled) color else Forge.ink0.copy(alpha = 0.10f))
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick).padding(horizontal = 12.dp, vertical = 6.dp),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center
    ) {
        Text(text, style = Kit.title(17f, if (enabled) Forge.onTeal else Forge.ink1).copy(fontWeight = FontWeight.Bold), textAlign = TextAlign.Center)
        if (sub != null) Text(sub, style = Kit.body(12f, if (enabled) Forge.onTeal.copy(alpha = 0.72f) else Forge.ink2), textAlign = TextAlign.Center)
    }
}

/** A 1 px outline, ink text, 16 semibold, 52 tall, radius 18. */
@Composable
fun SecondaryAction(text: String, onClick: () -> Unit, modifier: Modifier = Modifier, height: Dp = 52.dp,
                    enabled: Boolean = true, color: Color = Forge.ink0, border: Color = Forge.hair2, icon: ImageVector? = null) {
    val shape = RoundedCornerShape(18.dp)
    Row(
        modifier.fillMaxWidth().heightIn(min = height).clip(shape).border(1.dp, border, shape)
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick).padding(horizontal = 12.dp, vertical = 6.dp),
        horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically
    ) {
        if (icon != null) { KitIcon(icon, if (enabled) color else Forge.ink2, 20.dp); Spacer(Modifier.width(8.dp)) }
        Text(text, style = Kit.title(16f, if (enabled) color else Forge.ink2), textAlign = TextAlign.Center)
    }
}

/** A small tinted button inside a card row (Re-test, Turn off): 44 tall, radius 12. */
@Composable
fun SmallAction(text: String, onClick: () -> Unit, color: Color = Forge.teal, modifier: Modifier = Modifier) {
    Box(
        modifier.heightIn(min = 44.dp).clip(RoundedCornerShape(12.dp)).background(color.copy(alpha = 0.14f))
            .clickable(role = Role.Button, onClick = onClick).padding(horizontal = 14.dp),
        contentAlignment = Alignment.Center
    ) { Text(text, style = Kit.title(14f, color), maxLines = 1) }
}

/** Teal text link with a chevron ("Details ›"), 44 tall. */
@Composable
fun TextLink(text: String, onClick: () -> Unit, modifier: Modifier = Modifier, color: Color = Forge.teal) {
    Row(
        modifier.heightIn(min = 44.dp).clip(RoundedCornerShape(10.dp)).clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 4.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(text, style = Kit.title(14f, color))
        KitIcon(KitIcons.chevron, color, 16.dp)
    }
}

/** An icon-only button: 44 × 44, always with a content description. */
@Composable
fun IconAction(icon: ImageVector, description: String, onClick: () -> Unit, modifier: Modifier = Modifier,
               tint: Color = Forge.ink0, enabled: Boolean = true) {
    Box(
        modifier.size(44.dp).clip(CircleShape).clickable(enabled = enabled, role = Role.Button, onClick = onClick)
            .semantics { contentDescription = description },
        contentAlignment = Alignment.Center
    ) { KitIcon(icon, if (enabled) tint else Forge.ink2) }
}

// ── Pills, chips, segmented controls ──

/** The verdict pill: a dot and the words on a 12 % tint, 14 semibold. Wraps (centred) rather than clip at a large font size. */
@Composable
fun StatusPill(text: String, color: Color, modifier: Modifier = Modifier) {
    Row(
        modifier.clip(RoundedCornerShape(18.dp)).background(color.copy(alpha = 0.12f)).padding(horizontal = 14.dp, vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(Modifier.size(8.dp).clip(CircleShape).background(color))
        Spacer(Modifier.width(8.dp))
        Text(text, style = Kit.title(14f, color), maxLines = 2, textAlign = TextAlign.Center, modifier = Modifier.weight(1f, fill = false))
    }
}

@Composable
fun VerdictPill(text: String, tone: Verdict.Tone?, modifier: Modifier = Modifier) = StatusPill(text, Kit.toneColor(tone), modifier)

/** A dot and a verdict word on one line (Home's last check: "Normal for this model"). */
@Composable
fun VerdictLine(text: String, tone: Verdict.Tone?) {
    val c = Kit.toneColor(tone)
    Row(verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(8.dp).clip(CircleShape).background(c))
        Spacer(Modifier.width(8.dp))
        Text(text, style = Kit.title(14f, c))
    }
}

enum class ChipTone { PLAIN, ATTENTION, HEAT }

/** A run condition (mono 11, pill, hair2 border); amber or ember when it hurt the score. */
@Composable
fun ConditionChip(text: String, tone: ChipTone = ChipTone.PLAIN) {
    val c = when (tone) { ChipTone.PLAIN -> Forge.ink1; ChipTone.ATTENTION -> Forge.amber; ChipTone.HEAT -> Forge.emberText }
    val b = when (tone) { ChipTone.PLAIN -> Forge.hair2; ChipTone.ATTENTION -> Forge.amber.copy(alpha = 0.5f); ChipTone.HEAT -> Forge.ember.copy(alpha = 0.5f) }
    Text(text, style = Kit.mono(11f, c), maxLines = 1,
        modifier = Modifier.clip(RoundedCornerShape(50)).border(1.dp, b, RoundedCornerShape(50)).padding(horizontal = 10.dp, vertical = 4.dp))
}

/** A filter chip: selected = teal tint and border, and a check mark so it isn't colour alone. */
@Composable
fun FilterPill(text: String, selected: Boolean, onClick: () -> Unit) {
    val shape = RoundedCornerShape(50)
    Row(
        Modifier.heightIn(min = 40.dp).clip(shape).background(if (selected) Forge.teal.copy(alpha = 0.12f) else Color.Transparent)
            .border(1.dp, if (selected) Forge.teal.copy(alpha = 0.6f) else Forge.hair2, shape)
            .clickable(role = Role.Checkbox, onClick = onClick).padding(horizontal = 14.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        if (selected) { KitIcon(KitIcons.check, Forge.teal, 14.dp); Spacer(Modifier.width(6.dp)) }
        Text(text, style = Kit.title(13f, if (selected) Forge.teal else Forge.ink1), maxLines = 1)
    }
}

/** Segmented control: a card-coloured track, the selected segment on a mint tint with mint text. */
@Composable
fun Segmented(options: List<String>, selected: Int, onSelect: (Int) -> Unit, modifier: Modifier = Modifier) {
    val shape = RoundedCornerShape(18.dp)
    Row(
        modifier.fillMaxWidth().clip(shape).background(Forge.surface).border(1.dp, Forge.hairline, shape).padding(4.dp),
        horizontalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        options.forEachIndexed { i, label ->
            val on = i == selected
            val bg by animateColorAsState(if (on) Forge.teal.copy(alpha = 0.16f) else Color.Transparent, tween(200), label = "seg")
            Box(
                Modifier.weight(1f).heightIn(min = 44.dp).clip(RoundedCornerShape(14.dp)).background(bg)
                    .clickable(role = Role.Tab) { onSelect(i) }.padding(horizontal = 6.dp),
                contentAlignment = Alignment.Center
            ) {
                Text(label, style = Kit.title(15f, if (on) Forge.teal else Forge.ink1), textAlign = TextAlign.Center, maxLines = 2)
            }
        }
    }
}

// ── Rows ──

/** A row of the Home "More" list or a settings-like list: icon, title + one line, chevron. */
@Composable
fun ListRow(icon: ImageVector, iconTint: Color, title: String, sub: String?, onClick: () -> Unit, trailing: String? = null) {
    Row(
        Modifier.fillMaxWidth().heightIn(min = 56.dp).clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        KitIcon(icon, iconTint, 22.dp)
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Text(title, style = Kit.title(15f))
            if (sub != null) Text(sub, style = Kit.body(13f))
        }
        if (trailing != null) Text(trailing, style = Kit.mono(12f, Forge.ink2), modifier = Modifier.padding(end = 6.dp))
        KitIcon(KitIcons.chevron, Forge.ink2, 18.dp)
    }
}

@Composable
fun RowDivider() = Box(Modifier.fillMaxWidth().height(1.dp).background(Forge.divider))

/** One fact of a card, the name on the left and the value on the right: "Cores" · "8 cores (1 + 3 + 4)". */
@Composable
fun FactRow(label: String, value: String, modifier: Modifier = Modifier) {
    Row(modifier.fillMaxWidth().heightIn(min = 40.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(label, modifier = Modifier.weight(0.4f), style = Kit.body(14f, Forge.ink2))
        Text(value, modifier = Modifier.weight(0.6f), style = Kit.title(15f, Forge.ink0).copy(textAlign = TextAlign.End))
    }
}

@Composable
fun SectionDot(color: Color, size: Dp = 8.dp) = Box(Modifier.size(size).clip(CircleShape).background(color))

// ── The typical-range bar and the section bars ──

/**
 * The model's middle half (p25–p75) as a teal band, its median as a dashed tick, this run as a "You" marker. With fewer
 * than [Verdict.MIN_OTHERS] other runs only the median tick and You show (no band). [labelYou] off for a compact card.
 */
@Composable
fun TypicalRangeBar(total: Int, median: Int, p25: Int?, p75: Int?, best: Int?, showBand: Boolean, modifier: Modifier = Modifier,
                    labelYou: Boolean = true, height: Dp = 52.dp) {
    val scale = remember(total, median, p25, best) {
        Verdict.scale(total, p25?.takeIf { showBand } ?: median, best?.takeIf { showBand } ?: maxOf(median, total))
    }
    val you = Verdict.position(total, scale)
    val description = if (showBand && p25 != null && p75 != null)
        "Typical range %,d to %,d, typical score %,d; this run %,d".fmt(p25, p75, median, total)
        else "Typical score %,d; this run %,d".fmt(median, total)
    Box(modifier.fillMaxWidth().height(height + if (labelYou) 26.dp else 8.dp).semantics { contentDescription = description }) {
        Canvas(Modifier.fillMaxSize()) {
            val top = if (labelYou) 26.dp.toPx() else 8.dp.toPx()
            val trackH = 10.dp.toPx()
            val mid = top + (size.height - top) / 2
            // track
            drawRoundRect(Color.White.copy(alpha = 0.08f), Offset(0f, mid - trackH / 2), Size(size.width, trackH), CornerRadius(trackH / 2))
            if (showBand && p25 != null && p75 != null) {
                val a = Verdict.position(p25, scale) * size.width
                val b = Verdict.position(p75, scale) * size.width
                drawRoundRect(Forge.teal.copy(alpha = 0.35f), Offset(a, mid - trackH / 2), Size((b - a).coerceAtLeast(3f), trackH),
                    CornerRadius(trackH / 2))
            }
            val m = Verdict.position(median, scale) * size.width
            drawLine(Forge.ink0.copy(alpha = 0.45f), Offset(m, top), Offset(m, size.height), 1.dp.toPx(),
                pathEffect = PathEffect.dashPathEffect(floatArrayOf(3.dp.toPx(), 3.dp.toPx())))
            val y = you * size.width
            drawLine(Forge.ink0, Offset(y, top - 4.dp.toPx()), Offset(y, size.height), 2.dp.toPx(), cap = StrokeCap.Round)
        }
        if (labelYou) BoxWithConstraints(Modifier.fillMaxWidth().height(22.dp)) {
            val w = 40.dp
            val x = (maxWidth * you - w / 2).coerceIn(0.dp, maxWidth - w)
            Text("You", style = Kit.mono(11f, Forge.bg, FontWeight.Bold), textAlign = TextAlign.Center,
                modifier = Modifier.offset(x = x).width(w).clip(RoundedCornerShape(6.dp)).background(Forge.ink0).padding(vertical = 2.dp))
        }
    }
}

/**
 * One section against a typical unit: a diverging bar from the centre (teal right for +, amber left for −) with the
 * score and the difference. [diffPct] null: a plain bar of [plain] (0…1) instead (nothing to compare with).
 */
/** A section's name in plain words, as iOS and Windows show it (the codes stay the keys for colours and data). */
fun sectionLabel(code: String): String = when (code) {
    "CPU" -> "Processor"; "MEM" -> "Memory"; "GPU" -> "Graphics"; "UX" -> "Everyday"; else -> code
}

@Composable
fun SectionBarRow(name: String, color: Color, score: Int, diffPct: Int?, plain: Float? = null, bold: Boolean = false) {
    Row(Modifier.fillMaxWidth().heightIn(min = 34.dp), verticalAlignment = Alignment.CenterVertically) {
        Row(Modifier.width(104.dp), verticalAlignment = Alignment.CenterVertically) {
            SectionDot(color)
            Spacer(Modifier.width(8.dp))
            Text(sectionLabel(name), style = Kit.title(14f, Forge.ink0).copy(fontWeight = if (bold) FontWeight.Bold else FontWeight.Medium), maxLines = 1)
        }
        Canvas(Modifier.weight(1f).height(12.dp).padding(horizontal = 4.dp)) {
            val h = 6.dp.toPx()
            val y = (size.height - h) / 2
            if (diffPct != null) {
                val c = size.width / 2
                drawLine(Forge.ink0.copy(alpha = 0.35f), Offset(c, 0f), Offset(c, size.height), 1.dp.toPx())
                val frac = (kotlin.math.abs(diffPct) / 50f).coerceIn(0.02f, 1f)       // ±50 % fills a side
                val w = c * frac
                val x = if (diffPct >= 0) c else c - w
                drawRoundRect(if (diffPct >= 0) Forge.teal else Forge.amber, Offset(x, y), Size(w, h), CornerRadius(h / 2))
            } else if (plain != null) {
                drawRoundRect(Color.White.copy(alpha = 0.08f), Offset(0f, y), Size(size.width, h), CornerRadius(h / 2))
                drawRoundRect(color, Offset(0f, y), Size(size.width * plain.coerceIn(0.02f, 1f), h), CornerRadius(h / 2))
            }
        }
        Row(Modifier.width(104.dp), horizontalArrangement = Arrangement.End, verticalAlignment = Alignment.CenterVertically) {
            Text("%,d".fmt(score), style = Kit.mono(14f, Forge.ink0, FontWeight.Bold), maxLines = 1)
            if (diffPct != null) {
                Spacer(Modifier.width(8.dp))
                Text(Verdict.diffText(diffPct), style = Kit.mono(11f, if (diffPct >= 0) Forge.teal else Forge.amber),
                    textAlign = TextAlign.End, modifier = Modifier.widthIn(min = 36.dp), maxLines = 1)
            }
        }
    }
}

// ── Tab bar ──

/**
 * Test · Rankings · My phone: the bar is #0E141A with a hairline on top, 24 dp icons and 12 sp labels, the active tab mint
 * and bold. Its background runs on under the system navigation bar (the app pads for it above), so the bar is 84 dp on a
 * phone with gesture navigation, as drawn.
 */
@Composable
fun KitTabBar(selected: Int, onSelect: (Int) -> Unit, myLabel: String = "My phone") {
    val tabs = listOf(Triple("Test", KitIcons.gauge, 0), Triple("Rankings", KitIcons.rankings, 1), Triple(myLabel, KitIcons.phone, 2))
    val inset = com.example.thermohammer.ui.theme.LocalNavBarInset.current
    val insetPx = with(androidx.compose.ui.platform.LocalDensity.current) { inset.toPx() }
    Column(Modifier.fillMaxWidth().drawBehind {
        drawRect(Forge.tabBar, Offset.Zero, Size(size.width, size.height + insetPx))
    }.selectableGroup().semantics { contentDescription = "Main" }) {
        Box(Modifier.fillMaxWidth().height(1.dp).background(Forge.hairline))
        Row(Modifier.fillMaxWidth().padding(start = 12.dp, end = 12.dp, top = 7.dp, bottom = 7.dp), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            for ((label, icon, i) in tabs) {
                val on = i == selected
                val c by animateColorAsState(if (on) Forge.teal else Forge.ink2, tween(200), label = "tab$i")
                Column(
                    Modifier.weight(1f).heightIn(min = 52.dp).clip(RoundedCornerShape(12.dp))
                        .selectable(selected = on, role = Role.Tab) { onSelect(i) },
                    horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center
                ) {
                    KitIcon(icon, c, 24.dp)
                    Spacer(Modifier.height(4.dp))
                    Text(label, style = Kit.title(12f, c).copy(fontWeight = if (on) FontWeight.Bold else FontWeight.SemiBold), maxLines = 1)
                }
            }
        }
    }
}

/** Screen header for pushed screens: a back/close button, the title (Space Grotesk 20, left-aligned) and an optional action. */
@Composable
fun PushedHeader(title: String, onClose: () -> Unit, closeIcon: ImageVector = KitIcons.close, closeLabel: String = "Close",
                 action: (@Composable () -> Unit)? = null) {
    Row(Modifier.fillMaxWidth().heightIn(min = 44.dp), verticalAlignment = Alignment.CenterVertically) {
        IconAction(closeIcon, closeLabel, onClose)
        Text(title, style = Kit.display(20f, tracking = 0f, lineHeight = 1.2f), maxLines = 2, modifier = Modifier.weight(1f).padding(start = 4.dp)
            .semantics { heading() })
        if (action != null) action() else Spacer(Modifier.size(44.dp))
    }
}

/**
 * A pushed screen over the tabs: opaque, a header (back · title · action), scrolling content with the screen padding,
 * and an optional bottom bar for the actions (they stay in reach).
 */
@Composable
fun KitScreen(
    title: String,
    onClose: () -> Unit,
    closeIcon: ImageVector = KitIcons.back,
    closeLabel: String = "Back",
    action: (@Composable () -> Unit)? = null,
    bottom: (@Composable ColumnScope.() -> Unit)? = null,
    content: @Composable ColumnScope.() -> Unit
) {
    val scroll = androidx.compose.foundation.rememberScrollState()
    Column(
        Modifier.fillMaxSize().background(Forge.bg)
            .clickable(remember { androidx.compose.foundation.interaction.MutableInteractionSource() }, null) {}
    ) {
        Box(Modifier.padding(horizontal = 8.dp, vertical = 4.dp)) { PushedHeader(title, onClose, closeIcon, closeLabel, action) }
        Column(
            Modifier.weight(1f).verticalScroll(scroll).padding(horizontal = Kit.screenPadding),
            verticalArrangement = Arrangement.spacedBy(16.dp)
        ) {
            Spacer(Modifier.height(4.dp))
            content()
            Spacer(Modifier.height(12.dp))
        }
        // a hairline over the bar while there's more above it to scroll to, so nothing seems to end at the bar
        if (bottom != null && scroll.canScrollForward) Box(Modifier.fillMaxWidth().height(1.dp).background(Forge.hairline))
        if (bottom != null) Column(
            Modifier.fillMaxWidth().background(Forge.bg).padding(start = 20.dp, end = 20.dp, top = 10.dp, bottom = 12.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp), content = bottom
        )
    }
}

/** A thin progress bar in five section colours; [fill] per segment 0…1. */
@Composable
fun SectionProgressBar(colors: List<Color>, fill: List<Float>, modifier: Modifier = Modifier, height: Dp = 6.dp) {
    Canvas(modifier.fillMaxWidth().height(height)) {
        val gap = 3.dp.toPx()
        val w = (size.width - gap * (colors.size - 1)) / colors.size
        val r = CornerRadius(size.height / 2)
        colors.forEachIndexed { i, c ->
            val x = i * (w + gap)
            drawRoundRect(c.copy(alpha = 0.22f), Offset(x, 0f), Size(w, size.height), r)
            val f = fill.getOrElse(i) { 0f }.coerceIn(0f, 1f)
            if (f > 0f) drawRoundRect(c, Offset(x, 0f), Size(w * f, size.height), r)
        }
    }
}

/** A stat tile (Temperature, Battery, Hottest…): a quiet label, the value in Space Grotesk, an optional caption. */
@Composable
fun StatTile(label: String, value: String, modifier: Modifier = Modifier, caption: String? = null, valueColor: Color = Forge.ink0,
             marker: Color? = null, suffix: String? = null, suffixColor: Color = Forge.ink1) {
    Column(
        modifier.clip(Kit.tileShape).background(Forge.surface).border(1.dp, Forge.hairline, Kit.tileShape).padding(horizontal = 14.dp, vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(2.dp)
    ) {
        Text(label, style = Kit.caption(12f))
        Row(verticalAlignment = Alignment.CenterVertically) {
            if (marker != null) { SectionDot(marker, 10.dp); Spacer(Modifier.width(8.dp)) }
            Text(value, style = Kit.display(22f, valueColor, tracking = 0f))
            if (suffix != null) { Spacer(Modifier.width(8.dp)); Text(suffix, style = Kit.title(15f, suffixColor)) }
        }
        if (caption != null) Text(caption, style = Kit.body(12f))
    }
}

/** A progress ring (the Running screen's, 240 dp): [progress] 0…1 in mint on a faint track, the centre is [content]. */
@Composable
fun ProgressRing(progress: Float, modifier: Modifier = Modifier, size: Dp = 240.dp, description: String? = null,
                 content: @Composable ColumnScope.() -> Unit) {
    Box(modifier.size(size).then(if (description != null) Modifier.semantics { contentDescription = description } else Modifier),
        contentAlignment = Alignment.Center) {
        Canvas(Modifier.fillMaxSize()) {
            val stroke = this.size.minDimension * 12f / 240f
            val inset = this.size.minDimension * 16f / 240f
            val arc = Size(this.size.width - 2 * inset, this.size.height - 2 * inset)
            drawArc(Forge.track, 0f, 360f, false, Offset(inset, inset), arc, style = androidx.compose.ui.graphics.drawscope.Stroke(stroke))
            val sweep = 360f * progress.coerceIn(0f, 1f)
            if (sweep > 0f) drawArc(Forge.teal, -90f, sweep, false, Offset(inset, inset), arc,
                style = androidx.compose.ui.graphics.drawscope.Stroke(stroke, cap = StrokeCap.Round))
        }
        Column(Modifier.padding(horizontal = size * 0.17f), horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(2.dp), content = content)
    }
}

/**
 * The result's one bar: where this score sits between Slower and Faster, with "You" marked and a tick where the typical
 * score of the model is. [you] and [typical] are 0…1 positions (Verdict.position over Verdict.scale). Never drawn without
 * a comparison.
 */
@Composable
fun SpeedMeter(you: Float, typical: Float, modifier: Modifier = Modifier, description: String? = null) {
    Box(modifier.fillMaxWidth().height(66.dp).then(if (description != null) Modifier.semantics { contentDescription = description } else Modifier)) {
        BoxWithConstraints(Modifier.fillMaxSize()) {
            val w = maxWidth
            Canvas(Modifier.fillMaxSize()) {
                val h = 10.dp.toPx(); val top = 26.dp.toPx()
                val r = CornerRadius(h / 2)
                drawRoundRect(Forge.track, Offset(0f, top), Size(size.width, h), r)
                drawRoundRect(Forge.teal, Offset(0f, top), Size(size.width * you.coerceIn(0f, 1f), h), r)
                val tx = size.width * typical.coerceIn(0f, 1f)
                drawLine(Forge.ink0.copy(alpha = 0.45f), Offset(tx, 22.dp.toPx()), Offset(tx, 40.dp.toPx()), 2.dp.toPx())
                val cx = size.width * you.coerceIn(0f, 1f); val cy = top + h / 2
                drawCircle(Forge.teal, 13.dp.toPx(), Offset(cx, cy))
                drawCircle(Forge.bg, 11.dp.toPx(), Offset(cx, cy))
                drawCircle(Forge.ink0, 7.dp.toPx(), Offset(cx, cy))
            }
            val youW = 40.dp
            Text("You", style = Kit.title(13f, Forge.ink0).copy(fontWeight = FontWeight.Bold), textAlign = TextAlign.Center,
                modifier = Modifier.offset(x = (w * you - youW / 2).coerceIn(0.dp, w - youW)).width(youW))
            Text("Slower", style = Kit.body(13f, Forge.ink2), modifier = Modifier.align(Alignment.BottomStart))
            val typW = 64.dp
            Text("Typical", style = Kit.body(13f, Forge.ink1), textAlign = TextAlign.Center,
                modifier = Modifier.align(Alignment.BottomStart).offset(x = (w * typical - typW / 2).coerceIn(52.dp, w - typW - 48.dp)).width(typW))
            Text("Faster", style = Kit.body(13f, Forge.ink2), modifier = Modifier.align(Alignment.BottomEnd))
        }
    }
}
