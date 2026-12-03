package com.example.thermohammer.ui.overlays

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.example.thermohammer.data.BenchmarkComparison
import com.example.thermohammer.data.ComparedGroup
import com.example.thermohammer.data.ComparedRow
import com.example.thermohammer.data.ComparedSection
import com.example.thermohammer.data.Duel
import com.example.thermohammer.data.Lead
import com.example.thermohammer.data.advantageText
import com.example.thermohammer.data.deviceDisplayName
import com.example.thermohammer.network.ApiClient
import com.example.thermohammer.network.BenchmarkDetailDto
import com.example.thermohammer.network.BenchmarkDto
import com.example.thermohammer.ui.kit.*
import com.example.thermohammer.ui.theme.Forge
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

/** The two sides of a comparison: cyan and amber, the pair the Windows app's run comparison uses too. */
val CompareA = Color(0xFF00E6FF)
val CompareB = Color(0xFFFFAB00)

private fun leadColor(lead: Lead): Color = when (lead) { Lead.A -> CompareA; Lead.B -> CompareB; else -> Forge.ink1 }

private fun shortTitle(s: ComparedSection): String = when (s.key) {
    "cpu" -> "CPU"; "mem" -> "MEM"; "gpu" -> "GPU"; "ux" -> "UX"; "ai" -> "AI"; else -> s.title
}

/** Each section's accent, as on the result screen (by its short name). */
private fun accentOf(s: ComparedSection): Color = com.example.thermohammer.ui.share.sectionColor(shortTitle(s))

private fun platformLabel(os: Int, version: String): String = "${when (os) { 2 -> "Android"; 3 -> "macOS"; 4 -> "Windows"; else -> "iOS" }} $version"

/**
 * Two leaderboard runs head to head: who leads overall and by how much, the shape of both across the five sections, every
 * section as mirrored bars that open into each test's numbers (the better one lit in its side's colour, with its lead
 * written next to it), and the facts of both devices. [a] and [b] are board entries; their full runs are loaded here.
 */
@Composable
fun BenchmarkCompareOverlay(a: BenchmarkDto, rankA: Int, b: BenchmarkDto, rankB: Int, online: Boolean, onDismiss: () -> Unit) {
    var swapped by remember { mutableStateOf(false) }
    var details by remember(a.id, b.id) { mutableStateOf<Pair<BenchmarkDetailDto, BenchmarkDetailDto>?>(null) }
    var error by remember(a.id, b.id) { mutableStateOf<String?>(null) }
    var attempt by remember { mutableIntStateOf(0) }
    LaunchedEffect(a.id, b.id, attempt, online) {
        if (details != null) return@LaunchedEffect
        error = null
        if (!online) { error = "Offline"; return@LaunchedEffect }
        error = try {
            coroutineScope {
                val da = async { ApiClient.api.fetchBenchmarkDetail(a.id) }
                val db = async { ApiClient.api.fetchBenchmarkDetail(b.id) }
                details = da.await() to db.await()
            }
            null
        } catch (e: CancellationException) {
            throw e
        } catch (e: retrofit2.HttpException) {
            if (e.code() == 404) "One of these runs is no longer on the board" else "Server error ${e.code()}"
        } catch (e: Exception) {
            e.message ?: "Couldn't load the two runs"
        }
    }

    val entryA = if (swapped) b else a
    val entryB = if (swapped) a else b
    val shownRankA = if (swapped) rankB else rankA
    val shownRankB = if (swapped) rankA else rankB
    val comparison = remember(details, swapped) {
        details?.let { (da, db) -> if (swapped) BenchmarkComparison.of(db, da) else BenchmarkComparison.of(da, db) }
    }
    var open by remember { mutableStateOf(setOf<String>()) }
    val nameA = deviceDisplayName(entryA.deviceManufacturer, entryA.deviceModel)
    val nameB = deviceDisplayName(entryB.deviceManufacturer, entryB.deviceModel)

    KitScreen(
        title = "Compare", onClose = onDismiss, closeIcon = KitIcons.close, closeLabel = "Close",
        action = { IconAction(KitIcons.compare, "Swap the two phones", { swapped = !swapped }) }
    ) {
        // which colour is which, always in view
        Row(verticalAlignment = Alignment.CenterVertically) {
            LegendName(nameA, 'A', CompareA, Modifier.weight(1f), end = false)
            Text("vs", style = Kit.mono(11f, Forge.ink2), modifier = Modifier.padding(horizontal = 8.dp))
            LegendName(nameB, 'B', CompareB, Modifier.weight(1f), end = true)
        }

        when {
            comparison != null -> {
                Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    DeviceCard(entryA, shownRankA, comparison.a, 'A', CompareA, Modifier.weight(1f).fillMaxHeight())
                    DeviceCard(entryB, shownRankB, comparison.b, 'B', CompareB, Modifier.weight(1f).fillMaxHeight())
                }
                Verdict(comparison, nameA, nameB)
                KitCard(gap = 4.dp) {
                    Text("Profile", style = Kit.title(15f))
                    Text("Each axis: the better of the two reaches the edge.", style = Kit.body(13f))
                    RadarChart(comparison.sections, Modifier.fillMaxWidth().height(250.dp).padding(top = 4.dp).semantics {
                        contentDescription = "Section profile. " + comparison.sections.joinToString("; ") { s ->
                            "${shortTitle(s)}: A ${s.scoreA?.let { "%,d".format(it) } ?: "none"}, " +
                                "B ${s.scoreB?.let { "%,d".format(it) } ?: "none"}" + leadWords(s.duel)
                        }
                    })
                }
                Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 4.dp)) {
                    Eyebrow("Section by section", Modifier.weight(1f))
                    val all = comparison.sections.map { it.key }.toSet()
                    TextLink(if (open.containsAll(all)) "Close all" else "Open all",
                        { open = if (open.containsAll(all)) emptySet() else all })
                }
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    for (s in comparison.sections) {
                        SectionDuel(s, s.key in open) { open = if (s.key in open) open - s.key else open + s.key }
                    }
                }
                Facts(entryA, comparison.a, entryB, comparison.b)
            }
            error != null -> KitCard {
                Text(if (error == "Offline") "You're offline" else "Couldn't load the two runs", style = Kit.title(15f))
                Text(if (error == "Offline") "Turn on Wi-Fi or mobile data to compare them." else error ?: "",
                    style = Kit.body(14f))
                SmallAction("Retry", { attempt++ })
            }
            else -> Row(Modifier.fillMaxWidth().padding(vertical = 32.dp), horizontalArrangement = Arrangement.Center,
                verticalAlignment = Alignment.CenterVertically) {
                CircularProgressIndicator(Modifier.size(18.dp), color = Forge.teal, strokeWidth = 2.dp)
                Spacer(Modifier.width(10.dp))
                Text("Loading both runs…", style = Kit.body(14f))
            }
        }
    }
}

/** ", A ahead by 12%" / ", even" — what the colours show, in words (for the chart's description). */
private fun leadWords(duel: Duel): String = when (duel.winner) {
    Lead.A -> ", A ahead" + (duel.advantage?.let { " by ${advantageText(it).removePrefix("+")}" } ?: "")
    Lead.B -> ", B ahead" + (duel.advantage?.let { " by ${advantageText(it).removePrefix("+")}" } ?: "")
    Lead.EVEN -> ", even"
    Lead.NONE -> ""
}

/** The side's letter on its colour: the letter says which is which, so the colour never stands alone. */
@Composable
private fun LetterBadge(letter: Char, color: Color, size: Dp = 22.dp) {
    Box(Modifier.size(size).clip(CircleShape).background(color), contentAlignment = Alignment.Center) {
        Text("$letter", style = Kit.mono(11f, Forge.bg, FontWeight.Bold))
    }
}

@Composable
private fun LegendName(name: String, letter: Char, color: Color, modifier: Modifier, end: Boolean) {
    Row(modifier, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = if (end) Arrangement.End else Arrangement.Start) {
        if (!end) LetterBadge(letter, color, 20.dp)
        Text(name, style = Kit.title(14f), maxLines = 1, overflow = TextOverflow.Ellipsis,
            modifier = Modifier.padding(horizontal = 8.dp).weight(1f, fill = false))
        if (end) LetterBadge(letter, color, 20.dp)
    }
}

@Composable
private fun DeviceCard(e: BenchmarkDto, rank: Int, d: BenchmarkDetailDto, letter: Char, color: Color, modifier: Modifier) {
    val shape = RoundedCornerShape(18.dp)
    Column(
        modifier.clip(shape).background(Forge.surface).border(1.dp, color.copy(alpha = 0.45f), shape).padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(3.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            LetterBadge(letter, color)
            Spacer(Modifier.weight(1f))
            if (rank > 0) Text("#$rank", style = Kit.mono(13f, Forge.ink1, FontWeight.Bold))
        }
        Spacer(Modifier.height(5.dp))
        Text(deviceDisplayName(e.deviceManufacturer, e.deviceModel), style = Kit.title(15f), maxLines = 2,
            overflow = TextOverflow.Ellipsis)
        Text(listOfNotNull(d.socModel ?: e.socModel, d.gpuName ?: e.gpuName).joinToString(" · "), style = Kit.mono(11f, Forge.ink2),
            maxLines = 2, overflow = TextOverflow.Ellipsis)
        Text(platformLabel(d.os, d.osVersion), style = Kit.mono(11f, Forge.ink2), maxLines = 1)
        Spacer(Modifier.weight(1f))
        Spacer(Modifier.height(6.dp))
        Text("%,d".format(d.totalScore), style = Kit.mono(22f, Forge.ink0, FontWeight.Bold))
        Text("points", style = Kit.body(12f))
    }
}

@Composable
private fun Verdict(c: BenchmarkComparison, nameA: String, nameB: String) {
    val split = remember { Animatable(0.5f) }
    LaunchedEffect(c.totalShareA) { split.animateTo(c.totalShareA, tween(800, easing = FastOutSlowInEasing)) }
    KitCard(gap = 6.dp) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            if (c.total.winner == Lead.A || c.total.winner == Lead.B) {
                LetterBadge(if (c.total.winner == Lead.A) 'A' else 'B', leadColor(c.total.winner))
                Spacer(Modifier.width(10.dp))
            }
            Text(c.headline(nameA, nameB), style = Kit.title(17f), modifier = Modifier.weight(1f))
        }
        Text(c.sectionsLine(), style = Kit.body(13f))
        Spacer(Modifier.height(6.dp))
        val shareA = (c.totalShareA * 100).toInt()
        Row(
            Modifier.fillMaxWidth().height(10.dp).clip(RoundedCornerShape(5.dp)).semantics {
                contentDescription = "Share of both totals: A $shareA%, B ${100 - shareA}%"
            }
        ) {
            val f = split.value.coerceIn(0.02f, 0.98f)
            Box(Modifier.weight(f).fillMaxHeight().background(CompareA))
            Spacer(Modifier.width(2.dp).fillMaxHeight().background(Forge.surface))
            Box(Modifier.weight(1f - f).fillMaxHeight().background(CompareB))
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("A %,d".format(c.a.totalScore), style = Kit.mono(12f, Forge.ink0, FontWeight.Bold))
            Spacer(Modifier.weight(1f))
            Text("share of both totals", style = Kit.body(12f))
            Spacer(Modifier.weight(1f))
            Text("%,d B".format(c.b.totalScore), style = Kit.mono(12f, Forge.ink0, FontWeight.Bold))
        }
    }
}

/** A hexagon of the sections: each axis scaled so the better of the two touches the edge, A over B. */
@Composable
private fun RadarChart(sections: List<ComparedSection>, modifier: Modifier) {
    val measurer = rememberTextMeasurer()
    val reveal = remember { Animatable(0f) }
    LaunchedEffect(sections) { reveal.snapTo(0f); reveal.animateTo(1f, tween(900, easing = FastOutSlowInEasing)) }
    val grid = Forge.ink0
    Canvas(modifier) {
        val n = sections.size
        if (n < 3) return@Canvas
        val c = center
        val radius = size.minDimension / 2f * 0.72f
        fun at(i: Int, f: Float): Offset {
            val angle = -PI / 2 + 2 * PI * i / n
            return Offset(c.x + (cos(angle) * radius * f).toFloat(), c.y + (sin(angle) * radius * f).toFloat())
        }
        fun ring(f: Float) = Path().apply { for (i in 0 until n) { val p = at(i, f); if (i == 0) moveTo(p.x, p.y) else lineTo(p.x, p.y) }; close() }
        for (level in 1..4) drawPath(ring(level / 4f), grid.copy(alpha = if (level == 4) 0.16f else 0.06f), style = Stroke(1.dp.toPx()))
        for (i in 0 until n) drawLine(grid.copy(alpha = 0.07f), c, at(i, 1f), 1.dp.toPx())

        fun shape(shares: List<Float>, color: Color) {
            val path = Path().apply {
                shares.forEachIndexed { i, s -> val p = at(i, s * reveal.value); if (i == 0) moveTo(p.x, p.y) else lineTo(p.x, p.y) }
                close()
            }
            drawPath(path, color.copy(alpha = 0.16f))
            drawPath(path, color, style = Stroke(2.dp.toPx(), join = StrokeJoin.Round))
            shares.forEachIndexed { i, s -> drawCircle(color, 3.dp.toPx(), at(i, s * reveal.value)) }
        }
        shape(sections.map { it.shareB }, CompareB)
        shape(sections.map { it.shareA }, CompareA)

        sections.forEachIndexed { i, s ->
            val layout = measurer.measure(AnnotatedString(shortTitle(s)), Kit.mono(11f, leadColor(s.duel.winner), FontWeight.Bold))
            val p = at(i, 1.2f)
            drawText(layout, topLeft = Offset(p.x - layout.size.width / 2f, p.y - layout.size.height / 2f))
        }
    }
}

/** One side's half of a mirrored bar: A grows from the middle to the left, B to the right. */
@Composable
private fun HalfBar(share: Float, color: Color, strong: Boolean, towardStart: Boolean, height: Dp, modifier: Modifier) {
    val grow = remember { Animatable(0f) }
    LaunchedEffect(share) { grow.animateTo(share.coerceIn(0f, 1f), tween(700, easing = FastOutSlowInEasing)) }
    Box(modifier.height(height).clip(RoundedCornerShape(height / 2)).background(Color.White.copy(alpha = 0.08f))) {
        Box(
            Modifier.fillMaxHeight().fillMaxWidth(grow.value).align(if (towardStart) Alignment.CenterEnd else Alignment.CenterStart)
                .clip(RoundedCornerShape(height / 2)).background(color.copy(alpha = if (strong) 1f else 0.4f))
        )
    }
}

private fun strong(duel: Duel, side: Lead) = duel.winner == side || duel.winner == Lead.EVEN

@Composable
private fun SectionDuel(s: ComparedSection, open: Boolean, onToggle: () -> Unit) {
    val accent = accentOf(s)
    val shape = RoundedCornerShape(16.dp)
    Column(
        Modifier.fillMaxWidth().clip(shape).background(Forge.surface)
            .border(1.dp, if (open) accent.copy(alpha = 0.45f) else Forge.hairline, shape)
            .clickable(role = Role.Button, onClickLabel = if (open) "Close ${shortTitle(s)}" else "Open ${shortTitle(s)}", onClick = onToggle)
            .padding(horizontal = 12.dp, vertical = 12.dp)
    ) {
        Row(Modifier.heightIn(min = 32.dp), verticalAlignment = Alignment.CenterVertically) {
            ScoreCell(s.scoreA, s.duel, Lead.A, Modifier.width(64.dp))
            HalfBar(s.shareA, CompareA, strong(s.duel, Lead.A), towardStart = true, height = 8.dp, modifier = Modifier.weight(1f))
            Row(Modifier.width(70.dp), horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically) {
                SectionDot(accent)
                Spacer(Modifier.width(5.dp))
                Text(shortTitle(s), style = Kit.title(13f))
                KitIcon(KitIcons.chevron, Forge.ink2, 14.dp, Modifier.graphicsLayer { rotationZ = if (open) 90f else 0f })
            }
            HalfBar(s.shareB, CompareB, strong(s.duel, Lead.B), towardStart = false, height = 8.dp, modifier = Modifier.weight(1f))
            ScoreCell(s.scoreB, s.duel, Lead.B, Modifier.width(64.dp))
        }
        if (open) {
            Spacer(Modifier.height(4.dp))
            for (g in s.groups) GroupDuel(g)
        }
    }
}

@Composable
private fun ScoreCell(score: Int?, duel: Duel, side: Lead, modifier: Modifier) {
    val won = duel.winner == side
    val lost = (duel.winner == Lead.A || duel.winner == Lead.B) && !won
    val end = side == Lead.B
    Column(modifier, horizontalAlignment = if (end) Alignment.End else Alignment.Start) {
        Text(score?.let { "%,d".format(it) } ?: "—",
            style = Kit.mono(13f, when { won -> leadColor(side); lost -> Forge.ink2; else -> Forge.ink0 }, FontWeight.Bold))
        val note = when {
            won -> duel.advantage?.let { advantageText(it) } ?: "ahead"
            duel.winner == Lead.EVEN -> "even"
            else -> null
        }
        Text(note ?: " ", style = Kit.mono(10f, if (won) leadColor(side) else Forge.ink2))
    }
}

@Composable
private fun GroupDuel(g: ComparedGroup) {
    Column(Modifier.fillMaxWidth().padding(top = 12.dp)) {
        RowDivider()
        Spacer(Modifier.height(10.dp))
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(g.pointsA?.let { "%,d".format(it) } ?: "", style = Kit.mono(12f, pointsColor(g.duel, Lead.A), FontWeight.Bold),
                modifier = Modifier.weight(1f))
            Text(g.title, style = Kit.title(13f), textAlign = TextAlign.Center, modifier = Modifier.weight(1.6f), maxLines = 2)
            Text(g.pointsB?.let { "%,d".format(it) } ?: "", style = Kit.mono(12f, pointsColor(g.duel, Lead.B), FontWeight.Bold)
                .copy(textAlign = TextAlign.End), modifier = Modifier.weight(1f))
        }
        if (g.pointsA != null || g.pointsB != null) {
            Row(Modifier.padding(top = 4.dp, bottom = 2.dp)) {
                HalfBar(g.shareA, CompareA, strong(g.duel, Lead.A), towardStart = true, height = 4.dp, modifier = Modifier.weight(1f))
                Spacer(Modifier.width(6.dp))
                HalfBar(g.shareB, CompareB, strong(g.duel, Lead.B), towardStart = false, height = 4.dp, modifier = Modifier.weight(1f))
            }
        }
        for (r in g.rows) RowDuel(r)
    }
}

private fun pointsColor(duel: Duel, side: Lead): Color = when {
    duel.winner == side -> leadColor(side)
    duel.winner == Lead.A || duel.winner == Lead.B -> Forge.ink2
    else -> Forge.ink1
}

@Composable
private fun RowDuel(r: ComparedRow) {
    Column(Modifier.fillMaxWidth().padding(top = 8.dp)) {
        Text(r.label, style = Kit.body(12f, Forge.ink2), textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth())
        Row(verticalAlignment = Alignment.Top) {
            ValueCell(r.a, r.duel, Lead.A, Modifier.weight(1f))
            Spacer(Modifier.width(10.dp))
            ValueCell(r.b, r.duel, Lead.B, Modifier.weight(1f))
        }
    }
}

@Composable
private fun ValueCell(text: String?, duel: Duel, side: Lead, modifier: Modifier) {
    val won = duel.winner == side
    val lost = (duel.winner == Lead.A || duel.winner == Lead.B) && !won
    val color = when { won -> leadColor(side); lost -> Forge.ink2; else -> Forge.ink0 }
    Text(
        buildAnnotatedString {
            append(text ?: "—")
            if (won) duel.advantage?.let { withStyle(SpanStyle(fontSize = 10.sp)) { append("  " + advantageText(it)) } }
        },
        style = Kit.mono(12f, color, if (won) FontWeight.Bold else FontWeight.Normal)
            .copy(textAlign = if (side == Lead.B) TextAlign.End else TextAlign.Start),
        modifier = modifier
    )
}

@Composable
private fun Facts(ea: BenchmarkDto, da: BenchmarkDetailDto, eb: BenchmarkDto, db: BenchmarkDetailDto) {
    val facts = listOf(
        "Chip" to (da.socModel to db.socModel),
        "GPU" to (da.gpuName to db.gpuName),
        "System" to (platformLabel(da.os, da.osVersion) to platformLabel(db.os, db.osVersion)),
        "Build" to (da.osBuild to db.osBuild),
        "App" to (da.appVersion to db.appVersion),
        "Run date" to (da.createdAt.take(10) to db.createdAt.take(10)),
        "Runs on the board" to ("${ea.runs}" to "${eb.runs}"),
    )
    KitCard(gap = 0.dp) {
        Row(Modifier.fillMaxWidth().padding(bottom = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            LetterBadge('A', CompareA, 18.dp)
            Text("Devices", style = Kit.title(15f), textAlign = TextAlign.Center, modifier = Modifier.weight(1f))
            LetterBadge('B', CompareB, 18.dp)
        }
        facts.forEachIndexed { i, (label, values) ->
            if (i > 0) RowDivider()
            Column(Modifier.fillMaxWidth().padding(vertical = 8.dp)) {
                Text(label, style = Kit.body(12f, Forge.ink2), textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth())
                Row {
                    Text(values.first ?: "—", style = Kit.mono(12f, Forge.ink0), modifier = Modifier.weight(1f))
                    Spacer(Modifier.width(10.dp))
                    Text(values.second ?: "—", style = Kit.mono(12f, Forge.ink0).copy(textAlign = TextAlign.End), modifier = Modifier.weight(1f))
                }
            }
        }
    }
}
