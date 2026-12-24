package com.example.thermohammer.ui.share

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.DashPathEffect
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.Rect
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import android.text.TextUtils
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.core.content.res.ResourcesCompat
import com.example.thermohammer.R
import com.example.thermohammer.data.Fmt
import com.example.thermohammer.data.ShareLinks
import com.example.thermohammer.ui.kit.Kit
import com.example.thermohammer.ui.theme.ForgeStage as Forge   // the picture is dark, like Present
import com.example.thermohammer.ui.theme.SectionTint
import com.example.thermohammer.ui.theme.aiColor
import com.example.thermohammer.ui.theme.cpuColor
import com.example.thermohammer.ui.theme.memColor
import java.util.Locale

// ─────────────────────────────────────────────────────────────────────────────
// SHARE IMAGE — "Can your phone beat this?"
//
//   A 1080 × 1350 PNG drawn straight onto a Canvas (never a screenshot), in the
//   redesign's look: the app's mark and name, the device, the verdict pill (or
//   the first highlight), the score and the five sections in plain words. A
//   stress run gets its headline, the curve and its tiles instead. The footer
//   keeps the dare and the link. Sizes are the image's pixels; the curve is
//   shared with Present, which draws it at its own scale (`u` = pixels per dp).
// ─────────────────────────────────────────────────────────────────────────────

/** The bundled fonts as Typefaces for a plain Canvas (JetBrains Mono, Geist). */
class CardFonts(context: Context) {
    val mono: Typeface = font(context, R.font.jetbrainsmono_regular, Typeface.MONOSPACE)
    val monoBold: Typeface = font(context, R.font.jetbrainsmono_bold, Typeface.MONOSPACE)
    val display: Typeface = font(context, R.font.geist_700, Typeface.DEFAULT_BOLD)
    val displayMedium: Typeface = font(context, R.font.geist_500, Typeface.DEFAULT)

    private fun font(context: Context, id: Int, fallback: Typeface): Typeface =
        try { ResourcesCompat.getFont(context, id) ?: fallback } catch (_: Exception) { fallback }
}

/** Each section's accent on the app's light screens. */
fun sectionColor(name: String): Color = when (name) {
    "CPU" -> SectionTint.cpu
    "MEM" -> SectionTint.mem
    "GPU" -> SectionTint.gpu
    "UX" -> SectionTint.ux
    "AI" -> SectionTint.ai
    else -> com.example.thermohammer.ui.theme.Forge.ink1
}

/** The same five, bright, for the dark share picture and Present. */
fun stageSectionColor(name: String): Color = when (name) {
    "CPU" -> cpuColor()
    "MEM" -> memColor()
    "GPU" -> Forge.phaseCalibration
    "UX" -> Forge.phaseMeasured
    "AI" -> aiColor()
    else -> Forge.ink1
}

object RunCardArt {
    const val WIDTH = 1080
    const val HEIGHT = 1350
    private const val M = 64f                      // side margins
    private const val U = WIDTH / 390f             // image pixels per artboard dp (the phone screens are 390 wide)
    private const val FOOTER_H = 124f
    private const val MARK_BG = 0xFF0D0F14.toInt() // behind the app's mark, as on Home

    /** The share image of [card]. */
    fun render(context: Context, card: RunCard): Bitmap {
        val f = CardFonts(context)
        val bmp = Bitmap.createBitmap(WIDTH, HEIGHT, Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        c.drawColor(Forge.bg.toArgb())
        val w = WIDTH - 2 * M

        // ── the mark and the name; "Verified" on the right ──
        var y = drawBrand(c, context, f, card.verified)

        // ── the device (one line, shrinking; two at words when it must) and what it ran on ──
        val stress = card is RunCard.Stress
        val name = nameLayout(card.device, f, w, if (stress) 64f else 84f, if (stress) 50f else 60f)
        y += 40f
        c.save(); c.translate(M, y); name.draw(c); c.restore()
        y += name.height + 46f
        val sub = paint(f.mono, 30f, Forge.ink1.toArgb())
        c.drawText(ellipsize(card.subLine, sub, w), M, y, sub)

        // ── footer: the dare and the link ──
        val footerTop = HEIGHT - M - FOOTER_H
        c.drawLine(M, footerTop, WIDTH - M, footerTop, Paint().apply { color = Forge.hairline.toArgb(); strokeWidth = 2f })
        val dare = "Can your phone beat this?"
        c.drawText(dare, M, footerTop + 70f, fit(paint(f.display, 48f, Forge.ink0.toArgb()), dare, w))
        val link = ShareLinks.display(card.url)
        c.drawText(link, M, HEIGHT - M, fit(paint(f.monoBold, 30f, Forge.teal.toArgb()), link, w))

        // ── the run ──
        val bottom = footerTop - 44f
        when (card) {
            is RunCard.Benchmark -> drawBenchmark(c, card, f, y + 46f, bottom)
            is RunCard.Stress -> drawStress(c, card, f, y + 44f, bottom)
        }
        return bmp
    }

    /** The mark (the launcher icon's foreground, cropped as on Home) and "ThermoHammer"; its bottom. */
    private fun drawBrand(c: Canvas, context: Context, f: CardFonts, verified: Boolean): Float {
        val box = RectF(M, M, M + 64f, M + 64f)
        c.save()
        c.clipPath(Path().apply { addRoundRect(box, 16f, 16f, Path.Direction.CW) })
        c.drawColor(MARK_BG)
        runCatching { BitmapFactory.decodeResource(context.resources, R.mipmap.ic_launcher_foreground) }.getOrNull()?.let { m ->
            val s = box.width() * 1.5f
            c.drawBitmap(m, null, RectF(box.centerX() - s / 2, box.centerY() - s / 2, box.centerX() + s / 2, box.centerY() + s / 2),
                Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG))
            m.recycle()
        }
        c.restore()
        val p = paint(f.display, 40f, Forge.ink0.toArgb())
        c.drawText("ThermoHammer", box.right + 22f, capBaseline(p, box.centerY()), p)
        if (verified) drawPill(c, "Verified", Forge.teal, f, 28f, 56f, WIDTH - M, box.centerY(), fromRight = true)
        return box.bottom
    }

    /** Score, "points", the pill or the first highlight, and the section rows between [top] and [bottom]. */
    private fun drawBenchmark(c: Canvas, card: RunCard.Benchmark, f: CardFonts, top0: Float, bottom: Float) {
        val w = WIDTH - 2 * M
        var top = top0
        card.badge?.let { badge ->
            top = if (card.pill != null) drawPill(c, badge, Kit.toneColor(card.pillTone), f, 32f, 68f, M, top + 34f).bottom
            else drawHighlight(c, badge, f, top)
            top += 48f
        }

        // the score, as big as the room allows; "points" beside it when that costs at most 15 % of the size, else under it
        val total = Fmt.int(card.total)
        val num = paint(f.display, minOf(230f, (bottom - top) * 0.30f), Forge.ink0.toArgb(), spacing = -0.02f)
            .apply { fontFeatureSettings = "'tnum'" }
        fit(num, total, w)
        val pts = paint(f.displayMedium, 44f, Forge.ink1.toArgb())
        val gap = 24f
        val full = num.textSize
        while (num.measureText(total) + gap + pts.measureText("points") > w && num.textSize > full * 0.85f) num.textSize *= 0.97f
        val beside = num.measureText(total) + gap + pts.measureText("points") <= w
        if (!beside) num.textSize = full
        val digit = Rect().also { num.getTextBounds("0", 0, 1, it) }
        val base = top - digit.top
        c.drawText(total, M - num.textSize * 0.02f, base, num)
        val after = if (beside) base else base + 62f
        c.drawText("points", if (beside) M + num.measureText(total) + gap else M, after, pts)

        val n = card.sections.size
        if (n == 0) return
        val secTop = after + 50f
        val rowH = ((bottom - secTop) / n).coerceAtMost(100f)
        drawSections(c, RectF(M, secTop, WIDTH - M, secTop + rowH * n), card, f)
    }

    /** The section rows inside [r]: a dot, the plain name, a bar of points ÷ [RunCard.Benchmark.barMax], the points. */
    private fun drawSections(c: Canvas, r: RectF, card: RunCard.Benchmark, f: CardFonts) {
        val rowH = r.height() / card.sections.size
        val name = paint(f.displayMedium, 38f, Forge.ink0.toArgb())
        val value = paint(f.monoBold, 38f, Forge.ink0.toArgb(), align = Paint.Align.RIGHT)
        val nameW = 262f
        val valueW = 184f
        val barH = 16f
        val track = fill(Color.White.copy(alpha = 0.08f))
        for ((i, s) in card.sections.withIndex()) {
            val cy = r.top + rowH * (i + 0.5f)
            val col = stageSectionColor(s.name)
            c.drawCircle(r.left + 10f, cy, 10f, fill(col))
            c.drawText(s.label, r.left + 38f, capBaseline(name, cy), name)
            val bar = RectF(r.left + nameW, cy - barH / 2, r.right - valueW, cy + barH / 2)
            c.drawRoundRect(bar, barH / 2, barH / 2, track)
            val frac = (s.points.toFloat() / card.barMax).coerceIn(0.02f, 1f)
            c.drawRoundRect(RectF(bar.left, bar.top, bar.left + bar.width() * frac, bar.bottom), barH / 2, barH / 2, fill(col))
            c.drawText(Fmt.int(s.points), r.right, capBaseline(value, cy), value)
        }
    }

    /** The headline, the curve in a card with its legend, and two or three tiles above [bottom]. */
    private fun drawStress(c: Canvas, card: RunCard.Stress, f: CardFonts, top: Float, bottom: Float) {
        val w = (WIDTH - 2 * M).toInt()
        val hp = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = f.display; textSize = 58f; color = Forge.ink0.toArgb(); letterSpacing = -0.02f
        }
        var head = layout(card.headline, hp, w)
        while (head.lineCount > 3 && hp.textSize > 40f) { hp.textSize -= 2f; head = layout(card.headline, hp, w) }
        c.save(); c.translate(M, top); head.draw(c); c.restore()

        val tiles = card.tiles.take(3)
        val tileH = 204f
        val tilesTop = bottom - tileH
        val box = RectF(M, top + head.height + 30f, WIDTH - M, tilesTop - 24f)
        c.drawRoundRect(box, 18 * U, 18 * U, fill(Forge.surface))
        c.drawRoundRect(box, 18 * U, 18 * U, Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE; strokeWidth = 2f; color = Forge.hairline.toArgb()
        })
        val inner = RectF(box.left + 34f, box.top + 26f, box.right - 26f, box.bottom - 26f)
        drawCurve(c, RectF(inner.left, inner.top, inner.right, inner.bottom - 50f), card, U, f)
        drawLegend(c, card, f, inner.left, inner.bottom)
        drawTiles(c, tiles, f, tilesTop, tileH)
    }

    /**
     * The stress curve inside [r], as the result screen draws it: % of the starting speed over the run's whole length,
     * gridlines at 100 / 75 / 50 %, the scale on the right, the first slowdown as an amber dashed line. [u] is pixels per
     * dp (the image: [U]; Present: the screen's density).
     */
    fun drawCurve(c: Canvas, r: RectF, card: RunCard.Stress, u: Float, f: CardFonts) {
        val label = paint(f.mono, 10f * u, Forge.ink2.toArgb())
        val labelEnd = paint(f.mono, 10f * u, Forge.ink2.toArgb(), align = Paint.Align.RIGHT)
        val plot = RectF(r.left, r.top + 6f * u, r.right - 40f * u, r.bottom - 20f * u)
        val yMax = card.yMax
        fun yOf(v: Double) = plot.bottom - (v / yMax).toFloat().coerceIn(0f, 1f) * plot.height()

        val grid = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Forge.hairline.toArgb(); strokeWidth = u }
        for (g in listOf(100.0, 75.0, 50.0)) c.drawLine(plot.left, yOf(g), plot.right, yOf(g), grid)
        c.drawLine(plot.left, plot.bottom, plot.right, plot.bottom, grid)
        for (g in listOf(100, 50)) c.drawText("$g%", plot.right + 6f * u, capBaseline(label, yOf(g.toDouble())), label)
        c.drawText("0", plot.left, plot.bottom + 15f * u, label)
        c.drawText(card.endLabel, plot.right, plot.bottom + 15f * u, labelEnd)

        val pts = card.curve
        if (pts.isEmpty()) {
            c.drawText("No curve for this run", plot.centerX(), plot.centerY(),
                paint(f.displayMedium, 14f * u, Forge.ink2.toArgb(), align = Paint.Align.CENTER))
            return
        }
        val n = pts.size
        fun xOf(i: Int) = if (n == 1) plot.left else plot.left + i.toFloat() / (n - 1) * plot.width()
        val line = Path()
        pts.forEachIndexed { i, v -> if (i == 0) line.moveTo(xOf(i), yOf(v)) else line.lineTo(xOf(i), yOf(v)) }
        if (n == 1) line.lineTo(plot.right, yOf(pts[0]))
        val lastX = if (n == 1) plot.right else xOf(n - 1)
        val area = Path(line).apply { lineTo(lastX, plot.bottom); lineTo(plot.left, plot.bottom); close() }
        c.drawPath(area, Paint(Paint.ANTI_ALIAS_FLAG).apply {
            shader = LinearGradient(0f, plot.top, 0f, plot.bottom, Forge.teal.copy(alpha = 0.16f).toArgb(),
                Forge.teal.copy(alpha = 0f).toArgb(), Shader.TileMode.CLAMP)
        })
        c.drawPath(line, Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Forge.teal.toArgb(); style = Paint.Style.STROKE; strokeWidth = 2f * u
            strokeJoin = Paint.Join.ROUND; strokeCap = Paint.Cap.ROUND
        })
        card.slowdownAt?.let { at ->
            val x = plot.left + at * plot.width()
            c.drawLine(x, plot.top, x, plot.bottom, Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Forge.amber.toArgb(); strokeWidth = 1.2f * u; style = Paint.Style.STROKE
                pathEffect = DashPathEffect(floatArrayOf(4f * u, 4f * u), 0f)
            })
        }
    }

    /** "● Speed, start = 100%   ● First slowdown" on [baseline]. */
    private fun drawLegend(c: Canvas, card: RunCard.Stress, f: CardFonts, x: Float, baseline: Float) {
        val p = paint(f.displayMedium, 28f, Forge.ink1.toArgb())
        val cap = Rect().also { p.getTextBounds("H", 0, 1, it) }.height()
        var cx = x
        fun item(color: Color, text: String) {
            c.drawCircle(cx + 9f, baseline - cap / 2f, 9f, fill(color))
            c.drawText(text, cx + 28f, baseline, p)
            cx += 28f + p.measureText(text) + 40f
        }
        item(Forge.teal, "Speed, start = 100%")
        if (card.slowdownAt != null) item(Forge.amber, "First slowdown")
    }

    /** The tiles side by side, as the kit's stat tile: eyebrow, value (heat in ember), a caption of up to two lines. */
    private fun drawTiles(c: Canvas, tiles: List<RunCard.Tile>, f: CardFonts, top: Float, h: Float) {
        if (tiles.isEmpty()) return
        val gap = 24f
        val tw = (WIDTH - 2 * M - gap * (tiles.size - 1)) / tiles.size
        val pad = 28f
        val stroke = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE; strokeWidth = 2f; color = Forge.hairline.toArgb() }
        tiles.forEachIndexed { i, t ->
            val left = M + i * (tw + gap)
            val r = RectF(left, top, left + tw, top + h)
            c.drawRoundRect(r, 16 * U, 16 * U, fill(Forge.surface))
            c.drawRoundRect(r, 16 * U, 16 * U, stroke)
            val inner = tw - 2 * pad
            val eyebrow = t.label.uppercase(Locale.getDefault())
            c.drawText(eyebrow, left + pad, top + pad + 20f, fit(paint(f.mono, 26f, Forge.ink2.toArgb(), spacing = 0.14f), eyebrow, inner))
            c.drawText(t.value, left + pad, top + 108f,
                fit(paint(f.monoBold, 60f, (if (t.heat) Forge.emberText else Forge.ink0).toArgb()), t.value, inner))
            t.caption?.let { cap ->
                val l = layout(cap, TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
                    typeface = f.displayMedium; textSize = 24f; color = Forge.ink1.toArgb()
                }, inner.toInt(), maxLines = 2)
                c.save(); c.translate(left + pad, top + 126f); l.draw(c); c.restore()
            }
        }
    }

    /** A pill as the kit draws it: the colour at 10 %, a dot and the words, centred on [cy]; from [x] (or ending at it). */
    private fun drawPill(c: Canvas, text: String, color: Color, f: CardFonts, size: Float, height: Float, x: Float, cy: Float,
                         fromRight: Boolean = false, maxW: Float = WIDTH - 2 * M): RectF {
        val p = paint(f.display, size, color.toArgb())
        val dot = height * 0.24f
        val padL = height * 0.40f
        val between = height * 0.26f
        val padR = height * 0.48f
        fun width() = padL + dot + between + p.measureText(text) + padR
        while (width() > maxW && p.textSize > 18f) p.textSize *= 0.95f
        val left = if (fromRight) x - width() else x
        val r = RectF(left, cy - height / 2, left + width(), cy + height / 2)
        c.drawRoundRect(r, height / 2, height / 2, fill(color.copy(alpha = 0.10f)))
        c.drawCircle(r.left + padL + dot / 2, cy, dot / 2, fill(color))
        c.drawText(text, r.left + padL + dot + between, capBaseline(p, cy), p)
        return r
    }

    /** The server's first highlight, a teal dot and up to two lines; its bottom. */
    private fun drawHighlight(c: Canvas, text: String, f: CardFonts, top: Float): Float {
        val p = TextPaint(Paint.ANTI_ALIAS_FLAG).apply { typeface = f.displayMedium; textSize = 36f; color = Forge.ink0.toArgb() }
        val indent = 38f
        val l = layout(text, p, (WIDTH - 2 * M - indent).toInt(), maxLines = 2)
        val cap = Rect().also { p.getTextBounds("H", 0, 1, it) }.height()
        c.drawCircle(M + 9f, top + l.getLineBaseline(0) - cap / 2f, 9f, fill(Forge.teal))
        c.save(); c.translate(M + indent, top); l.draw(c); c.restore()
        return top + l.height
    }

    /**
     * The device's name: one line from [maxSize] down to [minOne]; past that at words onto two lines (down to 36 px);
     * an ellipsis only when even that can't hold it.
     */
    private fun nameLayout(text: String, f: CardFonts, width: Float, maxSize: Float, minOne: Float): StaticLayout {
        val p = TextPaint(Paint.ANTI_ALIAS_FLAG).apply { typeface = f.display; color = Forge.ink0.toArgb(); letterSpacing = -0.03f }
        var size = maxSize
        while (size >= minOne) {
            p.textSize = size
            if (p.measureText(text) <= width) return layout(text, p, width.toInt())
            size -= 2f
        }
        val words = text.split(' ').filter { it.isNotEmpty() }
        size = minOne
        while (size >= 36f) {
            p.textSize = size
            val l = layout(text, p, width.toInt())
            if (l.lineCount <= 2 && words.all { p.measureText(it) <= width }) return l
            size -= 2f
        }
        return layout(text, p, width.toInt(), maxLines = 2)
    }

    private fun layout(text: String, p: TextPaint, width: Int, maxLines: Int = Int.MAX_VALUE): StaticLayout =
        StaticLayout.Builder.obtain(text, 0, text.length, p, width)
            .setMaxLines(maxLines).setEllipsize(if (maxLines == Int.MAX_VALUE) null else TextUtils.TruncateAt.END)
            .setIncludePad(false).setAlignment(Layout.Alignment.ALIGN_NORMAL).setLineSpacing(0f, 0.96f).build()

    fun paint(tf: Typeface, size: Float, color: Int, spacing: Float = 0f, align: Paint.Align = Paint.Align.LEFT) =
        Paint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = tf; textSize = size; this.color = color; letterSpacing = spacing; textAlign = align
        }

    private fun fill(color: Color) = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = color.toArgb() }

    /** The baseline that centres [p]'s capitals on [cy]. */
    private fun capBaseline(p: Paint, cy: Float): Float = cy - Rect().also { p.getTextBounds("H", 0, 1, it) }.exactCenterY()

    /** Shrinks [p] until [text] fits [maxW]. */
    private fun fit(p: Paint, text: String, maxW: Float): Paint {
        while (p.measureText(text) > maxW && p.textSize > 12f) p.textSize *= 0.95f
        return p
    }

    private fun ellipsize(text: String, p: Paint, maxW: Float): String =
        TextUtils.ellipsize(text, TextPaint(p), maxW, TextUtils.TruncateAt.END).toString()
}
