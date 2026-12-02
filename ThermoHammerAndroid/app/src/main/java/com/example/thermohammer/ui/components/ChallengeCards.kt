package com.example.thermohammer.ui.components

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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.example.thermohammer.data.Challenges
import com.example.thermohammer.data.PendingChallenge
import com.example.thermohammer.network.ChallengeAnswerDto
import com.example.thermohammer.network.DuelDto
import com.example.thermohammer.network.DuelSectionDto
import com.example.thermohammer.network.HighlightDto
import com.example.thermohammer.ui.overlays.CompareA
import com.example.thermohammer.ui.overlays.CompareB
import com.example.thermohammer.ui.overlays.PrimaryButton
import com.example.thermohammer.ui.theme.*

// ─────────────────────────────────────────────────────────────────────────────
// HIGHLIGHTS & CHALLENGES
//
//   Highlights: the server's best lines about a run, shown as it words them — the first one prominent.
//   A shared run link is a challenge: the start screen holds it until the next benchmark answers it, the result
//   screen shows the duel, and the challenger's start screen hears who took it. The colours are the compare
//   screen's: cyan for this phone (A), amber for the other one (B).
// ─────────────────────────────────────────────────────────────────────────────

/** The server's highlights as given: the first in the accent colour, between the rank's size and the body's; the rest small. */
@Composable
fun HighlightLines(highlights: List<HighlightDto>, centered: Boolean, firstSize: Float = 14f, modifier: Modifier = Modifier) {
    val lines = highlights.mapNotNull { it.text?.trim()?.takeIf { t -> t.isNotEmpty() } }
    if (lines.isEmpty()) return
    val align = if (centered) TextAlign.Center else TextAlign.Start
    Column(modifier, horizontalAlignment = if (centered) Alignment.CenterHorizontally else Alignment.Start) {
        Text(lines.first(), style = ThermoType.data(firstSize, Forge.phaseMeasured, FontWeight.Black), textAlign = align)
        for (line in lines.drop(1)) {
            Spacer(Modifier.height(2.dp))
            Text(line, style = ThermoType.annotation(9f, Forge.ink2), textAlign = align)
        }
    }
}

/** Start screen: a challenge waiting for the next benchmark — the opponent and its score once fetched. */
@Composable
fun ChallengeCard(challenge: PendingChallenge, onTake: () -> Unit, onNotNow: () -> Unit, modifier: Modifier = Modifier) {
    val accent = CompareB
    Shell(accent, modifier) {
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
            StatusLED(accent)
            Spacer(Modifier.width(8.dp))
            Text("CHALLENGE", style = ThermoType.title(10f, accent), modifier = Modifier.weight(1f))
            Text(
                "NOT NOW",
                style = ThermoType.label(7.5f, Forge.ink2),
                modifier = Modifier.clip(RoundedCornerShape(4.dp)).clickable(onClick = onNotNow)
                    .padding(horizontal = 6.dp, vertical = 4.dp)
            )
        }
        Spacer(Modifier.height(10.dp))
        Text(Challenges.cardText(challenge.opponent), style = ThermoType.data(11f, Forge.ink0, FontWeight.Bold))
        Spacer(Modifier.height(12.dp))
        CardButton("TAKE THE CHALLENGE", accent, Modifier.fillMaxWidth(), onTake)
    }
}

/** Start screen: someone took one of this phone's challenges. [more]: "+2 more" when other answers wait behind it. */
@Composable
fun ChallengeAnsweredCard(answer: ChallengeAnswerDto, more: String?, onSeeDuel: () -> Unit, onOk: () -> Unit,
                          modifier: Modifier = Modifier) {
    val accent = Forge.phaseMeasured
    Shell(accent, modifier) {
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
            StatusLED(accent)
            Spacer(Modifier.width(8.dp))
            Text("CHALLENGE ANSWERED", style = ThermoType.title(10f, accent), modifier = Modifier.weight(1f))
            if (more != null) Text(more, style = ThermoType.label(7.5f, Forge.ink2))
        }
        Spacer(Modifier.height(10.dp))
        Text(answer.text.orEmpty(), style = ThermoType.data(11f, Forge.ink0, FontWeight.Bold))
        Spacer(Modifier.height(12.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
            CardButton("SEE THE DUEL", accent, Modifier.weight(2f), onSeeDuel)
            CardButton("OK", Forge.ink1, Modifier.weight(1f), onOk)
        }
    }
}

/**
 * Result screen, under the rank: the challenge this run just answered — the server's headline and detail, then the five
 * sections as two bars each (this phone cyan, theirs amber, scaled to the larger), and SEND IT BACK.
 */
@Composable
fun DuelBlock(duel: DuelDto, onSendBack: () -> Unit) {
    val opponent = duel.opponent?.deviceModel?.trim().orEmpty()
    Column(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(Forge.surface)
            .border(1.dp, CompareB.copy(alpha = 0.45f), RoundedCornerShape(14.dp)).padding(horizontal = 14.dp, vertical = 12.dp)
    ) {
        Text("CHALLENGE", style = ThermoType.label(9f, CompareB))
        Spacer(Modifier.height(4.dp))
        duel.headline?.let { Text(it, style = ThermoType.data(15f, Forge.ink0, FontWeight.Black)) }
        duel.detail?.let {
            Spacer(Modifier.height(3.dp))
            Text(it, style = ThermoType.annotation(9f, Forge.ink1))
        }
        val sections = duel.sections.orEmpty()
        if (sections.isNotEmpty()) {
            Spacer(Modifier.height(10.dp))
            Row(verticalAlignment = Alignment.CenterVertically) {
                Legend("YOU", CompareA)
                Spacer(Modifier.width(12.dp))
                Legend(opponent.uppercase(), CompareB, Modifier.weight(1f, fill = false))
            }
            Spacer(Modifier.height(6.dp))
            for (s in sections) DuelRow(s)
        }
        Spacer(Modifier.height(10.dp))
        PrimaryButton("SEND IT BACK", onSendBack, accent = CompareB)
    }
}

@Composable
private fun DuelRow(s: DuelSectionDto) {
    val top = maxOf(s.mine, s.theirs).coerceAtLeast(1).toFloat()
    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth().padding(vertical = 3.dp)) {
        Text(s.title ?: s.key?.uppercase().orEmpty(), style = ThermoType.data(8f, Forge.ink1, FontWeight.Bold),
            modifier = Modifier.width(70.dp), maxLines = 1, overflow = TextOverflow.Ellipsis)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Bar(s.mine / top, CompareA)
            Bar(s.theirs / top, CompareB)
        }
        Spacer(Modifier.width(8.dp))
        Column(horizontalAlignment = Alignment.End, modifier = Modifier.width(48.dp)) {
            Text("%,d".format(s.mine), style = ThermoType.data(8f, CompareA, FontWeight.Bold), maxLines = 1)
            Text("%,d".format(s.theirs), style = ThermoType.data(8f, CompareB, FontWeight.Bold), maxLines = 1)
        }
    }
}

@Composable
private fun Bar(fraction: Float, color: Color) {
    Box(Modifier.fillMaxWidth().height(5.dp).clip(RoundedCornerShape(2.dp)).background(Forge.ink0.copy(alpha = 0.06f))) {
        if (fraction > 0f) Box(Modifier.fillMaxWidth(fraction.coerceIn(0.02f, 1f)).fillMaxHeight()
            .clip(RoundedCornerShape(2.dp)).background(color))
    }
}

@Composable
private fun Legend(name: String, color: Color, modifier: Modifier = Modifier) {
    Row(verticalAlignment = Alignment.CenterVertically, modifier = modifier) {
        Box(Modifier.size(7.dp).clip(RoundedCornerShape(2.dp)).background(color))
        Spacer(Modifier.width(5.dp))
        Text(name, style = ThermoType.label(7.5f, color), maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

@Composable
private fun Shell(accent: Color, modifier: Modifier, content: @Composable ColumnScope.() -> Unit) {
    Column(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(20.dp))
            .background(Forge.surface)
            .cornerTicks(accent.copy(alpha = 0.5f))
            .border(1.dp, accent.copy(alpha = 0.25f), RoundedCornerShape(20.dp))
            .padding(16.dp),
        content = content
    )
}

@Composable
private fun CardButton(text: String, accent: Color, modifier: Modifier, onClick: () -> Unit) {
    Text(
        text,
        style = ThermoType.title(9f, accent),
        textAlign = TextAlign.Center,
        maxLines = 1,
        modifier = modifier
            .clip(RoundedCornerShape(10.dp))
            .background(accent.copy(alpha = 0.10f))
            .border(1.dp, accent.copy(alpha = 0.4f), RoundedCornerShape(10.dp))
            .clickable(onClick = onClick)
            .padding(vertical = 12.dp)
    )
}
