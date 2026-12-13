package com.example.thermohammer.ui.screens

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.platform.LocalDensity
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
// The pieces of Rankings (Rankings.dc.html): rows with a score bar inside one rounded card, the "your phone" card, the
// "···" gap, and the quiet filter panel.
// ─────────────────────────────────────────────────────────────────────────────

/**
 * One row of a list that is drawn as a single card even though a lazy list lays it out row by row: a hairline between rows,
 * the card's border down both sides, rounded at the top of the first row and the bottom of the last.
 */
fun Modifier.cardListRow(first: Boolean, last: Boolean, fill: Color = Color.Transparent): Modifier = this
    .clip(RoundedCornerShape(topStart = if (first) 20.dp else 0.dp, topEnd = if (first) 20.dp else 0.dp,
        bottomStart = if (last) 20.dp else 0.dp, bottomEnd = if (last) 20.dp else 0.dp))
    .background(Forge.surface)
    .background(fill)
    .drawBehind {
        val r = 20.dp.toPx(); val sw = 1.dp.toPx(); val half = sw / 2
        val line = Forge.hairline
        val corner = CornerRadius(r - half)
        when {
            first && last -> drawRoundRect(line, Offset(half, half), Size(size.width - sw, size.height - sw), corner, Stroke(sw))
            first -> clipRect(0f, 0f, size.width, size.height) {
                drawRoundRect(line, Offset(half, half), Size(size.width - sw, size.height + 2 * r), corner, Stroke(sw))
            }
            last -> clipRect(0f, 0f, size.width, size.height) {
                drawRoundRect(line, Offset(half, -2 * r), Size(size.width - sw, size.height + 2 * r - half), corner, Stroke(sw))
            }
            else -> {
                drawLine(line, Offset(half, 0f), Offset(half, size.height), sw)
                drawLine(line, Offset(size.width - half, 0f), Offset(size.width - half, size.height), sw)
            }
        }
        if (!first) drawLine(Color.White.copy(alpha = 0.06f), Offset(sw, half), Offset(size.width - sw, half), sw)
    }

/** The "···" between the top of the list and the user's own row. */
@Composable
fun GapRow(first: Boolean = false, last: Boolean = false) {
    Box(Modifier.fillMaxWidth().cardListRow(first, last, Forge.tabBar).heightIn(min = 22.dp).semantics { contentDescription = "Rows left out" },
        contentAlignment = Alignment.Center) {
        Text("···", style = Kit.body(16f, Forge.ink2).copy(letterSpacing = androidx.compose.ui.unit.TextUnit.Unspecified), textAlign = TextAlign.Center)
    }
}

/**
 * A ranking row: rank, the name with a thin score bar under it, the value on the right in a column of fixed width so the
 * bars line up. [fill] is the share of the bar (0…1). The user's own row is mint. [extra] is the compare mark or toggle.
 */
@Composable
fun RankingRow(
    rank: Int, name: String, nameNote: String?, value: String, fill: Float, mine: Boolean,
    first: Boolean, last: Boolean, onClick: () -> Unit,
    leading: (@Composable () -> Unit)? = null, trailing: (@Composable () -> Unit)? = null, selectedBorder: Color? = null
) {
    val valueWidth = 76.dp * LocalDensity.current.fontScale.coerceIn(1f, 1.5f)
    Row(
        Modifier.fillMaxWidth().cardListRow(first, last, if (mine) Forge.teal.copy(alpha = 0.10f) else Color.Transparent)
            .clickable(role = Role.Button, onClick = onClick).heightIn(min = 56.dp).padding(start = 14.dp, end = 16.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        if (leading != null) { leading(); Spacer(Modifier.width(8.dp)) }
        Text("$rank", style = Kit.display(16f, if (mine) Forge.teal else Forge.ink2, tracking = 0f), maxLines = 1,
            modifier = Modifier.widthIn(min = 38.dp).padding(end = 4.dp))
        Column(Modifier.weight(1f).padding(vertical = 8.dp).padding(end = 14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            val title: AnnotatedString = buildAnnotatedString {
                append(name)
                if (nameNote != null) withStyle(SpanStyle(color = Forge.ink2, fontWeight = FontWeight.Normal, fontSize = 13.sp)) { append("  $nameNote") }
            }
            Text(title, style = Kit.body(16f, Forge.ink0).copy(fontWeight = if (mine) FontWeight.Bold else FontWeight.Medium),
                maxLines = 1, overflow = TextOverflow.Ellipsis)
            Box(Modifier.fillMaxWidth().height(4.dp).clip(RoundedCornerShape(2.dp)).background(Color.White.copy(alpha = 0.08f))) {
                Box(Modifier.fillMaxWidth(fill.coerceIn(0.02f, 1f)).height(4.dp).clip(RoundedCornerShape(2.dp))
                    .background(if (mine) Forge.teal else Forge.ink1.copy(alpha = 0.5f)))
            }
        }
        Text(value, style = Kit.display(17f, if (mine) Forge.teal else Forge.ink0, tracking = 0f), textAlign = TextAlign.End, maxLines = 1,
            modifier = Modifier.width(valueWidth))
        if (trailing != null) { Spacer(Modifier.width(8.dp)); trailing() }
    }
}

/**
 * "Your Galaxy A55 5G · #14 of 86 phones · Top 16%": only drawn when the loaded board holds this phone; [rank] null draws
 * the honest short line instead ([missing]).
 */
@Composable
fun YourRankCard(name: String, rank: Int?, total: Int, unit: String, missing: String) {
    val shape = Kit.cardShape
    Row(
        Modifier.fillMaxWidth().clip(shape).background(Forge.surface).border(1.dp, Forge.teal.copy(alpha = 0.28f), shape)
            .padding(horizontal = 16.dp, vertical = 14.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text("Your $name", style = Kit.caption(13f), maxLines = 2)
            if (rank != null) @OptIn(ExperimentalLayoutApi::class) FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp),
                itemVerticalAlignment = Alignment.Bottom) {
                Text("#$rank", style = Kit.display(34f, Forge.teal, tracking = 0f))
                Text("of ${"%,d".format(total)} $unit", style = Kit.body(15f), modifier = Modifier.padding(bottom = 4.dp))
            } else Text(missing, style = Kit.body(14f, Forge.ink1))
        }
        if (rank != null && total >= 5) {
            Spacer(Modifier.width(12.dp))
            // the loaded list's own share, never an estimate: rank ÷ the number of rows, rounded
            val top = (rank * 100.0 / total).let { Math.round(it).toInt().coerceIn(1, 100) }
            Text("Top $top%", style = Kit.title(14f, Forge.teal).copy(fontWeight = FontWeight.Bold), maxLines = 1,
                modifier = Modifier.clip(RoundedCornerShape(16.dp)).background(Forge.teal.copy(alpha = 0.12f)).padding(horizontal = 14.dp, vertical = 7.dp))
        }
    }
}

/** The quiet "Filter" panel: search, then whatever narrows the board, in one card. */
@Composable
fun FilterPanel(content: @Composable ColumnScope.() -> Unit) = KitCard(gap = 12.dp, padding = 14.dp, content = content)
