using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using ThermoHammer.Engine;

namespace ThermoHammer.UI;

// ─────────────────────────────────────────────────────────────────────────────
// STRESS TEST — its setup (the existing options as segmented controls: length,
// all cores or one; Windows loads the processor only) and the live view while it
// runs: the testing strip on top, the existing live instruments under it.
// ─────────────────────────────────────────────────────────────────────────────

public sealed class StressSetupView : Grid
{
    private readonly ContentControl body = new();
    private readonly Action close;
    private readonly Action<TestDuration, StressThreadingType> onStart;
    private TestDuration duration;
    private StressThreadingType threading;

    /// <summary>Opens the setup over the tabs with [duration] and [threading] picked; Start stress test hands them to [onStart].</summary>
    public static void Open(TestDuration duration, StressThreadingType threading, Action<TestDuration, StressThreadingType> onStart)
    {
        Action close = () => { };
        close = Sheets.ShowScreen(new StressSetupView(duration, threading, onStart, () => close()));
    }

    private StressSetupView(TestDuration duration, StressThreadingType threading, Action<TestDuration, StressThreadingType> onStart, Action close)
    {
        this.duration = duration; this.threading = threading; this.onStart = onStart; this.close = close;
        Children.Add(Ui.Scroll(body));
        Render();
    }

    private void Render()
    {
        int minutes = (int)(duration.Seconds() / 60);
        var options = Ui.VStack(18,
            Ui.VStack(9, D.Title("How long", 16),
                D.Segmented([(TestDuration.Minutes5, "5 min"), (TestDuration.Minutes15, "15 min"), (TestDuration.Minutes30, "30 min")], duration,
                    d => { duration = d; Render(); })),
            Ui.VStack(9, D.Title("Processor cores", 16),
                D.Segmented([(StressThreadingType.Multi, "All (best)"), (StressThreadingType.Single, "Only one")], threading,
                    t => { threading = t; Render(); }),
                D.Body(threading == StressThreadingType.Multi
                    ? "Every core flat out: the most heat, the way a long export or a game loads the processor."
                    : "One thread: how long the fastest core holds its boost.")),
            D.Body("On Windows the heat test loads the processor. The graphics are tested by the speed test."));
        var hero = Ui.VStack(8, D.IconCircle(Icons.Flame, D.Ember, 72).Align(HorizontalAlignment.Center),
            D.H1("Heat test", 32, align: TextAlignment.Center).Pad(0, 6, 0, 0),
            D.Body($"Works the processor hard and shows how much of its speed your {ShareLinks.Device} keeps as it heats up.", 16, align: TextAlignment.Center).Also(t => t.MaxWidth = 440));
        var col = Ui.VStack(18,
            D.Header(close, ""),
            hero,
            D.Card(options),
            D.Body($"About {minutes + 1} minutes, cooling down first. Keep the app open; the {ShareLinks.Device} gets warm.", 15, align: TextAlignment.Center),
            D.Primary("Start the heat test", () => { close(); onStart(duration, threading); }));
        body.Content = D.Column(col, 640, padTop: 20);
    }
}

/// <summary>
/// The stress test while it runs: the strip (what it's doing, its progress, how warm the PC is, Stop) over the live instruments — the
/// capacity gauge, the speed ribbon, the cores and the thermal state.
/// </summary>
public sealed class StressLiveView : Grid
{
    private readonly TextBlock phase = Ui.Text("", 16, D.Ink1, Forge.W.Medium, display: true);
    private readonly TextBlock detail = Ui.Text("", 15, D.Ink1, Forge.W.Medium);
    private readonly TextBlock heat = Ui.Text("", 15, D.Ink1, Forge.W.Medium);
    private readonly System.Windows.Shapes.Ellipse heatDot = D.Dot(D.Teal);
    private readonly SegmentProgress progress = new() { Height = 6 };

    public StressLiveView(Action onStop, FrameworkElement gauge, FrameworkElement ribbon, FrameworkElement cores, FrameworkElement thermal, FrameworkElement xray)
    {
        Background = D.Bg.Brush();
        RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        RowDefinitions.Add(new RowDefinition());
        var strip = new Border
        {
            Background = D.Surface.Brush(), BorderBrush = D.Hair.Brush(), BorderThickness = new Thickness(0, 0, 0, 1),
            Padding = new Thickness(28, 12, 28, 14),
            Child = Ui.VStack(10,
                D.Row(14, D.Row(10, D.Dot(D.Ember, 10), D.Title("Heat test"), phase).Grow(), detail, D.Row(6, heatDot, heat), new HoldToAbortButton(onStop, light: true)),
                progress),
        };
        Children.Add(strip);
        var left = Ui.VStack(16, D.Card(gauge), cores);
        var right = Ui.VStack(16, D.Card(Ui.VStack(8, D.Row(8, D.Title("Speed over time").Grow(), D.Caption("Higher is better")), ribbon)), thermal, xray);
        var page = D.Page(new TwoColumns(left, right) { Threshold = 860 }, 1120);
        SetRow(page, 1);
        Children.Add(page);
    }

    public void Update(StressState s, TelemetrySample tel)
    {
        phase.Text = s.Phase switch
        {
            RunPhase.Cooldown => "· cooling down first",
            RunPhase.Warmup => "· warming up",
            RunPhase.Calibration => "· starting speed",
            RunPhase.Measured => "· under full load",
            _ => "",
        };
        int left = Math.Max(0, (int)(s.Duration - s.Elapsed));
        detail.Text = s.Phase switch
        {
            RunPhase.Cooldown => $"{(int)s.CooldownElapsed} s",
            RunPhase.Measured => $"{left / 60}:{left % 60:00} left",
            _ => "",
        };
        var level = s.Thermal;
        heat.Text = tel.ZoneTempC is { } z ? $"{z:0} °C" : D.ThermalWord(level);
        heatDot.Fill = (tel.ZoneTempC is { } c ? Ramp.At(Math.Clamp((c - 40) / 60, 0, 1)) : D.ThermalColor(level)).Brush();
        double cool = s.Phase == RunPhase.Cooldown ? Math.Min(1, s.CooldownElapsed / 30) : 1;
        double warm = s.Phase switch
        {
            RunPhase.Cooldown => 0,
            RunPhase.Warmup => Math.Min(0.5, s.PreRunIps.Count / (12.0 * 4) * 0.5),
            RunPhase.Calibration => 0.5 + Math.Clamp((s.PreRunIps.Count - 48) / (20.0 * 4), 0, 1) * 0.5,
            _ => 1,
        };
        double measured = s.Phase == RunPhase.Measured && s.Duration > 0 ? Math.Min(1, s.Elapsed / s.Duration) : 0;
        progress.Update([(D.Ice, cool), (D.Gpu, warm), (D.Mint, measured)]);
    }
}

/// <summary>
/// The PC's sensors right now — what the old home screen showed while nothing ran: the cores and their load, the thermal state over time
/// and the X-ray of the system. Home › More › Live sensors.
/// </summary>
public sealed class LiveSensorsView : Grid
{
    private readonly CoreConstellation constellation = new();
    private readonly ThermalHorizon horizon = new();
    private readonly ThermalXRay xray = new();
    private readonly System.Windows.Threading.DispatcherTimer timer = new() { Interval = TimeSpan.FromMilliseconds(500) };

    public static void Open()
    {
        Action close = () => { };
        var view = new LiveSensorsView(() => close());
        close = Sheets.ShowScreen(view, view.timer.Stop);
    }

    private LiveSensorsView(Action close)
    {
        var left = Ui.VStack(16, constellation, horizon);
        var right = Ui.VStack(16, xray);
        var col = Ui.VStack(18, D.Header(close, "Live sensors"),
            D.Body($"What Windows reports about this {ShareLinks.Device} right now: each core's load, the heat level and where the work goes.", 16, align: TextAlignment.Center),
            new TwoColumns(left, right) { Threshold = 860 });
        Children.Add(D.Page(col, 1120));
        timer.Tick += (_, _) => Tick();
        Loaded += (_, _) => { Tick(); timer.Start(); };
        Unloaded += (_, _) => timer.Stop();
    }

    private void Tick()
    {
        var engine = StressEngine.Shared;
        var tel = Telemetry.Shared.Current;
        var s = engine.State;
        constellation.Update(engine.Topology, s.WorkerRatios, engine.IsRunning ? engine.CoreCount : 0, tel);
        horizon.Update(tel.Thermal, engine.IsRunning ? s.SystemLoad : 0, s.Stamps.Select(x => x.ThermalState).ToList(), tel);
        xray.Update(s, engine.Topology, engine.CoreCount, tel);
    }
}
