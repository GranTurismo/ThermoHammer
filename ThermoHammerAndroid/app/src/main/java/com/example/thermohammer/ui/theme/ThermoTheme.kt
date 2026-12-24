package com.example.thermohammer.ui.theme

import android.view.HapticFeedbackConstants
import android.view.View
import androidx.compose.animation.core.*
import androidx.compose.foundation.layout.*
import androidx.compose.runtime.*
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import com.example.thermohammer.R
import com.example.thermohammer.engine.Attribution
import com.example.thermohammer.engine.BenchmarkTest
import com.example.thermohammer.engine.ThermalState

// ─────────────────────────────────────────────────────────────────────────────
// DESIGN TOKENS — look A, "Light" (canvas 2zv3nzmCA6xb6byFHsZhh5, December 2026): an airy near-white ground, white
// cards with a soft shadow and no outline, ink pills for the main action, green for good / you, orange only for heat.
// Every text colour here is at least 4.5:1 on the ground, on a card and on its own tint.
// ─────────────────────────────────────────────────────────────────────────────

object Forge {
    val bg        = Color(0xFFF7F9FA)  // ground
    val surface   = Color(0xFFFFFFFF)  // cards: white, radius 28, a soft shadow
    val raised    = Color(0xFFFFFFFF)  // dialogs
    val inset     = Color(0xFFF1F4F5)  // a panel inside a card
    val interact  = Color(0xFFE9EDEF)  // quiet buttons, the segmented control's track, chips
    val tabBar    = Color(0xFFFFFFFF)  // the floating tab bar
    val hairline  = Color(0xFFE6EAED)  // the outline of the few dense cards that keep one
    val ink0      = Color(0xFF101418)  // primary text, the main button
    val onInk     = Color(0xFFFFFFFF)  // text and icons ON ink
    val ink1      = Color(0xFF56606B)  // secondary text
    val ink2      = Color(0xFF626C78)  // quiet text, captions
    val divider   = Color(0xFFECEFF1)  // rows inside cards
    val hair2     = Color(0xFFCDD4DA)  // chip outlines, an empty step
    val track     = Color(0xFFDDE5E6)  // the empty part of bars and rings
    val teal      = Color(0xFF00735A)  // green: go / good / you, as text and icons
    val mint      = Color(0xFF0AA37D)  // the same green as a fill: bars, rings, the switch
    val onTeal    = Color(0xFFFFFFFF)  // text and icons ON green
    val amber     = Color(0xFF8A5700)  // below typical / attention
    val ember     = Color(0xFFD9480F)  // heat and slowdown: lines and icons
    val emberText = Color(0xFFA8380A)  // heat, as text
    val emberTint = Color(0xFFFFEDE4)  // heat tint fill
    val ice       = Color(0xFF0B66A0)  // phone check

    // the round Start and the "your place" card
    val startTop    = Color(0xFF10B58A)
    val startMid    = Color(0xFF039370)
    val startBottom = Color(0xFF007A60)
    val placeTop    = Color(0xFF008264)
    val placeBottom = Color(0xFF006F56)
    val glow        = Color(0xFF26D6A4)  // the soft light behind Start and the score

    // Phase accents
    val phasePreFlight   = Color(0xFF1F6FC4)  // blue
    val phaseCooldown    = Color(0xFF0B66A0)  // shedding heat
    val phaseWarmup      = Color(0xFF7A8792)  // dormant grey
    val phaseCalibration = Color(0xFF5B45C9)  // violet
    val phaseMeasured    = Color(0xFF0AA37D)  // measured: green
}

/** The five sections' accents on the light ground (the live stage keeps its own bright ones, below). */
object SectionTint {
    val cpu = Color(0xFF8A6A00)
    val mem = Color(0xFF9A5200)
    val gpu = Color(0xFF5B45C9)
    val ux  = Color(0xFF0B7F64)
    val ai  = Color(0xFF8A3FB0)
}

/**
 * The dark set, for the live test stage only (GpuStage and what it shows): text and panels over a running scene. These
 * are the values the stage has always had, so what is on screen while the benchmark measures did not change.
 */
object ForgeStage {
    val bg        = Color(0xFF0A0E12)  // ground
    val surface   = Color(0xFF121820)  // cards: 1 px hairline border, radius 20
    val raised    = Color(0xFF18212A)  // dialogs / raised panels
    val interact  = Color(0xFF1C2833)  // interactive elements / selected states
    val tabBar    = Color(0xFF0E141A)  // the tab bar
    val hairline  = Color.White.copy(alpha = 0.07f)
    val ink0      = Color(0xFFF2F6F8)  // primary text
    val ink1      = Color(0xFFA3B2BB)  // secondary text
    val ink2      = Color(0xFF8A9BA5)  // quiet text, captions: 4.5:1 or better on the ground and on cards
    val divider   = Color.White.copy(alpha = 0.07f)  // rows inside cards
    val hair2     = Color.White.copy(alpha = 0.18f)  // secondary buttons, chips
    val track     = Color.White.copy(alpha = 0.10f)  // the empty part of bars and rings
    val teal      = Color(0xFF3DE8C2)  // mint: go / good / you (primary action, active tab)
    val onTeal    = Color(0xFF06090B)  // text and icons ON mint
    val amber     = Color(0xFFFFB545)  // below typical / attention
    val ember     = Color(0xFFFF8A5C)  // heat and slowdown: lines and icons
    val emberText = Color(0xFFFFB08A)  // heat, as text on dark
    val emberTint = Color(0xFFFF7A45).copy(alpha = 0.14f)  // heat tint fill
    val ice       = Color(0xFF5BC8FF)  // phone check

    // Phase accents
    val phasePreFlight   = Color(0xFF4A9EFF)  // signal blue
    val phaseCooldown    = Color(0xFF5BC8FF)  // ice blue — shedding heat
    val phaseWarmup      = Color(0xFF5A6B73)  // dormant steel
    val phaseCalibration = Color(0xFF9D7BFF)  // arc violet
    val phaseMeasured    = Color(0xFF3DE8C2)  // forge teal
}

/** The Thermal Ramp — the app's signature. Continuous position 0..1; deep enough to read as lines, dots and text on white. */
object Ramp {
    private val stops = listOf(
        0.00f to Color(0xFF0AA37D),  // teal        — cool / full capacity
        0.25f to Color(0xFF5F9A12),  // green
        0.50f to Color(0xFFC98200),  // amber       — stressed
        0.68f to Color(0xFFD9480F),  // ember
        0.85f to Color(0xFFD11F3F),  // alarm       — critical
        1.00f to Color(0xFF8E1230),  // deepest     — worst
    )

    /** t = 0 → cool teal (good), t = 1 → deep red (hot/severe). */
    fun at(t: Float): Color {
        val c = t.coerceIn(0f, 1f)
        for (i in 0 until stops.size - 1) {
            val (p0, c0) = stops[i]
            val (p1, c1) = stops[i + 1]
            if (c <= p1) {
                val f = if (p1 > p0) (c - p0) / (p1 - p0) else 0f
                return lerp(c0, c1, f)
            }
        }
        return stops.last().second
    }

    /** Map a delivered-capacity percentage (100 = perfect) onto the ramp. */
    fun forCapacity(pct: Float): Color = at(((100f - pct) / 55f).coerceIn(0f, 1f))

    /** Map a temperature in °C onto the ramp (25° cool → 80° severe). */
    fun forTemp(c: Float): Color = at(((c - 25f) / 55f).coerceIn(0f, 1f))

    /** Soft glow color for bloom effects. */
    fun glow(t: Float, alpha: Float = 0.35f): Color = at(t).copy(alpha = alpha)
}

/** The bright ramp of the live test stage (over dark scenes). */
object RampStage {
    private val stops = listOf(
        0.00f to Color(0xFF3DE8C2),  // teal        — cool / full capacity
        0.25f to Color(0xFF9EE86A),  // green
        0.50f to Color(0xFFFFB545),  // amber       — stressed
        0.68f to Color(0xFFFF6A3D),  // ember
        0.85f to Color(0xFFFF3D5E),  // alarm       — critical
        1.00f to Color(0xFFFFE9D6),  // molten      — white-hot
    )

    /** t = 0 → cool teal (good), t = 1 → molten (hot/severe). */
    fun at(t: Float): Color {
        val c = t.coerceIn(0f, 1f)
        for (i in 0 until stops.size - 1) {
            val (p0, c0) = stops[i]
            val (p1, c1) = stops[i + 1]
            if (c <= p1) {
                val f = if (p1 > p0) (c - p0) / (p1 - p0) else 0f
                return lerp(c0, c1, f)
            }
        }
        return stops.last().second
    }

    /** Map a delivered-capacity percentage (100 = perfect) onto the ramp. */
    fun forCapacity(pct: Float): Color = at(((100f - pct) / 55f).coerceIn(0f, 1f))

    /** Map a temperature in °C onto the ramp (25° cool → 80° molten). */
    fun forTemp(c: Float): Color = at(((c - 25f) / 55f).coerceIn(0f, 1f))

    /** Soft glow color for bloom effects. */
    fun glow(t: Float, alpha: Float = 0.35f): Color = at(t).copy(alpha = alpha)
}

// ── Accents of the tests on the live stage (bright, over dark scenes) ──

/** Accent of each GPU benchmark test: lake violet, neon red, ray-traced ice blue. */
fun benchmarkColor(test: BenchmarkTest?): Color = when (test) {
    BenchmarkTest.NEON_CITY -> RampStage.at(0.85f)
    BenchmarkTest.NEON_CITY_RT -> ForgeStage.phaseCooldown
    else -> ForgeStage.phaseCalibration
}

/** Accent of the CPU tests: gold. */
fun cpuColor(): Color = Color(0xFFE8C547)

/** Accent of the MEM tests: copper. */
fun memColor(): Color = Color(0xFFF2A65A)

/** Accent of the AI tests: lavender. */
fun aiColor(): Color = Color(0xFFC792EA)


/** Accent of each UX test: browser teals, photo rose, video sky, export apricot, QR amber. */
fun uxColor(test: com.example.thermohammer.engine.UxTest?): Color = when (test) {
    com.example.thermohammer.engine.UxTest.SCROLL -> Color(0xFF6FE3A0)
    com.example.thermohammer.engine.UxTest.GALLERY -> Color(0xFF7FD6E8)
    com.example.thermohammer.engine.UxTest.PHOTO -> Color(0xFFFF8FB1)
    com.example.thermohammer.engine.UxTest.VIDEO -> Color(0xFF6FA8FF)
    com.example.thermohammer.engine.UxTest.EXPORT -> Color(0xFFFFB077)
    com.example.thermohammer.engine.UxTest.QR -> RampStage.at(0.55f)
    else -> ForgeStage.phaseMeasured
}

fun thermalStateColor(state: ThermalState): Color = when (state) {
    ThermalState.NOMINAL  -> Ramp.at(0.05f)
    ThermalState.FAIR     -> Ramp.at(0.30f)
    ThermalState.SERIOUS  -> Ramp.at(0.62f)
    ThermalState.CRITICAL -> Ramp.at(0.85f)
}

// ── Attribution — "why did throughput drop" colors & labels ────────────────────

fun attributionColor(a: Attribution): Color = when (a) {
    Attribution.NONE       -> Ramp.at(0.05f)
    Attribution.DVFS_CAP   -> Ramp.at(0.68f)
    Attribution.GOVERNOR   -> Ramp.at(0.50f)
    Attribution.MIGRATION  -> Forge.phaseCalibration
    Attribution.HOTPLUG    -> Ramp.at(0.85f)
    Attribution.CONTENTION -> Forge.phasePreFlight
    Attribution.UNKNOWN    -> Forge.ink2
}

// ── Typography ─────────────────────────────────────────────────────────────────

/** The live test stage's instrument voice — JetBrains Mono, bundled in res/font. */
val InstrumentMono = FontFamily(
    Font(R.font.jetbrainsmono_regular,   FontWeight.Normal),
    Font(R.font.jetbrainsmono_medium,    FontWeight.Medium),
    Font(R.font.jetbrainsmono_bold,      FontWeight.Bold),
    Font(R.font.jetbrainsmono_extrabold, FontWeight.Black)
)

/** The app's one voice: Geist (SIL Open Font License, assets/licenses). Headings and big numbers are its semibold. */
val UiFont = FontFamily(
    Font(R.font.geist_400, FontWeight.Normal),
    Font(R.font.geist_500, FontWeight.Medium),
    Font(R.font.geist_600, FontWeight.SemiBold),
    Font(R.font.geist_700, FontWeight.Bold)
)
val DisplayFont: FontFamily = UiFont

/** The height of the system navigation bar, read above the app's own inset padding (the tab bar paints under it). */
val LocalNavBarInset = androidx.compose.runtime.compositionLocalOf { androidx.compose.ui.unit.Dp.Hairline }

// ── Modifiers & drawing helpers ────────────────────────────────────────────────

/** Radial glow sprite — pre-baked gradient, cheap alternative to live blur. */
fun DrawScope.bloom(center: Offset, radius: Float, color: Color, strength: Float = 0.35f) {
    drawCircle(
        brush = Brush.radialGradient(
            colors = listOf(color.copy(alpha = strength), Color.Transparent),
            center = center, radius = radius
        ),
        radius = radius, center = center
    )
}

// ── Haptics ────────────────────────────────────────────────────────────────────

class ThermoHaptics(private val view: View) {
    private fun fb(constant: Int, minSdk: Int = 1) {
        if (android.os.Build.VERSION.SDK_INT >= minSdk) {
            try { view.performHapticFeedback(constant, HapticFeedbackConstants.FLAG_IGNORE_GLOBAL_SETTING) } catch (_: Exception) {}
        }
    }
    /** Subtle tick on every confirmed stamp. */
    fun stamp() = fb(if (android.os.Build.VERSION.SDK_INT >= 27) HapticFeedbackConstants.SEGMENT_TICK else HapticFeedbackConstants.CLOCK_TICK)
    /** Heavy thud on throttle-onset confirmation. */
    fun onset() = fb(HapticFeedbackConstants.LONG_PRESS)
    /** Verdict seals. */
    fun confirmed() = fb(HapticFeedbackConstants.CONFIRM, 30)
    fun rejected()  = fb(HapticFeedbackConstants.REJECT, 30)
    fun tap()       = fb(HapticFeedbackConstants.VIRTUAL_KEY)
}

@Composable
fun rememberThermoHaptics(): ThermoHaptics {
    val view = LocalView.current
    return remember { ThermoHaptics(view) }
}

/** Reduced-motion flag — honors system animator scale. */
@Composable
fun rememberReducedMotion(): Boolean {
    val view = LocalView.current
    return remember {
        try {
            android.provider.Settings.Global.getFloat(
                view.context.contentResolver,
                android.provider.Settings.Global.ANIMATOR_DURATION_SCALE, 1f
            ) == 0f
        } catch (_: Exception) { false }
    }
}
