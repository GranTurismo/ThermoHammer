using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using ThermoHammer.Engine;
using ThermoHammer.Engine.Ai;
using ThermoHammer.Engine.Gpu;

namespace ThermoHammer.UI;

// ─────────────────────────────────────────────────────────────────────────────
// BENCHMARK STAGE — the whole window while the speed test runs. The tests' live
// visuals are as they were (the 3D scenes, the real WebView, the QR frame, the
// CPU lanes, the block map). Around them, the "Speed test" screen (Running.dc.html):
//   · the testing strip over the top — "Speed test", the step, the percent and
//     the time left, the five-part progress, how warm the PC is, Cancel (held);
//   · between tests and while getting ready, the wait drawn in the middle: the
//     ring, the five steps, temperature and battery, a tip;
//   · beside a test's own picture, on a window wide enough, the same panel in a
//     column at the left (the picture moves right to make room; the two browser
//     tests keep the whole stage — a web page cannot be drawn under anything).
// The old header and progress rows stay in the layout, invisible, so the stage
// keeps exactly the room it had: the browser tests render at the same size.
// ─────────────────────────────────────────────────────────────────────────────

public static class BenchColor
{
    public static readonly Color Cpu = Forge.Hex(0xE8C547);       // gold
    public static readonly Color Mem = Forge.Hex(0xF2A65A);       // copper
    public static readonly Color MemWrite = Forge.Hex(0xFF7A6B);  // coral
    public static readonly Color Ai = Forge.Hex(0xC792EA);        // lavender
    public static Color Gpu(GpuTest t) => t switch { GpuTest.LakeValley => Stage.PhaseCalibration, GpuTest.NeonCity => RampStage.At(0.85), _ => Stage.PhaseCooldown };
    public static Color Ux(UxTest t) => t switch
    {
        UxTest.Web => Stage.PhaseMeasured, UxTest.Scroll => Forge.Hex(0x6FE3A0), UxTest.Gallery => Forge.Hex(0x7FD6E8),
        UxTest.Photo => Forge.Hex(0xFF8FB1), UxTest.Video => Forge.Hex(0x6FA8FF), UxTest.Export => Forge.Hex(0xFFB077), _ => RampStage.At(0.55),
    };
}

public sealed class BenchmarkStage : Grid
{
    private readonly BenchmarkEngine engine;
    private readonly TextBlock section = Ui.Text("", 9, BenchColor.Cpu, Forge.W.Bold);
    private readonly TextBlock title = Ui.Text("", 14, Stage.Ink0, Forge.W.Black);
    private readonly TextBlock detail = Ui.Text("", 10, Stage.Ink1);
    private readonly TickerText rate = new(30, Stage.Ink0, Forge.W.Black);
    private readonly TextBlock unit = Ui.Text("", 10, Stage.Ink2, Forge.W.Bold);
    private readonly ContentControl center = new();
    private readonly TextBlock background = Ui.Text("KEEP THERMOHAMMER IN FRONT — A COVERED WINDOW RUNS SLOWER, SO THIS RUN IS NOW UNVERIFIED",
        9, RampStage.At(0.5), Forge.W.Bold, wrap: true, align: TextAlignment.Center);
    private readonly BenchProgressBar bar;
    private readonly CpuLanes lanes = new();
    private readonly BlockMap blocks = new();
    private readonly StageChips chips = new();
    private readonly TextBlock cpuCaption = Ui.Text("", 13, Stage.Ink2, Forge.W.Medium, display: true, wrap: true, align: TextAlignment.Center);
    private readonly TextBlock memCaption = Ui.Text("", 13, Stage.Ink2, Forge.W.Medium, display: true, wrap: true, align: TextAlignment.Center);
    private readonly StageChips memChips = new();
    private readonly GpuFrameView gpuView = new();
    private readonly WebStage webStage;
    private readonly QrStageView qrView = new();
    private readonly AiStageView aiView = new();
    private readonly VideoStageView videoView = new();
    private readonly ExportStageView exportView = new();
    private readonly FrameworkElement cpuView, memView;
    private string centerKey = "";

    // the redesign's chrome, over the old (invisible) rows
    private readonly TextBlock stripSection = Ui.Text("", 15, Stage.Ink0, Forge.W.Bold, display: true);
    private readonly TextBlock stripTest = Ui.Text("", 14, Stage.Ink1, Forge.W.Medium, display: true);
    private readonly TextBlock stripStep = Ui.Text("", 13, Stage.Ink1, Forge.W.Medium);
    private readonly TextBlock stripHeat = Ui.Text("", 13, Stage.Ink1, Forge.W.Medium);
    private readonly System.Windows.Shapes.Ellipse stripDot = D.Dot(Stage.Cpu), heatDot = D.Dot(Stage.Teal);
    private readonly SegmentProgress stripProgress = new() { Height = 6 };
    private readonly TickerText liveRate = new(26, Stage.Ink0, Forge.W.Bold);
    private readonly TextBlock liveUnit = Ui.Text("", 12, Stage.Ink2, Forge.W.Medium);
    private readonly TextBlock liveDetail = Ui.Text("", 13, Stage.Ink1, Forge.W.Medium, display: true);
    private readonly TextBlock liveBackground = Ui.Text($"Keep ThermoHammer in front — a covered window runs slower, so this run is now unverified.",
        13, Stage.Amber, Forge.W.Bold, display: true, wrap: true);
    private readonly double[] heldFractions = new double[5];
    // the wait, drawn: in the middle between tests, in a column beside a test's picture
    private const double SideWidth = 380, SideNeeds = 1180;
    private readonly RunPanel runFull = new(240, 460), runSide = new(190, SideWidth);
    private readonly Border sidePanel;
    private readonly System.Diagnostics.Stopwatch clock = System.Diagnostics.Stopwatch.StartNew();

    public BenchmarkStage(BenchmarkEngine engine)
    {
        this.engine = engine;
        webStage = new WebStage(engine);
        Background = Brushes.Black;
        // each section's picture is built once; the stage only switches between them
        cpuView = Ui.VStack(26, chips, lanes, cpuCaption);
        memView = Ui.VStack(20, memChips, blocks, memCaption);
        bar = new BenchProgressBar(engine);
        RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        RowDefinitions.Add(new RowDefinition());
        RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        var rateRow = Ui.HStack(6, rate, unit);
        rateRow.Stretch = false;
        rate.VerticalAlignment = VerticalAlignment.Bottom;
        unit.VerticalAlignment = VerticalAlignment.Bottom;
        unit.Margin = new Thickness(0, 0, 0, 6);
        var header = Ui.HStack(12, Ui.VStack(4, section, title, detail).Grow(), rateRow).Pad(28, 18, 28, 0);
        header.Opacity = 0;
        header.IsHitTestVisible = false;
        Children.Add(header);
        center.HorizontalAlignment = HorizontalAlignment.Center;
        center.VerticalAlignment = VerticalAlignment.Center;
        center.MaxWidth = 900;
        center.Margin = new Thickness(28, 12, 28, 12);
        SetRow(center, 1);
        Children.Add(center);
        // (the old abort pill was 190 × 56: the same room is kept for it, so the stage's height doesn't change)
        var bottom = Ui.VStack(10, background, Ui.HStack(14, bar.Grow(), new Border { Width = 190, Height = 56 }.Align(HorizontalAlignment.Right, VerticalAlignment.Bottom)))
            .Pad(28, 0, 28, 18);
        bottom.Opacity = 0;
        bottom.IsHitTestVisible = false;
        SetRow(bottom, 2);
        Children.Add(bottom);
        // the testing strip, over the top of the stage on the background at 80 %
        var strip = new Border
        {
            Background = Stage.Bg.WithAlpha(0.8).Brush(), BorderBrush = Stage.Hair.Brush(), BorderThickness = new Thickness(0, 0, 0, 1),
            Padding = new Thickness(24, 8, 24, 8), VerticalAlignment = VerticalAlignment.Top,
            Child = Ui.VStack(8,
                D.Row(14, D.Row(10, stripDot, stripSection, stripTest).Grow(), stripStep, D.Row(6, heatDot, stripHeat), new HoldToAbortButton(engine.Stop)),
                stripProgress),
        };
        var layer = new OverlayLayer();
        layer.Children.Add(strip);
        SetRowSpan(layer, 3);
        Panel.SetZIndex(layer, 2);
        Children.Add(layer);
        // the wait drawn beside a test's picture: the same panel, scaled down to the room there is (never up)
        sidePanel = new Border
        {
            Width = SideWidth + 8, Margin = new Thickness(24, 92, 0, 100), HorizontalAlignment = HorizontalAlignment.Left,
            VerticalAlignment = VerticalAlignment.Stretch, Visibility = Visibility.Collapsed,
            Child = new Viewbox { Stretch = Stretch.Uniform, StretchDirection = StretchDirection.DownOnly, VerticalAlignment = VerticalAlignment.Top, Child = runSide },
        };
        layer.Children.Add(sidePanel);
        SizeChanged += (_, _) => PlaceSide();
        // the live number and what the test is doing, where the old progress row was
        liveRate.VerticalAlignment = VerticalAlignment.Bottom;
        liveUnit.VerticalAlignment = VerticalAlignment.Bottom;
        liveUnit.Margin = new Thickness(0, 0, 0, 5);
        var live = Ui.VStack(6, liveBackground, Ui.HStack(16, liveDetail.Align(HorizontalAlignment.Left, VerticalAlignment.Bottom).Grow(), D.Row(6, liveRate, liveUnit)))
            .Pad(28, 0, 28, 18);
        live.VerticalAlignment = VerticalAlignment.Bottom;
        layer.Children.Add(live);
        Refresh();
    }

    /// <summary>
    /// The strip and the live number lie over the stage without taking room in its rows (it asks for no size), so the stage — and the
    /// browser tests' render size — stays exactly what it was.
    /// </summary>
    private sealed class OverlayLayer : Panel
    {
        protected override Size MeasureOverride(Size available)
        {
            foreach (UIElement c in InternalChildren) c.Measure(available);
            return new Size(0, 0);
        }

        protected override Size ArrangeOverride(Size final)
        {
            foreach (UIElement c in InternalChildren) c.Arrange(new Rect(final));
            return final;
        }
    }

    private Color Accent => engine.CpuTest != null ? BenchColor.Cpu : engine.MemTest != null ? BenchColor.Mem
        : engine.GpuTest is { } g ? BenchColor.Gpu(g) : engine.UxTest is { } u ? BenchColor.Ux(u)
        : engine.AiTest != null ? BenchColor.Ai : Stage.PhaseCooldown;

    public void Refresh()
    {
        var accent = Accent;
        section.Text = engine.CpuTest != null ? "CPU BENCHMARK" : engine.MemTest != null ? "MEM BENCHMARK" : engine.GpuTest != null ? "GPU BENCHMARK"
            : engine.UxTest != null ? "UX BENCHMARK" : engine.AiTest != null ? "AI BENCHMARK" : "BENCHMARK";
        section.Foreground = accent.Brush();
        if (engine.CpuTest is { } ct)
        {
            title.Text = $"CPU TEST {ct.Number()}/{CpuTests.All.Length} · {ct.Title()}";
            detail.Text = engine.CpuProgress?.Kernel ?? "";
        }
        else if (engine.MemTest is { } mt)
        {
            title.Text = $"MEM TEST {mt.Number()}/{MemTests.All.Length} · {mt.Title()}";
            detail.Text = engine.MemProgress?.Measure ?? mt.Labels()[0];
        }
        else if (engine.GpuTest is { } gt)
        {
            title.Text = $"GPU TEST {gt.Number()}/{GpuTests.All.Length} · {gt.Title()}" + (gt.RayTracing() ? " · DIRECTX RAY TRACING" : "");
            detail.Text = engine.GpuDetail;
        }
        else if (engine.UxTest is { } ut)
        {
            title.Text = $"UX TEST {ut.Number()}/{UxTests.All.Length} · {ut.Title()}";
            detail.Text = engine.UxDetail;
        }
        else if (engine.AiTest is { } at)
        {
            title.Text = $"AI TEST {at.Number()}/{AiTests.All.Length} · {at.Title()}";
            detail.Text = engine.AiDetail;
        }
        else
        {
            // cooling and waiting for a quiet PC, or (Running) the next section building its scene
            title.Text = engine.Current == BenchmarkEngine.Phase.Running ? "NEXT TEST" : "GETTING READY";
            detail.Text = "";
        }
        // the live number glides to each new value (Android's TickerText); a test that has no rate yet reads 0, as there. Rates under 100 keep a
        // decimal (ops/s, MB/s, inferences, the gallery's and the editor's MP/s, the QR scans); frames and the rest are whole numbers
        static string Fine(double v) => v < 100 ? v.F(1) : v.N0();
        static string Whole(double v) => v.N0();
        (double v, string u, Func<double, string> f)? live = engine.CpuTest != null ? (Math.Max(0, engine.CpuProgress?.Rate ?? 0), "OPS/S", Fine)
            : engine.MemTest != null ? (Math.Max(0, engine.MemProgress?.Rate ?? 0), engine.MemProgress?.Unit ?? "", Fine)
            : engine.GpuTest != null ? (Math.Max(0, engine.GpuFps), "FPS", Whole)
            : engine.UxTest is { } ux ? (Math.Max(0, engine.UxValue), engine.UxUnit, ux == UxTest.Qr ? v => v.F(1) : ux is UxTest.Gallery or UxTest.Photo ? Fine : Whole)
            : engine.AiTest != null ? (Math.Max(0, engine.AiRate), "INF/S", Fine) : null;
        if (live is { } l) rate.Show(l.v, l.u, l.f); else rate.Clear();
        unit.Text = live?.u ?? "";
        background.Visibility = engine.InBackground ? Visibility.Visible : Visibility.Collapsed;
        RefreshChrome(live, accent);

        string key = engine.CpuTest != null ? $"cpu{engine.CpuTest}" : engine.MemTest != null ? $"mem{engine.MemTest}" : engine.GpuTest != null ? $"gpu{engine.GpuTest}"
            : engine.UxTest != null ? $"ux{engine.UxTest}" : engine.AiTest != null ? "ai" : "prep";
        if (key != centerKey)
        {
            centerKey = key;
            center.Content = engine.CpuTest != null ? cpuView : engine.MemTest != null ? memView : engine.GpuTest != null ? gpuView
                : engine.UxTest is { } k ? UxView(k) : engine.AiTest != null ? aiView : null;
            bool wide = engine.UxTest is UxTest.Web or UxTest.Scroll or UxTest.Gallery;
            center.MaxWidth = wide ? double.PositiveInfinity : 900;
            center.HorizontalAlignment = wide ? HorizontalAlignment.Stretch : HorizontalAlignment.Center;
            center.VerticalAlignment = wide ? VerticalAlignment.Stretch : VerticalAlignment.Center;
            PlaceSide();
        }
        if (engine.CpuTest is { } c)
        {
            var labels = c.Labels();
            chips.Update(labels, engine.CpuProgress is { } p ? Math.Max(0, Array.IndexOf(labels, p.Kernel)) : 0, BenchColor.Cpu);
            int threads = engine.CpuProgress?.Threads ?? 1;
            lanes.Threads = threads;
            cpuCaption.Text = threads > 1 ? $"{threads} threads · every core" : "1 thread · one core";
        }
        else if (engine.MemTest is { } m)
        {
            var labels = m.Labels();
            memChips.Update(labels, engine.MemProgress is { } p ? Math.Max(0, Array.IndexOf(labels, p.Measure)) : 0, BenchColor.Mem);
            blocks.Access = engine.MemProgress?.Access;
            blocks.Lanes = m == MemTest.Ram;
            memCaption.Text = engine.MemProgress?.Detail ?? "";
        }
        else if (engine.GpuTest != null)
        {
            gpuView.Update(engine, engine.GpuTest, labels: false);
        }
        else if (engine.AiTest != null)
        {
            aiView.Update(engine.AiVisual);
        }
        else if (engine.UxTest is { } u)
        {
            switch (u)
            {
                case UxTest.Photo: gpuView.Update(engine, u, labels: true); break;
                case UxTest.Qr: qrView.Update(engine); break;
                case UxTest.Video: videoView.Update(engine); break;
                case UxTest.Export: exportView.Update(engine); break;
            }
        }
        else
        {
            // cooling, or between two tests: the wait in the middle
            runFull.Update(Snapshot());
            if (!ReferenceEquals(center.Content, runFull)) center.Content = runFull;
        }
        if (sidePanel.Visibility == Visibility.Visible) runSide.Update(Snapshot());
        webStage.Show(engine.WebPage, keep: engine.UxTest is UxTest.Web or UxTest.Scroll or UxTest.Gallery);
        bar.InvalidateVisual();
    }

    private FrameworkElement UxView(UxTest t) => t switch
    {
        UxTest.Web or UxTest.Scroll or UxTest.Gallery => webStage,
        UxTest.Photo => gpuView,
        UxTest.Qr => qrView,
        UxTest.Video => videoView,
        UxTest.Export => exportView,
        _ => Ui.Text(t.Title(), 11, Stage.Ink1, align: TextAlignment.Center),
    };

    // ── the redesign's chrome ──

    private static readonly string[] SectionKeys = ["cpu", "mem", "gpu", "ux", "ai"];

    /// <summary>The section running now (0 CPU … 4 AI), or -1 between tests.</summary>
    private int SectionIndex => engine.CpuTest != null ? 0 : engine.MemTest != null ? 1 : engine.GpuTest != null ? 2 : engine.UxTest != null ? 3
        : engine.AiTest != null ? 4 : -1;

    private int lastSection = -1;

    /// <summary>How far each of the five sections is, 0…1 — never going back between two tests.</summary>
    private double[] Fractions()
    {
        var f = new double[5];
        var plan = engine.GpuPlan;
        static double Of(double done, double total) => total > 0 ? Math.Clamp(done / total, 0, 1) : 0;
        if (engine.CpuTest is { } c)
            f[0] = Of(CpuTests.All.Where(t => t.Number() < c.Number()).Sum(t => t.Seconds()) + (engine.CpuProgress?.Fraction ?? 0) * c.Seconds(), CpuTests.All.Sum(t => t.Seconds()));
        else if (engine.MemTest is { } m)
            f[1] = Of(MemTests.All.Where(t => t.Number() < m.Number()).Sum(t => t.Seconds()) + (engine.MemProgress?.Fraction ?? 0) * m.Seconds(), MemTests.All.Sum(t => t.Seconds()));
        else if (engine.GpuTest is { } g)
            f[2] = Of(plan.Where(t => t.Number() < g.Number()).Sum(t => t.Seconds()) + engine.GpuProgress * g.Seconds(), plan.Sum(t => t.Seconds()));
        else if (engine.UxTest is { } u)
            f[3] = Of(UxTests.All.Where(t => t.Number() < u.Number()).Sum(t => t.Seconds()) + engine.UxProgress * u.Seconds(), UxTests.All.Sum(t => t.Seconds()));
        else if (engine.AiTest is { } a)
            f[4] = Of(AiTests.All.Where(t => t.Number() < a.Number()).Sum(t => t.Seconds()) + engine.AiProgress * a.Seconds(), AiTests.All.Sum(t => t.Seconds()));
        int now = SectionIndex;
        for (int i = 0; i < now; i++) f[i] = 1;
        for (int i = 0; i < 5; i++) heldFractions[i] = f[i] = Math.Max(f[i], heldFractions[i]);
        return f;
    }

    private void RefreshChrome((double v, string u, Func<double, string> f)? live, Color accent)
    {
        int idx = SectionIndex;
        if (idx >= 0) lastSection = idx;
        var fr = Fractions();
        stripProgress.Update(Enumerable.Range(0, 5).Select(i => (Stage.Section(SectionKeys[i]), fr[i])).ToList());
        bool preparing = engine.Current != BenchmarkEngine.Phase.Running;
        var snap = Snapshot();
        stripDot.Fill = (preparing ? Stage.Ice : Stage.Section(SectionKeys[Math.Max(0, idx >= 0 ? idx : lastSection)])).Brush();
        // "Speed test · Graphics · Lake Valley" and, at the right of it, "62% · About 2 min left" (getting ready: just that)
        stripSection.Text = "Speed test";
        stripTest.Text = preparing ? "· Getting ready" : idx >= 0 ? $"· {RunSteps.All[idx].Name} · {RunWords.Nice(TestTitle())}" : "· Next test";
        stripStep.Text = preparing ? snap.Sub : $"{snap.Percent}% · {snap.Sub}";
        var tel = Telemetry.Shared.Current;
        stripHeat.Text = tel.ZoneTempC is { } z ? $"{z:0} °C" : D.ThermalWord(tel.Thermal);
        heatDot.Fill = (tel.ZoneTempC is { } zc ? RampStage.At(Math.Clamp((zc - 40) / 60, 0, 1)) : Stage.ThermalColor(tel.Thermal)).Brush();
        if (live is { } l) liveRate.Show(l.v, l.u, l.f); else liveRate.Clear();
        liveUnit.Text = live?.u.ToLowerInvariant() ?? "";
        liveDetail.Text = detail.Text;
        liveDetail.Foreground = accent.Brush();
        liveBackground.Visibility = engine.InBackground ? Visibility.Visible : Visibility.Collapsed;
    }

    private string TestTitle() => engine.CpuTest is { } c ? c.Title() : engine.MemTest is { } m ? m.Title() : engine.GpuTest is { } g ? g.Title()
        : engine.UxTest is { } u ? u.Title() : engine.AiTest is { } a ? a.Title() : "";

    /// <summary>
    /// What the wait shows now, from numbers the run already has: the percent of its planned seconds done and the time left, each step's state in
    /// the order Windows runs them, the temperature (or Windows' thermal state when no zone is measuring), the battery of a laptop, and the tip.
    /// A section that fails stops the run on Windows, so there is no "every finished section is saved" line here.
    /// </summary>
    private RunSnapshot Snapshot()
    {
        bool preparing = engine.Current != BenchmarkEngine.Phase.Running;
        var fr = Fractions();
        bool[] planned = SectionKeys.Select(k => engine.Only == null || engine.Only.Contains(k)).ToArray();
        int total = 0, done = 0;
        for (int i = 0; i < 5; i++)
        {
            if (!planned[i]) continue;
            int sec = SectionSeconds(i);
            total += sec;
            done += (int)(fr[i] * sec);
        }
        int percent = preparing ? 0 : RunProgress.Percent(done, total);
        string sub = preparing ? (engine.PreparingBusy ? "Waiting for background work" : "Getting ready") : RunProgress.TimeLeft(total - done);
        var steps = RunSteps.Build(fr, SectionIndex, preparing, planned);
        var tel = Telemetry.Shared.Current;
        string temp = tel.ZoneTempC is { } z ? $"{z:0} °C" : D.ThermalWord(tel.Thermal);
        string? word = tel.ZoneTempC != null ? RunHeat.Word(tel.Thermal) : null;
        string? battery = tel.HasBattery && tel.BatteryPct is { } b ? $"{b}%" : null;
        string? batteryWord = battery == null ? null : tel.OnAc ? "plugged in" : "on battery";
        string tip = engine.InBackground
            ? "Bring ThermoHammer to the front. A covered window runs slower, so this run is now unverified."
            : preparing && engine.PreparingBusy ? "Another app is using the processor. The test starts when it is quiet."
            : $"Keep this window in front and leave the {ShareLinks.Device} alone. It is normal for it to get a little warm.";
        return new RunSnapshot(percent, sub, steps, temp, word, Stage.ThermalColor(tel.Thermal), battery, batteryWord, tip);
    }

    /// <summary>
    /// Beside a test's own picture: the wait's panel at the left and the picture moved right to make room — only for the tests that draw
    /// themselves in the app, and only when the window is wide enough for both. The browser tests (web, scrolling, gallery) keep the whole
    /// stage and its margins exactly: their render size must not change.
    /// </summary>
    private void PlaceSide()
    {
        bool web = engine.UxTest is UxTest.Web or UxTest.Scroll or UxTest.Gallery;
        bool side = !web && SectionIndex >= 0 && ActualWidth >= SideNeeds;
        sidePanel.Visibility = side ? Visibility.Visible : Visibility.Collapsed;
        center.Margin = side ? new Thickness(28 + SideWidth + 32, 12, 28, 12) : new Thickness(28, 12, 28, 12);
        if (side) runSide.Update(Snapshot());
    }

    private int SectionSeconds(int i) => i switch
    {
        0 => CpuTests.All.Sum(t => t.Seconds()), 1 => MemTests.All.Sum(t => t.Seconds()), 2 => engine.GpuPlan.Sum(t => t.Seconds()),
        3 => UxTests.All.Sum(t => t.Seconds()), _ => AiTests.All.Sum(t => t.Seconds()),
    };
}

/// <summary>The test's measurements as chips: done, running, waiting.</summary>
public sealed class StageChips : WrapPanel
{
    private string key = "";

    public void Update(string[] labels, int current, Color accent)
    {
        string k = string.Join("|", labels) + current;
        if (k == key) return;
        key = k;
        Children.Clear();
        HorizontalAlignment = HorizontalAlignment.Center;
        for (int i = 0; i < labels.Length; i++)
        {
            bool done = i < current, now = i == current;
            // the kit's chips: mono 11 in a full-round outline; the current one tinted in the section's colour, the done ones ticked
            var b = Ui.Box(Ui.Text(RunWords.Nice(labels[i]), 11, now ? accent : done ? Stage.Ink1 : Stage.Ink2, now ? Forge.W.Bold : Forge.W.Medium,
                    align: TextAlignment.Center).Align(HorizontalAlignment.Center),
                now ? accent.WithAlpha(0.12) : null, 999, 0, now ? accent.WithAlpha(0.6) : Stage.Hair2);
            b.Padding = new Thickness(12, 6, 12, 6);
            b.Margin = new Thickness(4);
            b.MinWidth = 110;
            Children.Add(b);
        }
    }
}

/// <summary>One lane per logical processor; the busy ones pulse (Windows shows the clocks elsewhere).</summary>
public sealed class CpuLanes : Instrument
{
    public int Threads { get; set; } = 1;
    private readonly int lanes = Environment.ProcessorCount;
    protected override bool Animating => true;

    private const double LaneH = 180;

    public CpuLanes() { Height = LaneH + 28; }

    protected override Size MeasureOverride(Size s) => new(Math.Min(double.IsInfinity(s.Width) ? 900 : s.Width, lanes * 48), LaneH + 28);

    protected override void OnRender(DrawingContext dc)
    {
        double t = Time, w = ActualWidth;
        double laneW = Math.Min(36, (w - 8 * (lanes - 1)) / lanes), gap = lanes > 1 ? (w - laneW * lanes) / (lanes - 1) : 0;
        gap = Math.Min(gap, 12);
        double x0 = (w - (laneW * lanes + gap * (lanes - 1))) / 2;
        for (int i = 0; i < lanes; i++)
        {
            bool busy = i < Threads;
            double h = busy ? 0.55 + 0.45 * Math.Abs(Math.Sin(t * 3 + i * 0.9)) : 0.06;
            double x = x0 + i * (laneW + gap);
            dc.DrawRoundedRectangle(Stage.Surface.Brush(), null, new Rect(x, 0, laneW, LaneH), 6, 6);
            dc.DrawRoundedRectangle(BenchColor.Cpu.WithAlpha(busy ? 0.35 + 0.65 * h : 0.15).Brush(), null, new Rect(x, LaneH - LaneH * h, laneW, LaneH * h), 6, 6);
            if (lanes <= 32 || i % 2 == 0) dc.DrawText($"T{i}", 9, Stage.Ink2, new Point(x + laneW / 2, LaneH + 16), 0.5, 0.5);
        }
    }
}

/// <summary>The buffer or file as cols × rows blocks; each glows when touched and fades (reads copper, writes coral).</summary>
public sealed class BlockMap : Instrument
{
    private const int Cols = 24, Rows = 12;
    private readonly float[] heat = new float[Cols * Rows];
    private readonly bool[] written = new bool[Cols * Rows];
    private readonly List<int> trail = [];
    private double head, last, hopIn;
    private MemAccess? shown;
    private SplitMix rng = new(11);
    public MemAccess? Access { get; set; }
    public bool Lanes { get; set; }
    protected override bool Animating => true;

    protected override Size MeasureOverride(Size s)
    {
        double w = Math.Min(double.IsInfinity(s.Width) ? 760 : s.Width, 760);
        return new Size(w, w * Rows / Cols / 0.9);
    }

    private void Touch(int i, bool write) { heat[i] = 1; written[i] = write; }

    private void Step(double now)
    {
        var a = Access;
        if (a != shown) { shown = a; Array.Clear(heat); trail.Clear(); head = 0; }
        double dt = last == 0 ? 0 : Math.Min(0.1, now - last);
        last = now;
        float fade = (float)Math.Exp(-dt * 5);
        for (int i = 0; i < heat.Length; i++) heat[i] *= fade;
        switch (a)
        {
            case MemAccess.Read or MemAccess.Write:
            {
                bool write = a == MemAccess.Write;
                int span = Lanes ? Cols : Cols * Rows, from = (int)head;
                head = (head + dt * (Lanes ? 22 : 60)) % span;
                for (int c = from; c != (int)head; c = (c + 1) % span)
                    if (Lanes) for (int r = 0; r < Rows; r++) Touch(r * Cols + (c + r * 5) % Cols, write);
                    else Touch(c, write);
                break;
            }
            case MemAccess.Copy:
            {
                int from = (int)head;
                head = (head + dt * 22) % Cols;
                for (int c = from; c != (int)head; c = (c + 1) % Cols)
                    for (int r = 0; r < Rows / 2; r++)
                    {
                        Touch(r * Cols + (c + r * 5) % Cols, false);
                        Touch((r + Rows / 2) * Cols + (c + r * 5) % Cols, true);
                    }
                break;
            }
            case MemAccess.RandomRead or MemAccess.RandomWrite:
                for (int k = 0; k < Math.Max(1, (int)(dt * 160)); k++) Touch(rng.Below(heat.Length), a == MemAccess.RandomWrite);
                break;
            case MemAccess.Chase:
                hopIn -= dt;
                if (hopIn <= 0)
                {
                    hopIn = 0.07;
                    int next = rng.Below(heat.Length);
                    Touch(next, false);
                    trail.Add(next);
                    if (trail.Count > 7) trail.RemoveAt(0);
                }
                break;
        }
    }

    protected override void OnRender(DrawingContext dc)
    {
        Step(Time);
        double gap = 3, cw = (ActualWidth - gap * (Cols - 1)) / Cols, ch = (ActualHeight - gap * (Rows - 1)) / Rows;
        Rect R(int i) => new(i % Cols * (cw + gap), i / Cols * (ch + gap), cw, ch);
        for (int i = 0; i < heat.Length; i++)
        {
            var r = R(i);
            dc.DrawRoundedRectangle(Stage.Surface.Brush(), null, r, 2, 2);
            if (heat[i] > 0.02)
                dc.DrawRoundedRectangle((written[i] ? BenchColor.MemWrite : BenchColor.Mem).WithAlpha(0.15 + 0.85 * heat[i]).Brush(), null, r, 2, 2);
        }
        if (shown == MemAccess.Chase && trail.Count > 1)
            for (int k = 1; k < trail.Count; k++)
            {
                Rect a = R(trail[k - 1]), b = R(trail[k]);
                dc.DrawLine(BenchColor.Mem.WithAlpha(0.2 + 0.8 * k / trail.Count).Pen(1.5),
                    new Point(a.X + a.Width / 2, a.Y + a.Height / 2), new Point(b.X + b.Width / 2, b.Y + b.Height / 2));
            }
    }
}

/// <summary>Progress across the benchmark's sections, each a segment in its colour. Only the tests this PC runs have one (no Test 3 without ray tracing).</summary>
public sealed class BenchProgressBar : FrameworkElement
{
    private readonly BenchmarkEngine engine;
    private double held;   // the furthest point reached: between two tests the bar stays there instead of snapping back to 0
    public BenchProgressBar(BenchmarkEngine engine) { this.engine = engine; Height = 46; }

    private IEnumerable<(int secs, Color color)> Segments =>
        CpuTests.All.Select(t => (t.Seconds(), BenchColor.Cpu)).Concat(MemTests.All.Select(t => (t.Seconds(), BenchColor.Mem)))
            .Concat(engine.GpuPlan.Select(t => (t.Seconds(), BenchColor.Gpu(t)))).Concat(UxTests.All.Select(t => (t.Seconds(), BenchColor.Ux(t))))
            .Concat(AiTests.All.Select(t => (t.Seconds(), BenchColor.Ai)));

    private double Elapsed
    {
        get
        {
            var plan = engine.GpuPlan;
            int cpuTotal = CpuTests.All.Sum(t => t.Seconds()), memTotal = MemTests.All.Sum(t => t.Seconds());
            int gpuTotal = plan.Sum(t => t.Seconds()), uxTotal = UxTests.All.Sum(t => t.Seconds());
            if (engine.CpuTest is { } c)
                return CpuTests.All.Where(t => t.Number() < c.Number()).Sum(t => t.Seconds()) + (engine.CpuProgress?.Fraction ?? 0) * c.Seconds();
            if (engine.MemTest is { } m)
                return cpuTotal + MemTests.All.Where(t => t.Number() < m.Number()).Sum(t => t.Seconds()) + (engine.MemProgress?.Fraction ?? 0) * m.Seconds();
            int before = cpuTotal + memTotal;
            if (engine.GpuTest is { } g)
                return before + plan.Where(t => t.Number() < g.Number()).Sum(t => t.Seconds()) + engine.GpuProgress * g.Seconds();
            before += gpuTotal;
            if (engine.UxTest is { } u)
                return before + UxTests.All.Where(t => t.Number() < u.Number()).Sum(t => t.Seconds()) + engine.UxProgress * u.Seconds();
            before += uxTotal;
            if (engine.AiTest is { } a)
                return before + AiTests.All.Where(t => t.Number() < a.Number()).Sum(t => t.Seconds()) + engine.AiProgress * a.Seconds();
            return engine.Current == BenchmarkEngine.Phase.Running ? held : 0;   // between tests: where it was
        }
    }

    protected override void OnRender(DrawingContext dc)
    {
        var segs = Segments.ToList();
        double total = segs.Sum(s => s.secs), done = Math.Min(total, Elapsed), w = ActualWidth;
        held = Math.Max(held, done);
        string label = engine.CpuTest is { } c ? $"CPU TEST {c.Number()} · {c.Title()}" : engine.MemTest is { } m ? $"MEM TEST {m.Number()} · {m.Title()}"
            : engine.GpuTest is { } g ? $"GPU TEST {g.Number()} · {g.Title()}" : engine.UxTest is { } ux ? $"UX TEST {ux.Number()} · {ux.Title()}"
            : engine.AiTest is { } ai ? $"AI TEST {ai.Number()} · {ai.Title()}" : "PREPARING";
        dc.DrawText(label, 9, Stage.Ink0, new Point(0, 0), w: Forge.W.Bold, tracking: 1.5);
        dc.DrawText($"{(int)(done / total * 100)}%", 9, Stage.Ink1, new Point(w, 0), 1, 0);
        double gap = 3, x = 0, start = 0;
        foreach (var (secs, color) in segs)
        {
            double sw = (w - gap * (segs.Count - 1)) * secs / total;
            dc.DrawRoundedRectangle(color.WithAlpha(0.2).Brush(), null, new Rect(x, 18, sw, 6), 3, 3);
            double fill = Math.Clamp((done - start) / secs, 0, 1);
            if (fill > 0) dc.DrawRoundedRectangle(color.Brush(), null, new Rect(x, 18, sw * fill, 6), 3, 3);
            x += sw + gap;
            start += secs;
        }
        int remaining = Math.Max(0, (int)Math.Ceiling(total - done));
        dc.DrawText($"ENDS IN {remaining / 60:00}:{remaining % 60:00}", 9, Stage.Ink2, new Point(0, 32), tracking: 1.5);
    }
}

/// <summary>An indeterminate spinner in the accent colour.</summary>
public sealed class Spinner : Instrument
{
    private readonly Color color;
    public Spinner(Color c, double size = 34) { color = c; Width = Height = size; }
    protected override bool Animating => true;
    protected override void OnRender(DrawingContext dc)
    {
        var c = new Point(ActualWidth / 2, ActualHeight / 2);
        double r = ActualWidth * 14 / 34, line = ActualWidth >= 30 ? 3 : 2;
        dc.DrawEllipse(null, color.WithAlpha(0.15).Pen(line), c, r, r);
        dc.DrawGeometry(null, color.Pen(line, cap: PenLineCap.Round), Arc(c, r, Time * 360 % 360, 90));
    }
}

/// <summary>A live number that glides to each new value over 0.28 s on the FastOutSlowIn curve (Android's TickerText).</summary>
public sealed class TickerText : TextBlock
{
    private const double Ms = 280;
    private Func<double, string> format = v => v.N0();
    private string unit = "";
    private double from, to, shown;
    private long startedAt;
    private bool hooked, has;

    public TickerText(double size, Color color, Forge.W w)
    {
        var (family, weight) = Forge.Face(w);
        System.Windows.Documents.Typography.SetNumeralAlignment(this, FontNumeralAlignment.Tabular);
        FontFamily = family; FontWeight = weight; FontSize = size; Foreground = color.Brush();
        Unloaded += (_, _) => Unhook();
        Loaded += (_, _) => { if (shown != to) Hook(); };
    }

    /// <summary>Glides to `value`; a new unit (another kind of test) starts from the value itself rather than from the last test's number.</summary>
    public void Show(double value, string unit, Func<double, string> format)
    {
        this.format = format;
        if (!has || unit != this.unit) { has = true; this.unit = unit; from = to = shown = value; Unhook(); }
        else if (value != to) { from = shown; to = value; startedAt = Environment.TickCount64; Hook(); }
        if (!hooked) shown = to;
        Text = format(shown);
    }

    public void Clear() { has = false; unit = ""; Unhook(); Text = ""; }

    private void Hook() { if (!hooked) { CompositionTarget.Rendering += Tick; hooked = true; } }
    private void Unhook() { if (hooked) { CompositionTarget.Rendering -= Tick; hooked = false; } }

    private void Tick(object? sender, EventArgs e)
    {
        double f = Math.Clamp((Environment.TickCount64 - startedAt) / Ms, 0, 1);
        shown = f >= 1 ? to : from + (to - from) * Ease(f);
        Text = format(shown);
        if (f >= 1) Unhook();
    }

    /// <summary>cubic-bezier(0.4, 0, 0.2, 1): the t whose x is `x`, then its y.</summary>
    private static double Ease(double x)
    {
        double t = x;
        for (int i = 0; i < 8; i++)
        {
            double u = 1 - t, bx = 3 * u * u * t * 0.4 + 3 * u * t * t * 0.2 + t * t * t, dx = 1.2 * u * u - 1.2 * u * t + 2.4 * t * t;
            if (Math.Abs(dx) < 1e-6) break;
            t = Math.Clamp(t - (bx - x) / dx, 0, 1);
        }
        double v = 1 - t;
        return 3 * v * t * t + t * t * t;
    }
}

/// <summary>The GPU test's frame, a 16:9 picture the benchmark thread hands over about 30 times a second.</summary>
public sealed class GpuFrameView : FrameworkElement
{
    private readonly WriteableBitmap bitmap = new((int)GpuBench.ViewW, (int)GpuBench.ViewH, 96, 96, PixelFormats.Bgr32, null);
    private BenchmarkEngine? engine;
    private object? test;
    private int shown;
    private bool hasFrame;
    private bool labels;

    public GpuFrameView()
    {
        // the picture takes the newest frame once per screen refresh, so it moves as smoothly as the frames come in
        Loaded += (_, _) => { CompositionTarget.Rendering -= Pull; CompositionTarget.Rendering += Pull; };
        Unloaded += (_, _) => CompositionTarget.Rendering -= Pull;
    }

    private void Pull(object? sender, EventArgs e) { if (engine != null) Take(engine); }

    /// <summary>Follows the engine's test; a frame left over from the previous test is not shown. `labels`: name the photo editor's panels.</summary>
    public void Update(BenchmarkEngine engine, object? key, bool labels)
    {
        this.engine = engine;
        this.labels = labels;
        if (!Equals(key, test))
        {
            test = key;
            shown = engine.GpuFrameNumber;
            hasFrame = false;
            InvalidateVisual();
        }
        Take(engine);
    }

    private void Take(BenchmarkEngine engine)
    {
        if (engine.GpuFrame is { } f && engine.GpuFrameNumber != shown)
        {
            shown = engine.GpuFrameNumber;
            bitmap.WritePixels(new Int32Rect(0, 0, bitmap.PixelWidth, bitmap.PixelHeight), f, bitmap.PixelWidth * 4, 0);
            hasFrame = true;
            InvalidateVisual();
        }
    }

    protected override Size MeasureOverride(Size s)
    {
        double w = double.IsInfinity(s.Width) ? 900 : s.Width, h = double.IsInfinity(s.Height) ? w * 9 / 16 : s.Height;
        w = Math.Min(w, h * 16 / 9);
        return new Size(w, w * 9 / 16);
    }

    protected override void OnRender(DrawingContext dc)
    {
        var r = new Rect(0, 0, ActualWidth, ActualHeight);
        dc.PushClip(new RectangleGeometry(r, 10, 10));
        dc.DrawRectangle(Brushes.Black, null, r);
        if (hasFrame) dc.DrawImage(bitmap, r);
        if (labels)
            for (int i = 0; i < Engine.Ux.PhotoEditScene.Panels.Length; i++)
            {
                var at = new Point(r.Width * (i % 2 == 0 ? 0.25 : 0.75), r.Height * (i < 2 ? 0.06 : 0.56));
                string text = $"{i + 1} · {Engine.Ux.PhotoEditScene.Panels[i]}";
                var ft = Forge.Text(text, 8, Colors.White, Forge.W.Bold);
                dc.DrawRoundedRectangle(Color.FromArgb(140, 0, 0, 0).Brush(), null,
                    new Rect(at.X - ft.Width / 2 - 5, at.Y - ft.Height / 2 - 2, ft.Width + 10, ft.Height + 4), 4, 4);
                dc.DrawText(text, 8, Colors.White, at, 0.5, 0.5, Forge.W.Bold);
            }
        dc.Pop();
    }
}
