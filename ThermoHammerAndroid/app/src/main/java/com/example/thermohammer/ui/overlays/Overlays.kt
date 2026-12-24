package com.example.thermohammer.ui.overlays

import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.example.thermohammer.ui.kit.*
import com.example.thermohammer.ui.theme.Forge

// ─────────────────────────────────────────────────────────────────────────────
// HOW A RUN ENDED, when it isn't a result: stopped, interrupted, a test that
// couldn't run, no connection to send it. One plain screen each: an icon, an
// answer, what it means, and the way on.
// ─────────────────────────────────────────────────────────────────────────────

/** A full screen with one answer: [icon] in a tinted circle, [title], [body], then the actions at the bottom. */
@Composable
private fun EndScreen(
    icon: ImageVector?,
    tint: Color,
    title: String,
    body: String,
    actions: (@Composable ColumnScope.() -> Unit)?,
    busy: Boolean = false
) {
    Column(Modifier.fillMaxSize().background(Forge.bg).padding(horizontal = Kit.screenPadding).systemBarsPadding()) {
        Column(Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 8.dp, vertical = 24.dp),
            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
            if (busy) Box(Modifier.size(96.dp).clip(CircleShape).background(tintOf(tint)), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(Modifier.size(44.dp), color = Forge.mint, strokeWidth = 4.dp)
            } else if (icon != null) IconCircle(icon, tint, 96.dp)
            Spacer(Modifier.height(24.dp))
            Text(title, style = Kit.h1(30f), textAlign = TextAlign.Center, modifier = Modifier.semantics { heading() })
            Spacer(Modifier.height(10.dp))
            Text(body, style = Kit.body(17f), textAlign = TextAlign.Center)
        }
        if (actions != null) Column(Modifier.fillMaxWidth().padding(bottom = 16.dp), verticalArrangement = Arrangement.spacedBy(10.dp),
            content = actions)
    }
}

/** The app went to the background mid-run: the engine stops a run it can't watch. */
@Composable
fun BackgroundAbortedOverlay(onDismiss: () -> Unit) = EndScreen(
    KitIcons.alert, Forge.amber, "The test stopped",
    "ThermoHammer left the screen, so the run was stopped: a test only counts while the app stays open in front. " +
        "Nothing was saved. Start again when you're ready.",
    actions = { PrimaryAction("OK", onDismiss) }
)

/** Stop was tapped (and confirmed). */
@Composable
fun ManualCancelledOverlay(onDismiss: () -> Unit) = EndScreen(
    KitIcons.stop, Forge.ink1, "You stopped the test",
    "Nothing was saved: a run that didn't finish isn't a fair result.",
    actions = { PrimaryAction("OK", onDismiss) }
)

/** Opening a session with the server before a run. */
@Composable
fun ServerInitOverlay() = EndScreen(
    null, Forge.teal, "Connecting…", "Starting a secure session, so the result can be verified.", actions = null, busy = true
)

/** The session couldn't be opened: run anyway, offline (never ranked), or don't. */
@Composable
fun ServerErrorOverlay(errorMessage: String, onCancel: () -> Unit, onRunOffline: () -> Unit) = EndScreen(
    KitIcons.cloud, Forge.amber, "Couldn't reach our server",
    (if (errorMessage.isNotBlank()) "$errorMessage\n\n" else "") +
        "You can run the test offline, but an offline run can't go to the rankings.",
    actions = {
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            SecondaryAction("Cancel", onCancel, Modifier.weight(1f), height = 60.dp)
            PrimaryAction("Run offline", onRunOffline, Modifier.weight(1f))
        }
    }
)

/** A finished stress test while offline: a chance to connect before the result, or keep it to send later. */
@Composable
fun ConnectionRequestOverlay(onTurnedOn: () -> Unit, onSubmitLater: () -> Unit) = EndScreen(
    KitIcons.check, Forge.teal, "Your heat test is done",
    "You're offline. Turn on Wi-Fi or mobile data now to send it to the rankings, or keep it on this phone and send it later.",
    actions = {
        PrimaryAction("I turned it on", onTurnedOn)
        QuietAction("Send it later", onSubmitLater)
    }
)

/** A test that could not be scored (e.g. the GPU failed to build a scene): the run ends without a score. */
@Composable
fun BenchmarkErrorOverlay(message: String, onDismiss: () -> Unit) = EndScreen(
    KitIcons.alert, Forge.amber, "The speed test stopped",
    "A test couldn't run on this phone, so there's no score this time.\n\n$message",
    actions = { PrimaryAction("Close", onDismiss) }
)
