using System.Globalization;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Media;
using ThermoHammer.Engine;

namespace ThermoHammer.UI;

// ─────────────────────────────────────────────────────────────────────────────
// THE REDESIGN'S BARS AND CHARTS — the typical-range bar (the model's quartiles,
// not a histogram: the server has quartiles), sections against a typical unit as
// diverging bars, the run's five-part progress, the score over time and the
// stress test's speed. Every one carries a text description for screen readers.
// ─────────────────────────────────────────────────────────────────────────────

/// <summary>
/// The typical-range bar: a track, the p25–p75 band in teal 35 % ([band]), a dashed median tick, and "You" (an ink0 line and label) at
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
        Height = 52;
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
        double ty = 26, th = 10;
        dc.DrawRoundedRectangle(Color.FromArgb(20, 255, 255, 255).Brush(), null, new Rect(0, ty, w, th), th / 2, th / 2);
        if (band)
            dc.DrawRoundedRectangle(D.Teal.WithAlpha(0.35).Brush(), null, new Rect(X(stats.P25), ty, Math.Max(3, X(stats.P75) - X(stats.P25)), th), th / 2, th / 2);
        var dash = new DashStyle([2, 2], 0);
        double mx = Math.Round(X(stats.Median)) + 0.5;
        dc.DrawLine(D.Ink1.Pen(1.5, dash), new Point(mx, ty - 6), new Point(mx, ty + th + 6));
        double yx = Math.Round(X(total)) + 0.5;
        dc.DrawLine(D.Ink0.Pen(2), new Point(yx, ty - 8), new Point(yx, ty + th + 8));
        var ft = Forge.Text("You", 12, D.Ink0, Forge.W.Bold, display: true);
        double lx = Math.Clamp(yx - ft.Width / 2, 0, Math.Max(0, w - ft.Width));
        dc.DrawText(ft, new Point(lx, 2));
        _ = h;
    }
}

/// <summary>Sections against a typical unit of the model: teal to the right for faster, amber to the left for slower, the % beside.</summary>
public static class SectionBars
{
    /// <summary>One row per section that has a median: (key, this run's score, the model's median).</summary>
    public static FrameworkElement Diverging(IReadOnlyList<(string key, int score, int median)> rows)
    {
        var diffs = rows.Select(r => (r.key, pct: ResultVerdict.SectionDiff(r.score, r.median) ?? 0)).ToList();
        double scale = Math.Max(10, diffs.Count == 0 ? 10 : diffs.Max(d => Math.Abs(d.pct)));
        var col = Ui.VStack(12);
        foreach (var (key, pct) in diffs)
        {
            var color = pct >= 0 ? D.Teal : D.Amber;
            string words = pct > 0 ? "faster" : pct < 0 ? "slower" : "the same";
            var bar = new DiffBar(pct / scale, color) { Height = 12 };
            AutomationProperties.SetName(bar, $"{D.SectionName(key)}: {Math.Abs(pct)}% {words} than a typical unit");
            col.Children.Add(Line(key, bar, ResultVerdict.DiffText(pct), pct < 0 ? D.Amber : pct > 0 ? D.Teal : D.Ink1));
        }
        return col;
    }

    /// <summary>Any changes in % as diverging bars: (label, dot colour, change, bold) — the update's Overall and sections on My PC.</summary>
    public static FrameworkElement Percent(IReadOnlyList<(string label, Color dot, double pct, bool bold)> rows)
    {
        double scale = Math.Max(5, rows.Count == 0 ? 5 : rows.Max(r => Math.Abs(r.pct)));
        var col = Ui.VStack(12);
        foreach (var (label, dot, pct, bold) in rows)
        {
            var color = pct >= 0 ? D.Teal : D.Amber;
            var bar = new DiffBar(pct / scale, color) { Height = bold ? 14 : 12 };
            string text = BenchmarkUpdateImpact.Pct(Math.Abs(pct));
            string value = pct > 0.05 ? $"+{text}%" : pct < -0.05 ? $"−{text}%" : "0%";
            AutomationProperties.SetName(bar, $"{label}: {value}");
            col.Children.Add(Line(label, dot, bar, value, pct < -0.05 ? D.Amber : pct > 0.05 ? D.Teal : D.Ink1, bold));
        }
        return col;
    }

    /// <summary>The first of its model: each section as a plain bar against the 9,000-point reference.</summary>
    public static FrameworkElement Plain(IReadOnlyList<(string key, int score)> rows)
    {
        double max = Math.Max(BenchmarkScore.RefPoints * 1.25, rows.Count == 0 ? 0 : rows.Max(r => r.score));
        var col = Ui.VStack(12);
        foreach (var (key, score) in rows)
        {
            var bar = new PlainBar(score / max, BenchmarkScore.RefPoints / max, D.Section(key)) { Height = 12 };
            AutomationProperties.SetName(bar, $"{D.SectionName(key)}: {score.N0()} points; the reference is {BenchmarkScore.RefPoints.N0()}");
            col.Children.Add(Line(key, bar, score.N0(), D.Ink0));
        }
        return col;
    }

    private static FrameworkElement Line(string key, FrameworkElement bar, string value, Color valueColor) =>
        Line(D.SectionName(key), D.Section(key), bar, value, valueColor, false);

    private static FrameworkElement Line(string label, Color dot, FrameworkElement bar, string value, Color valueColor, bool bold)
    {
        var g = new Grid();
        g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(150) });
        g.ColumnDefinitions.Add(new ColumnDefinition());
        g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(72) });
        var name = D.Row(8, D.Dot(dot), Ui.Text(label, 14, bold ? D.Ink0 : D.Ink1, bold ? Forge.W.Bold : Forge.W.Medium, display: true));
        g.Children.Add(name);
        bar.VerticalAlignment = VerticalAlignment.Center;
        Grid.SetColumn(bar, 1);
        g.Children.Add(bar);
        var v = D.Mono(value, 14, valueColor, Forge.W.Bold, TextAlignment.Right);
        v.VerticalAlignment = VerticalAlignment.Center;
        Grid.SetColumn(v, 2);
        g.Children.Add(v);
        return g;
    }

    /// <summary>[share] −1…1 of the half width from the centre line.</summary>
    private sealed class DiffBar(double share, Color color) : FrameworkElement
    {
        protected override System.Windows.Automation.Peers.AutomationPeer OnCreateAutomationPeer() => new ChartPeer(this);

        protected override void OnRender(DrawingContext dc)
        {
            double w = ActualWidth, h = ActualHeight, c = Math.Round(w / 2) + 0.5;
            dc.DrawRoundedRectangle(Color.FromArgb(12, 255, 255, 255).Brush(), null, new Rect(0, 0, w, h), h / 2, h / 2);
            double len = Math.Abs(share) * (w / 2 - 2);
            if (len >= 1)
                dc.DrawRoundedRectangle(color.Brush(), null, share >= 0 ? new Rect(c, 1, len, h - 2) : new Rect(c - len, 1, len, h - 2), (h - 2) / 2, (h - 2) / 2);
            dc.DrawLine(D.Ink2.Pen(1), new Point(c, -2), new Point(c, h + 2));
        }
    }

    /// <summary>[fill] 0…1 of the width, with the reference tick at [reference].</summary>
    private sealed class PlainBar(double fill, double reference, Color color) : FrameworkElement
    {
        protected override System.Windows.Automation.Peers.AutomationPeer OnCreateAutomationPeer() => new ChartPeer(this);

        protected override void OnRender(DrawingContext dc)
        {
            double w = ActualWidth, h = ActualHeight;
            dc.DrawRoundedRectangle(Color.FromArgb(12, 255, 255, 255).Brush(), null, new Rect(0, 0, w, h), h / 2, h / 2);
            double len = Math.Clamp(fill, 0, 1) * w;
            if (len >= 1) dc.DrawRoundedRectangle(color.Brush(), null, new Rect(0, 1, len, h - 2), (h - 2) / 2, (h - 2) / 2);
            double rx = Math.Round(reference * w) + 0.5;
            dc.DrawLine(D.Ink1.Pen(1.5, new DashStyle([2, 2], 0)), new Point(rx, -3), new Point(rx, h + 3));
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
/// This PC's benchmark totals, one point per run, evenly spaced: a teal line through the runs on normal settings, hollow amber points for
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
        double left = 40, right = 12, top = 22, bottom = 26;
        int hi = points.Max(p => p.Total), lo = points.Min(p => p.Total);
        double span = Math.Max(1, hi - lo), pad = span * 0.15 + (hi == lo ? hi * 0.05 : 0);
        double yLo = Math.Max(0, lo - pad), yHi = hi + pad;
        double Y(double v) => top + (h - top - bottom) * (1 - (v - yLo) / (yHi - yLo));
        double X(int i) => points.Count == 1 ? (left + w - right) / 2 : left + (w - left - right) * i / (points.Count - 1);
        var grid = Color.FromArgb(15, 255, 255, 255).Pen(1);
        for (int g = 0; g <= 2; g++)
        {
            double v = yLo + (yHi - yLo) * g / 2, y = Math.Round(Y(v)) + 0.5;
            dc.DrawLine(grid, new Point(left, y), new Point(w - right, y));
            dc.DrawText(K(v), 11, D.Ink2, new Point(left - 8, y), 1, 0.5);
        }
        // where Windows changed: between the two runs, labelled with the new version
        var dash = D.Amber.WithAlpha(0.8).Pen(1.5, new DashStyle([3, 3], 0));
        for (int i = 1; i < points.Count; i++)
        {
            if (!OsChanged(i)) continue;
            double x = Math.Round((X(i - 1) + X(i)) / 2) + 0.5;
            dc.DrawLine(dash, new Point(x, top - 4), new Point(x, h - bottom));
            dc.DrawText($"Windows {points[i].Os}", 11, D.Amber, new Point(Math.Min(x + 4, w - 4), 2), x + 4 > w - 120 ? 1 : 0, 0, Forge.W.Medium);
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
            var pen = new Pen(D.Teal.Brush(), 2) { LineJoin = PenLineJoin.Round, StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round };
            pen.Freeze();
            dc.DrawGeometry(null, pen, path);
        }
        for (int i = 0; i < points.Count; i++)
        {
            var c = new Point(X(i), Y(points[i].Total));
            if (points[i].PowerSaving) dc.DrawEllipse(D.Bg.Brush(), D.Amber.Pen(2), c, 4.5, 4.5);
            else dc.DrawEllipse(D.Teal.Brush(), D.Bg.Pen(2), c, 5, 5);
        }
        // months under the first point of each
        string? lastMonth = null;
        for (int i = 0; i < points.Count; i++)
        {
            string m = points[i].At.ToString("MMM", CultureInfo.InvariantCulture);
            if (m == lastMonth) continue;
            lastMonth = m;
            dc.DrawText(m, 11, D.Ink2, new Point(X(i), h - 6), points.Count == 1 ? 0.5 : i == 0 ? 0 : i == points.Count - 1 ? 1 : 0.5, 1);
        }
    }
}

/// <summary>
/// Speed over time, as % of each run's own starting speed (RunArt.SpeedCurve): the stress result's one teal curve with its first
/// slowdown, or two runs (compare: A teal, B ice), each drawn over its whole length. The pointer reads out the values under it.
/// </summary>
public sealed class SpeedChart : FrameworkElement
{
    protected override System.Windows.Automation.Peers.AutomationPeer OnCreateAutomationPeer() => new ChartPeer(this);

    private readonly IReadOnlyList<CurveLine> lines;
    private readonly int minutes;
    private double? pointerX;

    public SpeedChart(IReadOnlyList<(double sec, double pct)> curve, int minutes, int? slowdownSec)
        : this([new CurveLine(curve, D.Teal, slowdownSec)], minutes) { }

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
        RunArt.SpeedCurve(dc, new Rect(0, 0, w, h), lines, End, 1, Forge.PixelsPerDip);
        if (pointerX is not { } px) return;
        // the plot's left edge as SpeedCurve lays it out: the "100%" label and its gap
        double left = Forge.Text("100%", 11, D.Ink2).Width + 10, right = w - 10;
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
        dc.DrawLine(D.Ink1.WithAlpha(0.4).Pen(1, new DashStyle([3, 3], 0)), new Point(px, 16), new Point(px, h - 24));
        string clock = StressSlowdown.Clock((int)sec);
        var texts = new List<FormattedText> { Forge.Text(clock, 11, D.Ink1, Forge.W.Medium) };
        texts.AddRange(parts.Select(p => Forge.Text(p.Item1, 11, p.Item2, Forge.W.Bold)));
        double width = texts.Sum(t => t.Width) + 10 * (texts.Count - 1) + 16, x = Math.Clamp(px - width / 2, 0, Math.Max(0, w - width));
        dc.DrawRoundedRectangle(D.Raised.Brush(), D.Hair2.Pen(1), new Rect(x, 0, width, 18), 9, 9);
        double at = x + 8;
        foreach (var t in texts) { dc.DrawText(t, new Point(at, 9 - t.Height / 2)); at += t.Width + 10; }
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
/// A thin bar for a list row: a track (white 8 %) with [Fraction] of it filled in [Fill]. Drawn, 4 high, as wide as it is given; the row's
/// words carry the value, so it has nothing to say to a screen reader.
/// </summary>
public sealed class FractionBar : FrameworkElement
{
    public double Fraction { get; }
    public Color Fill { get; }
    private static readonly Brush Track = new SolidColorBrush(Color.FromArgb(24, 255, 255, 255));

    public FractionBar(double fraction, Color fill)
    {
        Fraction = Math.Clamp(fraction, 0, 1);
        Fill = fill;
        Height = 4;
        IsHitTestVisible = false;
        SnapsToDevicePixels = true;
        Track.Freeze();
    }

    protected override Size MeasureOverride(Size available) => new(double.IsInfinity(available.Width) ? 0 : available.Width, 4);

    protected override void OnRender(DrawingContext dc)
    {
        double w = ActualWidth;
        if (w <= 0) return;
        dc.DrawRoundedRectangle(Track, null, new Rect(0, 0, w, 4), 2, 2);
        if (Fraction > 0) dc.DrawRoundedRectangle(Fill.Brush(), null, new Rect(0, 0, Math.Max(4, w * Fraction), 4), 2, 2);
    }
}

/// <summary>
/// My PC's score line: one point per run, oldest to newest, a mint line over a faint fill, the newest run a dot, the month under the first run of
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
            dc.DrawGeometry(D.Teal.WithAlpha(0.14).Brush(), null, area);
            var line = new StreamGeometry();
            using (var c = line.Open())
            {
                c.BeginFigure(pts[0], false, false);
                foreach (var p in pts.Skip(1)) c.LineTo(p, true, true);
            }
            line.Freeze();
            var pen = new Pen(D.Teal.Brush(), 2.5) { LineJoin = PenLineJoin.Round, StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round };
            pen.Freeze();
            dc.DrawGeometry(null, pen, line);
        }
        dc.DrawEllipse(D.Teal.Brush(), null, pts[^1], 5, 5);
        foreach (var (index, label) in ScoresSpark.Months(runs.Select(r => r.At).ToList()))
            dc.DrawText(label, 12, D.Ink2, new Point(pts[index].X, h - 4), runs.Count == 1 ? 0.5 : index == 0 ? 0 : index == runs.Count - 1 ? 1 : 0.5, 1);
    }
}

/// <summary>
/// The result's Slower · Typical · Faster bar: a track filled in mint up to where this run falls among its model's runs, a tick at Typical, a
/// round "You" marker on it, the three words under it (<see cref="ResultGauge"/> gives the position, 0…1; there is no number on it, only a place).
/// Drawn at a fixed 76 high: it holds no wrapping text, so a long window or a big title never squeezes it.
/// </summary>
public sealed class VerdictBar : FrameworkElement
{
    protected override System.Windows.Automation.Peers.AutomationPeer OnCreateAutomationPeer() => new ChartPeer(this);

    private readonly double position;

    public VerdictBar(double position, string model)
    {
        this.position = Math.Clamp(position, 0, 1);
        Height = 76;
        string where = this.position < 0.4 ? "on the slower side" : this.position > 0.6 ? "on the faster side" : "typical";
        AutomationProperties.SetName(this, $"Where your score falls among other {model}s, slower to faster: {where}");
    }

    protected override void OnRender(DrawingContext dc)
    {
        double w = ActualWidth;
        if (w < 80) return;
        double trackY = 34, edge = 14;
        double x = edge + (w - 2 * edge) * position;
        var track = new Rect(0, trackY - 4, w, 8);
        dc.DrawRoundedRectangle(Color.FromArgb(30, 255, 255, 255).Brush(), null, track, 4, 4);
        dc.DrawRoundedRectangle(D.Teal.Brush(), null, new Rect(0, trackY - 4, Math.Max(8, x), 8), 4, 4);
        // Typical: a thin tick in the middle
        dc.DrawLine(D.Ink2.Pen(2), new Point(w / 2, trackY - 9), new Point(w / 2, trackY + 9));
        // You: a light disc with a mint ring, its label above
        dc.DrawEllipse(D.Ink0.Brush(), D.Teal.Pen(3), new Point(x, trackY), 11, 11);
        dc.DrawText("You", 14, D.Ink0, new Point(x, 2), x < 24 ? 0 : x > w - 24 ? 1 : 0.5, 0, Forge.W.Bold);
        dc.DrawText("Slower", 14, D.Ink1, new Point(0, 72), 0, 1);
        dc.DrawText("Typical", 14, D.Ink1, new Point(w / 2, 72), 0.5, 1);
        dc.DrawText("Faster", 14, D.Ink1, new Point(w, 72), 1, 1);
    }
}

/// <summary>
/// The heat result's "Speed over time" (Heat.dc.html): the run's speed as % of its start, a gridline at 100 %, the middle and the lowest
/// 20 % step (<see cref="HeatChartMath"/>), mint until the slowdown starts and ember after it, a dashed marker "Starts slowing at 8 min" and a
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
        var pen = new Pen(c.Brush(), 2.5) { LineJoin = PenLineJoin.Round, StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round };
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
        dc.DrawRoundedRectangle(Color.FromArgb(10, 255, 255, 255).Brush(), null, new Rect(left, top, right - left, bottom - top), 6, 6);
        var gridPen = Color.FromArgb(26, 255, 255, 255).Pen(1);
        foreach (int g in grid)
        {
            double y = Math.Round(HeatChartMath.Y(g, low, top, bottom)) + 0.5;
            dc.DrawLine(gridPen, new Point(left, y), new Point(right, y));
            dc.DrawText($"{g}%", 14, D.Ink1, new Point(left - 8, y), 1, 0.5);
        }
        Point P((double sec, double pct) c) => new(HeatChartMath.X(c.sec, end, left, right), HeatChartMath.Y(c.pct, low, top, bottom));
        var (mint, ember) = HeatChartMath.Split(curve, slowdownSec);
        Poly(dc, mint.Select(P).ToList(), Line(D.Teal));
        Poly(dc, ember.Select(P).ToList(), Line(D.Ember));
        // the slowdown: a dashed marker with its words, on the side with room
        if (slowdownSec is { } s && ember.Count > 0)
        {
            double x = Math.Round(HeatChartMath.X(s, end, left, right)) + 0.5;
            dc.DrawLine(D.Ember.WithAlpha(0.7).Pen(1.5, new DashStyle([3, 3], 0)), new Point(x, top), new Point(x, bottom));
            string words = $"Starts slowing at {HeatWords.Minutes(s)}";
            double room = right - x - 12;
            bool onRight = Forge.Text(words, 14, D.EmberText, Forge.W.Medium).Width <= room;
            dc.DrawText(words, 14, D.EmberText, new Point(onRight ? x + 8 : x - 8, bottom - 8), onRight ? 0 : 1, 1, Forge.W.Medium);
        }
        // the end of the line: a dot and its value
        if (curve.Count > 0)
        {
            var last = P(curve[^1]);
            var color = slowdownSec != null && ember.Count > 0 ? D.Ember : D.Teal;
            dc.DrawEllipse(color.Brush(), null, last, 5, 5);
            dc.DrawText($"{curve[^1].pct:0}%", 15, D.Ink0, new Point(last.X, last.Y - 10), last.X > left + 60 ? 1 : 0, 1, Forge.W.Bold);
        }
        // the time axis: Start, the middle, the end
        dc.DrawText("Start", 14, D.Ink1, new Point(left, h - 4), 0, 1);
        if (end >= 120) dc.DrawText(HeatWords.Minutes((int)Math.Round(end / 2)), 14, D.Ink1, new Point((left + right) / 2, h - 4), 0.5, 1);
        dc.DrawText(HeatWords.Minutes((int)Math.Round(end)), 14, D.Ink1, new Point(right, h - 4), 1, 1);
    }
}
