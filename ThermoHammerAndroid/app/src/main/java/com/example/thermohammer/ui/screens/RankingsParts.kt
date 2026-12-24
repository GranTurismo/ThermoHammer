package com.example.thermohammer.ui.screens

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.shadow.Shadow
import androidx.compose.ui.draw.dropShadow
import androidx.compose.ui.platform.LocalGraphicsContext
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.remember
import androidx.compose.ui.unit.DpOffset
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.example.thermohammer.ui.kit.*
import com.example.thermohammer.ui.theme.Forge

// ─────────────────────────────────────────────────────────────────────────────
// The pieces of Rankings (look A): plain rows (place, name, score) inside one white card, the green "your place" card, the
// three-dot gap, and the filter panel.
// ─────────────────────────────────────────────────────────────────────────────

/**
 * One row of a list that is drawn as a single white card even though a lazy list lays it out row by row: rounded at the top
 * of the first row and the bottom of the last, 6 dp of air inside, and each row paints its own slice of the card's shadow.
 */
@Composable
fun Modifier.cardListRow(first: Boolean, last: Boolean): Modifier {
    val r = 28.dp
    val shape = RoundedCornerShape(topStart = if (first) r else 0.dp, topEnd = if (first) r else 0.dp,
        bottomStart = if (last) r else 0.dp, bottomEnd = if (last) r else 0.dp)
    val graphics = LocalGraphicsContext.current
    val shadow = remember(graphics) { graphics.shadowContext.createDropShadowPainter(RoundedCornerShape(r),
        Shadow(radius = 30.dp, color = Forge.ink0.copy(alpha = 0.06f), offset = DpOffset(0.dp, 10.dp))) }
    return this
        .drawBehind {
            // the shadow of a card that goes on above and below this row, cut to the row (and free at the card's own ends)
            val on = 90.dp.toPx(); val out = 44.dp.toPx()
            val top = if (first) 0f else -on
            val bottom = size.height + if (last) 0f else on
            clipRect(-out, if (first) -out else 0f, size.width + out, size.height + if (last) out else 0f) {
                translate(0f, top) { with(shadow) { draw(Size(size.width, bottom - top)) } }
            }
        }
        .background(Forge.surface, shape)
        .padding(start = 6.dp, end = 6.dp, top = if (first) 6.dp else 0.dp, bottom = if (last) 6.dp else 0.dp)
}

/** The three dots between the top of the list and the user's own row. */
@Composable
fun GapRow(first: Boolean = false, last: Boolean = false) {
    Row(Modifier.fillMaxWidth().cardListRow(first, last).height(22.dp).semantics { contentDescription = "Rows left out" },
        horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally), verticalAlignment = Alignment.CenterVertically) {
        repeat(3) { Box(Modifier.size(4.dp).clip(CircleShape).background(Forge.ink2)) }
    }
}

/**
 * A ranking row: the place, the name, the value on the right. The user's own row sits on a green tint and is bolder.
 * [trailing] is the compare mark or toggle.
 */
@Composable
fun RankingRow(
    rank: Int, name: String, nameNote: String?, value: String, mine: Boolean,
    first: Boolean, last: Boolean, onClick: () -> Unit,
    leading: (@Composable () -> Unit)? = null, trailing: (@Composable () -> Unit)? = null
) {
    Row(
        Modifier.fillMaxWidth().cardListRow(first, last).clip(RoundedCornerShape(22.dp))
            .background(if (mine) Forge.mint.copy(alpha = 0.14f) else Color.Transparent)
            .clickable(role = Role.Button, onClick = onClick).heightIn(min = 52.dp).padding(horizontal = 14.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        if (leading != null) { leading(); Spacer(Modifier.width(8.dp)) }
        Text("$rank", style = Kit.title(16f, if (mine) Forge.ink0 else Forge.ink1).copy(fontFeatureSettings = "tnum"), maxLines = 1,
            modifier = Modifier.widthIn(min = 28.dp))
        Spacer(Modifier.width(8.dp))
        val title: AnnotatedString = buildAnnotatedString {
            append(name)
            if (nameNote != null) withStyle(SpanStyle(color = Forge.ink1, fontWeight = FontWeight.Normal, fontSize = 14.sp)) { append("  $nameNote") }
        }
        Text(title, style = Kit.title(17f).copy(fontWeight = if (mine) FontWeight.SemiBold else FontWeight.Medium),
            maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
        Spacer(Modifier.width(10.dp))
        Text(value, style = Kit.title(17f).copy(fontFeatureSettings = "tnum"), textAlign = TextAlign.End, maxLines = 1,
            modifier = Modifier.widthIn(min = 56.dp))
        if (trailing != null) trailing()
    }
}

/**
 * "Your Galaxy A55 5G · #14 of 86 phones · Top 16%", white on green: only drawn when the loaded board holds this phone;
 * [rank] null draws the honest short line instead ([missing]), on a white card.
 */
@Composable
fun YourRankCard(name: String, rank: Int?, total: Int, unit: String, missing: String) {
    if (rank == null) {
        KitCard(gap = 2.dp) {
            Text("Your $name", style = Kit.title(17f), maxLines = 2)
            Text(missing, style = Kit.body(15f))
        }
        return
    }
    Row(
        Modifier.fillMaxWidth().dropShadow(Kit.cardShape, Shadow(radius = 28.dp, color = Forge.startBottom.copy(alpha = 0.22f), offset = DpOffset(0.dp, 12.dp)))
            .clip(Kit.cardShape).background(Brush.linearGradient(listOf(Forge.placeTop, Forge.placeBottom)))
            .heightIn(min = 92.dp).padding(horizontal = 20.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Column(Modifier.weight(1f)) {
            Text("Your $name", style = Kit.caption(15f, Forge.onTeal), maxLines = 2)
            @OptIn(ExperimentalLayoutApi::class) FlowRow(horizontalArrangement = Arrangement.spacedBy(7.dp),
                itemVerticalAlignment = Alignment.Bottom) {
                Text("#$rank", style = Kit.display(38f, Forge.onTeal, tracking = -0.03f))
                Text("of ${"%,d".format(total)} $unit", style = Kit.caption(16f, Forge.onTeal), modifier = Modifier.padding(bottom = 6.dp))
            }
        }
        if (total >= 5) {
            Spacer(Modifier.width(12.dp))
            // the loaded list's own share, never an estimate: rank ÷ the number of rows, rounded
            val top = (rank * 100.0 / total).let { Math.round(it).toInt().coerceIn(1, 100) }
            Text("Top $top%", style = Kit.title(15f, Forge.placeBottom), maxLines = 1,
                modifier = Modifier.clip(Kit.pill).background(Forge.surface).padding(horizontal = 15.dp, vertical = 9.dp))
        }
    }
}

/** The quiet "Filter" panel: search, then whatever narrows the board, in one card. */
@Composable
fun FilterPanel(content: @Composable ColumnScope.() -> Unit) = KitCard(gap = 12.dp, padding = 16.dp, content = content)
