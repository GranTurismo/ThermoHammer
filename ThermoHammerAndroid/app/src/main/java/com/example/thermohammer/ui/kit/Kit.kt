package com.example.thermohammer.ui.kit

import com.example.thermohammer.data.fmt
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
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
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.shadow.Shadow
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
import androidx.compose.foundation.selection.toggleable
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.draw.dropShadow
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.DpOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import com.example.thermohammer.data.Verdict
import com.example.thermohammer.ui.theme.DisplayFont
import com.example.thermohammer.ui.theme.Forge
import com.example.thermohammer.ui.theme.UiFont
import java.util.Locale

// ─────────────────────────────────────────────────────────────────────────────
// THE KIT — look A, "Light": white cards with a soft shadow on a near-white ground, one job per screen, ink pills for the
// main action, green for good / you. Tokens are Forge's; sizes follow the canvas (390×844): screen padding 20, cards
// radius 28 (tiles 22), buttons fully round, touch targets ≥ 44. Geist for everything; no running text under 14 sp.
// Colour never stands alone: every coloured state carries a word too.
// ─────────────────────────────────────────────────────────────────────────────

object Kit {
    val screenPadding = 20.dp
    val cardShape = RoundedCornerShape(28.dp)
    val tileShape = RoundedCornerShape(22.dp)
    val pill = RoundedCornerShape(50)

    /** What the floating tab bar covers at the bottom of a tab: its scrolling content ends with this much room. */
    val tabBarSpace = 104.dp

    /** Headings and big numbers: semibold, tight tracking. */
    fun display(size: Float, color: Color = Forge.ink0, tracking: Float = -0.03f, lineHeight: Float = 1.12f,
                weight: FontWeight = FontWeight.SemiBold) = TextStyle(
        color = color, fontSize = size.sp, lineHeight = (size * lineHeight).sp, fontFamily = DisplayFont,
        fontWeight = weight, letterSpacing = tracking.em)
    fun h1(size: Float = 30f, color: Color = Forge.ink0) = display(size, color, -0.035f, 1.12f)
    /** A row's or a card's heading: semibold. */
    fun title(size: Float = 17f, color: Color = Forge.ink0) = TextStyle(
        color = color, fontSize = size.sp, lineHeight = (size * 1.28f).sp, fontFamily = UiFont, fontWeight = FontWeight.SemiBold,
        letterSpacing = (-0.01f).em)
    /** Running text: never under 14 sp, whatever the caller asks for. */
    fun body(size: Float = 15f, color: Color = Forge.ink1) = size.coerceAtLeast(14f).let { TextStyle(
        color = color, fontSize = it.sp, lineHeight = (it * 1.4f).sp, fontFamily = UiFont, fontWeight = FontWeight.Normal) }
    /** A quiet label above or beside a value: medium, the quiet ink, never under 13 sp. */
    fun caption(size: Float = 14f, color: Color = Forge.ink2) = size.coerceAtLeast(13f).let { TextStyle(
        color = color, fontSize = it.sp, lineHeight = (it * 1.3f).sp, fontFamily = UiFont, fontWeight = FontWeight.Medium) }
    /** Numbers in lists and tables: the same voice with figures of one width, so columns line up. */
    fun mono(size: Float = 13f, color: Color = Forge.ink1, weight: FontWeight = FontWeight.Medium) = size.coerceAtLeast(13f).let { TextStyle(
        color = color, fontSize = it.sp, lineHeight = (it * 1.35f).sp, fontFamily = UiFont, fontWeight = weight,
        fontFeatureSettings = "tnum") }
    fun eyebrow(color: Color = Forge.ink2) = caption(14f, color)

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
    val down = icon("down", "M6 9l6 6 6-6", stroke = 2f)
    val up = icon("up", "M6 15l6-6 6 6", stroke = 2f)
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
    /** Three dots: "More". */
    val more = icon("more", "M6 12h.01", "M12 12h.01", "M18 12h.01", stroke = 2.6f)
    val search = icon("search", circle(11f, 11f, 6.5f), "M16 16l4 4", stroke = 2f)
    val trophy = icon("trophy", "M8 4h8v5a4 4 0 0 1-8 0z", "M8 5.5H4.8c0 3 1.2 4.7 3.6 5", "M16 5.5h3.2c0 3-1.2 4.7-3.6 5", "M12 13v3.5", "M8.5 20h7l-1-3.5h-5z")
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

/** A quiet label (the design drops the small all-caps mono eyebrows): sentence case, 14 sp, the quiet ink. */
@Composable
fun Eyebrow(text: String, modifier: Modifier = Modifier, color: Color = Forge.ink2) =
    Text(text, style = Kit.caption(14f, color), modifier = modifier)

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

/** Look A's card: white, no outline, a tight and a wide soft shadow. [lift] doubles the wide one (the floating tab bar). */
fun Modifier.softCard(shape: Shape = Kit.cardShape, background: Color = Forge.surface, lift: Boolean = false): Modifier = this
    .dropShadow(shape, Shadow(radius = 2.dp, color = Forge.ink0.copy(alpha = 0.05f), offset = DpOffset(0.dp, 1.dp)))
    .dropShadow(shape, Shadow(radius = if (lift) 34.dp else 30.dp, color = Forge.ink0.copy(alpha = if (lift) 0.13f else 0.06f),
        offset = DpOffset(0.dp, if (lift) 14.dp else 10.dp)))
    .clip(shape).background(background)

/** The soft green light behind Start and the score: a circle of [radius] around [center] (fractions of the size). */
fun Modifier.mintGlow(radius: Dp = 250.dp, centerY: Dp, strength: Float = 0.20f): Modifier = drawBehind {
    val c = Offset(size.width / 2, centerY.toPx())
    // the light is gone at 68 % of the radius; above the centre it must be gone at this box's top edge, where a scrolling
    // page cuts it off: the circle is squeezed a little then
    val r = radius.toPx()
    val squeeze = (c.y / (r * 0.68f)).coerceIn(0.4f, 1f)
    scale(1f, squeeze, c) {
        drawCircle(Brush.radialGradient(0f to Forge.glow.copy(alpha = strength), 0.42f to Forge.glow.copy(alpha = strength * 0.45f),
            0.68f to Forge.glow.copy(alpha = 0f), center = c, radius = r), r, c)
    }
}

/** A card. [background] tints it (an amber or green note): a tinted card lies flat, a white one has the soft shadow. */
@Composable
fun KitCard(
    modifier: Modifier = Modifier,
    background: Color = Forge.surface,
    padding: Dp = 20.dp,
    gap: Dp = 12.dp,
    content: @Composable ColumnScope.() -> Unit
) {
    Column(
        modifier.fillMaxWidth().then(if (background == Forge.surface) Modifier.softCard() else Modifier.clip(Kit.cardShape).background(background))
            .padding(padding),
        verticalArrangement = Arrangement.spacedBy(gap), content = content
    )
}

/** The tint of a card or a circle that carries [color]'s meaning. */
fun tintOf(color: Color): Color = color.copy(alpha = 0.10f).compositeOver(Forge.surface)

/** A 40 dp circle in the icon's own light tint, as in look A's rows. */
@Composable
fun IconCircle(icon: ImageVector, tint: Color, size: Dp = 40.dp, modifier: Modifier = Modifier) = Box(
    modifier.size(size).clip(CircleShape).background(if (tint == Forge.ink0 || tint == Forge.ink1 || tint == Forge.ink2) Forge.interact
        else if (tint == Forge.ember || tint == Forge.emberText) Forge.emberTint else tintOf(tint)),
    contentAlignment = Alignment.Center) { KitIcon(icon, tint, size * 0.55f) }

// ── Buttons ──

/** The one main action: an ink pill, white text, 60 tall. Grows with the font size instead of clipping. */
@Composable
fun PrimaryAction(text: String, onClick: () -> Unit, modifier: Modifier = Modifier, sub: String? = null,
                  enabled: Boolean = true, height: Dp = if (sub != null) 68.dp else 60.dp, color: Color = Forge.ink0) {
    val shape = RoundedCornerShape(34.dp)
    Column(
        modifier.fillMaxWidth().heightIn(min = height).clip(shape)
            .background(if (enabled) color else Forge.interact)
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick).padding(horizontal = 18.dp, vertical = 8.dp),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center
    ) {
        Text(text, style = Kit.title(18f, if (enabled) Forge.onInk else Forge.ink2), textAlign = TextAlign.Center)
        if (sub != null) Text(sub, style = Kit.body(14f, if (enabled) Forge.onInk.copy(alpha = 0.78f) else Forge.ink2), textAlign = TextAlign.Center)
    }
}

/** A quiet pill on the neutral fill, ink text, 56 tall. */
@Composable
fun SecondaryAction(text: String, onClick: () -> Unit, modifier: Modifier = Modifier, height: Dp = 56.dp,
                    enabled: Boolean = true, color: Color = Forge.ink0, background: Color = Forge.interact, icon: ImageVector? = null) {
    Row(
        modifier.fillMaxWidth().heightIn(min = height).clip(RoundedCornerShape(34.dp)).background(background)
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick).padding(horizontal = 16.dp, vertical = 8.dp),
        horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically
    ) {
        if (icon != null) { KitIcon(icon, if (enabled) color else Forge.ink2, 20.dp); Spacer(Modifier.width(8.dp)) }
        Text(text, style = Kit.title(17f, if (enabled) color else Forge.ink2), textAlign = TextAlign.Center)
    }
}

/** The second choice under a main action: green words, no fill, 56 tall ("Challenge a friend"). */
@Composable
fun QuietAction(text: String, onClick: () -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true, color: Color = Forge.teal) =
    SecondaryAction(text, onClick, modifier, enabled = enabled, color = color, background = Color.Transparent)

/** A small tinted pill inside a card row (Re-test, Turn off): 44 tall. */
@Composable
fun SmallAction(text: String, onClick: () -> Unit, color: Color = Forge.teal, modifier: Modifier = Modifier) {
    Box(
        modifier.heightIn(min = 44.dp).clip(Kit.pill).background(if (color == Forge.ink0) Forge.interact else tintOf(color))
            .clickable(role = Role.Button, onClick = onClick).padding(horizontal = 18.dp),
        contentAlignment = Alignment.Center
    ) { Text(text, style = Kit.title(15f, color), maxLines = 1) }
}

/** Green text link with a chevron ("Details ›"), 44 tall. */
@Composable
fun TextLink(text: String, onClick: () -> Unit, modifier: Modifier = Modifier, color: Color = Forge.teal) {
    Row(
        modifier.heightIn(min = 44.dp).clip(RoundedCornerShape(10.dp)).clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 4.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(text, style = Kit.title(15f, color))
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

/** The round white button of a header (back, close, share, search): 48 × 48 with a soft shadow. */
@Composable
fun RoundAction(icon: ImageVector, description: String, onClick: () -> Unit, modifier: Modifier = Modifier,
                tint: Color = Forge.ink0, background: Color = Forge.surface) = Box(
    modifier.size(48.dp).dropShadow(CircleShape, Shadow(radius = 16.dp, color = Forge.ink0.copy(alpha = 0.09f), offset = DpOffset(0.dp, 5.dp)))
        .clip(CircleShape).background(background).clickable(role = Role.Button, onClick = onClick)
        .semantics { contentDescription = description },
    contentAlignment = Alignment.Center) { KitIcon(icon, tint, 22.dp) }

// ── Pills, chips, segmented controls ──

/** The verdict pill: a dot and the words on a light tint, 15 semibold. Wraps (centred) rather than clip at a large font size. */
@Composable
fun StatusPill(text: String, color: Color, modifier: Modifier = Modifier) {
    Row(
        modifier.clip(RoundedCornerShape(18.dp)).background(if (color == Forge.ink1) Forge.interact else tintOf(color)).padding(horizontal = 14.dp, vertical = 7.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(Modifier.size(8.dp).clip(CircleShape).background(color))
        Spacer(Modifier.width(8.dp))
        Text(text, style = Kit.title(15f, color), maxLines = 2, textAlign = TextAlign.Center, modifier = Modifier.weight(1f, fill = false))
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
        Text(text, style = Kit.title(15f, c))
    }
}

enum class ChipTone { PLAIN, ATTENTION, HEAT }

/** A run condition: a small pill, amber or orange when it hurt the score. */
@Composable
fun ConditionChip(text: String, tone: ChipTone = ChipTone.PLAIN) {
    val c = when (tone) { ChipTone.PLAIN -> Forge.ink1; ChipTone.ATTENTION -> Forge.amber; ChipTone.HEAT -> Forge.emberText }
    val b = when (tone) { ChipTone.PLAIN -> Forge.interact; ChipTone.ATTENTION -> tintOf(Forge.amber); ChipTone.HEAT -> Forge.emberTint }
    Text(text, style = Kit.caption(13f, c), maxLines = 1,
        modifier = Modifier.clip(Kit.pill).background(b).padding(horizontal = 11.dp, vertical = 5.dp))
}

/** A filter chip, 44 tall: selected = ink with white words and a check mark, so it isn't colour alone. */
@Composable
fun FilterPill(text: String, selected: Boolean, onClick: () -> Unit) {
    val bg by animateColorAsState(if (selected) Forge.ink0 else Forge.interact, tween(160), label = "chip")
    Row(
        Modifier.heightIn(min = 44.dp).clip(Kit.pill).background(bg)
            .toggleable(value = selected, role = Role.Checkbox) { onClick() }.padding(horizontal = 16.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        if (selected) { KitIcon(KitIcons.check, Forge.onInk, 15.dp); Spacer(Modifier.width(6.dp)) }
        Text(text, style = Kit.title(15f, if (selected) Forge.onInk else Forge.ink0).copy(fontWeight = FontWeight.Medium), maxLines = 1)
    }
}

/** Segmented control: a quiet round track, the selected segment a white pill with ink words. */
@Composable
fun Segmented(options: List<String>, selected: Int, onSelect: (Int) -> Unit, modifier: Modifier = Modifier) {
    val shape = RoundedCornerShape(27.dp)
    Row(
        modifier.fillMaxWidth().clip(shape).background(Forge.interact).padding(4.dp).selectableGroup(),
        horizontalArrangement = Arrangement.spacedBy(2.dp)
    ) {
        options.forEachIndexed { i, label ->
            val on = i == selected
            val bg by animateColorAsState(if (on) Forge.surface else Forge.surface.copy(alpha = 0f), tween(200), label = "seg")
            Box(
                Modifier.weight(1f).heightIn(min = 46.dp)
                    .then(if (on) Modifier.dropShadow(RoundedCornerShape(23.dp), Shadow(radius = 8.dp, color = Forge.ink0.copy(alpha = 0.10f), offset = DpOffset(0.dp, 2.dp))) else Modifier)
                    .clip(RoundedCornerShape(23.dp)).background(bg)
                    .selectable(selected = on, role = Role.Tab) { onSelect(i) }.padding(horizontal = 6.dp),
                contentAlignment = Alignment.Center
            ) {
                Text(label, style = Kit.title(16f, if (on) Forge.ink0 else Forge.ink1).copy(fontWeight = if (on) FontWeight.SemiBold else FontWeight.Medium),
                    textAlign = TextAlign.Center, maxLines = 2)
            }
        }
    }
}

// ── Rows ──

/** A row of a card: the icon in its tinted circle, a title and one line, a chevron. The card brings the side padding. */
@Composable
fun ListRow(icon: ImageVector, iconTint: Color, title: String, sub: String?, onClick: () -> Unit, trailing: String? = null,
            chevron: ImageVector = KitIcons.chevron, padding: Dp = 20.dp) {
    Row(
        Modifier.fillMaxWidth().heightIn(min = 68.dp).clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = padding, vertical = 11.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        IconCircle(icon, iconTint)
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f)) {
            Text(title, style = Kit.title(17f))
            if (sub != null) Text(sub, style = Kit.body(15f))
        }
        if (trailing != null) {
            Spacer(Modifier.width(8.dp))
            Text(trailing, style = Kit.mono(14f, Forge.ink0, FontWeight.SemiBold), modifier = Modifier.clip(Kit.pill).background(Forge.interact)
                .padding(horizontal = 9.dp, vertical = 3.dp))
        }
        Spacer(Modifier.width(8.dp))
        KitIcon(chevron, Forge.ink2, 18.dp)
    }
}

@Composable
fun RowDivider(inset: Dp = 20.dp) = Box(Modifier.fillMaxWidth().padding(horizontal = inset).height(1.dp).background(Forge.divider))

/** One fact of a card, the name on the left and the value on the right: "Cores" · "8 cores (1 + 3 + 4)". */
@Composable
fun FactRow(label: String, value: String, modifier: Modifier = Modifier) {
    Row(modifier.fillMaxWidth().heightIn(min = 40.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(label, modifier = Modifier.weight(0.4f), style = Kit.body(15f, Forge.ink1))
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
    Box(modifier.fillMaxWidth().height(height + if (labelYou) 28.dp else 8.dp).semantics { contentDescription = description }) {
        Canvas(Modifier.fillMaxSize()) {
            val top = if (labelYou) 28.dp.toPx() else 8.dp.toPx()
            val trackH = 10.dp.toPx()
            val mid = top + (size.height - top) / 2
            // track
            drawRoundRect(Forge.track, Offset(0f, mid - trackH / 2), Size(size.width, trackH), CornerRadius(trackH / 2))
            if (showBand && p25 != null && p75 != null) {
                val a = Verdict.position(p25, scale) * size.width
                val b = Verdict.position(p75, scale) * size.width
                drawRoundRect(Forge.mint.copy(alpha = 0.45f), Offset(a, mid - trackH / 2), Size((b - a).coerceAtLeast(3f), trackH),
                    CornerRadius(trackH / 2))
            }
            val m = Verdict.position(median, scale) * size.width
            drawLine(Forge.ink0.copy(alpha = 0.45f), Offset(m, top), Offset(m, size.height), 1.dp.toPx(),
                pathEffect = PathEffect.dashPathEffect(floatArrayOf(3.dp.toPx(), 3.dp.toPx())))
            val y = you * size.width
            drawLine(Forge.ink0, Offset(y, top - 4.dp.toPx()), Offset(y, size.height), 2.dp.toPx(), cap = StrokeCap.Round)
        }
        if (labelYou) BoxWithConstraints(Modifier.fillMaxWidth().height(24.dp)) {
            val w = 44.dp
            val x = (maxWidth * you - w / 2).coerceIn(0.dp, maxWidth - w)
            Text("You", style = Kit.mono(13f, Forge.onInk, FontWeight.SemiBold), textAlign = TextAlign.Center,
                modifier = Modifier.offset(x = x).width(w).clip(Kit.pill).background(Forge.ink0).padding(vertical = 2.dp))
        }
    }
}

/** A section's name in plain words, as iOS and Windows show it (the codes stay the keys for colours and data). */
fun sectionLabel(code: String): String = when (code) {
    "CPU" -> "Processor"; "MEM" -> "Memory"; "GPU" -> "Graphics"; "UX" -> "Everyday"; else -> code
}

/** Text set clearly larger than normal in Android's settings: side-by-side pieces stack then. */
@Composable
fun largeText(): Boolean = androidx.compose.ui.platform.LocalDensity.current.fontScale > 1.25f

/** "3% faster", "12% slower", "the same": a section's difference in words. */
fun diffWords(pct: Int): String = when { pct > 0 -> "$pct% faster"; pct < 0 -> "${-pct}% slower"; else -> "the same" }

/** Green when it is faster, grey for the few percent every phone varies by, amber from 10 % slower. */
private fun diffColor(pct: Int): Color = when { pct > 0 -> Forge.teal; pct <= -10 -> Forge.amber; else -> Forge.ink1 }

/**
 * One section against a typical unit: its name and points, a bar that leaves a centre line to the right (faster) or the
 * left (slower), and the difference in words. [diffPct] null: a plain bar of [plain] (0…1) instead (nothing to compare with).
 */
@Composable
fun SectionBarRow(name: String, color: Color, score: Int, diffPct: Int?, plain: Float? = null, bold: Boolean = false) {
    val large = largeText()             // the words get the room then: "3% faster" says what the small picture shows
    Row(Modifier.fillMaxWidth().heightIn(min = 62.dp).padding(vertical = 6.dp).semantics(mergeDescendants = true) {},
        verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(sectionLabel(name), style = Kit.title(17f).copy(fontWeight = if (bold) FontWeight.Bold else FontWeight.SemiBold), maxLines = 1)
            Text("%,d points".fmt(score), style = Kit.body(14f), maxLines = 1)
        }
        Spacer(Modifier.width(10.dp))
        if (!large || diffPct == null) Canvas(Modifier.width(if (diffPct != null) 96.dp else if (large) 84.dp else 150.dp).height(24.dp)) {
            val h = 8.dp.toPx()
            val y = (size.height - h) / 2
            if (diffPct != null) {
                val c = size.width / 2
                drawRoundRect(Forge.hair2, Offset(c - 1.dp.toPx(), 2.dp.toPx()), Size(2.dp.toPx(), size.height - 4.dp.toPx()), CornerRadius(1.dp.toPx()))
                if (diffPct != 0) {
                    val gap = 3.dp.toPx()
                    val room = c - gap
                    // ±25 % fills a side; a small difference still shows as a dot
                    val w = (room * kotlin.math.abs(diffPct) / 25f).coerceIn(h, room)
                    val fill = when { diffPct > 0 -> Forge.mint; diffPct <= -10 -> Forge.amber; else -> Forge.ink2 }
                    drawRoundRect(fill, Offset(if (diffPct > 0) c + gap else c - gap - w, y), Size(w, h), CornerRadius(h / 2))
                }
            } else if (plain != null) {
                drawRoundRect(Forge.track, Offset(0f, y), Size(size.width, h), CornerRadius(h / 2))
                drawRoundRect(color, Offset(0f, y), Size(size.width * plain.coerceIn(0.03f, 1f), h), CornerRadius(h / 2))
            }
        }
        if (diffPct != null) Text(diffWords(diffPct), style = Kit.title(15f, diffColor(diffPct)), textAlign = TextAlign.End,
            modifier = Modifier.widthIn(min = 88.dp).padding(start = 6.dp), maxLines = 1)
    }
}

// ── Tab bar ──

/**
 * Test · Rankings · My phone: a white pill that floats over the tab, 20 dp from the sides; the chosen tab sits on a quiet
 * pill in ink. The ground fades in behind it, so what scrolls below never ends in a hard line. Place it at the bottom of a
 * Box over the tab; the tab's own content ends with [Kit.tabBarSpace].
 */
@Composable
fun KitTabBar(selected: Int, onSelect: (Int) -> Unit, modifier: Modifier = Modifier, myLabel: String = "My phone") {
    val tabs = listOf(Triple("Test", KitIcons.gauge, 0), Triple("Rankings", KitIcons.rankings, 1), Triple(myLabel, KitIcons.phone, 2))
    val inset = com.example.thermohammer.ui.theme.LocalNavBarInset.current
    val insetPx = with(androidx.compose.ui.platform.LocalDensity.current) { inset.toPx() }
    Box(modifier.fillMaxWidth().drawBehind {
        drawRect(Brush.verticalGradient(0f to Forge.bg.copy(alpha = 0f), 0.45f to Forge.bg.copy(alpha = 0.85f), 1f to Forge.bg),
            Offset.Zero, size)
        drawRect(Forge.bg, Offset(0f, size.height), Size(size.width, insetPx))
    }.padding(start = 20.dp, end = 20.dp, top = 14.dp, bottom = if (inset > 16.dp) 6.dp else 16.dp), contentAlignment = Alignment.Center) {
        Row(
            Modifier.widthIn(max = 460.dp).fillMaxWidth().softCard(RoundedCornerShape(36.dp), lift = true).padding(6.dp)
                .selectableGroup().semantics { contentDescription = "Main" },
            horizontalArrangement = Arrangement.spacedBy(2.dp)
        ) {
            for ((label, icon, i) in tabs) {
                val on = i == selected
                val c by animateColorAsState(if (on) Forge.ink0 else Forge.ink1, tween(200), label = "tab$i")
                val bg by animateColorAsState(if (on) Forge.interact else Forge.interact.copy(alpha = 0f), tween(200), label = "tabBg$i")
                Column(
                    Modifier.weight(1f).heightIn(min = 58.dp).clip(RoundedCornerShape(30.dp)).background(bg)
                        .selectable(selected = on, role = Role.Tab) { onSelect(i) }.padding(horizontal = 4.dp),
                    horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center
                ) {
                    KitIcon(icon, c, 23.dp)
                    Spacer(Modifier.height(2.dp))
                    // three words share one line, so they grow only a little with the text size (the icons and size help too)
                    val d = androidx.compose.ui.platform.LocalDensity.current
                    androidx.compose.runtime.CompositionLocalProvider(androidx.compose.ui.platform.LocalDensity provides
                        androidx.compose.ui.unit.Density(d.density, d.fontScale.coerceAtMost(1.2f))) {
                        Text(label, style = Kit.title(14f, c).copy(fontWeight = if (on) FontWeight.SemiBold else FontWeight.Medium), maxLines = 1)
                    }
                }
            }
        }
    }
}

/** Screen header for pushed screens: a round white back/close button, the title in the middle and an optional action. */
@Composable
fun PushedHeader(title: String, onClose: () -> Unit, closeIcon: ImageVector = KitIcons.close, closeLabel: String = "Close",
                 action: (@Composable () -> Unit)? = null) {
    Row(Modifier.fillMaxWidth().heightIn(min = 56.dp), verticalAlignment = Alignment.CenterVertically) {
        RoundAction(closeIcon, closeLabel, onClose)
        Text(title, style = Kit.title(17f), maxLines = 2, textAlign = TextAlign.Center,
            modifier = Modifier.weight(1f).padding(horizontal = 8.dp).semantics { heading() })
        if (action != null) action() else Spacer(Modifier.size(48.dp))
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
        Box(Modifier.padding(horizontal = 14.dp, vertical = 4.dp)) { PushedHeader(title, onClose, closeIcon, closeLabel, action) }
        Column(
            Modifier.weight(1f).verticalScroll(scroll).padding(horizontal = Kit.screenPadding),
            verticalArrangement = Arrangement.spacedBy(16.dp)
        ) {
            Spacer(Modifier.height(4.dp))
            content()
            Spacer(Modifier.height(24.dp))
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

/** A stat tile (Temperature, Battery, Hottest…): a quiet label, the value large, an optional caption. */
@Composable
fun StatTile(label: String, value: String, modifier: Modifier = Modifier, caption: String? = null, valueColor: Color = Forge.ink0,
             marker: Color? = null, suffix: String? = null, suffixColor: Color = Forge.ink1) {
    Column(
        modifier.softCard(Kit.tileShape).padding(horizontal = 16.dp, vertical = 14.dp),
        verticalArrangement = Arrangement.spacedBy(3.dp)
    ) {
        Text(label, style = Kit.caption(14f, Forge.ink1))
        Row(verticalAlignment = Alignment.CenterVertically) {
            if (marker != null) { SectionDot(marker, 10.dp); Spacer(Modifier.width(8.dp)) }
            Text(value, style = Kit.display(22f, valueColor, tracking = 0f))
            if (suffix != null) { Spacer(Modifier.width(8.dp)); Text(suffix, style = Kit.title(15f, suffixColor)) }
        }
        if (caption != null) Text(caption, style = Kit.body(14f))
    }
}

/** Tiles side by side, all as high as the highest; under each other when the text is set large. */
@Composable
fun TileRow(tiles: List<@Composable (Modifier) -> Unit>) {
    if (largeText()) Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(10.dp)) { tiles.forEach { it(Modifier.fillMaxWidth()) } }
    else Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        tiles.forEach { it(Modifier.weight(1f).fillMaxHeight()) }
    }
}

/** A progress ring (the Running screen's, 240 dp): [progress] 0…1 in green on a pale track, the centre is [content]. */
@Composable
fun ProgressRing(progress: Float, modifier: Modifier = Modifier, size: Dp = 240.dp, description: String? = null,
                 content: @Composable ColumnScope.() -> Unit) {
    Box(modifier.size(size).then(if (description != null) Modifier.semantics { contentDescription = description } else Modifier),
        contentAlignment = Alignment.Center) {
        Canvas(Modifier.fillMaxSize()) {
            val stroke = this.size.minDimension * 15f / 240f
            val inset = this.size.minDimension * 16f / 240f
            val arc = Size(this.size.width - 2 * inset, this.size.height - 2 * inset)
            drawArc(Forge.track, 0f, 360f, false, Offset(inset, inset), arc, style = androidx.compose.ui.graphics.drawscope.Stroke(stroke))
            val sweep = 360f * progress.coerceIn(0f, 1f)
            if (sweep > 0f) drawArc(Forge.mint, -90f, sweep, false, Offset(inset, inset), arc,
                style = androidx.compose.ui.graphics.drawscope.Stroke(stroke, cap = StrokeCap.Round))
        }
        Column(Modifier.padding(horizontal = size * 0.17f), horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(2.dp), content = content)
    }
}

/**
 * The result's score inside an arc: where this run sits between the slower and the faster runs of the same model, with a
 * tick where the typical one is. [you] and [typical] are 0…1 positions (Verdict.position over Verdict.scale). Never drawn
 * without a comparison; [below] turns the arc amber.
 */
@Composable
fun SpeedGauge(you: Float, typical: Float, modifier: Modifier = Modifier, below: Boolean = false, description: String? = null,
               content: @Composable ColumnScope.() -> Unit) {
    val fill = if (below) Forge.amber else Forge.mint
    val shown by androidx.compose.animation.core.animateFloatAsState(you.coerceIn(0f, 1f), tween(700), label = "gauge")
    Box(modifier.widthIn(max = 320.dp).fillMaxWidth().aspectRatio(320f / 226f)
        .then(if (description != null) Modifier.semantics { contentDescription = description } else Modifier)) {
        Canvas(Modifier.fillMaxSize()) {
            val u = size.width / 320f
            val c = Offset(160f * u, 150f * u); val radius = 130f * u
            val box = Offset(c.x - radius, c.y - radius); val arc = Size(radius * 2, radius * 2)
            val line = Stroke(16f * u, cap = StrokeCap.Round)
            fun at(f: Float, r: Float): Offset { val a = Math.toRadians(160.0 + 220.0 * f); return Offset(c.x + r * kotlin.math.cos(a).toFloat(), c.y + r * kotlin.math.sin(a).toFloat()) }
            drawArc(Forge.track, 160f, 220f, false, box, arc, style = line)
            drawArc(fill, 160f, 220f * shown, false, box, arc, style = line)
            val t = typical.coerceIn(0f, 1f)
            drawLine(Forge.ink0.copy(alpha = 0.55f), at(t, radius + 12f * u), at(t, radius + 19f * u), 2.5f * u, cap = StrokeCap.Round)
            val m = at(shown, radius)
            drawCircle(fill, 18.5f * u, m)
            drawCircle(Forge.surface, 11.5f * u, m)
        }
        Column(Modifier.align(Alignment.Center).padding(top = 34.dp, start = 44.dp, end = 44.dp), horizontalAlignment = Alignment.CenterHorizontally,
            content = content)
        Text("Slower", style = Kit.body(14f), modifier = Modifier.align(Alignment.BottomStart).padding(start = 14.dp))
        Text("Faster", style = Kit.body(14f), modifier = Modifier.align(Alignment.BottomEnd).padding(end = 14.dp))
    }
}
