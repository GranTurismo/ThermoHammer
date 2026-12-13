package com.example.thermohammer.ui.screens

import com.example.thermohammer.data.fmt
import android.text.format.DateUtils
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.example.thermohammer.R
import com.example.thermohammer.data.BenchmarkRecord
import com.example.thermohammer.data.BenchmarkUpdateImpact
import com.example.thermohammer.data.ReadyLine
import com.example.thermohammer.data.RunRecord
import com.example.thermohammer.data.UpdateImpact
import com.example.thermohammer.data.Verdict
import com.example.thermohammer.network.ModelStatsDto
import com.example.thermohammer.ui.kit.*
import com.example.thermohammer.ui.theme.Forge

// ─────────────────────────────────────────────────────────────────────────────
// TEST (Main.dc.html) — one job: start the speed test. The phone's name, one sentence about whether it is ready, the big
// round Start, the heat test, the last result. What applies now (an OS update, a friend's challenge) sits below Start;
// everything else the app offers is one tap away under "More".
// ─────────────────────────────────────────────────────────────────────────────

/** One entry of Home's "More" list. */
data class MoreItem(val icon: ImageVector, val tint: Color, val title: String, val sub: String?, val trailing: String? = null,
                    val onClick: () -> Unit)

@Composable
fun HomeScreen(
    deviceName: String,
    deviceCode: String?,                        // the phone's own code while the title is only the maker
    ready: ReadyLine.Line?,                     // the one sentence; null until the phone has been read
    lastCheck: @Composable () -> Unit,
    cards: @Composable ColumnScope.() -> Unit,
    benchmarkMinutes: Int,
    stressMinutes: String,
    onRunBenchmark: () -> Unit,
    onStressTest: () -> Unit,
    more: List<MoreItem>
) {
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = Kit.screenPadding),
        verticalArrangement = Arrangement.spacedBy(16.dp)
    ) {
        // top bar: the app's mark and its name
        Row(Modifier.fillMaxWidth().heightIn(min = 44.dp).padding(top = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(32.dp).clip(RoundedCornerShape(9.dp)).background(Color(0xFF0D0F14))) {
                Image(painterResource(R.mipmap.ic_launcher_foreground), contentDescription = null, contentScale = ContentScale.Crop,
                    modifier = Modifier.fillMaxSize().graphicsLayer(scaleX = 1.5f, scaleY = 1.5f))
            }
            Spacer(Modifier.width(10.dp))
            Text("ThermoHammer", style = Kit.display(18f, tracking = -0.01f), modifier = Modifier.weight(1f))
        }

        // this phone, and whether it is ready
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(if (deviceCode.isNullOrBlank()) "Your phone" else "Your phone · $deviceCode", style = Kit.caption(13f))
            FittedH1(deviceName, size = 32f, minSize = 24f, modifier = Modifier.semantics { heading() })
            if (ready != null) Row(Modifier.padding(top = 4.dp).semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite },
                verticalAlignment = Alignment.Top) {
                Box(Modifier.padding(top = 6.dp).size(8.dp).clip(CircleShape).background(if (ready.ok) Forge.teal else Forge.amber))
                Spacer(Modifier.width(8.dp))
                Text(ready.text, style = Kit.body(14f, Forge.ink1))
            }
        }

        StartBlock(benchmarkMinutes, onRunBenchmark)

        // what applies now: an update, a challenge
        cards()

        HeatRow(stressMinutes, onStressTest)
        lastCheck()
        if (more.isNotEmpty()) MoreSection(more)
        Spacer(Modifier.height(12.dp))
    }
}

/** The round Start (148 dp) inside two faint rings, then "Speed test · About N minutes". */
@Composable
private fun StartBlock(minutes: Int, onStart: () -> Unit) {
    Column(Modifier.fillMaxWidth().padding(top = 4.dp), horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Box(Modifier.size(200.dp), contentAlignment = Alignment.Center) {
            Canvas(Modifier.fillMaxSize()) {
                val hair = 1.dp.toPx()
                drawCircle(Forge.teal.copy(alpha = 0.16f), size.minDimension / 2 - hair / 2, style = Stroke(hair))
                drawCircle(Forge.teal.copy(alpha = 0.30f), size.minDimension / 2 - 14.dp.toPx() - hair / 2, style = Stroke(hair))
            }
            Column(
                Modifier.size(148.dp).clip(CircleShape).background(Forge.teal)
                    .clickable(role = Role.Button, onClickLabel = "Start the speed test", onClick = onStart)
                    .semantics { contentDescription = "Start the speed test, about $minutes minutes" },
                horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp, Alignment.CenterVertically)
            ) {
                KitIcon(KitIcons.play, Forge.onTeal, 30.dp)
                Text("Start", style = Kit.display(24f, Forge.onTeal, tracking = -0.01f), maxLines = 1)
            }
        }
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text("Speed test", style = Kit.display(20f, tracking = 0f))
            Text("About $minutes minutes", style = Kit.body(14f), textAlign = TextAlign.Center)
        }
    }
}

/** The heat test: a flame in an ember circle, its length range and what it answers. */
@Composable
private fun HeatRow(minutes: String, onClick: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().padding(top = 4.dp).heightIn(min = 72.dp).clip(Kit.cardShape).background(Forge.surface)
            .border(1.dp, Forge.hairline, Kit.cardShape).clickable(role = Role.Button, onClick = onClick).padding(horizontal = 16.dp, vertical = 14.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(Modifier.size(44.dp).clip(CircleShape).background(Forge.emberTint), contentAlignment = Alignment.Center) {
            KitIcon(KitIcons.flame, Forge.ember, 24.dp)
        }
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(1.dp)) {
            Text("Heat test", style = Kit.title(16f))
            Text("$minutes · does it slow when hot?", style = Kit.body(13f))
        }
        KitIcon(KitIcons.chevron, Forge.ink2, 20.dp)
    }
}

/** "More": one quiet row that opens the list of everything else (phone check, lost speed, sensors, how it works…). */
@Composable
private fun MoreSection(items: List<MoreItem>) {
    var open by rememberSaveable { mutableStateOf(false) }
    Column {
        Row(
            Modifier.fillMaxWidth().heightIn(min = 48.dp).clip(RoundedCornerShape(12.dp))
                .clickable(role = Role.Button, onClickLabel = if (open) "Hide more" else "Show more") { open = !open }
                .padding(horizontal = 4.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text("More", style = Kit.title(14f, Forge.ink1), modifier = Modifier.weight(1f))
            KitIcon(KitIcons.chevron, Forge.ink2, 18.dp, Modifier.graphicsLayer { rotationZ = if (open) -90f else 90f })
        }
        if (open) KitCard(padding = 0.dp, gap = 0.dp, modifier = Modifier.padding(top = 4.dp)) {
            items.forEachIndexed { i, m ->
                if (i > 0) RowDivider()
                ListRow(m.icon, m.tint, m.title, m.sub, m.onClick, m.trailing)
            }
        }
    }
}

/** "Faster than 64% of …": the first percentage in the sentence in mint, the rest as it is. */
fun mintPercent(text: String, base: Color, accent: Color = Forge.teal): AnnotatedString {
    val m = Regex("""\d{1,3}%""").find(text) ?: return AnnotatedString(text)
    return buildAnnotatedString {
        append(text.substring(0, m.range.first))
        withStyle(SpanStyle(color = accent)) { append(m.value) }
        append(text.substring(m.range.last + 1))
    }
}

/**
 * The last speed test on this phone: when, its score, and how it compares with the same model (the server's own words, or
 * the median line; never a number the app doesn't have). [updateLine] is the amber line when a new Android makes a re-test
 * useful. The whole card opens the result.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun LastCheckCard(record: BenchmarkRecord, stats: ModelStatsDto?, model: String, highlight: String?, onDetails: () -> Unit,
                  updateLine: String? = null, onDismissUpdate: (() -> Unit)? = null) {
    val vStats = stats?.let { Verdict.Stats(it.runs, it.total?.median, it.total?.p25, it.total?.p75, it.total?.best) }
    val verified = record.validityFlags == 0
    val verdict = Verdict.of(record.score, model, vStats, record.submitted && verified, highlight)
    val ago = DateUtils.getRelativeTimeSpanString(record.timestamp, System.currentTimeMillis(), DateUtils.MINUTE_IN_MILLIS).toString()
    // the score is right beside it: don't say it twice (offline, or a first run without a highlight)
    val compare = verdict.headline.takeIf { it != com.example.thermohammer.data.Fmt.points(record.score) }
    Row(
        Modifier.fillMaxWidth().clip(Kit.cardShape).background(Forge.surface).border(1.dp, Forge.hairline, Kit.cardShape)
            .clickable(role = Role.Button, onClickLabel = "Open the result", onClick = onDetails).padding(horizontal = 16.dp, vertical = 14.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Text("Last result · $ago", style = Kit.caption(12f))
            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(2.dp),
                itemVerticalAlignment = Alignment.Bottom) {
                Text("%,d".fmt(record.score), style = Kit.display(22f, tracking = 0f))
                if (compare != null) Text(mintPercent(compare, Forge.ink1), style = Kit.body(14f), modifier = Modifier.padding(bottom = 1.dp))
            }
            if (updateLine != null) Row(verticalAlignment = Alignment.CenterVertically) {
                Text(updateLine, style = Kit.title(13f, Forge.amber), modifier = Modifier.weight(1f, fill = false))
                if (onDismissUpdate != null) Box(
                    Modifier.size(44.dp).clip(CircleShape).clickable(role = Role.Button, onClickLabel = "Hide this", onClick = onDismissUpdate)
                        .semantics { contentDescription = "Hide the update note" },
                    contentAlignment = Alignment.Center
                ) { KitIcon(KitIcons.close, Forge.ink2, 14.dp) }
            }
        }
        Spacer(Modifier.width(8.dp))
        KitIcon(KitIcons.chevron, Forge.ink2, 20.dp)
    }
}

/** No speed test on this phone yet. */
@Composable
fun IntroCard() {
    Column(
        Modifier.fillMaxWidth().clip(Kit.cardShape).background(Forge.surface).border(1.dp, Forge.hairline, Kit.cardShape)
            .padding(horizontal = 16.dp, vertical = 14.dp),
        verticalArrangement = Arrangement.spacedBy(3.dp)
    ) {
        Text("No result yet", style = Kit.caption(12f))
        Text("Run the speed test to see how your phone compares with others of the same model.", style = Kit.body(14f))
    }
}

/**
 * A compact Home banner (Main.dc.html's update row, 64–76 dp): an icon, a one-line title, a one-line sub-line, the action,
 * and a small dismiss. Several can stand together and Run benchmark still shows without scrolling. Tapping the banner
 * opens the whole story: [onOpen] (e.g. My phone's update detail), else a dialog with [detail].
 */
@Composable
fun HomeBanner(
    icon: ImageVector, title: String, sub: String, action: String, onAction: () -> Unit,
    onDismiss: (() -> Unit)?, dismissLabel: String = "Not now", tint: Color = Forge.amber,
    onOpen: (() -> Unit)? = null, detail: String? = null
) {
    var showDetail by remember { mutableStateOf(false) }
    val open: (() -> Unit)? = onOpen ?: detail?.let { { showDetail = true } }
    Row(
        Modifier.fillMaxWidth().heightIn(min = 64.dp).clip(RoundedCornerShape(16.dp)).background(tint.copy(alpha = 0.06f))
            .border(1.dp, tint.copy(alpha = 0.35f), RoundedCornerShape(16.dp))
            .then(if (open != null) Modifier.clickable(role = Role.Button, onClickLabel = "Show more", onClick = open) else Modifier)
            .padding(start = 14.dp, end = 6.dp, top = 10.dp, bottom = 10.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        KitIcon(icon, tint, 22.dp)
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(title, style = Kit.title(14f, Forge.ink0), maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(sub, style = Kit.body(13f), maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        Spacer(Modifier.width(8.dp))
        // the action at the trailing edge, then a small × (iOS's HomeBanner: 24 × 44, read out as the dismiss label)
        Box(Modifier.heightIn(min = 44.dp).clip(RoundedCornerShape(12.dp)).background(tint.copy(alpha = 0.14f))
            .clickable(role = Role.Button, onClick = onAction).padding(horizontal = 14.dp), contentAlignment = Alignment.Center) {
            Text(action, style = Kit.title(14f, tint), maxLines = 1)
        }
        if (onDismiss != null) Box(
            Modifier.size(width = 32.dp, height = 44.dp).clip(RoundedCornerShape(10.dp))
                .clickable(role = Role.Button, onClickLabel = dismissLabel, onClick = onDismiss)
                .semantics { contentDescription = dismissLabel },
            contentAlignment = Alignment.Center
        ) { KitIcon(KitIcons.close, Forge.ink2, 14.dp) }
    }
    if (showDetail && detail != null) AlertDialog(
        onDismissRequest = { showDetail = false },
        containerColor = Forge.raised,
        title = { Text(title, style = Kit.title(18f)) },
        text = { Text(detail, style = Kit.body(14f)) },
        confirmButton = { TextButton(onClick = { showDetail = false; onAction() }) { Text(action, style = Kit.title(15f, Forge.teal)) } },
        dismissButton = {
            TextButton(onClick = { showDetail = false; onDismiss?.invoke() }) {
                Text(if (onDismiss != null) dismissLabel else "Close", style = Kit.title(15f, Forge.ink1))
            }
        }
    )
}

/** The benchmark's update banner: a new OS since the last run (re-test), or what the re-test found. Tap: My phone's detail. */
@Composable
fun BenchmarkUpdateNotice(insight: BenchmarkUpdateImpact.Insight, onRetest: () -> Unit, onSee: () -> Unit, onDismiss: () -> Unit) {
    when (insight) {
        is BenchmarkUpdateImpact.Insight.Prompt -> HomeBanner(KitIcons.update,
            "Android ${BenchmarkUpdateImpact.osLabel(insight.now, insight.before)} is new", "See what it changed",
            "Re-test", onRetest, onDismiss, onOpen = onSee)
        is BenchmarkUpdateImpact.Insight.Result -> HomeBanner(KitIcons.update,
            "Since Android ${BenchmarkUpdateImpact.osLabel(insight.after.os, insight.before.os)}",
            // short enough for one line; the full sentence is on My phone
            BenchmarkUpdateImpact.resultText(insight)?.removeSuffix(" the update")?.replaceFirstChar { it.uppercase() }
                ?: "No clear change",
            "See", onSee, onDismiss, onOpen = onSee,
            tint = if (insight.verdict == BenchmarkUpdateImpact.Verdict.SLOWER) Forge.amber else Forge.teal)
    }
}

/** The stress test's update banner (its own history); tap for the whole sentence. */
@Composable
fun StressUpdateNotice(insight: UpdateImpact.Insight, onRetest: (RunRecord) -> Unit, onDismiss: () -> Unit) {
    when (insight) {
        is UpdateImpact.Insight.Prompt -> HomeBanner(KitIcons.update, "Android ${insight.nowOsVersion} is new",
            "Repeat your heat test to compare", "Re-test", { onRetest(insight.last) }, onDismiss,
            detail = "Android ${insight.nowOsVersion} is new since your last heat test. Repeat the same test to see what changed.")
        is UpdateImpact.Insight.Result -> {
            val pts = kotlin.math.abs(insight.deltaPts)
            val line = when (insight.verdict) {
                UpdateImpact.Verdict.SLOWER -> "Keeps %.0f points less speed".format(pts)
                UpdateImpact.Verdict.FASTER -> "Keeps %.0f points more speed".format(pts)
                UpdateImpact.Verdict.NO_CLEAR_CHANGE -> "No clear change"
            }
            HomeBanner(KitIcons.update, "Heat test since Android ${insight.after.latest.osVersion}", line,
                "Re-test", { onRetest(insight.after.latest) }, onDismiss,
                tint = if (insight.verdict == UpdateImpact.Verdict.SLOWER) Forge.amber else Forge.teal,
                detail = "$line since the update: your heat test on Android ${insight.after.latest.osVersion} against the runs " +
                    "before it" + if (insight.weak) " (one run a side, so a weak comparison)." else ".")
        }
    }
}

/** A challenge waiting for the next benchmark, as a banner; tap for the whole challenge. */
@Composable
fun ChallengeBanner(challenge: com.example.thermohammer.data.PendingChallenge, onTake: () -> Unit, onNotNow: () -> Unit) {
    val o = challenge.opponent
    HomeBanner(KitIcons.compare, "A friend challenged you",
        o?.let { "${it.deviceModel} · ${com.example.thermohammer.data.Fmt.int(it.totalScore)} points" } ?: "Run the speed test to answer",
        "Take it", onTake, onNotNow, tint = Forge.teal, detail = com.example.thermohammer.data.Challenges.cardText(o))
}

/** Someone took one of this phone's challenges, as a banner; tap for the whole answer. */
@Composable
fun ChallengeAnsweredBanner(answer: com.example.thermohammer.network.ChallengeAnswerDto, more: String?, onSeeDuel: () -> Unit,
                            onOk: () -> Unit) {
    val text = answer.text.orEmpty()
    HomeBanner(KitIcons.compare, "Challenge answered" + (more?.let { " · $it" } ?: ""), text.ifBlank { "See how it went" },
        "See", onSeeDuel, onOk, dismissLabel = "OK", tint = Forge.teal, detail = text.ifBlank { null })
}

