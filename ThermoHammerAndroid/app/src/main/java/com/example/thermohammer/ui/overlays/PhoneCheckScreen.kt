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
        action = { if (url != null) IconAction(KitIcons.share, "Share report", { onShareLink(url) }) else Spacer(Modifier.size(44.dp)) },
        bottom = if (url != null) ({ PrimaryAction("Share report", { onShareLink(url) }) }) else null
    ) {
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Eyebrow("Sold as")
            H1(device, size = 26f)
            Text("Android $osVersion · Checked $date", style = Kit.mono(12f, Forge.ink1))
        }

        // the verdict
        val good = state == Verdict.State.FASTEST || state == Verdict.State.NORMAL
        val tint = if (state == Verdict.State.BELOW) Forge.amber else if (good) Forge.teal else Forge.ink1
        KitCard(border = tint.copy(alpha = 0.45f)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                KitIcon(if (state == Verdict.State.BELOW) KitIcons.alert else KitIcons.shield, tint, 26.dp)
                Spacer(Modifier.width(12.dp))
                Column(Modifier.weight(1f)) {
                    Text(when {
                            statsLoading -> "Comparing with other ${model}s…"
                            stats == null && healthLine != null -> healthLine
                            else -> Verdict.phoneCheckLine(state, model)
                        }, style = Kit.title(17f))
                    Text(when (state) {
                            Verdict.State.NONE -> if (isNetworkConnected) "Couldn't reach our server to compare" else "Connect to compare with other units"
                            Verdict.State.FIRST -> if (serverId != null) "First of its model on the board" else "No others of this model yet"
                            else -> if (others == 1) "Compared with 1 verified run of this model"
                                else "Compared with %,d verified runs of this model".fmt(others)
                        }, style = Kit.body(13f))
                }
            }
        }

        // what the run measured
        KitCard(padding = 16.dp, gap = 10.dp) {
            CheckLine("Total score", "%,d points".fmt(total), null)
            facts?.sections?.let { list ->
                val medians = stats?.sections.orEmpty()
                val compare = state != Verdict.State.FIRST && state != Verdict.State.NONE && medians.isNotEmpty()
                for ((name, score) in list) {
                    val diff = if (compare) Verdict.sectionDiff(score, medians[name.lowercase()]) else null
                    RowDivider()
                    CheckLine(name, "%,d".fmt(score), diff?.let { "${Verdict.diffText(it)} vs typical" }, sectionColor(name),
                        warn = diff != null && diff < -10)
                }
            }
            if (facts?.storageReadMbs != null && facts.storageReadMbs > 0) {
                RowDivider()
                CheckLine("Storage", "read %,.0f MB/s · write %,.0f MB/s".fmt(facts.storageReadMbs, facts.storageWriteMbs ?: 0.0), "measured")
            }
            facts?.sustained?.let { (kept, minutes) ->
                RowDivider()
                CheckLine("Sustained speed", "keeps %.0f%% after %d min".format(kept, minutes), "stress test")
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
                        Text("Verified run #$serverId", style = Kit.title(15f))
                        Text(ShareLinks.display(url), style = Kit.mono(11f, Forge.teal))
                        Text("The buyer scans it to see the server's copy. The report can't be edited.", style = Kit.body(13f))
                    }
                }
            }
        }
        Text("A below-typical result can also mean wear or heat, so this report says “below typical”, never “fake”.",
            style = Kit.body(12f, Forge.ink2), textAlign = TextAlign.Start)
    }
}

@Composable
private fun CheckLine(name: String, value: String, note: String?, dot: androidx.compose.ui.graphics.Color? = null, warn: Boolean = false) {
    Row(Modifier.fillMaxWidth().heightIn(min = 32.dp), verticalAlignment = Alignment.CenterVertically) {
        if (dot != null) { SectionDot(dot); Spacer(Modifier.width(8.dp)) }
        Text(name, style = Kit.title(14f), modifier = Modifier.weight(1f))
        Column(horizontalAlignment = Alignment.End) {
            Text(value, style = Kit.mono(13f, Forge.ink0))
            if (note != null) Text(note, style = Kit.mono(11f, if (warn) Forge.amber else Forge.ink2))
        }
    }
}

/** The phone check before there is a run to certify: it needs a full, verified benchmark of this phone. */
@Composable
fun PhoneCheckEmpty(device: String, hasRuns: Boolean, onRunBenchmark: () -> Unit, onDismiss: () -> Unit) {
    KitScreen(title = "Phone check", onClose = onDismiss, bottom = { PrimaryAction("Run benchmark", onRunBenchmark) }) {
        H1("Before you buy or sell", size = 26f)
        Text("The phone check is a report of one full, verified benchmark of this $device, compared with other units of the " +
            "same model. A buyer scans its QR code to see the server's copy.", style = Kit.body())
        KitCard {
            Text(if (hasRuns) "None of the runs on this phone is complete and verified yet" else "No benchmark on this phone yet",
                style = Kit.title(15f))
            Text("Run the benchmark with the phone unplugged, battery saver off and nothing else open. It takes a few minutes.",
                style = Kit.body(14f))
        }
    }
}
