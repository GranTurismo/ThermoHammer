using System.Globalization;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Media;
using ThermoHammer.Engine;

namespace ThermoHammer.UI;

// ─────────────────────────────────────────────────────────────────────────────
// THE BARS AND CHARTS — the result's gauge (where a score falls among the same
// model), the typical-range bar, sections against a typical unit with the
// difference in words, the run's five-part progress, the score over time and the
// heat test's speed. Every one carries a text description for screen readers.
// ─────────────────────────────────────────────────────────────────────────────

/// <summary>
/// The typical-range bar: a track, the p25–p75 band in green ([band]), a dashed median tick, and "You" (an ink line under an ink pill) at
/// the run's total, on a scale from min(total, p25) × 0.9 to max(total, best) × 1.02.
/// </summary>
public sealed class RangeBar : FrameworkElement
{
    protected override System.Windows.Automation.Peers.AutomationPeer OnCreateAutomationPeer() => new ChartPeer(this);

    private readonly int total;
    private readonly VerdictStats stats;
    private readonly bool band;

    public RangeBar(int total, VerdictStats stats, bool band)
    {
        this.total = total; this.stats = stats; this.band = band;
        Height = 62;
        AutomationProperties.SetName(this, band
            ? $"Your run {total.N0()}; typical for this model {stats.P25.N0()} to {stats.P75.N0()}; median {stats.Median.N0()}"
            : $"Your run {total.N0()}; median of this model {stats.Median.N0()}");
    }

    protected override void OnRender(DrawingContext dc)
    {
        double w = ActualWidth, h = ActualHeight;
        if (w <= 0) return;
        var (lo, hi) = ResultVerdict.RangeScale(total, stats);
        double X(double v) => Math.Clamp((v - lo) / (hi - lo), 0, 1) * w;
        double mid = 44, th = 10;
        dc.DrawRoundedRectangle(D.Track.Brush(), null, new Rect(0, mid - th / 2, w, th), th / 2, th / 2);
        if (band)
            dc.DrawRoundedRectangle(D.Mint.WithAlpha(0.45).Brush(), null, new Rect(X(stats.P25), mid - th / 2, Math.Max(3, X(stats.P75) - X(stats.P25)), th), th / 2, th / 2);
        double mx = Math.Round(X(stats.Median)) + 0.5;
        dc.DrawLine(D.Ink0.WithAlpha(0.45).Pen(1, new DashStyle([3, 3], 0)), new Point(mx, mid - 14), new Point(mx, mid + 14));
        double yx = Math.Round(X(total));
        dc.DrawLine(D.Ink0.Pen(2, cap: PenLineCap.Round), new Point(yx, 20), new Point(yx, mid + 14));
        double lw = 44, lx = Math.Clamp(yx - lw / 2, 0, Math.Max(0, w - lw));
        dc.DrawRoundedRectangle(D.Ink0.Brush(), null, new Rect(lx, 0, lw, 22), 11, 11);
        dc.DrawText("You", 13, D.OnInk, new Point(lx + lw / 2, 11), 0.5, 0.5, Forge.W.Bold);
        _ = h;
    }
}

/// <summary>
/// Sections as rows: the name over its points, a bar that leaves a centre line to the right (faster than a typical unit) or the left (slower),
/// and the difference in words. Green when faster, grey for the few percent every unit varies by, amber from 10 % slower.
/// </summary>
public static class SectionBars
{
    /// <summary>"3% faster", "12% slower", "the same".</summary>
    public static string Words(double pct)
    {
        string n = Math.Abs(pct).ToString("0.#", System.Globalization.CultureInfo.InvariantCulture);
        return pct > 0.05 ? $"{n}% faster" : pct < -0.05 ? $"{n}% slower" : "the same";
    }

    public static Color WordsColor(double pct) => pct > 0.05 ? D.Teal : pct <= -10 ? D.Amber : D.Ink1;
    private static Color Fill(double pct) => pct > 0 ? D.Mint : pct <= -10 ? D.Amber : D.Ink2;

    /// <summary>One row per section that has a median: (key, this run's score, the model's median).</summary>
    public static FrameworkElement Diverging(IReadOnlyList<(string key, int score, int median)> rows)
    {
        var col = Ui.VStack(0);
        foreach (var (key, score, median) in rows)
        {
            int pct = ResultVerdict.SectionDiff(score, median) ?? 0;
            var bar = new DiffBar(pct / 25.0, Fill(pct));
            AutomationProperties.SetName(bar, $"{D.SectionName(key)}: {Words(pct)} than a typical unit");
            Add(col, Line(D.SectionName(key), $"{score.N0()} points", bar, 110, Words(pct), WordsColor(pct), false));
        }
        return col;
    }

    /// <summary>Any changes in % as the same rows: (label, change, bold) — the update's Overall and sections on My PC.</summary>
    public static FrameworkElement Percent(IReadOnlyList<(string label, double pct, bool bold)> rows)
    {
        var col = Ui.VStack(0);
        foreach (var (label, pct, bold) in rows)
        {
            var bar = new DiffBar(pct / 25.0, Fill(pct));
            AutomationProperties.SetName(bar, $"{label}: {Words(pct)}");
            Add(col, Line(label, null, bar, 110, Words(pct), WordsColor(pct), bold));
        }
        return col;
    }

    /// <summary>Nothing to compare with: each section as a plain bar in its colour, the longest section (at least the 9,000 reference) the whole track.</summary>
    public static FrameworkElement Plain(IReadOnlyList<(string key, int score)> rows)
    {
        double max = FullBar(rows);
        var col = Ui.VStack(0);
        foreach (var (key, score) in rows)
        {
            var bar = new PlainBar(score / max, D.Section(key));
            AutomationProperties.SetName(bar, $"{D.SectionName(key)}: {score.N0()} points");
            Add(col, Line(D.SectionName(key), $"{score.N0()} points", bar, 190, null, D.Ink0, false));
        }
        return col;
    }

    /// <summary>What a full plain bar stands for.</summary>
    public static int FullBar(IReadOnlyList<(string key, int score)> rows) => (int)Math.Max(BenchmarkScore.RefPoints, rows.Count == 0 ? 0 : rows.Max(r => r.score));

    private static void Add(Flex col, UIElement row)
    {
        if (col.Children.Count > 0) col.Children.Add(Ui.Line(D.Divider));
        col.Children.Add(row);
    }

    private static FrameworkElement Line(string label, string? under, FrameworkElement bar, double barWidth, string? value, Color valueColor, bool bold)
    {
        var words = Ui.VStack(1, D.Title(label, 17));
        if (under != null) words.Children.Add(D.Mono(under, 14, D.Ink1, Forge.W.Regular));
        words.VerticalAlignment = VerticalAlignment.Center;
        bar.Width = barWidth;
        bar.Height = 24;
        var row = D.Row(12, words.Grow(), bar);
        if (value != null) row.Children.Add(D.Mono(value, 15, valueColor, bold ? Forge.W.Black : Forge.W.Bold, TextAlignment.Right).Size(w: 98).Also(t => t.VerticalAlignment = VerticalAlignment.Center));
        row.MinHeight = 58;
        row.Margin = new Thickness(0, 4, 0, 4);
        return row;
    }

    /// <summary>[share] −1…1 of the half width from the centre line; a small difference still shows as a dot.</summary>
    private sealed class DiffBar(double share, Color color) : FrameworkElement
    {
        protected override System.Windows.Automation.Peers.AutomationPeer OnCreateAutomationPeer() => new ChartPeer(this);

        protected override void OnRender(DrawingContext dc)
        {
            double w = ActualWidth, h = ActualHeight, c = w / 2, t = 8, gap = 3, room = c - gap;
            dc.DrawRoundedRectangle(D.Hair2.Brush(), null, new Rect(c - 1, 2, 2, h - 4), 1, 1);
            if (share == 0) return;
            double len = Math.Clamp(Math.Abs(share) * room, t, room);
            dc.DrawRoundedRectangle(color.Brush(), null, new Rect(share > 0 ? c + gap : c - gap - len, (h - t) / 2, len, t), t / 2, t / 2);
        }
    }

    /// <summary>[fill] 0…1 of the width.</summary>
    private sealed class PlainBar(double fill, Color color) : FrameworkElement
    {
        protected override System.Windows.Automation.Peers.AutomationPeer OnCreateAutomationPeer() => new ChartPeer(this);

        protected override void OnRender(DrawingContext dc)
        {
            double w = ActualWidth, h = ActualHeight, t = 8;
            dc.DrawRoundedRectangle(D.Track.Brush(), null, new Rect(0, (h - t) / 2, w, t), t / 2, t / 2);
            dc.DrawRoundedRectangle(color.Brush(), null, new Rect(0, (h - t) / 2, w * Math.Clamp(fill, 0.03, 1), t), t / 2, t / 2);
        }
    }
}

/// <summary>The benchmark's five parts as segments in their colours: done full, the running one filled as far as it got, the rest dim.</summary>
public sealed class SegmentProgress : FrameworkElement
{
    protected override System.Windows.Automation.Peers.AutomationPeer OnCreateAutomationPeer() => new ChartPeer(this);

    private (Color color, double fill)[] segments = [];

    public SegmentProgress() { Height = 6; }

    public void Update(IReadOnlyList<(Color color, double fill)> s)
    {
        segments = [.. s];
        InvalidateVisual();
        int done = s.Count(x => x.fill >= 1);
        AutomationProperties.SetName(this, $"{done} of {s.Count} parts done");
    }

    protected override void OnRender(DrawingContext dc)
    {
        if (segments.Length == 0) return;
        double gap = 4, w = (ActualWidth - gap * (segments.Length - 1)) / segments.Length, h = ActualHeight;
        for (int i = 0; i < segments.Length; i++)
        {
            var (c, f) = segments[i];
            double x = i * (w + gap);
            dc.DrawRoundedRectangle(c.WithAlpha(0.18).Brush(), null, new Rect(x, 0, w, h), h / 2, h / 2);
            if (f > 0) dc.DrawRoundedRectangle(c.Brush(), null, new Rect(x, 0, Math.Max(h, w * Math.Min(1, f)), h), h / 2, h / 2);
        }
    }
}

/// <summary>
/// This PC's benchmark totals, one point per run, evenly spaced: a green line through the runs on normal settings, hollow amber points for
/// runs made with power saving on, and a dashed amber marker where Windows' version changed, labelled with the new version.
/// </summary>
public sealed class TotalsChart : FrameworkElement
{
    protected override System.Windows.Automation.Peers.AutomationPeer OnCreateAutomationPeer() => new ChartPeer(this);

    public sealed record Point_(int Total, bool PowerSaving, string? Os, DateTime At);

    private readonly IReadOnlyList<Point_> points;

    public TotalsChart(IReadOnlyList<Point_> points)
    {
        this.points = points;
        Height = 200;
        int changes = Enumerable.Range(1, Math.Max(0, points.Count - 1)).Count(i => OsChanged(i));
        AutomationProperties.SetName(this, points.Count == 0 ? "No runs yet" :
            $"{points.Count} runs from {points.Min(p => p.Total).N0()} to {points.Max(p => p.Total).N0()} points; the latest {points[^1].Total.N0()}" +
            (changes > 0 ? $"; Windows changed {changes} time{(changes == 1 ? "" : "s")}" : ""));
    }

    private bool OsChanged(int i) => points[i].Os is { Length: > 0 } now && points[i - 1].Os is { Length: > 0 } was && now != was;

    private static string K(double v) => v >= 10000 ? $"{v / 1000:0}k" : $"{v / 1000:0.#}k";

    protected override void OnRender(DrawingContext dc)
    {
        double w = ActualWidth, h = ActualHeight;
        if (points.Count == 0 || w < 60) return;
        double left = 46, right = 12, top = 24, bottom = 28;
        int hi = points.Max(p => p.Total), lo = points.Min(p => p.Total);
        double span = Math.Max(1, hi - lo), pad = span * 0.15 + (hi == lo ? hi * 0.05 : 0);
        double yLo = Math.Max(0, lo - pad), yHi = hi + pad;
        double Y(double v) => top + (h - top - bottom) * (1 - (v - yLo) / (yHi - yLo));
        double X(int i) => points.Count == 1 ? (left + w - right) / 2 : left + (w - left - right) * i / (points.Count - 1);
        var grid = D.Divider.Pen(1);
        for (int g = 0; g <= 2; g++)
        {
            double v = yLo + (yHi - yLo) * g / 2, y = Math.Round(Y(v)) + 0.5;
            dc.DrawLine(grid, new Point(left, y), new Point(w - right, y));
            dc.DrawText(K(v), 13, D.Ink1, new Point(left - 8, y), 1, 0.5);
        }
        // where Windows changed: between the two runs, labelled with the new version
        var dash = D.Amber.WithAlpha(0.8).Pen(1.5, new DashStyle([3, 3], 0));
        for (int i = 1; i < points.Count; i++)
        {
            if (!OsChanged(i)) continue;
            double x = Math.Round((X(i - 1) + X(i)) / 2) + 0.5;
            dc.DrawLine(dash, new Point(x, top - 4), new Point(x, h - bottom));
            dc.DrawText($"Windows {points[i].Os}", 13, D.Amber, new Point(Math.Min(x + 4, w - 4), 2), x + 4 > w - 140 ? 1 : 0, 0, Forge.W.Medium);
        }
        // the line through the normal runs
        var normal = Enumerable.Range(0, points.Count).Where(i => !points[i].PowerSaving).ToList();
        if (normal.Count >= 2)
        {
            var path = new StreamGeometry();
            using (var c = path.Open())
            {
                c.BeginFigure(new Point(X(normal[0]), Y(points[normal[0]].Total)), false, false);
                foreach (int i in normal.Skip(1)) c.LineTo(new Point(X(i), Y(points[i].Total)), true, true);
            }
            path.Freeze();
            var pen = new Pen(D.Mint.Brush(), 2.5) { LineJoin = PenLineJoin.Round, StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round };
            pen.Freeze();
            dc.DrawGeometry(null, pen, path);
        }
        for (int i = 0; i < points.Count; i++)
        {
            var c = new Point(X(i), Y(points[i].Total));
            if (points[i].PowerSaving) dc.DrawEllipse(D.Surface.Brush(), D.Amber.Pen(2), c, 4.5, 4.5);
            else dc.DrawEllipse(D.Mint.Brush(), D.Surface.Pen(2), c, 5, 5);
        }
        // months under the first point of each
        string? lastMonth = null;
        for (int i = 0; i < points.Count; i++)
        {
            string m = points[i].At.ToString("MMM", CultureInfo.InvariantCulture);
            if (m == lastMonth) continue;
            lastMonth = m;
            dc.DrawText(m, 13, D.Ink1, new Point(X(i), h - 6), points.Count == 1 ? 0.5 : i == 0 ? 0 : i == points.Count - 1 ? 1 : 0.5, 1);
        }
    }
}

/// <summary>
/// Speed over time, as % of each run's own starting speed (RunArt.SpeedCurve): one green curve with its first
/// slowdown, or two runs (compare: A green, B blue), each drawn over its whole length. The pointer reads out the values under it.
/// </summary>
public sealed class SpeedChart : FrameworkElement
{
    protected override System.Windows.Automation.Peers.AutomationPeer OnCreateAutomationPeer() => new ChartPeer(this);

    private readonly IReadOnlyList<CurveLine> lines;
    private readonly int minutes;
    private double? pointerX;

    public SpeedChart(IReadOnlyList<(double sec, double pct)> curve, int minutes, int? slowdownSec)
        : this([new CurveLine(curve, D.Mint, slowdownSec)], minutes) { }

    public SpeedChart(IReadOnlyList<CurveLine> lines, int minutes)
    {
        this.lines = lines; this.minutes = Math.Max(1, minutes);
        Height = 200;
        string Say(CurveLine l) => l.Points.Count == 0 ? "no speed recorded" :
            $"from {l.Points[0].Pct:0}% to {l.Points[^1].Pct:0}% of the starting speed, lowest {l.Points.Min(c => c.Pct):0}%" +
            (l.SlowdownSec is { } s ? $"; first slowdown at {StressSlowdown.Clock(s)}" : "");
        AutomationProperties.SetName(this, $"Speed over {minutes} minutes: " + string.Join("; against ", lines.Select(Say)));
    }

    protected override void OnMouseMove(System.Windows.Input.MouseEventArgs e) { pointerX = e.GetPosition(this).X; InvalidateVisual(); }
    protected override void OnMouseLeave(System.Windows.Input.MouseEventArgs e) { pointerX = null; InvalidateVisual(); }

    private double End => Math.Max(minutes * 60, lines.Where(l => l.Points.Count > 0).Select(l => l.Points[^1].Sec).DefaultIfEmpty(0).Max());

    protected override void OnRender(DrawingContext dc)
    {
        double w = ActualWidth, h = ActualHeight;
        dc.DrawRectangle(Brushes.Transparent, null, new Rect(0, 0, w, h));   // the whole chart takes the pointer
        RunArt.SpeedCurve(dc, new Rect(0, 0, w, h), lines, End, 1, Forge.PixelsPerDip, light: true);
        if (pointerX is not { } px) return;
        // the plot's left edge as SpeedCurve lays it out: the "100%" label and its gap
        double left = Forge.Text("100%", 13, D.Ink1).Width + 10, right = w - 10;
        if (px < left || px > right) return;
        double sec = (px - left) / (right - left) * End;
        var parts = new List<(string, Color)>();
        foreach (var l in lines)
        {
            if (l.Points.Count == 0 || sec > l.Points[^1].Sec + 1) continue;
            var near = l.Points.MinBy(p => Math.Abs(p.Sec - sec));
            parts.Add(($"{near.Pct:0}%", l.Color));
        }
        if (parts.Count == 0) return;
        dc.DrawLine(D.Ink1.WithAlpha(0.4).Pen(1, new DashStyle([3, 3], 0)), new Point(px, 22), new Point(px, h - 26));
        string clock = StressSlowdown.Clock((int)sec);
        var texts = new List<FormattedText> { Forge.Text(clock, 13, D.Ink1, Forge.W.Medium) };
        texts.AddRange(parts.Select(p => Forge.Text(p.Item1, 13, D.Readable(p.Item2), Forge.W.Bold)));
        double width = texts.Sum(t => t.Width) + 10 * (texts.Count - 1) + 16, x = Math.Clamp(px - width / 2, 0, Math.Max(0, w - width));
        SoftShadow.Draw(dc, Soft.Segment, new Rect(x, 0, width, 22), 11);
        dc.DrawRoundedRectangle(D.Surface.Brush(), D.Hair.Pen(1), new Rect(x, 0, width, 22), 11, 11);
        double at = x + 8;
        foreach (var t in texts) { dc.DrawText(t, new Point(at, 11 - t.Height / 2)); at += t.Width + 10; }
    }
}

/// <summary>What a screen reader is told a chart is: a picture whose name (AutomationProperties.Name) describes it in words.</summary>
internal sealed class ChartPeer(FrameworkElement owner) : System.Windows.Automation.Peers.FrameworkElementAutomationPeer(owner)
{
    protected override System.Windows.Automation.Peers.AutomationControlType GetAutomationControlTypeCore() =>
        System.Windows.Automation.Peers.AutomationControlType.Image;
    protected override string GetClassNameCore() => "Chart";
}

/// <summary>
/// My PC's score line: one point per run, oldest to newest, a green line over a faint fill, the newest run a dot, the month under the first run of
/// each (the points come from <see cref="ScoresSpark"/>). Plain on purpose: the detailed chart (power saving, Windows changes) is further down.
/// </summary>
public sealed class ScoreSpark : FrameworkElement
{
    protected override System.Windows.Automation.Peers.AutomationPeer OnCreateAutomationPeer() => new ChartPeer(this);

    private readonly IReadOnlyList<(int Score, DateTime At)> runs;

    public ScoreSpark(IReadOnlyList<(int Score, DateTime At)> runs)
    {
        this.runs = runs;
        Height = 104;
        AutomationProperties.SetName(this, runs.Count == 0 ? "No runs yet" :
            $"{runs.Count} run{(runs.Count == 1 ? "" : "s")} from {runs.Min(r => r.Score).N0()} to {runs.Max(r => r.Score).N0()} points; the latest {runs[^1].Score.N0()}");
    }

    protected override void OnRender(DrawingContext dc)
    {
        double w = ActualWidth, h = ActualHeight;
        if (runs.Count == 0 || w < 60) return;
        double top = 10, bottom = h - 26, left = 8, right = w - 10;
        var pts = ScoresSpark.Points(runs.Select(r => (double)r.Score).ToList(), left, right, top, bottom).Select(p => new Point(p.x, p.y)).ToList();
        if (pts.Count >= 2)
        {
            var area = new StreamGeometry();
            using (var c = area.Open())
            {
                c.BeginFigure(new Point(pts[0].X, bottom + 4), true, true);
                foreach (var p in pts) c.LineTo(p, false, false);
                c.LineTo(new Point(pts[^1].X, bottom + 4), false, false);
            }
            area.Freeze();
            dc.DrawGeometry(D.Mint.WithAlpha(0.14).Brush(), null, area);
            var line = new StreamGeometry();
            using (var c = line.Open())
            {
                c.BeginFigure(pts[0], false, false);
                foreach (var p in pts.Skip(1)) c.LineTo(p, true, true);
            }
            line.Freeze();
            var pen = new Pen(D.Mint.Brush(), 2.5) { LineJoin = PenLineJoin.Round, StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round };
            pen.Freeze();
            dc.DrawGeometry(null, pen, line);
        }
        dc.DrawEllipse(D.Mint.Brush(), null, pts[^1], 5.5, 5.5);
        foreach (var (index, label) in ScoresSpark.Months(runs.Select(r => r.At).ToList()))
            dc.DrawText(label, 14, D.Ink1, new Point(pts[index].X, h - 2), runs.Count == 1 ? 0.5 : index == 0 ? 0 : index == runs.Count - 1 ? 1 : 0.5, 1);
    }
}

/// <summary>
/// The result's gauge: a 220° arc filled up to where this run falls among its model's runs (<see cref="ResultGauge"/> gives the place, 0…1), a
/// white knob on it, a tick at a typical unit, "Slower" and "Faster" at the ends and the score in the middle. Amber when it is below typical.
/// </summary>
public sealed class SpeedGauge : Grid
{
    public SpeedGauge(double position, string model, bool below, UIElement score)
    {
        position = Math.Clamp(position, 0, 1);
        Width = 340; Height = 250;
        HorizontalAlignment = HorizontalAlignment.Center;
        var arc = new Arc(position, below ? D.Amber : D.Mint);
        string where = position < 0.4 ? "on the slower side" : position > 0.6 ? "on the faster side" : "typical";
        AutomationProperties.SetName(arc, $"Where your score falls among other {model}s, slower to faster: {where}");
        Children.Add(arc);
        Children.Add(new Border { Child = score, Padding = new Thickness(46, 40, 46, 0), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center });
        Children.Add(Ui.Text("Slower", 14, D.Ink1, ui: true).Align(HorizontalAlignment.Left, VerticalAlignment.Bottom).Pad(16, 0, 0, 0));
        Children.Add(Ui.Text("Faster", 14, D.Ink1, ui: true).Align(HorizontalAlignment.Right, VerticalAlignment.Bottom).Pad(0, 0, 16, 0));
    }

    private sealed class Arc(double position, Color fill) : FrameworkElement
    {
        protected override System.Windows.Automation.Peers.AutomationPeer OnCreateAutomationPeer() => new ChartPeer(this);

        protected override void OnRender(DrawingContext dc)
        {
            double u = ActualWidth / 320, r = 130 * u;
            var c = new Point(160 * u, 150 * u);
            Point At(double f, double radius)
            {
                double a = (160 + 220 * f) * Math.PI / 180;
                return new Point(c.X + radius * Math.Cos(a), c.Y + radius * Math.Sin(a));
            }
            void Sweep(double to, Color color)
            {
                if (to <= 0) return;
                var g = new StreamGeometry();
                using (var k = g.Open())
                {
                    k.BeginFigure(At(0, r), false, false);
                    k.ArcTo(At(to, r), new Size(r, r), 0, 220 * to > 180, SweepDirection.Clockwise, true, false);
                }
                g.Freeze();
                dc.DrawGeometry(null, color.Pen(16 * u, cap: PenLineCap.Round), g);
            }
            Sweep(1, D.Track);
            Sweep(position, fill);
            // a typical unit is the middle of the scale
            dc.DrawLine(D.Ink0.WithAlpha(0.55).Pen(2.5 * u, cap: PenLineCap.Round), At(0.5, r + 12 * u), At(0.5, r + 19 * u));
            var knob = At(position, r);
            dc.DrawEllipse(fill.Brush(), null, knob, 18.5 * u, 18.5 * u);
            dc.DrawEllipse(D.Surface.Brush(), null, knob, 11.5 * u, 11.5 * u);
        }
    }
}

/// <summary>
/// The heat result's "Speed over time" (Heat.dc.html): the run's speed as % of its start, a gridline at 100 %, the middle and the lowest
/// 20 % step (<see cref="HeatChartMath"/>), green until the slowdown starts and orange after it, a dashed marker "Starts slowing at 8 min" and a
/// dot at the end with its value. Drawn at a fixed 230 high: its words are drawn text, so nothing in it wraps or clips.
/// </summary>
public sealed class HeatChart : FrameworkElement
{
    protected override System.Windows.Automation.Peers.AutomationPeer OnCreateAutomationPeer() => new ChartPeer(this);

    private readonly IReadOnlyList<(double sec, double pct)> curve;
    private readonly int endSec;
    private readonly int? slowdownSec;

    public HeatChart(IReadOnlyList<(double sec, double pct)> curve, int endSec, int? slowdownSec)
    {
        this.curve = curve;
        this.endSec = Math.Max(1, endSec);
        this.slowdownSec = slowdownSec;
        Height = 230;
        AutomationProperties.SetName(this, curve.Count == 0 ? "Speed over time: nothing recorded" :
            $"Speed over time, from {curve[0].pct:0}% to {curve[^1].pct:0}% of its starting speed, lowest {curve.Min(c => c.pct):0}%" +
            (slowdownSec is { } s ? $"; starts slowing at {HeatWords.Minutes(s)}" : "; never slowed down"));
    }

    private static Pen Line(Color c)
    {
        var pen = new Pen(c.Brush(), 3) { LineJoin = PenLineJoin.Round, StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round };
        pen.Freeze();
        return pen;
    }

    private static void Poly(DrawingContext dc, IReadOnlyList<Point> pts, Pen pen)
    {
        if (pts.Count < 2) return;
        var g = new StreamGeometry();
        using (var c = g.Open())
        {
            c.BeginFigure(pts[0], false, false);
            foreach (var p in pts.Skip(1)) c.LineTo(p, true, true);
        }
        g.Freeze();
        dc.DrawGeometry(null, pen, g);
    }

    protected override void OnRender(DrawingContext dc)
    {
        double w = ActualWidth, h = ActualHeight;
        if (w < 120) return;
        double left = 50, right = w - 12, top = 10, bottom = h - 34;
        double end = Math.Max(endSec, curve.Count > 0 ? curve[^1].sec : 0);
        double lowest = curve.Count > 0 ? curve.Min(c => c.pct) : 100;
        int[] grid = HeatChartMath.Gridlines(lowest);
        double low = grid[2];
        var gridPen = D.Divider.Pen(1);
        foreach (int g in grid)
        {
            double y = Math.Round(HeatChartMath.Y(g, low, top, bottom)) + 0.5;
            dc.DrawLine(gridPen, new Point(left, y), new Point(right, y));
            dc.DrawText($"{g}%", 14, D.Ink1, new Point(left - 8, y), 1, 0.5);
        }
        Point P((double sec, double pct) c) => new(HeatChartMath.X(c.sec, end, left, right), HeatChartMath.Y(c.pct, low, top, bottom));
        var (mint, ember) = HeatChartMath.Split(curve, slowdownSec);
        Poly(dc, mint.Select(P).ToList(), Line(D.Mint));
        Poly(dc, ember.Select(P).ToList(), Line(D.Ember));
        var line = curve.Select(P).ToList();
        // words at [x], at the first of [ys] where the line keeps 6 px away from them, else at the one it leaves most room (on white, so they read)
        void Label(FormattedText t, double x, params double[] ys)
        {
            double Room(double y) => line.Where(p => p.X > x - 6 && p.X < x + t.Width + 6).Select(p => Math.Max(y - p.Y, p.Y - (y + t.Height))).DefaultIfEmpty(99).Min();
            double at = ys.FirstOrDefault(y => Room(y) >= 6, double.NaN);
            if (double.IsNaN(at))
            {
                at = ys.MaxBy(Room);
                if (Room(at) < 1) dc.DrawRoundedRectangle(D.Surface.WithAlpha(0.88).Brush(), null, new Rect(x - 4, at - 1, t.Width + 8, t.Height + 2), 6, 6);
            }
            dc.DrawText(t, new Point(x, at));
        }
        // the slowdown: a dashed marker with its words, on the side with room
        if (slowdownSec is { } s && ember.Count > 0)
        {
            double x = Math.Round(HeatChartMath.X(s, end, left, right)) + 0.5;
            dc.DrawLine(D.Ember.WithAlpha(0.7).Pen(1.5, new DashStyle([3, 3], 0)), new Point(x, top), new Point(x, bottom));
            string words = $"Starts slowing at {HeatWords.Minutes(s)}";
            double room = right - x - 12;
            var text = Forge.Text(words, 14, D.EmberText, Forge.W.Medium);
            bool onRight = text.Width <= room;
            Label(text, onRight ? x + 8 : x - 8 - text.Width, bottom - 8 - text.Height, top + 4);
        }
        // the end of the line: a dot and its value
        if (curve.Count > 0)
        {
            var last = P(curve[^1]);
            var color = slowdownSec != null && ember.Count > 0 ? D.Ember : D.Mint;
            dc.DrawEllipse(color.Brush(), null, last, 5, 5);
            // above the end of the line or under it, wherever the line itself is not
            var value = Forge.Text($"{curve[^1].pct:0}%", 15, D.Ink0, Forge.W.Bold);
            double over = last.Y - 12 - value.Height, under = last.Y + 14;
            double[] places = under + value.Height > bottom - 2 ? [over, over - 16] : over < top ? [under, under + 16] : [over, under, over - 16, under + 16];
            Label(value, last.X > left + 60 ? last.X - value.Width : last.X, places);
        }
        // the time axis: Start, the middle, the end
        dc.DrawText("Start", 14, D.Ink1, new Point(left, h - 4), 0, 1);
        if (end >= 120) dc.DrawText(HeatWords.Minutes((int)Math.Round(end / 2)), 14, D.Ink1, new Point((left + right) / 2, h - 4), 0.5, 1);
        dc.DrawText(HeatWords.Minutes((int)Math.Round(end)), 14, D.Ink1, new Point(right, h - 4), 1, 1);
    }
}
