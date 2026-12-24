package com.example.thermohammer.ui.screens

import com.example.thermohammer.data.fmt
import android.text.format.DateUtils
import androidx.compose.ui.unit.em
import androidx.compose.foundation.text.appendInlineContent
import androidx.compose.foundation.background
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
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.dropShadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.shadow.Shadow
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.DpOffset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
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
// TEST (look A) — one job: start the speed test. The phone's name, one question, the big round Start and one line on whether
// the phone is ready. Under it a single white card: the heat test, the last result, and everything else under "More". What
// applies now (an OS update, a friend's challenge) sits between them.
// ─────────────────────────────────────────────────────────────────────────────

/** One entry of Home's "More" list. */
data class MoreItem(val icon: ImageVector, val tint: Color, val title: String, val sub: String?, val trailing: String? = null,
                    val onClick: () -> Unit)

@Composable
fun HomeScreen(
    deviceName: String,
    deviceCode: String?,                        // the phone's own code while the title is only the maker
    ready: ReadyLine.Line?,                     // the one sentence; null until the phone has been read
    lastCheck: (@Composable () -> Unit)?,       // the last result's row; null before the first test
    cards: @Composable ColumnScope.() -> Unit,
    benchmarkMinutes: Int,
    stressMinutes: String,
    onRunBenchmark: () -> Unit,
    onStressTest: () -> Unit,
    more: List<MoreItem>
) {
    BoxWithConstraints(Modifier.fillMaxSize()) {
        // a tall phone gets air above the question, a short one a smaller button, so the card's first rows still show
        val air = ((maxHeight - 740.dp) / 3).coerceIn(0.dp, 44.dp)
        val button = if (maxHeight < 640.dp) 168.dp else 208.dp
        Column(
            Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = Kit.screenPadding),
            horizontalAlignment = Alignment.CenterHorizontally
        ) {
            Spacer(Modifier.height(14.dp + air))
            Text(if (deviceCode.isNullOrBlank()) deviceName else "$deviceName · $deviceCode", style = Kit.caption(16f, Forge.ink1),
                textAlign = TextAlign.Center)
            Text("How fast is\nyour phone?", style = Kit.h1(32f), textAlign = TextAlign.Center,
                modifier = Modifier.padding(top = 8.dp).semantics { heading(); contentDescription = "How fast is your phone?" })

            StartButton(button, benchmarkMinutes, onRunBenchmark)

            Text("Speed test, about $benchmarkMinutes minutes", style = Kit.title(17f), textAlign = TextAlign.Center)
            if (ready != null) {
                // the mark sits in the text, so it stays beside the first word when the sentence wraps
                val c = if (ready.ok) Forge.teal else Forge.amber
                val mark = androidx.compose.ui.text.buildAnnotatedString {
                    appendInlineContent("mark", " "); append(" "); append(ready.text)
                }
                Text(mark, style = Kit.caption(15f, c), textAlign = TextAlign.Center,
                    inlineContent = mapOf("mark" to androidx.compose.foundation.text.InlineTextContent(
                        androidx.compose.ui.text.Placeholder(1.25.em, 1.25.em, androidx.compose.ui.text.PlaceholderVerticalAlign.TextCenter)) {
                        Box(Modifier.fillMaxSize().padding(1.dp).clip(CircleShape).background(c), contentAlignment = Alignment.Center) {
                            KitIcon(if (ready.ok) KitIcons.check else KitIcons.alert, Forge.surface, 13.dp)
                        }
                    }),
                    modifier = Modifier.padding(top = 6.dp, start = 8.dp, end = 8.dp).semantics { liveRegion = LiveRegionMode.Polite })
            }
            Spacer(Modifier.height(22.dp + air / 2))

            // what applies now: an update, a challenge
            Column(Modifier.widthIn(max = 560.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                cards()
                KitCard(padding = 0.dp, gap = 0.dp) {
                    ListRow(KitIcons.flame, Forge.ember, "Heat test", "Does it slow down when hot?", onStressTest)
                    if (lastCheck != null) { RowDivider(); lastCheck() }
                    if (more.isNotEmpty()) { RowDivider(); MoreRows(more) }
                }
            }
            Spacer(Modifier.height(Kit.tabBarSpace))
        }
    }
}

/** The round green Start inside two soft rings, with a light glow behind it. */
@Composable
private fun StartButton(size: Dp, minutes: Int, onStart: () -> Unit) {
    val touch = remember { MutableInteractionSource() }
    val pressed by touch.collectIsPressedAsState()
    val press by animateFloatAsState(if (pressed) 0.96f else 1f, tween(140), label = "press")
    Box(Modifier.fillMaxWidth().height(size + 88.dp).mintGlow(250.dp, size / 2 + 44.dp), contentAlignment = Alignment.Center) {
        Box(Modifier.size(size + 64.dp).graphicsLayer { scaleX = press; scaleY = press }.drawBehind {
            drawCircle(Forge.mint.copy(alpha = 0.07f))
            drawCircle(Forge.mint.copy(alpha = 0.13f), (size / 2 + 14.dp).toPx())
        }, contentAlignment = Alignment.Center) {
            Box(
                Modifier.size(size)
                    .dropShadow(CircleShape, Shadow(radius = 54.dp, color = Forge.placeBottom.copy(alpha = 0.28f), offset = DpOffset(0.dp, 28.dp)))
                    .clip(CircleShape)
                    .background(Brush.verticalGradient(0f to Forge.startTop, 0.52f to Forge.startMid, 1f to Forge.startBottom))
                    .clickable(touch, androidx.compose.material3.ripple(color = Forge.onTeal), role = Role.Button,
                        onClickLabel = "Start the speed test", onClick = onStart)
                    .semantics { contentDescription = "Start the speed test, about $minutes minutes" },
                contentAlignment = Alignment.Center
            ) {
                // the word never grows with the font scale: it is already the biggest thing on the screen
                val fs = LocalDensity.current.fontScale.coerceAtLeast(1f)
                Text("Start", style = Kit.display((if (size < 200.dp) 36f else 42f) / fs, Forge.onTeal), maxLines = 1)
            }
        }
    }
}

/** "More": a row that opens the list of everything else (phone check, lost speed, sensors, how it works…) under itself. */
@Composable
private fun MoreRows(items: List<MoreItem>) {
    var open by rememberSaveable { mutableStateOf(false) }
    val turn by animateFloatAsState(if (open) -90f else 90f, tween(200), label = "more")
    val waiting = items.sumOf { it.trailing?.toIntOrNull() ?: 0 }        // unsent heat tests show on the closed row too
    Row(
        Modifier.fillMaxWidth().heightIn(min = 68.dp).clickable(role = Role.Button, onClickLabel = if (open) "Hide more" else "Show more") { open = !open }
            .padding(horizontal = 20.dp, vertical = 11.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        IconCircle(KitIcons.more, Forge.ink1)
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f)) {
            Text("More", style = Kit.title(17f))
            Text("Phone check, sensors, help", style = Kit.body(15f))
        }
        if (waiting > 0 && !open) Text("$waiting", style = Kit.mono(14f, Forge.ink0, FontWeight.SemiBold),
            modifier = Modifier.clip(Kit.pill).background(Forge.interact).padding(horizontal = 9.dp, vertical = 3.dp))
        Spacer(Modifier.width(8.dp))
        KitIcon(KitIcons.chevron, Forge.ink2, 18.dp, Modifier.graphicsLayer { rotationZ = turn })
    }
    AnimatedVisibility(open) {
        Column {
            for (m in items) {
                RowDivider()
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
 * The last speed test on this phone, as a row of Home's card: its score, how it compares with the same model (the server's
 * own words, or the median line; never a number the app doesn't have) and when. [updateLine] is the amber line when a new
 * Android makes a re-test useful. The whole row opens the result.
 */
@Composable
fun LastCheckRow(record: BenchmarkRecord, stats: ModelStatsDto?, model: String, highlight: String?, onDetails: () -> Unit,
                 updateLine: String? = null, onDismissUpdate: (() -> Unit)? = null) {
    val vStats = stats?.let { Verdict.Stats(it.runs, it.total?.median, it.total?.p25, it.total?.p75, it.total?.best) }
    val verified = record.validityFlags == 0
    val verdict = Verdict.of(record.score, model, vStats, record.submitted && verified, highlight)
    val ago = DateUtils.getRelativeTimeSpanString(record.timestamp, System.currentTimeMillis(), DateUtils.MINUTE_IN_MILLIS).toString()
    // the score is right above it: don't say it twice (offline, or a first run without a highlight)
    val compare = verdict.headline.takeIf { it != com.example.thermohammer.data.Fmt.points(record.score) }
    ListRow(KitIcons.clock, if (verdict.state == Verdict.State.BELOW) Forge.amber else Forge.teal, "Last result: %,d".fmt(record.score),
        if (compare != null) "$compare, $ago" else ago.replaceFirstChar { it.uppercase() }, onDetails)
    if (updateLine != null) Row(Modifier.fillMaxWidth().padding(start = 74.dp, end = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(updateLine, style = Kit.caption(15f, Forge.amber), modifier = Modifier.weight(1f))
        if (onDismissUpdate != null) Box(
            Modifier.size(44.dp).clip(CircleShape).clickable(role = Role.Button, onClickLabel = "Hide this", onClick = onDismissUpdate)
                .semantics { contentDescription = "Hide the update note" },
            contentAlignment = Alignment.Center
        ) { KitIcon(KitIcons.close, Forge.ink2, 16.dp) }
    }
}

/**
 * A compact Home banner: a white card with an icon, a short title, a short sub-line, the action and a small dismiss. Several can stand together and Run benchmark still shows without scrolling. Tapping the banner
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
        Modifier.fillMaxWidth().heightIn(min = 72.dp).softCard()
            .then(if (open != null) Modifier.clickable(role = Role.Button, onClickLabel = "Show more", onClick = open) else Modifier)
            .padding(start = 20.dp, end = 8.dp, top = 12.dp, bottom = 12.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        IconCircle(icon, tint)
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f)) {
            Text(title, style = Kit.title(16f), maxLines = 2, overflow = TextOverflow.Ellipsis)
            Text(sub, style = Kit.body(15f), maxLines = 2, overflow = TextOverflow.Ellipsis)
        }
        Spacer(Modifier.width(8.dp))
        // the action at the trailing edge, then a small × (iOS's HomeBanner: 24 × 44, read out as the dismiss label)
        SmallAction(action, onAction, tint)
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

