package com.example.thermohammer.ui.overlays

import com.example.thermohammer.data.fmt
import androidx.compose.foundation.layout.*
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.example.thermohammer.data.ShareLinks
import com.example.thermohammer.data.Verdict
import com.example.thermohammer.network.ModelStatsDto
import com.example.thermohammer.ui.kit.*
import com.example.thermohammer.ui.share.sectionColor
import com.example.thermohammer.ui.theme.Forge

// ─────────────────────────────────────────────────────────────────────────────
// PHONE CHECK (BuyCheck.dc.html) — the verified health certificate, for
// selling or buying a used phone. The proof is the run's page on the site
// (SITE/cert/{id}/) as a QR code the buyer scans from the phone itself; a run
// not on the leaderboard yet is sent first. The verdict uses the same rules as
// the result screen, said for a buyer: "typical", "below typical", never "fake".
// ─────────────────────────────────────────────────────────────────────────────

/** What the run measured, for the check rows. Section scores in CPU, MEM, GPU, UX, AI order. */
data class PhoneCheckFacts(
    val sections: List<Pair<String, Int>>,
    val storageReadMbs: Double?, val storageWriteMbs: Double?,
    val sustained: Pair<Double, Int>?              // the latest stress run: % kept, minutes
)

@Composable
fun PhoneCheckScreen(
    device: String,
    osVersion: String,
    date: String,
    total: Int,
    serverId: Int?,
    facts: PhoneCheckFacts?,
    stats: ModelStatsDto?,
    statsLoading: Boolean,
    healthLine: String?,
    isNetworkConnected: Boolean,
    isSubmitting: Boolean,
    submitError: String?,
    onSubmit: () -> Unit,
    onShareLink: (String) -> Unit,
    onDismiss: () -> Unit
) {
    // a buyer may take a while to find their camera
    val view = LocalView.current
    DisposableEffect(view) {
        view.keepScreenOn = true
        onDispose { view.keepScreenOn = false }
    }
    val model = stats?.deviceModel?.takeIf { it.isNotBlank() } ?: device
    val vStats = stats?.let { Verdict.Stats(it.runs, it.total?.median, it.total?.p25, it.total?.p75, it.total?.best) }
    val state = Verdict.state(total, vStats, submittedAndVerified = serverId != null)
    val others = vStats?.let { Verdict.others(it.runs, serverId != null) } ?: 0
    val url = serverId?.let { ShareLinks.certUrl(it) }

    KitScreen(
        title = "Phone check", onClose = onDismiss,
        action = { if (url != null) RoundAction(KitIcons.share, "Share report", { onShareLink(url) }) else Spacer(Modifier.size(48.dp)) },
        bottom = if (url != null) ({ PrimaryAction("Share report", { onShareLink(url) }) }) else null
    ) {
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Eyebrow("Sold as")
            H1(device, size = 30f)
            Text("Android $osVersion · Checked $date", style = Kit.body(15f))
        }

        // the verdict
        val good = state == Verdict.State.FASTEST || state == Verdict.State.NORMAL
        val tint = if (state == Verdict.State.BELOW) Forge.amber else if (good) Forge.teal else Forge.ink1
        KitCard {
            Row(verticalAlignment = Alignment.CenterVertically) {
                IconCircle(if (state == Verdict.State.BELOW) KitIcons.alert else KitIcons.shield, tint, 48.dp)
                Spacer(Modifier.width(14.dp))
                Column(Modifier.weight(1f)) {
                    Text(when {
                            statsLoading -> "Comparing with other ${model}s…"
                            stats == null && healthLine != null -> healthLine
                            else -> Verdict.phoneCheckLine(state, model)
                        }, style = Kit.title(17f))
                    Text(when (state) {
                            Verdict.State.NONE -> if (isNetworkConnected) "Couldn't reach our server to compare" else "Connect to compare with other units"
                            Verdict.State.FIRST -> if (serverId != null) "First of its model on the board" else "No others of this model yet"
                            else -> if (others == 1) "Compared with 1 other test of this model"
                                else "Compared with %,d other tests of this model".fmt(others)
                        }, style = Kit.body(15f))
                }
            }
        }

        // what the run measured
        KitCard(padding = 20.dp, gap = 9.dp) {
            CheckLine("Total score", "%,d points".fmt(total), null)
            facts?.sections?.let { list ->
                val medians = stats?.sections.orEmpty()
                val compare = state != Verdict.State.FIRST && state != Verdict.State.NONE && medians.isNotEmpty()
                for ((name, score) in list) {
                    val diff = if (compare) Verdict.sectionDiff(score, medians[name.lowercase()]) else null
                    RowDivider(0.dp)
                    CheckLine(sectionLabel(name), "%,d".fmt(score), diff?.let { if (it == 0) "typical" else diffWords(it) + " than typical" }, sectionColor(name),
                        warn = diff != null && diff < -10)
                }
            }
            if (facts?.storageReadMbs != null && facts.storageReadMbs > 0) {
                RowDivider(0.dp)
                CheckLine("Storage", "read %,.0f MB/s · write %,.0f MB/s".fmt(facts.storageReadMbs, facts.storageWriteMbs ?: 0.0), "measured")
            }
            facts?.sustained?.let { (kept, minutes) ->
                RowDivider(0.dp)
                CheckLine("Sustained speed", "keeps %.0f%% after %d min".format(kept, minutes), "heat test")
            }
        }

        // the proof
        KitCard {
            if (url == null) {
                Text("The proof is a page on thermohammer.gtgroup.dev, so the run has to be on the leaderboard first.",
                    style = Kit.body(14f, Forge.ink0))
                when {
                    isSubmitting -> Row(verticalAlignment = Alignment.CenterVertically) {
                        CircularProgressIndicator(Modifier.size(14.dp), color = Forge.teal, strokeWidth = 2.dp)
                        Spacer(Modifier.width(8.dp)); Text("Sending…", style = Kit.body(14f))
                    }
                    isNetworkConnected -> SecondaryAction("Send it to the leaderboard", onSubmit)
                    else -> Text("Turn on Wi-Fi or mobile data to send it.", style = Kit.body(14f, Forge.amber))
                }
                submitError?.let { Text("Couldn't send it: $it", style = Kit.body(13f, Forge.amber)) }
            } else {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    QrCode(url, Modifier.size(132.dp).semantics { contentDescription = "QR code of ${ShareLinks.display(url)}" })
                    Spacer(Modifier.width(14.dp))
                    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text("Verified run #$serverId", style = Kit.title(17f))
                        Text(ShareLinks.display(url), style = Kit.caption(14f, Forge.teal))
                        Text("The buyer scans it to see the server's copy. The report can't be edited.", style = Kit.body(13f))
                    }
                }
            }
        }
        Text("A below-typical result can also mean wear or heat, so this report says “below typical”, never “fake”.",
            style = Kit.body(14f, Forge.ink1), textAlign = TextAlign.Start)
    }
}

@Composable
private fun CheckLine(name: String, value: String, note: String?, dot: androidx.compose.ui.graphics.Color? = null, warn: Boolean = false) {
    Row(Modifier.fillMaxWidth().heightIn(min = 32.dp), verticalAlignment = Alignment.CenterVertically) {
        if (dot != null) { SectionDot(dot); Spacer(Modifier.width(8.dp)) }
        Text(name, style = Kit.title(16f), modifier = Modifier.weight(1f))
        Column(horizontalAlignment = Alignment.End) {
            Text(value, style = Kit.mono(15f, Forge.ink0, FontWeight.SemiBold), textAlign = TextAlign.End)
            if (note != null) Text(note, style = Kit.body(14f, if (warn) Forge.amber else Forge.ink1))
        }
    }
}

/** The phone check before there is a run to certify: it needs a full, verified benchmark of this phone. */
@Composable
fun PhoneCheckEmpty(device: String, hasRuns: Boolean, onRunBenchmark: () -> Unit, onDismiss: () -> Unit) {
    KitScreen(title = "Phone check", onClose = onDismiss, bottom = { PrimaryAction("Start the speed test", onRunBenchmark) }) {
        Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
            IconCircle(KitIcons.shield, Forge.ice, 72.dp)
            Spacer(Modifier.height(4.dp))
            H1("Before you buy or sell", size = 30f)
            Text("A report of one full speed test of this $device, compared with others of the same model. The buyer scans its " +
                "QR code to check it.", style = Kit.body(16f), textAlign = TextAlign.Center)
        }
        KitCard {
            Text(if (hasRuns) "None of the runs on this phone is complete and verified yet" else "No speed test on this phone yet",
                style = Kit.title(17f))
            Text("Run the speed test with the phone unplugged, battery saver off and nothing else open. It takes a few minutes.",
                style = Kit.body(14f))
        }
    }
}
