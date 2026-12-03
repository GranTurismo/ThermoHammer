using System.Windows;
using System.Windows.Media;
using ThermoHammer.Engine;

namespace ThermoHammer.UI;

// ─────────────────────────────────────────────────────────────────────────────
// LIVE INSTRUMENTS — the stress test's live visuals, drawn in OnRender, in the
// redesign's words and colours: the speed gauge, the speed ribbon, the cores
// and the heat. (The live visuals stay; their labels are plain words.)
// ─────────────────────────────────────────────────────────────────────────────

/// <summary>A custom-drawn instrument that can animate (redrawn every frame while <see cref="Animating"/>).</summary>
public abstract class Instrument : FrameworkElement
{
    private bool hooked;
    protected double Time => Environment.TickCount64 / 1000.0;

    protected virtual bool Animating => false;

    protected Instrument()
    {
        Loaded += (_, _) => Hook();
        Unloaded += (_, _) => Unhook();
        IsVisibleChanged += (_, _) => { if (IsVisible) Hook(); else Unhook(); };
    }

    private void Hook() { if (!hooked) { CompositionTarget.Rendering += Tick; hooked = true; } }
    private void Unhook() { if (hooked) { CompositionTarget.Rendering -= Tick; hooked = false; } }
    private void Tick(object? s, EventArgs e) { if (Animating) InvalidateVisual(); }

    /// <summary>The kit's card behind an instrument: surface, radius 18, the hair border.</summary>
    protected static void Panel(DrawingContext dc, double w, double h) =>
        dc.DrawRoundedRectangle(D.Surface.Brush(), D.Hair.Pen(1), new Rect(0.5, 0.5, Math.Max(0, w - 1), Math.Max(0, h - 1)), 18, 18);

    /// <summary>A phase's colour, as the live strip's progress bar has it: cooling ice, warming up and measuring violet, under load teal.</summary>
    protected static Color PhaseTint(RunPhase p) => p switch
    {
        RunPhase.Cooldown => D.Ice, RunPhase.Warmup or RunPhase.Calibration => D.Gpu, RunPhase.Measured => D.Teal, _ => D.Ink2,
    };

    protected static StreamGeometry Arc(Point c, double r, double startDeg, double sweepDeg)
    {
        var g = new StreamGeometry();
        if (Math.Abs(sweepDeg) < 0.01) { g.Freeze(); return g; }
        sweepDeg = Math.Min(sweepDeg, 359.99);
        double a0 = startDeg * Math.PI / 180, a1 = (startDeg + sweepDeg) * Math.PI / 180;
        using (var ctx = g.Open())
        {
            ctx.BeginFigure(new Point(c.X + r * Math.Cos(a0), c.Y + r * Math.Sin(a0)), false, false);
            ctx.ArcTo(new Point(c.X + r * Math.Cos(a1), c.Y + r * Math.Sin(a1)), new Size(r, r), 0, sweepDeg > 180, SweepDirection.Clockwise, true, false);
        }
        g.Freeze();
        return g;
    }
}

/// <summary>
/// The speed gauge — the stress test's hero visual. Outer ring: one arc per core type (its workers' share of the work) with a tick per
/// worker; middle ring: the thermal headroom (the firmware's level); centre: the speed now as % of the starting speed.
/// </summary>
public sealed class ThermalReactor : Instrument
{
    private StressState state = new();
    private ClusterTopology topology = ClusterTopology.Flat(1);
    private bool completed;
    private double shownCapacity = 100;

    public ThermalReactor() { Width = 250; Height = 250; }

    public void Update(StressState s, ClusterTopology t, bool done) { state = s; topology = t; completed = done; InvalidateVisual(); }

    private bool Running => state.Phase != RunPhase.Idle;
    private bool Idle => state.Phase == RunPhase.Idle && !completed;
    private bool Arming => state.Phase is RunPhase.Cooldown or RunPhase.Warmup or RunPhase.Calibration;
    protected override bool Animating => Arming || Running;

    private double Capacity => state.BaselineIps > 0 ? Math.Min(110, state.LiveIps / state.BaselineIps * 100) : 100;

    private double Headroom => state.Thermal switch
    {
        ThermalLevel.Fair => 0.66, ThermalLevel.Serious => 0.33, ThermalLevel.Critical => 0.05, _ => 1.0,
    };

    private int? OnsetSec()
    {
        double b = state.BaselineIps;
        var s = state.Stamps;
        if (b <= 0 || s.Count < 3) return null;
        for (int i = 0; i < s.Count - 2; i++)
            if (s[i].IpsTotal < b * 0.9 && s[i + 1].IpsTotal < b * 0.9 && s[i + 2].IpsTotal < b * 0.9) return s[i].ElapsedMs / 1000;
        return null;
    }

    protected override void OnRender(DrawingContext dc)
    {
        var c = new Point(ActualWidth / 2, ActualHeight / 2);
        double R = Math.Min(ActualWidth, ActualHeight) / 2;
        shownCapacity += (Capacity - shownCapacity) * 0.15;
        var ramp = Ramp.ForCapacity(shownCapacity);
        var phaseCol = PhaseTint(state.Phase);

        if (Running)
        {
            double strength = Math.Min(45, Math.Max(0, 100 - shownCapacity)) / 100 * 0.5 + 0.06;
            var glow = new RadialGradientBrush(ramp.WithAlpha(strength), Colors.Transparent) { GradientOrigin = new Point(0.5, 0.5) };
            dc.DrawEllipse(glow, null, c, R * 1.05, R * 1.05);
        }

        // OUTER — the core-type tick ring
        double outerR = R * 0.92, gap = 6;
        int n = Math.Max(1, topology.Clusters.Count);
        double segSweep = 360.0 / n;
        dc.DrawEllipse(null, D.Hair2.WithAlpha(Idle ? 0.5 : 0.35).Pen(2), c, outerR, outerR);
        for (int ci = 0; ci < topology.Clusters.Count; ci++)
        {
            var cores = topology.Clusters[ci];
            double start = -90 + ci * segSweep + gap / 2, sweep = segSweep - gap;
            var rs = cores.Where(k => k < state.WorkerRatios.Length).Select(k => state.WorkerRatios[k]).ToList();
            double ratio = Math.Clamp(rs.Count == 0 ? 0 : rs.Average(), 0, 1);
            if (Idle)
            {
                dc.DrawGeometry(null, D.Ink2.WithAlpha(0.45).Pen(2), Arc(c, outerR, start, sweep));
                continue;
            }
            dc.DrawGeometry(null, D.Hair2.Pen(7), Arc(c, outerR, start, sweep));
            dc.DrawGeometry(null, Ramp.At(1 - ratio).WithAlpha(Arming ? 0.55 : 1).Pen(7), Arc(c, outerR, start, sweep * ratio));
            for (int k = 0; k < cores.Length; k++)
            {
                int core = cores[k];
                double cr = Math.Clamp(core < state.WorkerRatios.Length ? state.WorkerRatios[core] : 0, 0, 1);
                double a = (start + (k + 0.5) * (sweep / Math.Max(1, cores.Length))) * Math.PI / 180;
                double inner = outerR - 14, outer = outerR - 14 - 8 * cr - 2;
                dc.DrawLine(Ramp.At(1 - cr).WithAlpha(0.9).Pen(cores.Length > 24 ? 1.5 : 2.5, cap: PenLineCap.Round),
                    new Point(c.X + inner * Math.Cos(a), c.Y + inner * Math.Sin(a)), new Point(c.X + outer * Math.Cos(a), c.Y + outer * Math.Sin(a)));
            }
        }

        // MIDDLE — thermal coolant
        double midR = R * 0.70;
        dc.DrawEllipse(null, D.Hair2.Pen(3), c, midR, midR);
        if (!Idle) dc.DrawGeometry(null, Ramp.At(1 - Headroom).WithAlpha(0.9).Pen(3.5, cap: PenLineCap.Round), Arc(c, midR, -90, 360 * Headroom));
        if (Idle) dc.DrawEllipse(null, D.Ink2.WithAlpha(0.15).Pen(1.5), c, R * 0.55, R * 0.55);

        // arming radar sweep
        if (Arming)
        {
            double angle = Time % 2.2 / 2.2 * 360;
            dc.DrawGeometry(null, phaseCol.WithAlpha(0.8).Pen(2.5), Arc(c, R * 0.80, angle - 60, 60));
        }

        // centre readout, in plain words
        if (Idle)
        {
            dc.DrawText("Ready", 18, D.Ink1, new Point(c.X, c.Y - 10), 0.5, 0.5, Forge.W.Bold, display: true);
            dc.DrawText("speed gauge", 12, D.Ink2, new Point(c.X, c.Y + 12), 0.5, 0.5, Forge.W.Medium, display: true);
        }
        else if (state.Phase != RunPhase.Measured)
        {
            (string head, string sub) = state.Phase switch
            {
                RunPhase.Cooldown => ("Cooling down", $"{D.ThermalWord(state.Thermal)} · {(int)state.CooldownElapsed} s"),
                RunPhase.Warmup => ("Warming up", "letting the PC settle"),
                _ => ("Measuring", "its starting speed"),
            };
            dc.DrawText(head, 18, phaseCol, new Point(c.X, c.Y - 10), 0.5, 0.5, Forge.W.Bold, display: true);
            dc.DrawText(sub, 12, D.Ink2, new Point(c.X, c.Y + 12), 0.5, 0.5, Forge.W.Medium, display: true);
        }
        else
        {
            dc.DrawText($"{shownCapacity.F(1)}%", 44, ramp, new Point(c.X, c.Y - 22), 0.5, 0.5, Forge.W.Bold, display: true);
            dc.DrawText("of its starting speed", 12, D.Ink2, new Point(c.X, c.Y + 8), 0.5, 0.5, Forge.W.Medium, display: true);
            int remaining = Math.Max(0, (int)(state.Duration - state.Elapsed));
            dc.DrawText($"{remaining / 60}:{remaining % 60:00} left", 12, D.Ink1, new Point(c.X, c.Y + 26), 0.5, 0.5);
            if (OnsetSec() is { } onset)
                dc.DrawText($"slowed at {onset / 60}:{onset % 60:00}", 12, D.Amber, new Point(c.X, c.Y + 43), 0.5, 0.5, Forge.W.Medium);
        }
    }
}

/// <summary>
/// The speed ribbon — the warm-up and the measuring of its starting speed (faint, first), then the speed under load as % of that
/// start, each segment tinted by what the engine says slowed it.
/// </summary>
public sealed class ThroughputRibbon : Instrument
{
    private List<StampV2> stamps = [];
    private List<(RunPhase phase, double ips)> preRun = [];
    private double baseline = 1, duration = 300;
    private const double WarmupS = 12, CalS = 20;

    public ThroughputRibbon() { Height = 130; }

    public void Update(StressState s)
    {
        stamps = s.Stamps; preRun = s.PreRunIps; baseline = Math.Max(1, s.BaselineIps); duration = Math.Max(1, s.Duration);
        InvalidateVisual();
    }

    private static double X(double t, double measSpan, double w)
    {
        double preW = w * 0.22;
        return t < 0 ? preW * (1 + t / 32) : preW + (w - preW) * (t / measSpan);
    }

    protected override void OnRender(DrawingContext dc)
    {
        double w = ActualWidth, h = ActualHeight;
        double Y(double pct) => h - Math.Clamp(pct, 0, 1.05) / 1.05 * h;
        dc.DrawRectangle(D.Gpu.WithAlpha(0.05).Brush(), null, new Rect(0, 0, w * 0.22 * (WarmupS / 32), h));
        dc.DrawRectangle(D.Gpu.WithAlpha(0.09).Brush(), null, new Rect(w * 0.22 * (WarmupS / 32), 0, w * 0.22 * (CalS / 32), h));
        dc.DrawLine(D.Ink1.WithAlpha(0.35).Pen(1, new DashStyle([4, 4], 0)), new Point(0, Y(1)), new Point(w, Y(1)));
        dc.DrawText("100%", 11, D.Ink2, new Point(w - 2, Y(1) - 3), 1, 1);
        double x0 = w * 0.22;
        dc.DrawLine(D.Hair2.Pen(1), new Point(x0, 0), new Point(x0, h));

        if (preRun.Count > 1)
        {
            var g = new StreamGeometry();
            using (var ctx = g.Open())
            {
                for (int i = 0; i < preRun.Count; i++)
                {
                    double t = -32 + 32.0 * (i + 1) / preRun.Count;
                    var p = new Point(X(t, 1, w), Y(preRun[i].ips / baseline));
                    if (i == 0) ctx.BeginFigure(p, false, false); else ctx.LineTo(p, true, true);
                }
            }
            g.Freeze();
            dc.DrawGeometry(null, D.Ink1.WithAlpha(0.55).Pen(1.5), g);
        }

        if (stamps.Count >= 2)
        {
            var pts = stamps.Select(s => (p: new Point(X(s.ElapsedMs / 1000.0, duration, w), Y(s.IpsTotal / baseline)), a: (Attribution)s.Attribution)).ToList();
            var area = new StreamGeometry();
            using (var ctx = area.Open())
            {
                ctx.BeginFigure(new Point(pts[0].p.X, h), true, true);
                foreach (var p in pts) ctx.LineTo(p.p, false, false);
                ctx.LineTo(new Point(pts[^1].p.X, h), false, false);
            }
            area.Freeze();
            dc.DrawGeometry(D.Teal.WithAlpha(0.10).Brush(), null, area);
            for (int i = 1; i < pts.Count; i++) dc.DrawLine(Forge.AttributionColor(pts[i].a).Pen(2.5, cap: PenLineCap.Round), pts[i - 1].p, pts[i].p);
            var last = pts[^1];
            var lc = Forge.AttributionColor(last.a);
            dc.DrawEllipse(lc.WithAlpha(0.3).Brush(), null, last.p, 5, 5);
            dc.DrawEllipse(lc.Brush(), null, last.p, 2.5, 2.5);
        }
        dc.DrawText("warm-up", 11, D.Ink2, new Point(w * 0.11, h - 8), 0.5, 0.5);
        dc.DrawText("under load →", 11, D.Ink2, new Point(x0 + 8, h - 8), 0, 0.5);
    }
}

/// <summary>The cores — per core type: each worker's share of the work and the cores' clock from Windows.</summary>
public sealed class CoreConstellation : Instrument
{
    private ClusterTopology topology = ClusterTopology.Flat(1);
    private double[] ratios = [];
    private int active;
    private TelemetrySample tel = new();

    public void Update(ClusterTopology t, double[] workerRatios, int activeWorkers, TelemetrySample telemetry)
    {
        topology = t; ratios = workerRatios; active = activeWorkers; tel = telemetry;
        Height = 48 + topology.Clusters.Count * 48 + 30;
        InvalidateVisual();
    }

    protected override void OnRender(DrawingContext dc)
    {
        double w = ActualWidth, h = ActualHeight;
        Panel(dc, w, h);
        double pad = 16;
        dc.DrawText("Cores", 15, D.Ink0, new Point(pad, pad), w: Forge.W.Bold, display: true);
        dc.DrawText(string.Join(" + ", topology.Clusters.Select((c, i) => $"{c.Length} {ClusterWord(i)}")), 12, D.Ink2, new Point(w - pad, pad + 2), 1, 0);
        double y = 48;
        for (int ci = 0; ci < topology.Clusters.Count; ci++)
        {
            var cores = topology.Clusters[ci];
            var col = ci == topology.SlowestClusterIdx && topology.Clusters.Count > 1 ? D.Gpu : D.Teal;
            dc.DrawText(ClusterWord(ci), 12, col, new Point(pad, y + 2), w: Forge.W.Bold, display: true);
            // the cores' clock now (Windows' per-processor counters)
            var mhz = cores.Where(k => k < tel.CoreMhz.Length).Select(k => tel.CoreMhz[k]).ToList();
            if (mhz.Count > 0) dc.DrawText($"{mhz.Average() / 1000:0.0} GHz", 12, D.Ink1, new Point(pad, y + 19));
            double gx = 92, gw = w - gx - pad, gap = cores.Length > 16 ? 2 : 4;
            double cw = (gw - gap * (cores.Length - 1)) / Math.Max(1, cores.Length);
            for (int k = 0; k < cores.Length; k++)
            {
                int core = cores[k];
                bool on = core < active;
                double r = Math.Clamp(on && core < ratios.Length ? ratios[core] : 0, 0, 1);
                var rect = new Rect(gx + k * (cw + gap), y, Math.Max(1, cw), 36);
                dc.DrawRoundedRectangle(D.Ink0.WithAlpha(0.06).Brush(), null, rect, 3, 3);
                double fh = rect.Height * r;
                dc.DrawRoundedRectangle((on ? Ramp.At(1 - r) : D.Ink2.WithAlpha(0.3)).Brush(), null, new Rect(rect.X, rect.Bottom - fh, rect.Width, fh), 3, 3);
            }
            y += 48;
        }
        dc.DrawText(tel.HasClocks ? "Bars: each core's share of the work. Clocks: Windows' processor counters."
                                  : "Bars: each core's share of the work. Windows reports no clocks on this PC.",
            11, D.Ink2, new Point(pad, h - 22));
    }

    /// <summary>"performance cores" / "efficiency cores" on a hybrid chip, "cores" otherwise.</summary>
    private string ClusterWord(int i)
    {
        string n = i < topology.Names.Count ? topology.Names[i] : "CPU";
        return n.Contains("PERF", StringComparison.OrdinalIgnoreCase) ? "performance" : n.Contains("EFF", StringComparison.OrdinalIgnoreCase) ? "efficiency" : "cores";
    }
}

/// <summary>The heat — the firmware's thermal state, its history over the run, and the power context, in plain words.</summary>
public sealed class ThermalHorizon : Instrument
{
    private ThermalLevel level;
    private double load;
    private List<int> history = [];
    private TelemetrySample tel = new();

    public ThermalHorizon() { Height = 132; }

    public void Update(ThermalLevel t, double systemLoad, List<int> h, TelemetrySample telemetry)
    {
        level = t; load = systemLoad; history = h; tel = telemetry;
        InvalidateVisual();
    }

    protected override void OnRender(DrawingContext dc)
    {
        double w = ActualWidth, h = ActualHeight;
        Panel(dc, w, h);
        double pad = 16;
        dc.DrawText("Heat", 15, D.Ink0, new Point(pad, pad), w: Forge.W.Bold, display: true);
        dc.DrawText(tel.HasBattery ? $"battery {tel.BatteryPct?.ToString() ?? "--"}%" : "plugged in", 12, D.Ink2, new Point(w - pad, pad + 2), 1, 0);
        var col = D.ThermalColor(level);
        dc.DrawText(D.ThermalWord(level), 22, col, new Point(pad, 62), 0, 0.5, Forge.W.Bold, display: true);
        dc.DrawText("thermal state", 11, D.Ink2, new Point(pad, 82), 0, 0.5);
        if (history.Count >= 2)
        {
            double sx = 130, sw = w - sx - pad, sy = 46, sh = 34;
            var g = new StreamGeometry();
            using (var ctx = g.Open())
                for (int i = 0; i < history.Count; i++)
                {
                    var p = new Point(sx + sw * i / (history.Count - 1), sy + sh * (1 - history[i] / 3.0));
                    if (i == 0) ctx.BeginFigure(p, false, false); else ctx.LineTo(p, true, true);
                }
            g.Freeze();
            dc.DrawGeometry(null, col.WithAlpha(0.8).Pen(1.5), g);
        }
        double x = pad, cy = h - 24;
        void Chip(string s, Color c)
        {
            dc.DrawText(s, 11, c, new Point(x, cy), w: Forge.W.Medium);
            x += Forge.Text(s, 11, c, Forge.W.Medium).Width + 16;
        }
        Chip($"background load {(int)(load * 100)}%", D.Ink2);
        if (tel.PerfLimitPct is { } l) Chip($"speed limit {l:0}%", l < 95 ? D.Amber : D.Ink2);
        if (tel.ZoneTempC is { } z) Chip($"sensor {z:0} °C", z >= 85 ? D.Amber : D.Ink2);
        if (tel.LowPower) Chip(tel.BatterySaver ? "battery saver" : "best power efficiency", D.Amber);
        if (tel.HasBattery && !tel.OnAc) Chip("on battery", D.Amber);
    }
}
