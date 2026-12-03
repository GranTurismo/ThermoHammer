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
// THERMOHAMMER FORGE — design tokens
// "The forge is dark. The metal glows. The instrument tells the truth beautifully."
// ─────────────────────────────────────────────────────────────────────────────

object Forge {
    val bg        = Color(0xFF06090B)  // deepest layer — inside of a cold forge
    val surface   = Color(0xFF0B1117)  // card surface
    val raised    = Color(0xFF111A21)  // raised panels / overlay cards
    val interact  = Color(0xFF1A2630)  // interactive elements / selected states
    val hairline  = Color.White.copy(alpha = 0.08f)
    val ink0      = Color(0xFFEAF4F4)  // primary data text
    val ink1      = Color(0xFF9FB4BC)  // secondary text
    val ink2      = Color(0xFF7D919A)  // eyebrows, captions — passes 4.5:1 on bg and surface (redesign)
    val divider   = Color.White.copy(alpha = 0.06f)  // rows inside cards
    val hair2     = Color.White.copy(alpha = 0.15f)  // secondary buttons, chips
    val teal      = Color(0xFF3DE8C2)  // primary action, good verdict, active tab
    val amber     = Color(0xFFFFB545)  // below typical / attention
    val ember     = Color(0xFFFF6A3D)  // heat
    val emberText = Color(0xFFFF8A63)  // heat, as text
    val ice       = Color(0xFF5BC8FF)  // phone check

    // Phase accents
    val phasePreFlight   = Color(0xFF4A9EFF)  // signal blue
    val phaseCooldown    = Color(0xFF5BC8FF)  // ice blue — shedding heat
    val phaseWarmup      = Color(0xFF5A6B73)  // dormant steel
    val phaseCalibration = Color(0xFF9D7BFF)  // arc violet
    val phaseMeasured    = Color(0xFF3DE8C2)  // forge teal
}

/** The Thermal Ramp — the app's signature. Continuous position 0..1. */
object Ramp {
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

/** Accent of each GPU benchmark test: lake violet, neon red, ray-traced ice blue. */
fun benchmarkColor(test: BenchmarkTest?): Color = when (test) {
    BenchmarkTest.NEON_CITY -> Ramp.at(0.85f)
    BenchmarkTest.NEON_CITY_RT -> Forge.phaseCooldown
    else -> Forge.phaseCalibration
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
    com.example.thermohammer.engine.UxTest.QR -> Ramp.at(0.55f)
    else -> Forge.phaseMeasured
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

/** Instrument voice — JetBrains Mono bundled in res/font. */
val InstrumentMono = FontFamily(
    Font(R.font.jetbrainsmono_regular,   FontWeight.Normal),
    Font(R.font.jetbrainsmono_medium,    FontWeight.Medium),
    Font(R.font.jetbrainsmono_bold,      FontWeight.Bold),
    Font(R.font.jetbrainsmono_extrabold, FontWeight.Black)
)

/** Display voice — Space Grotesk for hero numerals & verdicts. */
val DisplayFont = FontFamily(
    Font(R.font.spacegrotesk_500, FontWeight.Medium),
    Font(R.font.spacegrotesk_700, FontWeight.Bold)
)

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
