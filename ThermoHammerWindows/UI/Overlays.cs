using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Animation;
using ThermoHammer.Engine;

namespace ThermoHammer.UI;

// ─────────────────────────────────────────────────────────────────────────────
// OVERLAYS — Before we start (the launch check as a checklist), the stress test's
// result (Stress.dc.html), hold to stop, and the short questions: stopped, no
// connection, quit while running.
// ─────────────────────────────────────────────────────────────────────────────

public static class Overlays
{
    /// <summary>Shows [e] with a short fade. The keyboard goes with it: Tab stays among its controls while it covers the window.</summary>
    public static void FadeIn(UIElement e, double scaleFrom = 0.96)
    {
        KeyboardNavigation.SetTabNavigation(e, KeyboardNavigationMode.Cycle);
        KeyboardNavigation.SetControlTabNavigation(e, KeyboardNavigationMode.Cycle);
        e.Opacity = 0;
        e.BeginAnimation(UIElement.OpacityProperty, new DoubleAnimation(0, 1, TimeSpan.FromMilliseconds(200)) { EasingFunction = new QuadraticEase() });
        if (e is FrameworkElement fe)
        {
            var st = new ScaleTransform(scaleFrom, scaleFrom);
            fe.RenderTransformOrigin = new Point(0.5, 0.5);
            fe.RenderTransform = st;
            var anim = new DoubleAnimation(scaleFrom, 1, TimeSpan.FromMilliseconds(260)) { EasingFunction = new CubicEase { EasingMode = EasingMode.EaseOut } };
            st.BeginAnimation(ScaleTransform.ScaleXProperty, anim);
            st.BeginAnimation(ScaleTransform.ScaleYProperty, anim);
            fe.Focusable = true;
            fe.FocusVisualStyle = null;
            // a card taller than the window would be scrolled by getting the focus: it starts at its top
            fe.RequestBringIntoView += (_, a) => { if (a.TargetObject == fe) a.Handled = true; };
            fe.Loaded += (_, _) => { if (!fe.IsKeyboardFocusWithin) fe.Focus(); };
        }
    }

    /// <summary>The white card of every overlay and sheet.</summary>
    public static FrameworkElement Card(UIElement content, double width) => D.Sheet(content, width);

    /// <summary>The dark scrim the card sits on (blocks the window under it).</summary>
    public static Grid Scrim(UIElement card)
    {
        var g = new Grid { Background = D.Scrim.Brush() };
        if (card is FrameworkElement fe) { fe.HorizontalAlignment = HorizontalAlignment.Center; fe.VerticalAlignment = VerticalAlignment.Center; }
        g.Children.Add(card);
        return g;
    }

    /// <summary>A short message with one button, on a scrim.</summary>
    public static Grid Message(string title, string text, Action onDismiss, string button = "OK") => Scrim(Card(Ui.VStack(12,
        D.H1(title, 24), D.Body(text, 16), D.Primary(button, onDismiss, height: 56).Pad(0, 8, 0, 0)), 420));
}

/// <summary>
/// Before we start (Preflight.dc.html): the launch check as a checklist — each check the app makes, passed (green), worth knowing (amber,
/// with a fix where the app can act) or blocking (the start stays off until it clears) — re-checked every 1.5 s while open; what the run
/// costs; Start.
/// </summary>
public sealed class PreflightOverlay : Grid, IDisposable
{
    private readonly ContentControl list = new() { HorizontalContentAlignment = HorizontalAlignment.Stretch };
    private readonly ContentControl start = new() { HorizontalContentAlignment = HorizontalAlignment.Stretch };
    private readonly CancellationTokenSource cancel = new();
    private readonly bool benchmark;
    private readonly Action onProceed;

    /// <summary>[benchmark]: the benchmark (else the stress test); [cost]: how long it takes, for the cost line.</summary>
    public PreflightOverlay(bool benchmark, string cost, Action onProceed, Action onCancel)
    {
        this.benchmark = benchmark;
        this.onProceed = onProceed;
        Background = D.Bg.Brush();
        list.Content = D.Card(Ui.VStack(12, D.Row(12, new Spinner(D.Mint, 24), D.Body("Checking this PC…"))));
        ShowStart(false);
        var col = Ui.VStack(18,
            D.Header(onCancel, benchmark ? "Speed test" : "Heat test"),
            Ui.VStack(8, D.H1("Before we start", 32, align: TextAlignment.Center),
                D.Body($"A fair result needs a cool {ShareLinks.Device}.", 16, align: TextAlignment.Center)).Pad(0, 0, 0, 4),
            list,
            D.Body($"{cost}. Keep the app open and in front.", 15, align: TextAlignment.Center),
            Ui.VStack(6, start, D.Quiet("Not now", onCancel)));
        Children.Add(D.Page(col, 640));
        _ = Poll();
    }

    private void ShowStart(bool canRun) =>
        start.Content = D.Primary(benchmark ? "Start the speed test" : "Start the heat test", onProceed, enabled: canRun);

    private async Task Poll()
    {
        while (!cancel.IsCancellationRequested)
        {
            var r = await Task.Run(StressEngine.RunPreflight);
            if (cancel.IsCancellationRequested) return;
            Show(r);
            try { await Task.Delay(1500, cancel.Token); } catch (TaskCanceledException) { return; }
        }
    }

    private enum Mark { Ok, Warn, Block, Note }

    private void Show(PreflightReport r)
    {
        var t = Telemetry.Shared.Current;
        var rows = r.Gates.Select(g => Row(Words(g, t))).ToList();
        list.Content = D.ListCard([.. rows]);
        ShowStart(r.CanRun);
    }

    /// <summary>A gate in plain words: its title, one line why, how it stands, and the fix the app can make.</summary>
    private static (string title, string reason, Mark mark, (string label, Action act)? fix) Words(GateResult g, TelemetrySample t)
    {
        string pct = t.BatteryPct is { } b ? $" · battery {b}%" : "";
        switch (g.Id)
        {
            case "charger":
                if (g.Blocking && !g.Passed) return ($"Battery {t.BatteryPct}%", "Plug in the charger first — the run would drain it.", Mark.Block, null);
                if (!t.HasBattery) return ("Mains power", "A desktop runs at full speed.", Mark.Ok, null);
                if (t.OnAc) return ("On the charger" + pct, "That's how a laptop is normally used.", Mark.Ok, null);
                return ("On battery" + pct, "A laptop runs slower unplugged. Plug in for a full-speed result.", Mark.Warn, null);
            case "thermal":
                return t.Thermal == ThermalLevel.Nominal
                    ? ("Cool enough", "It starts at full speed.", Mark.Ok, null)
                    : ($"{D.ThermalWord(t.Thermal)} now", "We let it cool before measuring.", Mark.Warn, null);
            case "lowpower":
                if (g.Passed) return ($"Power mode: {t.PowerMode.ToLowerInvariant()}", "Its normal settings.", Mark.Ok, null);
                return (t.BatterySaver ? "Battery saver is on" : "Best power efficiency is on",
                    "It slows the processor. The result is marked unverified and kept out of the rankings.", Mark.Warn,
                    ("Power settings", () => D.Open(SpeedMath.PowerSettingsUri)));
            case "clocks":
                return g.Passed ? ("Clock speed readable", Sentence(g.Detail) + ".", Mark.Ok, null)
                    : ("No clock readings", "Windows reports no clock speeds on this PC. The run still counts.", Mark.Note, null);
            case "front":
                return ("Keep this window in front", "Leaving it while it measures makes the run unverified.", Mark.Note, null);
            case "bgload":
                return g.Passed ? ("Quiet in the background", $"Other apps use {Share(g.Detail)} of the processor.", Mark.Ok, null)
                    : ("Other apps are busy", $"They use {Share(g.Detail)} of the processor. Close them: Start unlocks once it is quiet.", Mark.Block, null);
            default:
                return (RunWords.Nice(g.Title), Sentence(g.Detail), g.Advisory ? Mark.Note : g.Passed ? Mark.Ok : g.Blocking ? Mark.Block : Mark.Warn, null);
        }
    }

    /// <summary>"17% ambient" → "17%".</summary>
    private static string Share(string detail) => detail[..(detail.IndexOf('%') + 1)];

    /// <summary>The engine's wording with a capital first letter (the rest as it is: "GHz", "Windows").</summary>
    private static string Sentence(string s) => s.Length == 0 ? s : char.ToUpperInvariant(s[0]) + s[1..];

    private static FrameworkElement Row((string title, string reason, Mark mark, (string label, Action act)? fix) w)
    {
        var (color, icon, word) = w.mark switch
        {
            Mark.Ok => (D.Teal, Icons.Check, "Passed"), Mark.Warn => (D.Amber, Icons.Alert, "Worth fixing"), Mark.Block => (D.EmberText, Icons.Alert, "Blocks the start"),
            _ => (D.Ink1, Icons.Info, "Note"),
        };
        var circle = D.IconCircle(icon, color, 36, 2.2);
        AutomationProperties.SetName(circle, word);
        var title = D.Title(w.title, 17, w.mark is Mark.Warn or Mark.Block ? color : D.Ink0);
        FrameworkElement head = w.mark != Mark.Block ? title : D.Row(8, title.Grow(), D.Chip("Needed", D.EmberText).Pad(0));
        var row = D.Row(14, circle, Ui.VStack(1, head, D.Body(w.reason)).Grow(), w.fix is { } f ? D.Small(f.label, f.act, color) : null);
        // a row that needs something stands on a trace of its colour
        return new Border
        {
            Child = row, Padding = new Thickness(14, 11, 14, 11), MinHeight = 64, CornerRadius = new CornerRadius(22),
            Background = (w.mark is Mark.Warn or Mark.Block ? color.WithAlpha(0.06) : Colors.Transparent).Brush(),
        };
    }

    public void Dispose() => cancel.Cancel();
}

/// <summary>Hold to stop: a ring fills over 0.6 s while the button is held; let go early and nothing happens.</summary>
public sealed class HoldToAbort : Instrument
{
    private readonly Action onAbort;
    private DateTime? since;

    private readonly bool light;

    /// <summary>[light]: on the light ground; else on the dark stage.</summary>
    public HoldToAbort(Action onAbort, double size = 46, bool light = false)
    {
        this.onAbort = onAbort;
        this.light = light;
        Width = Height = size;
        Cursor = Cursors.Hand;
        ToolTip = "Hold to stop";
        AutomationProperties.SetName(this, "Hold to stop the test");
    }

    protected override bool Animating => since != null;

    protected override void OnMouseLeftButtonDown(MouseButtonEventArgs e) { since = DateTime.UtcNow; CaptureMouse(); InvalidateVisual(); }
    protected override void OnMouseLeftButtonUp(MouseButtonEventArgs e) { since = null; ReleaseMouseCapture(); InvalidateVisual(); }

    protected override void OnRender(DrawingContext dc)
    {
        var c = new Point(ActualWidth / 2, ActualHeight / 2);
        double r = Math.Min(ActualWidth, ActualHeight) / 2;
        double p = since is { } t ? Math.Min(1, (DateTime.UtcNow - t).TotalSeconds / 0.6) : 0;
        if (p >= 1) { since = null; ReleaseMouseCapture(); onAbort(); p = 0; }
        dc.DrawEllipse(Brushes.Transparent, null, c, r, r);
        var (ember, ground, mark) = light ? (D.Ember, D.Surface, D.Ink0) : (Stage.Ember, Stage.Interact, Stage.Ink1);
        if (p > 0) dc.DrawGeometry(null, ember.Pen(3, cap: PenLineCap.Round), Arc(c, r - 2, -90, 360 * p));
        bool holding = since != null;
        double inner = r * 0.78, sq = r * 0.22;
        dc.DrawEllipse((holding ? ember.WithAlpha(0.25) : ground).Brush(), null, c, inner, inner);
        dc.DrawRoundedRectangle((holding ? ember : mark).Brush(), null, new Rect(c.X - sq, c.Y - sq, sq * 2, sq * 2), 2, 2);
    }
}

/// <summary>
/// The heat test's result: how much of its speed the PC kept after how long, a pill (Holds up well · Slows a little · Slows a lot), "Speed
/// over time" (green until it starts slowing, orange after), the tiles the run can truthfully fill (Slows from, Hottest), what became of it
/// in the rankings, See rankings / Run again. Below: every number, share, present, export, and Compare on the rankings' heat board; when
/// it lost speed while it was still cool, the way to Find my lost speed comes right under the tiles.
/// </summary>
public sealed class VerdictOverlay : Grid
{
    private readonly ContentControl status = new() { HorizontalContentAlignment = HorizontalAlignment.Stretch };
    private readonly Func<Task> onSubmit;
    private readonly Action onChange;
    private readonly bool verified;
    private bool submitted, submitting;
    private string? error;

    /// <summary>
    /// [stamps]/[minutes]: the run's samples and its length; [onFindSpeed] non-null: it slowed down while cool (SpeedMath.SlowedWhileCool);
    /// [onCompare]: the rankings' stress board; [onRunAgain]: the same test once more (its before-we-start screen).
    /// </summary>
    public VerdictOverlay(Scorecard sc, bool canSubmit, Func<Task> onSubmit, Action onDismiss, Action? onShare = null, Action? onPresent = null,
        Action? onExport = null, Action? onFindSpeed = null, IReadOnlyList<StampV2>? stamps = null, int minutes = 5, string? threading = null,
        Action? onCompare = null, Action? onRunAgain = null)
    {
        this.onSubmit = onSubmit;
        verified = sc.IsVerified;
        // Change: the switch lives on My PC
        onChange = () => { onDismiss(); Sheets.CloseAll(); Nav.ToMyPc(); };
        Background = D.Bg.Brush();
        stamps ??= [];
        int kept = (int)Math.Round(sc.DeliveredCapacity);
        var curve = StressCurve.Downsample(StressCurve.OfBaseline(stamps.Select(s => (s.ElapsedMs, (double)s.IpsTotal)), sc.BaselineIps))
            .Select(p => (p.Seconds, p.Percent)).ToList();
        int? slowdown = StressSlowdown.FirstSec(stamps.Select(s => (s.ElapsedMs, (double)s.IpsTotal)).ToList());
        int ranMin = stamps.Count > 0 ? Math.Max(1, (int)Math.Round(stamps[^1].ElapsedMs / 60000.0)) : minutes;
        double covered = stamps.Count > 0 ? stamps[^1].ElapsedMs / 1000.0 : 0;
        bool allCores = threading != "1 thread";

        var verdict = HeatWords.Verdict(sc.DeliveredCapacity);
        var tone = verdict switch { HeatVerdict.HoldsUp => D.Teal, HeatVerdict.SlowsALittle => D.Amber, _ => D.EmberText };
        var hero = Ui.VStack(10,
            new FitText(Ui.Text($"{kept}%", 92, D.Ink0, Forge.W.Bold, display: true, align: TextAlignment.Center)) { Max = 92, Min = 56, HorizontalAlignment = HorizontalAlignment.Center },
            D.Body(HeatWords.KeptLine(ranMin, allCores), 17, align: TextAlignment.Center),
            D.Pill(HeatWords.Pill(verdict), tone).Align(HorizontalAlignment.Center)).Pad(0, 6, 0, 8);
        var col = Ui.VStack(16, D.Header(onDismiss, "Heat test result"), verdict == HeatVerdict.HoldsUp ? Glow.Behind(hero, 230, 90, 0.18) : hero);
        col.MaxWidth = 600;
        // Speed over time
        var chartHead = D.Row(8, D.Title("Speed over time").Grow(), D.Body("Higher is better", 14));
        col.Children.Add(D.Card(Ui.VStack(10, chartHead, new HeatChart(curve, ranMin * 60, slowdown))));
        // the tiles it can fill truthfully: when it starts slowing and how hot the system said it got (Windows reports a level, not a temperature);
        // no battery tile — a Windows heat test records none
        var tiles = new List<FrameworkElement>();
        if (slowdown is { } sl) tiles.Add(D.Tile("Slows from", HeatWords.Minutes(sl)));
        else if (covered >= 70) tiles.Add(D.Tile("Slows from", "Never"));
        if (stamps.Count > 0) tiles.Add(D.Tile("Hottest", HeatWords.Hottest((ThermalLevel)Math.Clamp(stamps.Max(x => x.ThermalState), 0, 3))));
        if (tiles.Count > 0)
        {
            var grid = new System.Windows.Controls.Primitives.UniformGrid { Columns = tiles.Count };
            for (int t = 0; t < tiles.Count; t++) { tiles[t].Margin = new Thickness(t == 0 ? 0 : 6, 0, t == tiles.Count - 1 ? 0 : 6, 0); grid.Children.Add(tiles[t]); }
            col.Children.Add(grid);
        }
        if (onFindSpeed != null)
            col.Children.Add(D.Card(D.Row(14, D.IconCircle(Icons.Bolt, D.Amber), Ui.VStack(1, D.Title("It slowed down while it was still cool"),
                D.Body("That's usually a power setting, not heat.")).Grow(), D.Small("Find my lost speed", onFindSpeed, D.Amber))));
        // where it stands on the board, then the two buttons
        Show();
        Loaded += (_, _) => { NetworkMonitor.Shared.Changed += Show; Show(); };
        Unloaded += (_, _) => NetworkMonitor.Shared.Changed -= Show;
        col.Children.Add(D.Card(status, 6));
        col.Children.Add(Ui.VStack(6,
            D.Primary("See rankings", () => { onDismiss(); onCompare?.Invoke(); }),
            onRunAgain != null ? D.Quiet("Run again", onRunAgain) : null).Pad(0, 4, 0, 0));
        // below: every number, the tools, and what it recorded
        var chips = new List<UIElement>();
        foreach (var f in ValidityFlag.Names(sc.ValidityFlags))
            chips.Add(D.Chip(char.ToUpperInvariant(f[0]) + f[1..].ToLowerInvariant(), f == "NO CLOCK DATA" ? null : D.Amber));
        chips.Add(D.Chip(sc.IsVerified ? "Verified" : "Unverified", sc.IsVerified ? null : D.Amber));
        chips.Add(D.Chip($"{minutes} min"));
        chips.Add(D.Chip(allCores ? "All cores" : "One core"));
        chips.Add(D.Chip(DeviceInfo.OsLabel(DeviceInfo.OsPlatform, DeviceInfo.OsVersion)));
        col.Children.Add(Details(sc, chips));
        var tools = new List<UIElement?>();
        if (onShare != null) tools.Add(D.ListRow(Icons.Share, D.Ink1, "Share result", "A picture of this heat test", onShare));
        if (onPresent != null) tools.Add(D.ListRow(Icons.Present, D.Ink1, "Present", "Full screen, for a camera or a reviewer", onPresent));
        if (onExport != null) tools.Add(D.ListRow(Icons.Download, D.Ink1, "Export CSV", "Every second of this heat test", onExport));
        if (onCompare != null) tools.Add(D.ListRow(Icons.Compare, D.Ink1, "Compare two runs", "On the rankings' Stays fast list", () => { onDismiss(); onCompare(); }));
        if (tools.Count > 0) col.Children.Add(D.ListCard([.. tools]));
        Children.Add(D.Page(col, 600));
    }

    /// <summary>The scorecard's other numbers: starting speed, the end of the run, the lowest, the old onset, time throttled, confidence — and what the run recorded.</summary>
    private static FrameworkElement Details(Scorecard sc, List<UIElement> chips)
    {
        FrameworkElement Line(string label, string value) => D.Row(12, D.Body(label).Grow(), D.Mono(value, 15, D.Ink0, Forge.W.Bold)).Pad(0, 9, 0, 9);
        return D.Card(Ui.VStack(4, D.Title("Every number"),
            D.Rows(
            [
                Line($"Average speed ÷ starting speed", $"{sc.DeliveredCapacity:0.0}%"),
                Line("Starting speed (calibrated)", $"{(int)(sc.BaselineIps / 1000)}K it/s"),
                Line("Speed over the last quarter", $"{sc.SustainedRatio.F(1)}%"),
                Line("Lowest held speed", sc.MinSustained is { } m ? $"{m.F(1)}%" : "—"),
                Line("Slowing began", sc.ThrottleOnsetSec is { } o ? $"{o / 60}:{o % 60:00}" : "never"),
                Line("Time slowed", $"{sc.TimeInThrottlePct:0}%"),
                Line("Confidence", $"{sc.Confidence} of 100"),
            ], 0),
            D.Chips(chips).Pad(0, 10, 0, -6)));
    }

    /// <summary>Submits the run, as if the button was pressed (the connection overlay's Retry).</summary>
    public void Submit() => _ = onSubmit();

    /// <summary>The status row from where the run stands: on the board, going there, failed, or why it is not going.</summary>
    private void Show()
    {
        bool online = NetworkMonitor.Shared.IsConnected;
        // a heat test finished offline is saved on this PC and added from the rankings' list: nothing sends it by itself later
        var s = ResultStatus.Of(submitted, submitting, error != null, complete: true, verified, online, autoSends: AutoSendUi.SendsByItself && online);
        var row = RankStatusRow.View(s, s.Text, onChange, () => _ = onSubmit(), canSend: !submitting, error: submitted ? null : error);
        var col = Ui.VStack(0, row);
        if (!submitted && error == null && !online && verified)
            col.Children.Add(D.Caption($"Saved on this {ShareLinks.Device}. Add it from Rankings › Stays fast when you're online.").Pad(14, 0, 14, 12));
        status.Content = col;
    }

    public void SetSubmitting() { submitting = true; error = null; Show(); }

    /// <summary>The run is on the board ([msg] is the old wording, "In the rankings"; the status row says "Added to the rankings").</summary>
    public void SetSubmitted(string msg) { submitting = false; submitted = true; error = null; Show(); }

    public void SetError(string err) { submitting = false; error = err; Show(); }
}

/// <summary>A stress test stopped by hand before it measured anything.</summary>
public sealed class AbortOverlay : Grid
{
    public AbortOverlay(double elapsed, Action onDismiss)
    {
        Children.Add(Overlays.Scrim(Overlays.Card(Ui.VStack(12,
            D.H1("Heat test stopped", 24),
            D.Mono($"{(int)elapsed / 60}:{(int)elapsed % 60:00} recorded", 18, D.Ink0, Forge.W.Bold),
            D.Body("Partial data is kept but marked as a short run.", 16),
            D.Primary("OK", onDismiss, height: 56).Pad(0, 8, 0, 0)), 420)));
    }
}

/// <summary>A verified run ended offline: ask for a connection before it can be submitted (the phones' connection overlay).</summary>
public sealed class ConnectionOverlay : Grid
{
    public ConnectionOverlay(Action onRetry, Action onDismiss)
    {
        Children.Add(Overlays.Scrim(Overlays.Card(Ui.VStack(12,
            D.H1("No internet connection", 24),
            D.Body($"Turn on Wi-Fi or connect a network cable to add this result to the rankings. Until then it's saved on this {ShareLinks.Device} — add it from Rankings when you're online.", 16),
            Ui.HStack(10, D.Secondary("Later", onDismiss).Grow(), D.Primary("Retry", onRetry, height: 56).Grow()).Pad(0, 8, 0, 0)), 440)));
    }
}

/// <summary>Closing the window while a run is going: the run can't be resumed, so ask first (the phones block Back during a run).</summary>
public sealed class QuitOverlay : Grid
{
    public QuitOverlay(Action onKeepRunning, Action onQuit)
    {
        Children.Add(Overlays.Scrim(Overlays.Card(Ui.VStack(12,
            D.H1("A test is running", 24),
            D.Body("Closing ThermoHammer now ends the run and its results are lost.", 16),
            Ui.HStack(10, D.Secondary("Quit", onQuit).Grow(), D.Primary("Keep running", onKeepRunning, height: 56).Grow()).Pad(0, 8, 0, 0)), 440)));
    }
}
