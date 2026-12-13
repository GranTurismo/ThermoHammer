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
    public static void FadeIn(UIElement e, double scaleFrom = 0.96)
    {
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
        }
    }

    /// <summary>The raised card of every overlay and sheet.</summary>
    public static FrameworkElement Card(UIElement content, double width) => D.Sheet(content, width);

    /// <summary>The dark scrim the card sits on (blocks the window under it).</summary>
    public static Grid Scrim(UIElement card)
    {
        var g = new Grid { Background = Color.FromArgb(200, 0, 0, 0).Brush() };
        if (card is FrameworkElement fe) { fe.HorizontalAlignment = HorizontalAlignment.Center; fe.VerticalAlignment = VerticalAlignment.Center; }
        g.Children.Add(card);
        return g;
    }

    /// <summary>A short message with one button, on a scrim.</summary>
    public static Grid Message(string title, string text, Action onDismiss, string button = "OK") => Scrim(Card(Ui.VStack(14,
        D.Title(title, 20), D.Body(text), D.Primary(button, onDismiss, height: 48).Pad(0, 6, 0, 0)), 420));
}

/// <summary>
/// Before we start (Preflight.dc.html): the launch check as a checklist — each check the app makes, passed (teal), worth knowing (amber,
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
        list.Content = D.Card(Ui.VStack(12, D.Row(10, new Spinner(D.Teal, 20), D.Caption("Checking this PC…", 14))));
        ShowStart(false);
        var col = Ui.VStack(18,
            D.Header(onCancel, benchmark ? "Speed test" : "Heat test"),
            D.H1("Before we start"),
            D.Body($"A fair result needs a cool {ShareLinks.Device} on its normal settings. Here is what we see."),
            list,
            D.Mono($"{cost} · Keep the app open and in front", 13, D.Ink1),
            start,
            D.Link("Not now", onCancel, D.Ink1).Align(HorizontalAlignment.Center));
        Children.Add(D.Page(col, 640));
        _ = Poll();
    }

    private void ShowStart(bool canRun) =>
        start.Content = D.Primary(benchmark ? "Start the speed test" : "Start the heat test", onProceed, enabled: canRun, height: 64);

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
        list.Content = D.Card(D.Rows(rows), 20);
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
                if (g.Passed) return ($"Power mode: {Sentence(t.PowerMode)}", "Its normal settings.", Mark.Ok, null);
                return (t.BatterySaver ? "Battery saver is on" : "Best power efficiency is on",
                    "It slows the processor. The result is marked unverified and kept out of the rankings.", Mark.Warn,
                    ("Power settings", () => D.Open(SpeedMath.PowerSettingsUri)));
            case "clocks":
                return g.Passed ? ("Clock speed readable", Sentence(g.Detail) + ".", Mark.Ok, null)
                    : ("No clock readings", "Windows reports no clock speeds on this PC. The run still counts.", Mark.Note, null);
            case "front":
                return ("Keep this window in front", "Leaving it while it measures makes the run unverified.", Mark.Note, null);
            case "bgload":
                return g.Passed ? ("Quiet in the background", Sentence(g.Detail) + ".", Mark.Ok, null)
                    : ("Other apps are busy", Sentence(g.Detail) + ". Start unlocks once the processor is quiet.", Mark.Block, null);
            default:
                return (RunWords.Nice(g.Title), Sentence(g.Detail), g.Advisory ? Mark.Note : g.Passed ? Mark.Ok : g.Blocking ? Mark.Block : Mark.Warn, null);
        }
    }

    /// <summary>The engine's wording with a capital first letter (the rest as it is: "GHz", "Windows").</summary>
    private static string Sentence(string s) => s.Length == 0 ? s : char.ToUpperInvariant(s[0]) + s[1..];

    private static FrameworkElement Row((string title, string reason, Mark mark, (string label, Action act)? fix) w)
    {
        var (color, glyph, word) = w.mark switch
        {
            Mark.Ok => (D.Teal, "✓", "Passed"), Mark.Warn => (D.Amber, "!", "Worth fixing"), Mark.Block => (D.EmberText, "✕", "Blocks the start"),
            _ => (D.Ink1, "i", "Note"),
        };
        var circle = Ui.Box(Ui.Text(glyph, 13, color, Forge.W.Bold).Align(HorizontalAlignment.Center, VerticalAlignment.Center), color.WithAlpha(0.14), 999, 0,
            color.WithAlpha(0.5)).Size(28, 28);
        AutomationProperties.SetName(circle, word);
        var words = Ui.VStack(3, D.Title(w.title, 15, w.mark is Mark.Warn or Mark.Block ? color : D.Ink0), D.Caption(w.reason, 13));
        return D.Row(14, circle, words.Grow(), w.fix is { } f ? D.Small(f.label, f.act, color) : null);
    }

    public void Dispose() => cancel.Cancel();
}

/// <summary>Hold to stop: a ring fills over 0.6 s while the button is held; let go early and nothing happens.</summary>
public sealed class HoldToAbort : Instrument
{
    private readonly Action onAbort;
    private DateTime? since;

    public HoldToAbort(Action onAbort, double size = 46)
    {
        this.onAbort = onAbort;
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
        if (p > 0) dc.DrawGeometry(null, D.Ember.Pen(3, cap: PenLineCap.Round), Arc(c, r - 2, -90, 360 * p));
        bool holding = since != null;
        double inner = r * 0.78, sq = r * 0.22;
        dc.DrawEllipse((holding ? D.Ember.WithAlpha(0.25) : D.Interact).Brush(), null, c, inner, inner);
        dc.DrawRoundedRectangle((holding ? D.Ember : D.Ink1).Brush(), null, new Rect(c.X - sq, c.Y - sq, sq * 2, sq * 2), 2, 2);
    }
}

/// <summary>
/// The heat test's result (Heat.dc.html): one block — a pill (Holds up well · Slows a little · Slows a lot), how much of its speed it kept
/// after how long, "Speed over time" (mint until it starts slowing, ember after), the tiles the run can truthfully fill (Slows from, Hottest),
/// the status row ("Added to the rankings · Change") and See rankings / Run again. Below it, what it recorded, the numbers, share, present,
/// export, and Compare on the rankings' stress board; when it lost speed while it was still cool, the way to Find my lost speed comes
/// right under the tiles.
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
        var tone = verdict switch { HeatVerdict.HoldsUp => D.Teal, HeatVerdict.SlowsALittle => D.Amber, _ => D.Ember };
        var col = Ui.VStack(18, D.Header(onDismiss, "Heat test result"), D.Pill(HeatWords.Pill(verdict), tone).Align(HorizontalAlignment.Center));
        col.MaxWidth = 560;
        var big = new FitText(Ui.Text($"{kept}%", 96, D.Ink0, Forge.W.Bold, display: true, align: TextAlignment.Center)) { Max = 96, Min = 56, HorizontalAlignment = HorizontalAlignment.Center };
        col.Children.Add(big);
        col.Children.Add(Ui.Text(HeatWords.KeptLine(ranMin, allCores), 18, D.Ink1, ui: true, wrap: true, align: TextAlignment.Center));
        // Speed over time
        var chartHead = D.Row(8, Ui.Text("Speed over time", 18, D.Ink0, Forge.W.Bold, display: true).Grow(), Ui.Text("Higher is better", 13, D.Ink2, ui: true));
        col.Children.Add(D.Card(Ui.VStack(10, chartHead, new HeatChart(curve, ranMin * 60, slowdown)), 16));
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
            col.Children.Add(D.Card(D.Row(14, Ui.VStack(4, D.Title("It slowed down while it was still cool"),
                D.Caption("That's usually a power setting, not heat.", 13)).Grow(), D.Small("Find my lost speed", onFindSpeed, D.Amber)), 18, D.Amber.WithAlpha(0.4)));
        // where it stands on the board, then the two buttons
        Show();
        Loaded += (_, _) => { NetworkMonitor.Shared.Changed += Show; Show(); };
        Unloaded += (_, _) => NetworkMonitor.Shared.Changed -= Show;
        col.Children.Add(Ui.Box(status, D.Surface, 20, 0, D.Hair));
        col.Children.Add(Ui.VStack(12,
            D.Primary("See rankings", () => { onDismiss(); onCompare?.Invoke(); }),
            onRunAgain != null ? D.Secondary("Run again", onRunAgain) : null).Pad(0, 6, 0, 0));
        // below: what it recorded, the numbers, and the tools
        col.Children.Add(D.Title("More about this run", 18).Pad(4, 14, 0, 0));
        var chips = new List<UIElement>();
        foreach (var f in ValidityFlag.Names(sc.ValidityFlags))
            chips.Add(D.Chip(char.ToUpperInvariant(f[0]) + f[1..].ToLowerInvariant(), f == "NO CLOCK DATA" ? null : D.Amber));
        chips.Add(D.Chip(sc.IsVerified ? "Verified" : "Unverified", sc.IsVerified ? null : D.Amber));
        chips.Add(D.Chip($"{minutes} min"));
        chips.Add(D.Chip(allCores ? "All cores" : "One core"));
        chips.Add(D.Chip(DeviceInfo.OsLabel(DeviceInfo.OsPlatform, DeviceInfo.OsVersion)));
        col.Children.Add(D.Card(Ui.VStack(10, D.Body($"{PcHealth.Name()} · stability {sc.DeliveredCapacity:0.0}% (average speed ÷ starting speed)", 14, D.Ink1), D.Chips(chips)), 18));
        col.Children.Add(Details(sc));
        var tools = new WrapPanel();
        void Tool(string label, Action act) => tools.Children.Add(D.Small(label, act).Also(b => b.Margin = new Thickness(0, 0, 8, 8)));
        if (onShare != null) Tool("Share", onShare);
        if (onPresent != null) Tool("Present", onPresent);
        if (onExport != null) Tool("Export CSV", onExport);
        if (onCompare != null) Tool("⇄ Compare two runs", () => { onDismiss(); onCompare(); });
        if (tools.Children.Count > 0) col.Children.Add(tools);
        Children.Add(D.Page(col, 560));
    }

    /// <summary>The scorecard's other numbers, as before: starting speed, the end of the run, the lowest, the old onset, time throttled, confidence.</summary>
    private static FrameworkElement Details(Scorecard sc)
    {
        FrameworkElement Line(string label, string value) => D.Row(8, D.Caption(label, 13).Grow(), D.Mono(value, 13, D.Ink0, Forge.W.Bold));
        return D.Card(Ui.VStack(10, D.Title("The numbers", 15),
            D.Rows(
            [
                Line("Starting speed (calibrated)", $"{(int)(sc.BaselineIps / 1000)}K it/s"),
                Line("Speed over the last quarter", $"{sc.SustainedRatio.F(1)}%"),
                Line("Lowest held speed", sc.MinSustained is { } m ? $"{m.F(1)}%" : "—"),
                Line("Throttling began", sc.ThrottleOnsetSec is { } o ? $"{o / 60}:{o % 60:00}" : "never"),
                Line("Time throttled", $"{sc.TimeInThrottlePct:0}%"),
                Line("Confidence", $"{sc.Confidence} of 100"),
            ], 10)));
    }

    /// <summary>Submits the run, as if the button was pressed (the connection overlay's Retry).</summary>
    public void Submit() => _ = onSubmit();

    /// <summary>The status row from where the run stands: on the board, going there, failed, or why it is not going.</summary>
    private void Show()
    {
        bool online = NetworkMonitor.Shared.IsConnected;
        // a heat test finished offline is saved on this PC and added from the rankings' list: nothing sends it by itself later
        var s = ResultStatus.Of(submitted, submitting, error != null, complete: true, verified, online, autoSends: AutoSendUi.SendsByItself && online);
        var row = RankStatusRow.View(s, s.Text, onChange, () => _ = onSubmit(), canSend: !submitting);
        var col = Ui.VStack(0, row);
        if (!submitted && error != null) col.Children.Add(D.Caption("⚠ " + error, 13, D.EmberText).Pad(18, 0, 18, 12));
        else if (!submitted && !online && verified)
            col.Children.Add(D.Caption($"Saved on this {ShareLinks.Device}. Add it from Rankings › Stays fast when you're online.", 12, D.Ink2).Pad(18, 0, 18, 12));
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
        Background = Color.FromArgb(200, 0, 0, 0).Brush();
        var card = Overlays.Card(Ui.VStack(14,
            D.Title("Heat test stopped", 20),
            D.Mono($"{(int)elapsed / 60}:{(int)elapsed % 60:00} recorded", 22, D.Ink0, Forge.W.Bold),
            D.Body("Partial data is kept but marked as a short run."),
            D.Primary("OK", onDismiss, height: 48)), 380);
        card.HorizontalAlignment = HorizontalAlignment.Center;
        card.VerticalAlignment = VerticalAlignment.Center;
        Children.Add(card);
    }
}

/// <summary>A verified run ended offline: ask for a connection before it can be submitted (the phones' connection overlay).</summary>
public sealed class ConnectionOverlay : Grid
{
    public ConnectionOverlay(Action onRetry, Action onDismiss)
    {
        Background = Color.FromArgb(200, 0, 0, 0).Brush();
        var card = Overlays.Card(Ui.VStack(14,
            D.Title("No internet connection", 20),
            D.Body($"Turn on Wi-Fi or connect a network cable to add this result to the rankings. Until then it's saved on this {ShareLinks.Device} — add it from Rankings when you're online."),
            Ui.HStack(10, D.Secondary("Later", onDismiss, height: 48).Grow(), D.Primary("Retry", onRetry, height: 48).Grow())), 420);
        card.HorizontalAlignment = HorizontalAlignment.Center;
        card.VerticalAlignment = VerticalAlignment.Center;
        Children.Add(card);
    }
}

/// <summary>Closing the window while a run is going: the run can't be resumed, so ask first (the phones block Back during a run).</summary>
public sealed class QuitOverlay : Grid
{
    public QuitOverlay(Action onKeepRunning, Action onQuit)
    {
        Background = Color.FromArgb(200, 0, 0, 0).Brush();
        var card = Overlays.Card(Ui.VStack(14,
            D.Title("A test is running", 20),
            D.Body("Closing ThermoHammer now ends the run and its results are lost."),
            Ui.HStack(10, D.Secondary("Quit", onQuit, height: 48).Grow(), D.Primary("Keep running", onKeepRunning, height: 48).Grow())), 420);
        card.HorizontalAlignment = HorizontalAlignment.Center;
        card.VerticalAlignment = VerticalAlignment.Center;
        Children.Add(card);
    }
}
