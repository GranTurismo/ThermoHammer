using System.Globalization;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using ThermoHammer.Engine;

namespace ThermoHammer.UI;

// ─────────────────────────────────────────────────────────────────────────────
// RUN SHOWCASE — one run as the share card and Present show it (own or from
// the rankings, benchmark or stress), and the drawing both use, in the
// redesign's look: the brand mark, the verdict pill, the five section bars
// with plain names, the speed curve and the tiles.
// ─────────────────────────────────────────────────────────────────────────────

/// <summary>What the share card, Present and the share text say about a run.</summary>
public sealed record ShowcaseRun
{
    public bool Stress { get; init; }
    /// <summary>This PC's own run ("My … scored") rather than one from the rankings.</summary>
    public bool Mine { get; init; }
    public string Device { get; init; } = "";
    /// <summary>"Windows 11 24H2".</summary>
    public string Os { get; init; } = "";
    public DateTime? Date { get; init; }
    public string? Chip { get; init; }
    public bool Verified { get; init; }
    /// <summary>The run's id on the server (its page); null before it's submitted — the link is then the site's front page.</summary>
    public int? ServerId { get; init; }

    // benchmark
    public int Total { get; init; }
    /// <summary>The sections the run has, in the order CPU, MEM, GPU, UX, AI.</summary>
    public List<(string Key, int Score)> Sections { get; init; } = [];
    /// <summary>The scoring version the run was scored with (the facts line's "Scoring v5").</summary>
    public int? ScoringVersion { get; init; }
    /// <summary>The verdict pill (A1: never the model's name), when the run has one; its tone colours it.</summary>
    public string? Pill { get; init; }
    public VerdictTone PillTone { get; init; } = VerdictTone.Neutral;
    /// <summary>The server's first highlight as a line ("The fastest Windows PC tested"): the card shows it when there's no pill.</summary>
    public string? Note { get; init; }

    // stress
    public double Capacity { get; init; }
    public int Minutes { get; init; } = 5;
    public string Load { get; init; } = "CPU";
    /// <summary>"all cores" / "1 thread" when known.</summary>
    public string? Threading { get; init; }
    public List<CurvePoint> Curve { get; init; } = [];
    /// <summary>The first slowdown, seconds in (the stress result's rule: below 90 % of the first minute for 10 s); null when it never slowed.</summary>
    public int? SlowdownSec { get; init; }

    public string Url => Stress ? ShareLinks.Stress(ServerId) : ShareLinks.Run(ServerId);
    /// <summary>Its place on the rankings, when it was just submitted (only with its leaderboard id).</summary>
    public int? Rank { get; init; }
    /// <summary>The submit's first highlight, worded to go inside a sentence ("the 3rd fastest Windows PC tested"): said instead of the
    /// rank (only with its leaderboard id).</summary>
    public string? Highlight { get; init; }
    public string Text => Stress ? ShareLinks.StressText(Device, Capacity, Minutes, Url, Mine)
        : ShareLinks.BenchmarkText(Device, Total, Url, Mine, ServerId != null ? Rank : null, ServerId != null ? Highlight : null);
    public string DateText => Date?.ToString("d MMM yyyy", CultureInfo.InvariantCulture) ?? "";
    /// <summary>"Windows 11 24H2 · 12 Nov 2026".</summary>
    public string SubLine => string.Join(" · ", new[] { Os, DateText }.Where(s => !string.IsNullOrWhiteSpace(s)));
    /// <summary>Present's facts line: "Windows 11 24H2 · 12 Nov 2026 · Verified · Scoring v5" (a stress run: its length, load and threads).</summary>
    public string Facts => string.Join(" · ", new[]
    {
        Os, DateText, Verified ? "Verified" : "Unverified",
        Stress ? $"{Minutes} min {Load}" + (Threading is { } t ? $", {t}" : "") : ScoringVersion is { } v ? $"Scoring v{v}" : null,
    }.Where(s => !string.IsNullOrWhiteSpace(s)));
    /// <summary>The run's seconds on the curve's time axis.</summary>
    public double CurveSeconds => Math.Max(1, Curve.Count > 0 ? Curve[^1].Seconds : Minutes * 60);
    /// <summary>The minutes the curve covers: the run's setting when it covers (almost) all of it, else what it does cover.</summary>
    public int RanMinutes => Curve.Count == 0 || CurveSeconds >= Minutes * 60 * 0.9 ? Minutes : Math.Max(1, (int)Math.Round(CurveSeconds / 60));
    /// <summary>"Keeps 94% of its speed over 5 minutes".</summary>
    public string StressHeadline => CompareWords.KeepsLine(Capacity, RanMinutes);
    /// <summary>The stress tiles: stability, the first slowdown (only when the curve covers enough to tell), the length.</summary>
    public List<(string Label, string Value, Color? Color)> StressTiles
    {
        get
        {
            var tiles = new List<(string, string, Color?)> { ("Stability", $"{Capacity.F(1)}%", RampStage.ForCapacity(Capacity)) };
            if (SlowdownSec is { } s) tiles.Add(("First slowdown", StressSlowdown.Clock(s), Stage.Amber));
            else if (CurveSeconds >= 70) tiles.Add(("First slowdown", "None", null));
            tiles.Add(("Length", $"{Minutes} min", null));
            return tiles;
        }
    }

    private static List<(string, int)> Ordered(IEnumerable<(string Key, int Score)> sections)
    {
        var have = sections.ToList();
        return SectionScores.Keys.Where(k => have.Any(s => s.Key == k)).Select(k => (k, have.First(s => s.Key == k).Score)).ToList();
    }

    private static string Threads(int? threading) => (threading ?? 1) == 0 ? "1 thread" : "all cores";

    /// <summary>This PC's benchmark result, just finished; [rank] and [highlight] come with its submit.</summary>
    public static ShowcaseRun ForResult(BenchmarkResult r, BenchmarkRecord? rec, int? rank = null, string? highlight = null)
    {
        var sections = new List<(string, int)>();
        if (r.Cpu != null) sections.Add(("cpu", r.CpuScore));
        if (r.Mem != null) sections.Add(("mem", r.MemScore));
        if (r.Gpu.Count > 0) sections.Add(("gpu", r.GpuScore));
        if (r.Ux != null) sections.Add(("ux", r.UxScore));
        if (r.Ai != null) sections.Add(("ai", r.AiScore));
        return new ShowcaseRun
        {
            Mine = true, Device = PcHealth.Name(), Os = DeviceInfo.OsLabel(DeviceInfo.OsPlatform, DeviceInfo.OsVersion),
            Date = rec?.Timestamp ?? DateTime.Now, Chip = DeviceInfo.ShortCpu(DeviceInfo.CpuName), Verified = r.IsVerified && r.IsComplete,
            ServerId = rec?.ServerId, Total = r.Total, Sections = sections, Rank = rank, Highlight = highlight, ScoringVersion = BenchmarkScore.Version,
        };
    }

    /// <summary>One of this PC's earlier runs, from its record (My PC, Home's last check): the sections it kept.</summary>
    public static ShowcaseRun ForRecord(BenchmarkRecord rec, int? rank = null)
    {
        var s = rec.Sections();
        return new ShowcaseRun
        {
            Mine = true, Device = PcHealth.Name(), Os = DeviceInfo.OsLabel(DeviceInfo.OsPlatform, rec.OsVersion ?? DeviceInfo.OsVersion),
            Date = rec.Timestamp, Chip = DeviceInfo.ShortCpu(DeviceInfo.CpuName), Verified = rec.ValidityFlags == 0 && rec.Complete,
            ServerId = rec.ServerId, Total = rec.Score, Rank = rank, ScoringVersion = rec.Version,
            Sections = SectionScores.Keys.Where(k => s[k] > 0).Select(k => (k, s[k])).ToList(),
        };
    }

    /// <summary>This PC's stress run, just finished: the curve from its stamps against its calibration baseline.</summary>
    public static ShowcaseRun ForStress(Scorecard sc, IReadOnlyList<StampV2> stamps, PendingTestResult p, int? serverId) => new()
    {
        Stress = true, Mine = true, Device = DeviceInfo.FullName, Os = DeviceInfo.OsLabel(DeviceInfo.OsPlatform, p.OsVersion),
        Date = DateTimeOffset.FromUnixTimeMilliseconds((long)(p.Timestamp * 1000)).LocalDateTime, Chip = p.SocModel, Verified = sc.IsVerified,
        ServerId = serverId, Capacity = sc.DeliveredCapacity, Minutes = StressCurve.Minutes(p.TestDurationType), Threading = Threads(p.TestThreadingType),
        Curve = StressCurve.Downsample(StressCurve.OfBaseline(stamps.Select(s => (s.ElapsedMs, (double)s.IpsTotal)), sc.BaselineIps)),
        SlowdownSec = StressSlowdown.FirstSec(stamps.Select(s => (s.ElapsedMs, (double)s.IpsTotal)).ToList()),
    };

    /// <summary>A leaderboard benchmark run (GET /benchmark/{id}); the rankings keep verified runs only.</summary>
    public static ShowcaseRun ForBoard(BenchmarkDetail d, BenchmarkDto e) => new()
    {
        Device = e.Name, Os = DeviceInfo.OsLabel(d.Os, d.OsVersion),
        Date = d.CreatedAt.Kind == DateTimeKind.Local ? d.CreatedAt.ToUniversalTime() : d.CreatedAt,
        Chip = d.SocModel, Verified = true, ServerId = d.Id, Total = d.TotalScore, ScoringVersion = d.BenchmarkVersion,
        Sections = Ordered(d.Sections.Select(s => (s.Key.ToLowerInvariant(), s.Score))),
        Note = d.Highlights?.FirstOrDefault(h => !string.IsNullOrWhiteSpace(h.Text))?.Text,
    };

    /// <summary>A leaderboard stress run: its curve from GET /stamps/{id} against the median of its first 5 seconds.</summary>
    public static ShowcaseRun ForBoard(HammerDto e, IReadOnlyList<DeviceHammerStamp> stamps)
    {
        var all = StressCurve.OfFirstSeconds(stamps.Select(s => (s.ElapsedMs, s.Score)).ToList());
        return new ShowcaseRun
        {
            Stress = true, Device = e.Name, Os = DeviceInfo.OsLabel(e.Os, e.OsVersion), Date = e.CreatedAt, Chip = e.SocModel, Verified = true,
            ServerId = e.Id, Capacity = e.StabilityPercentage, Minutes = StressCurve.Minutes(e.Type), Load = StressCurve.Load(e.StressMode),
            Threading = Threads(e.TestThreadingType), Curve = StressCurve.Downsample(all),
            SlowdownSec = StressSlowdown.FirstSec(stamps.Select(s => (s.ElapsedMs, (double)s.Score)).ToList()),
        };
    }
}

/// <summary>One curve of a speed chart: (seconds, % of its own starting speed), its colour, and its first slowdown.</summary>
public sealed record CurveLine(IReadOnlyList<(double Sec, double Pct)> Points, Color Color, int? SlowdownSec = null);

/// <summary>The drawing the share card (1 px = 1 unit, at 96 dpi), Present (on screen) and the speed charts share.</summary>
public static class RunArt
{
    public static FormattedText Text(string s, double size, Color color, Forge.W w, bool display, double ppd, double maxWidth = 0, int maxLines = 0)
    {
        var (family, weight) = display ? Forge.Display(w >= Forge.W.Bold) : Forge.PictureMono(w);
        var t = new FormattedText(s, CultureInfo.InvariantCulture, FlowDirection.LeftToRight, new Typeface(family, FontStyles.Normal, weight, FontStretches.Normal),
            size, color.Brush(), ppd);
        // too long: cut between words ("…"), never inside one; a single token (a link) can only be cut inside
        if (maxWidth > 0) { t.MaxTextWidth = maxWidth; t.Trimming = s.Contains(' ') ? TextTrimming.WordEllipsis : TextTrimming.CharacterEllipsis; }
        if (maxLines > 0) t.MaxLineCount = maxLines;
        return t;
    }

    /// <summary>[s] at [size], or smaller so that one line fits [width].</summary>
    public static FormattedText Fit(string s, double size, Color c, Forge.W w, bool display, double width, double ppd)
    {
        var t = Text(s, size, c, w, display, ppd);
        return t.WidthIncludingTrailingWhitespace <= width ? t : Text(s, Math.Max(8, size * width / t.WidthIncludingTrailingWhitespace), c, w, display, ppd);
    }

    /// <summary>Text with its first line's baseline at [baseline]; [ax] 0 left, 0.5 centre, 1 right of [x]. Returns its width.</summary>
    public static double Draw(DrawingContext dc, FormattedText t, double x, double baseline, double ax = 0)
    {
        dc.DrawText(t, new Point(x - t.WidthIncludingTrailingWhitespace * ax, baseline - t.Baseline));
        return t.WidthIncludingTrailingWhitespace;
    }

    /// <summary>The eyebrow, drawn: mono capitals, letter-spaced (the kit's D.Eyebrow), baseline at [baseline]. Returns the width.</summary>
    public static double Eyebrow(DrawingContext dc, string s, double size, Color color, double x, double baseline, double ppd, double ax = 0)
    {
        var glyphs = s.ToUpperInvariant().Select(ch => Text(ch.ToString(), size, color, Forge.W.Medium, false, ppd)).ToList();
        double tracking = size * 0.12;
        double width = glyphs.Sum(g => g.WidthIncludingTrailingWhitespace) + tracking * Math.Max(0, glyphs.Count - 1);
        double at = x - width * ax;
        foreach (var g in glyphs) { dc.DrawText(g, new Point(at, baseline - g.Baseline)); at += g.WidthIncludingTrailingWhitespace + tracking; }
        return width;
    }

    private static readonly Lazy<ImageSource?> icon = new(() =>
    {
        try
        {
            var b = new BitmapImage();
            b.BeginInit();
            b.UriSource = new Uri("pack://application:,,,/Assets/AppIcon256.png");
            b.CacheOption = BitmapCacheOption.OnLoad;
            b.EndInit();
            b.Freeze();
            return b;
        }
        catch (Exception) { return null; }
    });

    /// <summary>The brand: the app's mark ([size] square, rounded) and "ThermoHammer" beside it, top-left at ([x], [y]). Returns the width.</summary>
    public static double Brand(DrawingContext dc, double x, double y, double size, double ppd, double ax = 0)
    {
        var name = Text("ThermoHammer", size * 0.6, Stage.Ink0, Forge.W.Bold, true, ppd);
        double gap = size * 0.32, width = size + gap + name.WidthIncludingTrailingWhitespace;
        double left = x - width * ax;
        if (icon.Value is { } img)
        {
            dc.PushClip(new RectangleGeometry(new Rect(left, y, size, size), size * 0.22, size * 0.22));
            dc.DrawImage(img, new Rect(left, y, size, size));
            dc.Pop();
        }
        else dc.DrawRoundedRectangle(Stage.Teal.Brush(), null, new Rect(left, y, size, size), size * 0.22, size * 0.22);
        dc.DrawText(name, new Point(left + size + gap, y + (size - name.Height) / 2));
        return width;
    }

    /// <summary>The verdict pill, drawn (the kit's D.Pill): tinted, a dot and the words in the tone's colour, top-left at ([x], [y]). Returns its size.</summary>
    public static Size Pill(DrawingContext dc, string text, Color color, double x, double y, double size, double maxWidth, double ppd)
    {
        double dot = size * 0.5, padL = size * 0.85, padR = size * 1.0, gap = size * 0.55, h = size * 2.1;
        var t = Text(text, size, color, Forge.W.Bold, true, ppd, Math.Max(20, maxWidth - padL - dot - gap - padR), 1);
        double w = padL + dot + gap + t.WidthIncludingTrailingWhitespace + padR;
        var r = new Rect(x, y, w, h);
        dc.DrawRoundedRectangle(color.WithAlpha(0.12).Brush(), color.WithAlpha(0.35).Pen(Math.Max(1, size / 13)), r, h / 2, h / 2);
        dc.DrawEllipse(color.Brush(), null, new Point(x + padL + dot / 2, y + h / 2), dot / 2, dot / 2);
        dc.DrawText(t, new Point(x + padL + dot + gap, y + (h - t.Height) / 2));
        return new Size(w, h);
    }

    /// <summary>A chip ("Verified"): mono in a full-round outline, right edge at [right], top at [y]. Returns its width.</summary>
    public static double Chip(DrawingContext dc, string text, Color color, double right, double y, double size, double ppd)
    {
        var t = Text(text, size, color, Forge.W.Medium, false, ppd);
        double h = size * 1.9, w = t.WidthIncludingTrailingWhitespace + size * 1.6;
        var r = new Rect(right - w, y, w, h);
        dc.DrawRoundedRectangle(null, Stage.Hair2.Pen(Math.Max(1, size / 12)), r, h / 2, h / 2);
        dc.DrawText(t, new Point(r.X + size * 0.8, y + (h - t.Height) / 2));
        return w;
    }

    /// <summary>
    /// The five section bars, one row each in [area]: the plain name (Processor, Memory, Graphics, Everyday, AI), a bar in the section's colour
    /// as long as score ÷ max(twice the reference, the largest score), a tick at the reference, and the score. [size] is the text size.
    /// </summary>
    public static void Bars(DrawingContext dc, Rect area, IReadOnlyList<(string Key, int Score)> sections, double size, double ppd)
    {
        if (sections.Count == 0) return;
        double top = Math.Max(2 * BenchmarkScore.RefPoints, sections.Max(s => s.Score));
        double row = area.Height / sections.Count, bar = Math.Max(4, size * 0.34);
        double nameW = SectionScores.Keys.Max(k => Text(D.SectionName(k), size, Stage.Ink1, Forge.W.Medium, true, ppd).WidthIncludingTrailingWhitespace) + size * 0.9;
        double valueW = Text("88,888", size, Stage.Ink0, Forge.W.Bold, false, ppd).Width + size * 0.9;
        double trackX = area.X + nameW, trackW = Math.Max(10, area.Width - nameW - valueW);
        double refX = trackX + Math.Clamp(BenchmarkScore.RefPoints / top, 0, 1) * trackW;
        for (int i = 0; i < sections.Count; i++)
        {
            var (key, score) = sections[i];
            var c = Stage.Section(key);
            double mid = area.Y + row * (i + 0.5), baseline = mid + size * 0.34;
            Draw(dc, Text(D.SectionName(key), size, Stage.Ink1, Forge.W.Medium, true, ppd), area.X, baseline);
            dc.DrawRoundedRectangle(Stage.Ink0.WithAlpha(0.07).Brush(), null, new Rect(trackX, mid - bar / 2, trackW, bar), bar / 2, bar / 2);
            double len = Math.Clamp(score / top, 0, 1) * trackW;
            if (len > 0) dc.DrawRoundedRectangle(c.Brush(), null, new Rect(trackX, mid - bar / 2, Math.Max(bar, len), bar), bar / 2, bar / 2);
            dc.DrawLine(Stage.Ink1.WithAlpha(0.5).Pen(Math.Max(1, size / 16)), new Point(refX, mid - bar * 1.1), new Point(refX, mid + bar * 1.1));
            Draw(dc, Text(ShareLinks.Points(score), size, Stage.Ink0, Forge.W.Bold, false, ppd), area.Right, baseline, 1);
        }
    }

    /// <summary>
    /// Speed over time: each line as % of its own starting speed, grid lines every 25 % up to 100 %, minutes along the bottom to
    /// [endSec] (at least every line's last point: each whole curve is drawn), the first slowdown dashed. One line: teal with a fill and the
    /// slowdown labelled; more: each in its colour. [size] scales text and lines (1 = 11 px labels, as on screen).
    /// </summary>
    public static void SpeedCurve(DrawingContext dc, Rect area, IReadOnlyList<CurveLine> lines, double endSec, double size, double ppd, bool light = false)
    {
        if (area.Width < 60 * size || area.Height < 40 * size) return;
        // on a light screen: the screen's own type and colours, 13 px labels; on the dark pictures the stage's
        double label = (light ? 13 : 11) * size;
        var (ink, quiet, line, amber) = light ? (D.Ink1, D.Ink1, D.Divider, D.Amber) : (Stage.Ink1, Stage.Ink2, Stage.Divider, Stage.Amber);
        FormattedText Label(string s, Color c, Forge.W w = Forge.W.Regular) => light ? Forge.Text(s, label, c, w) : Text(s, label, c, w, false, ppd);
        var all = lines.SelectMany(l => l.Points).ToList();
        double end = Math.Max(60, Math.Max(endSec, lines.Where(l => l.Points.Count > 0).Select(l => l.Points[^1].Sec).DefaultIfEmpty(0).Max()));
        double yLo = Math.Min(50, all.Count > 0 ? Math.Floor(all.Min(c => c.Pct) / 25) * 25 : 50);
        double yHi = Math.Max(100, all.Count > 0 ? all.Max(c => c.Pct) : 100);
        double left = area.X + Label("100%", quiet).Width + 10 * size;
        double right = area.Right - 10 * size, top = area.Y + (light ? 24 : 20) * size, bottom = area.Bottom - (light ? 28 : 24) * size;
        double Y(double v) => top + (bottom - top) * (1 - (v - yLo) / Math.Max(1, yHi - yLo));
        double X(double s) => left + (right - left) * Math.Clamp(s / end, 0, 1);
        var grid = line.Pen(Math.Max(1, size));
        for (double v = yLo; v <= 100.01; v += 25)
        {
            double y = Y(v);
            dc.DrawLine(v == 100 ? ink.WithAlpha(0.35).Pen(Math.Max(1, size), new DashStyle([4, 4], 0)) : grid, new Point(left, y), new Point(right, y));
            Draw(dc, Label($"{v:0}%", quiet), left - 8 * size, y + label * 0.35, 1);
        }
        int minutes = Math.Max(1, (int)Math.Ceiling(end / 60 - 0.01));
        int step = minutes <= 6 ? 1 : minutes <= 15 ? 5 : 10;
        double timeBase = area.Bottom - 4 * size;
        for (int m = 0; m <= minutes; m += step)
            Draw(dc, Label(m == minutes ? $"{m} min" : $"{m}", quiet), X(m * 60), timeBase,
                m == 0 ? 0 : m == minutes ? 1 : 0.5);
        if (minutes % step != 0)
            Draw(dc, Label($"{minutes} min", quiet), X(minutes * 60), timeBase, 1);
        bool single = lines.Count == 1;
        foreach (var l in lines)
        {
            if (l.SlowdownSec is not { } s) continue;
            double x = X(s);
            var c = single ? amber : l.Color;
            dc.DrawLine(c.WithAlpha(0.8).Pen(Math.Max(1, 1.5 * size), new DashStyle([3, 3], 0)), new Point(x, top - 4 * size), new Point(x, bottom));
            if (single)
                Draw(dc, Label($"{(light ? "First" : "first")} slowdown {StressSlowdown.Clock(s)}", amber, Forge.W.Medium), Math.Min(x + 4 * size, right),
                    area.Y + label, x > right - (light ? 160 : 140) * size ? 1 : 0);
        }
        foreach (var l in lines)
        {
            var pts = l.Points;
            if (pts.Count == 0) continue;
            var path = new StreamGeometry();
            using (var c = path.Open())
            {
                c.BeginFigure(new Point(X(pts[0].Sec), Y(pts[0].Pct)), false, false);
                if (pts.Count == 1) c.LineTo(new Point(X(pts[0].Sec) + 2 * size, Y(pts[0].Pct)), true, true);
                foreach (var p in pts.Skip(1)) c.LineTo(new Point(X(p.Sec), Y(p.Pct)), true, true);
            }
            path.Freeze();
            if (single && pts.Count > 1)
            {
                var fill = new StreamGeometry();
                using (var c = fill.Open())
                {
                    c.BeginFigure(new Point(X(pts[0].Sec), bottom), true, true);
                    foreach (var p in pts) c.LineTo(new Point(X(p.Sec), Y(p.Pct)), true, true);
                    c.LineTo(new Point(X(pts[^1].Sec), bottom), true, true);
                }
                fill.Freeze();
                dc.DrawGeometry(new LinearGradientBrush(l.Color.WithAlpha(light ? 0.14 : 0.22), l.Color.WithAlpha(0), 90), null, fill);
            }
            var pen = new Pen(l.Color.Brush(), Math.Max(1.5, (light ? 2.5 : 2) * size)) { LineJoin = PenLineJoin.Round, StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round };
            pen.Freeze();
            dc.DrawGeometry(null, pen, path);
        }
    }

    /// <summary>Tiles side by side in [area] (the kit's D.Tile): an eyebrow, the value big in mono, on a surface card.</summary>
    public static void Tiles(DrawingContext dc, Rect area, IReadOnlyList<(string Label, string Value, Color? Color)> tiles, double size, double ppd)
    {
        if (tiles.Count == 0) return;
        double gap = size * 0.6, w = (area.Width - gap * (tiles.Count - 1)) / tiles.Count, r = size * 0.9;
        for (int i = 0; i < tiles.Count; i++)
        {
            var (label, value, color) = tiles[i];
            var box = new Rect(area.X + i * (w + gap), area.Y, w, area.Height);
            dc.DrawRoundedRectangle(Stage.Surface.Brush(), Stage.Hair.Pen(Math.Max(1, size / 22)), box, r, r);
            double pad = size * 0.75;
            Eyebrow(dc, label, size * 0.5, Stage.Ink2, box.X + pad, box.Y + pad + size * 0.45, ppd);
            var v = Fit(value, size * 1.25, color ?? Stage.Ink0, Forge.W.Bold, false, box.Width - 2 * pad, ppd);
            Draw(dc, v, box.X + pad, box.Bottom - pad - size * 0.1);
        }
    }

    /// <summary>The run's page as a QR code in [box] (white, the quiet zone included), each module whole device pixels; false when benchcore can't make one.</summary>
    public static bool Qr(DrawingContext dc, string url, Rect box, double pixelsPerDip)
    {
        (int side, byte[] modules)? code;
        try { code = BenchCore.QrEncode(url); } catch (Exception) { return false; }   // benchcore.dll missing or too old
        if (code is not { } q) return false;
        const int quiet = 4;
        int n = q.side + 2 * quiet;
        double unit = Math.Max(1, Math.Floor(Math.Min(box.Width, box.Height) * pixelsPerDip / n)) / pixelsPerDip, size = unit * n;
        double ox = Math.Round(box.X * pixelsPerDip) / pixelsPerDip, oy = Math.Round(box.Y * pixelsPerDip) / pixelsPerDip;
        dc.DrawRectangle(Brushes.White, null, new Rect(ox, oy, size, size));
        var g = new StreamGeometry { FillRule = FillRule.Nonzero };
        using (var c = g.Open())
            for (int y = 0; y < q.side; y++)
                for (int x = 0; x < q.side;)
                {
                    if (q.modules[y * q.side + x] == 0) { x++; continue; }
                    int run = 1;
                    while (x + run < q.side && q.modules[y * q.side + x + run] != 0) run++;
                    double rx = ox + (quiet + x) * unit, ry = oy + (quiet + y) * unit;
                    c.BeginFigure(new Point(rx, ry), true, true);
                    c.PolyLineTo([new Point(rx + run * unit, ry), new Point(rx + run * unit, ry + unit), new Point(rx, ry + unit)], false, false);
                    x += run;
                }
        g.Freeze();
        dc.DrawGeometry(Brushes.Black, null, g);
        return true;
    }
}
