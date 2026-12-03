package com.example.thermohammer.ui.components

import com.example.thermohammer.data.fmt
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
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
import com.example.thermohammer.ui.kit.Eyebrow
import com.example.thermohammer.ui.kit.Kit
import com.example.thermohammer.ui.kit.KitIcon
import com.example.thermohammer.ui.kit.KitIcons
import com.example.thermohammer.ui.kit.PrimaryAction
import com.example.thermohammer.ui.kit.SmallAction
import com.example.thermohammer.ui.theme.Forge

// ─────────────────────────────────────────────────────────────────────────────
// HIGHLIGHTS & CHALLENGES (redesign)
//
//   Highlights: the server's best lines about a run, shown as it words them — the first one prominent.
//   A shared run link is a challenge: Home holds it until the next benchmark answers it, the result screen shows
//   the duel, and the challenger's Home hears who took it. In the duel, this phone is teal and the other one ink1;
//   each bar also carries its name and number, so colour never stands alone.
// ─────────────────────────────────────────────────────────────────────────────

private val YouColor = Forge.teal
private val ThemColor = Forge.ink1

/** The server's highlights as given: the first one as a title line, the rest as body lines with a star. */
@Composable
fun HighlightLines(highlights: List<HighlightDto>, centered: Boolean, firstSize: Float = 14f, modifier: Modifier = Modifier) {
    val lines = highlights.mapNotNull { it.text?.trim()?.takeIf { t -> t.isNotEmpty() } }
    if (lines.isEmpty()) return
    val align = if (centered) TextAlign.Center else TextAlign.Start
    Column(modifier, horizontalAlignment = if (centered) Alignment.CenterHorizontally else Alignment.Start,
        verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            KitIcon(KitIcons.star, Forge.teal, 18.dp)
            Spacer(Modifier.width(10.dp))
            Text(lines.first(), style = Kit.title(firstSize, Forge.ink0), textAlign = align)
        }
        for (line in lines.drop(1)) Row(verticalAlignment = Alignment.CenterVertically) {
            KitIcon(KitIcons.arrow, Forge.teal, 18.dp)
            Spacer(Modifier.width(10.dp))
            Text(line, style = Kit.body(13f), textAlign = align)
        }
    }
}

/**
 * Result screen, under the sections: the challenge this run just answered — who won, the server's headline and detail,
 * then the five sections as two bars each (this phone teal, theirs ink1, scaled to the larger), and Send it back.
 */
@Composable
fun DuelBlock(duel: DuelDto, onSendBack: () -> Unit) {
    val opponent = duel.opponent?.deviceModel?.trim().orEmpty().ifEmpty { "Their phone" }
    val shape = RoundedCornerShape(18.dp)
    Column(
        Modifier.fillMaxWidth().clip(shape).background(Forge.surface).border(1.dp, Forge.hairline, shape).padding(18.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Eyebrow("Challenge", Modifier.weight(1f))
            val (word, tint) = when (duel.won) {
                true -> "You won" to Forge.teal
                false -> "They won" to Forge.amber
                null -> "A tie" to Forge.ink1
            }
            Row(Modifier.clip(RoundedCornerShape(50)).background(tint.copy(alpha = 0.10f)).padding(horizontal = 10.dp, vertical = 4.dp),
                verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.size(6.dp).clip(CircleShape).background(tint))
                Spacer(Modifier.width(6.dp))
                Text(word, style = Kit.title(12f, tint))
            }
        }
        duel.headline?.let { Text(it, style = Kit.title(17f)) }
        duel.detail?.let { Text(it, style = Kit.body(13f)) }
        val sections = duel.sections.orEmpty()
        if (sections.isNotEmpty()) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Legend("You", YouColor)
                Spacer(Modifier.width(14.dp))
                Legend(opponent, ThemColor, Modifier.weight(1f, fill = false))
            }
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) { for (s in sections) DuelRow(s, opponent) }
        }
        PrimaryAction("Send it back", onSendBack, height = 52.dp)
    }
}

@Composable
private fun DuelRow(s: DuelSectionDto, opponent: String) {
    val top = maxOf(s.mine, s.theirs).coerceAtLeast(1).toFloat()
    val name = s.title ?: s.key?.uppercase().orEmpty()
    Row(verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier.fillMaxWidth().heightIn(min = 40.dp).padding(vertical = 3.dp)
            .semantics { contentDescription = "$name: you ${"%,d".fmt(s.mine)}, $opponent ${"%,d".fmt(s.theirs)}" }) {
        Text(name, style = Kit.title(13f, Forge.ink0).copy(fontWeight = FontWeight.Medium),
            modifier = Modifier.width(76.dp), maxLines = 1, overflow = TextOverflow.Ellipsis)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Bar(s.mine / top, YouColor)
            Bar(s.theirs / top, ThemColor)
        }
        Spacer(Modifier.width(10.dp))
        Column(horizontalAlignment = Alignment.End, modifier = Modifier.widthIn(min = 52.dp)) {
            Text("%,d".fmt(s.mine), style = Kit.mono(12f, Forge.ink0, FontWeight.Bold), maxLines = 1)
            Text("%,d".fmt(s.theirs), style = Kit.mono(12f, Forge.ink1), maxLines = 1)
        }
    }
}

@Composable
private fun Bar(fraction: Float, color: Color) {
    Box(Modifier.fillMaxWidth().height(6.dp).clip(RoundedCornerShape(3.dp)).background(Color.White.copy(alpha = 0.08f))) {
        if (fraction > 0f) Box(Modifier.fillMaxWidth(fraction.coerceIn(0.02f, 1f)).fillMaxHeight()
            .clip(RoundedCornerShape(3.dp)).background(color))
    }
}

@Composable
private fun Legend(name: String, color: Color, modifier: Modifier = Modifier) {
    Row(verticalAlignment = Alignment.CenterVertically, modifier = modifier) {
        Box(Modifier.size(8.dp).clip(CircleShape).background(color))
        Spacer(Modifier.width(6.dp))
        Text(name, style = Kit.body(12f), maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}
