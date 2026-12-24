package com.example.thermohammer.ui.overlays

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.example.thermohammer.data.BenchmarkComparison
import com.example.thermohammer.data.CompareWords
import com.example.thermohammer.data.ComparedGroup
import com.example.thermohammer.data.ComparedRow
import com.example.thermohammer.data.ComparedSection
import com.example.thermohammer.data.Duel
import com.example.thermohammer.data.Fmt
import com.example.thermohammer.data.Lead
import com.example.thermohammer.data.deviceDisplayName
import com.example.thermohammer.network.ApiClient
import com.example.thermohammer.network.BenchmarkDetailDto
import com.example.thermohammer.network.BenchmarkDto
import com.example.thermohammer.ui.kit.*
import com.example.thermohammer.ui.share.sectionColor
import com.example.thermohammer.ui.theme.Forge
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope

/** The two sides of a comparison (polish B1/B2): run A teal #3DE8C2, run B ice #5BC8FF. Also the Rankings' pick marks. */
val CompareA: Color get() = Forge.teal
val CompareB: Color get() = Forge.ice

private fun sideColor(lead: Lead): Color = when (lead) { Lead.A -> CompareA; Lead.B -> CompareB; else -> Forge.ink1 }

private fun platformLabel(os: Int, version: String): String = "${when (os) { 2 -> "Android"; 3 -> "macOS"; 4 -> "Windows"; else -> "iOS" }} $version"

/** A section's plain name (Processor, Memory, Graphics, Everyday, AI); one the app doesn't know keeps the server's title. */
private fun sectionName(s: ComparedSection): String = sectionLabel(s.code).takeIf { it != s.code || s.code == "AI" } ?: s.title

/**
 * Two leaderboard runs head to head (polish B1): both runs on top (colour dot, model, OS, score, verified), one verdict line,
 * the five sections as bars that grow from the centre toward whoever leads, each opening into its tests' numbers, and the
 * facts of both runs. [a] and [b] are board entries; their full runs are loaded here. Swap and Close at the bottom.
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
    val (wordA, wordB) = CompareWords.sides(nameA, nameB)

    KitScreen(
        title = "Compare", onClose = onDismiss, closeIcon = KitIcons.close, closeLabel = "Close",
        bottom = {
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                SecondaryAction("Swap", { swapped = !swapped }, Modifier.weight(1f), height = 60.dp)
                PrimaryAction("Close", onDismiss, Modifier.weight(1f))
            }
        }
    ) {
        // the two runs, A left and B right; the board's own figures until both full runs are in
        Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            SideCard(entryA, shownRankA, comparison?.a, CompareA, "A", Modifier.weight(1f).fillMaxHeight())
            SideCard(entryB, shownRankB, comparison?.b, CompareB, "B", Modifier.weight(1f).fillMaxHeight())
        }

        when {
            comparison != null -> {
                Text(comparison.overall(nameA, nameB), style = Kit.h1(26f), modifier = Modifier.semantics { heading() })
                KitCard(padding = 20.dp, gap = 0.dp) {
                    Row(Modifier.fillMaxWidth().padding(bottom = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                        Eyebrow("By section", Modifier.weight(1f))
                        val all = comparison.sections.map { it.key }.toSet()
                        if (comparison.sections.any { it.groups.isNotEmpty() }) TextLink(if (open.containsAll(all)) "Close all" else "Open all",
                            { open = if (open.containsAll(all)) emptySet() else all })
                    }
                    comparison.sections.forEachIndexed { i, s ->
                        if (i > 0) RowDivider(0.dp)
                        SectionRow(s, wordA, wordB, s.key in open) { open = if (s.key in open) open - s.key else open + s.key }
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
                CircularProgressIndicator(Modifier.size(20.dp), color = Forge.mint, strokeWidth = 2.dp)
                Spacer(Modifier.width(10.dp))
                Text("Loading both runs…", style = Kit.body(14f))
            }
        }
    }
}

/**
 * One run on top: its colour dot, model, OS (and place on the board), the score, and "Verified" — every benchmark on the
 * board is a verified run (the server drops a run from it, 404, once it isn't). [d] is null while the full run loads.
 */
@Composable
private fun SideCard(e: BenchmarkDto, rank: Int, d: BenchmarkDetailDto?, color: Color, letter: String, modifier: Modifier) {
    val name = deviceDisplayName(e.deviceManufacturer, e.deviceModel)
    val os = platformLabel(d?.os ?: e.os, d?.osVersion ?: e.osVersion)
    val total = d?.totalScore ?: e.totalScore
    Column(
        modifier.softCard().padding(16.dp).semantics(mergeDescendants = true) {},
        verticalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            SectionDot(color, 10.dp)
            Spacer(Modifier.width(8.dp))
            Text("Run $letter", style = Kit.caption(14f, Forge.ink1))
        }
        Text(name, style = Kit.title(17f))
        Text(listOfNotNull(os, if (rank > 0) "#$rank" else null).joinToString(" · "), style = Kit.body(14f))
        Spacer(Modifier.weight(1f))
        Spacer(Modifier.height(8.dp))
        Text(Fmt.int(total), style = Kit.display(30f, tracking = -0.03f), maxLines = 1)
        Text("points", style = Kit.body(12f))
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 4.dp)) {
            KitIcon(KitIcons.check, Forge.teal, 14.dp)
            Spacer(Modifier.width(4.dp))
            Text("Verified", style = Kit.caption(14f, Forge.teal))
        }
    }
}

/**
 * One section: its dot and plain name, A's score, a bar from the centre toward the leader in the leader's colour with
 * "+N%", B's score. A side without the section shows "—" and there is no bar. Tapping opens the section's tests.
 */
@Composable
private fun SectionRow(s: ComparedSection, wordA: String, wordB: String, open: Boolean, onToggle: () -> Unit) {
    val lead = s.lead
    val name = sectionName(s)
    val said = buildString {
        append("$name: $wordA ${s.scoreA?.let { Fmt.int(it) } ?: "none"}, $wordB ${s.scoreB?.let { Fmt.int(it) } ?: "none"}")
        when (lead.side) {
            Lead.A -> append(", $wordA ahead by ${lead.pct}%")
            Lead.B -> append(", $wordB ahead by ${lead.pct}%")
            Lead.EVEN -> append(", even")
            Lead.NONE -> {}
        }
    }
    val canOpen = s.groups.isNotEmpty()
    Column(
        Modifier.fillMaxWidth()
            .then(if (canOpen) Modifier.clickable(role = Role.Button, onClickLabel = if (open) "Close $name" else "Open $name", onClick = onToggle)
                else Modifier)
            .padding(vertical = 12.dp)
    ) {
        Row(Modifier.clearAndSetSemantics { contentDescription = said }, verticalAlignment = Alignment.CenterVertically) {
            SectionDot(sectionColor(s.code))
            Spacer(Modifier.width(8.dp))
            Text(name, style = Kit.title(16f), modifier = Modifier.weight(1f))
            if (canOpen) KitIcon(KitIcons.chevron, Forge.ink2, 16.dp, Modifier.graphicsLayer { rotationZ = if (open) 90f else 0f })
        }
        Spacer(Modifier.height(6.dp))
        Row(Modifier.clearAndSetSemantics {}, verticalAlignment = Alignment.CenterVertically) {
            ScoreText(s.scoreA, lead.side == Lead.A, lead.side == Lead.B, TextAlign.Start, Modifier.width(60.dp))
            LeadBar(lead, Modifier.weight(1f).height(22.dp))
            ScoreText(s.scoreB, lead.side == Lead.B, lead.side == Lead.A, TextAlign.End, Modifier.width(60.dp))
        }
        if (open) for (g in s.groups) GroupRows(g)
    }
}

@Composable
private fun ScoreText(score: Int?, leads: Boolean, trails: Boolean, align: TextAlign, modifier: Modifier) =
    Text(score?.let { Fmt.int(it) } ?: "—", style = Kit.mono(15f, if (trails) Forge.ink1 else Forge.ink0, if (leads) FontWeight.Bold else FontWeight.Medium),
        textAlign = align, maxLines = 1, modifier = modifier)

/**
 * The centre line, and the leader's bar growing from it toward the leader's side, "+N%" at its tip. A square-root scale
 * (+50 % fills a side) so the usual few-percent leads still read as bars rather than dots.
 */
@Composable
private fun LeadBar(lead: CompareWords.SectionLead, modifier: Modifier) {
    val grow = remember { Animatable(0f) }
    val target = kotlin.math.sqrt((lead.pct ?: 0) / 50f).coerceIn(0.12f, 1f)
    LaunchedEffect(lead) { grow.animateTo(target, tween(600, easing = FastOutSlowInEasing)) }
    BoxWithConstraints(modifier) {
        val half = maxWidth / 2
        // room for "+102%" at the text size in use, and never more than most of its half
        val label = (54.dp * androidx.compose.ui.platform.LocalDensity.current.fontScale.coerceIn(1f, 1.4f)).coerceAtMost(half * 0.8f)
        val bar = ((half - label) * grow.value).coerceAtLeast(2.dp)
        Box(Modifier.align(Alignment.Center).width(1.dp).fillMaxHeight().background(Forge.hair2))
        val color = sideColor(lead.side)
        val shape = RoundedCornerShape(4.dp)
        when (lead.side) {
            Lead.A -> Row(Modifier.align(Alignment.CenterStart).offset(x = half - bar - label).width(label + bar),
                verticalAlignment = Alignment.CenterVertically) {
                Text(lead.text ?: "", style = Kit.mono(11f, color, FontWeight.Bold), textAlign = TextAlign.End, maxLines = 1,
                    modifier = Modifier.width(label).padding(end = 5.dp))
                Box(Modifier.width(bar).height(8.dp).clip(shape).background(color))
            }
            Lead.B -> Row(Modifier.align(Alignment.CenterStart).offset(x = half).width(label + bar),
                verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.width(bar).height(8.dp).clip(shape).background(color))
                Text(lead.text ?: "", style = Kit.mono(11f, color, FontWeight.Bold), maxLines = 1, modifier = Modifier.padding(start = 5.dp))
            }
            Lead.EVEN -> Text("even", style = Kit.mono(11f, Forge.ink2), modifier = Modifier.align(Alignment.Center)
                .background(Forge.surface).padding(horizontal = 4.dp))
            Lead.NONE -> {}
        }
    }
}

/** An opened section's test: its points on both sides, then each measurement, the better one with its "+N%". */
@Composable
private fun GroupRows(g: ComparedGroup) {
    Column(Modifier.fillMaxWidth().padding(top = 12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(g.pointsA?.let { Fmt.int(it) } ?: "", style = Kit.mono(12f, pointsColor(g.duel, Lead.A), FontWeight.Bold),
                modifier = Modifier.weight(1f))
            Text(g.title, style = Kit.title(13f), textAlign = TextAlign.Center, modifier = Modifier.weight(1.6f))
            Text(g.pointsB?.let { Fmt.int(it) } ?: "", style = Kit.mono(12f, pointsColor(g.duel, Lead.B), FontWeight.Bold),
                textAlign = TextAlign.End, modifier = Modifier.weight(1f))
        }
        for (r in g.rows) MeasureRow(r)
    }
}

private fun pointsColor(duel: Duel, side: Lead): Color = when {
    duel.winner == side -> sideColor(side)
    duel.winner == Lead.A || duel.winner == Lead.B -> Forge.ink2
    else -> Forge.ink1
}

@Composable
private fun MeasureRow(r: ComparedRow) {
    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(Forge.inset).padding(horizontal = 12.dp, vertical = 9.dp)) {
        Text(r.label, style = Kit.body(14f, Forge.ink1), textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth())
        Row(verticalAlignment = Alignment.Top) {
            ValueText(r.a, r.duel, Lead.A, Modifier.weight(1f))
            Spacer(Modifier.width(10.dp))
            ValueText(r.b, r.duel, Lead.B, Modifier.weight(1f))
        }
    }
}

@Composable
private fun ValueText(text: String?, duel: Duel, side: Lead, modifier: Modifier) {
    val won = duel.winner == side
    val lost = (duel.winner == Lead.A || duel.winner == Lead.B) && !won
    val lead = if (won) CompareWords.advantage(duel.advantage) else null
    val value = Fmt.thin(text ?: "—")
    Text(
        if (lead == null) value else if (side == Lead.A) "$value  $lead" else "$lead  $value",
        style = Kit.mono(12f, when { won -> sideColor(side); lost -> Forge.ink1; else -> Forge.ink0 }, if (won) FontWeight.Bold else FontWeight.Normal),
        textAlign = if (side == Lead.B) TextAlign.End else TextAlign.Start,
        modifier = modifier
    )
}

/** The rest of what the board knows of both runs, label above, A left and B right. */
@Composable
private fun Facts(ea: BenchmarkDto, da: BenchmarkDetailDto, eb: BenchmarkDto, db: BenchmarkDetailDto) {
    val facts = listOf(
        "Chip" to (da.socModel to db.socModel),
        "Graphics chip" to (da.gpuName to db.gpuName),
        "System" to (platformLabel(da.os, da.osVersion) to platformLabel(db.os, db.osVersion)),
        "Build" to (da.osBuild to db.osBuild),
        "App version" to (da.appVersion to db.appVersion),
        "Run date" to (da.createdAt.take(10) to db.createdAt.take(10)),
        "Runs on the board" to (Fmt.int(ea.runs) to Fmt.int(eb.runs)),
    )
    KitCard(padding = 20.dp, gap = 0.dp) {
        Row(Modifier.fillMaxWidth().padding(bottom = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            SectionDot(CompareA, 10.dp)
            Text("About the two runs", style = Kit.title(16f), textAlign = TextAlign.Center, modifier = Modifier.weight(1f))
            SectionDot(CompareB, 10.dp)
        }
        facts.forEachIndexed { i, (label, values) ->
            if (i > 0) RowDivider(0.dp)
            Column(Modifier.fillMaxWidth().padding(vertical = 8.dp).semantics(mergeDescendants = true) {}) {
                Text(label, style = Kit.body(14f, Forge.ink1), textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth())
                Row {
                    Text(values.first ?: "—", style = Kit.mono(12f, Forge.ink0), modifier = Modifier.weight(1f))
                    Spacer(Modifier.width(10.dp))
                    Text(values.second ?: "—", style = Kit.mono(12f, Forge.ink0), textAlign = TextAlign.End, modifier = Modifier.weight(1f))
                }
            }
        }
    }
}
