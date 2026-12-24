using System.Diagnostics;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using ThermoHammer.Engine;

namespace ThermoHammer.UI;

/// <summary>
/// Find my lost speed — one card for the whole check: what it does, 30 seconds of measuring, what's slowing the PC down (and the
/// setting to change), then the same check again and how the two compare. The last check is kept for an hour, so the card opens on
/// its diagnosis after a trip to Settings — even after the app was closed.
/// </summary>
public sealed class SpeedCheckView : Grid, IDisposable
{
    private const double CardWidth = 520;
    private readonly Action close;
    private readonly ContentControl body = new();
    private CancellationTokenSource? cancel;
    /// <summary>The check the next one is compared with.</summary>
    private SpeedResult? first;

    /// <summary>Opens the check over everything (not while a benchmark or stress test runs).</summary>
    public static void Open()
    {
        Action close = () => { };
        var view = new SpeedCheckView(() => close());
        close = Sheets.Show(view);
    }

    private SpeedCheckView(Action close)
    {
        this.close = close;
        Children.Add(Overlays.Card(body, CardWidth));
        first = SpeedCheckStore.Fresh();
        if (first != null) ShowDiagnosis(first, saved: true); else ShowIntro();
    }

    public void Dispose() => cancel?.Cancel();

    private static bool TestRunning => StressEngine.Shared.IsRunning || BenchmarkEngine.Shared.IsRunning;

    /// <summary>The card's head: what this is (a small line) over the page's title.</summary>
    private static FrameworkElement Title(string small, string big) => Ui.VStack(4, D.Eyebrow(small, D.Ink1, 15), D.H1(big, 26));

    private static Button Primary(string label, Action act, bool enabled = true) => D.Primary(label, act, enabled: enabled);

    private static Button Secondary(string label, Action act, bool enabled = true) => D.Secondary(label, act, enabled);

    private Button Done() => D.Quiet("Done", close);

    // ── what it is ──

    private void ShowIntro()
    {
        FrameworkElement Find(string icon, Color tint, string title, string text) => D.Row(14, D.IconCircle(icon, tint), Ui.VStack(1, D.Title(title), D.Body(text)).Grow());
        body.Content = Ui.VStack(16,
            Ui.VStack(6, D.IconCircle(Icons.Bolt, D.Amber, 72).Align(HorizontalAlignment.Center), D.H1("Find my lost speed", 28, align: TextAlignment.Center).Pad(0, 8, 0, 0),
                D.Body($"See how fast your {ShareLinks.Device} really runs, and what is slowing it down.", 16, align: TextAlignment.Center)),
            D.Card(Ui.VStack(14, D.Eyebrow("What it can find", D.Ink1, 15), D.Rows(
            [
                Find(Icons.Battery, D.Amber, "Power saving", "It caps the processor's speed"),
                Find(Icons.Bolt, D.Amber, "A power setting", $"Some {ShareLinks.Device}s slow down after a short burst, even when cool"),
                Find(Icons.Thermometer, D.EmberText, "Heat", $"A hot {ShareLinks.Device} slows itself down to cool off"),
            ], 12)), bg: D.Bg, radius: 22),
            D.Body("Takes 30 seconds, with every core at work. Close other apps first.", align: TextAlignment.Center),
            TestRunning ? D.Body("A test is running. The check can start when it has finished.", 15, D.Amber, TextAlignment.Center) : null,
            Ui.VStack(4, Primary("Start 30-second check", () => _ = Measure(), !TestRunning), Done()));
    }

    // ── measuring ──

    private async Task Measure()
    {
        if (TestRunning) { ShowIntro(); return; }
        bool again = first != null;
        var bar = new FillBar(D.Mint);
        var spark = new Sparkline { Height = 90 };
        var rate = D.Mono("—", 48, D.Ink0, Forge.W.Bold);
        var second = D.Body($"Second 0 of {SpeedMath.Seconds}");
        cancel = new CancellationTokenSource();
        var token = cancel.Token;
        body.Content = Ui.VStack(14,
            Title("Find my lost speed", again ? "Checking again" : "Checking"),
            Ui.HStack(8, rate, D.Body("work units a second", 16).Align(HorizontalAlignment.Left, VerticalAlignment.Bottom).Pad(0, 0, 0, 9)),
            Ui.VStack(6, bar, second),
            spark,
            D.Body($"Every core works flat out, so the {ShareLinks.Device} gets a little warm. Keep this window in front and leave it alone until it's done."),
            Secondary("Cancel", () => { cancel?.Cancel(); if (first != null) ShowDiagnosis(first, saved: true); else ShowIntro(); }));
        SpeedResult result;
        try
        {
            result = await new SpeedCheck().Run(p => Dispatcher.BeginInvoke(() =>
            {
                if (token.IsCancellationRequested) return;
                rate.Text = p.Rate.N0();
                second.Text = $"Second {p.Second} of {SpeedMath.Seconds}";
                bar.Fraction = (double)p.Second / SpeedMath.Seconds;
                spark.Values = p.Rates;
            }), token);
        }
        catch (OperationCanceledException) { return; }
        catch (Exception e)
        {
            if (token.IsCancellationRequested) return;
            body.Content = Ui.VStack(14, Title("Find my lost speed", "The check stopped"), D.Body(e.Message, 15, D.EmberText), Done());
            return;
        }
        if (token.IsCancellationRequested) return;
        SpeedCheckStore.Save(result);
        var before = first;
        first = result;
        if (before != null) ShowComparison(before, result); else ShowDiagnosis(result, saved: false);
    }

    // ── what it found ──

    private void ShowDiagnosis(SpeedResult r, bool saved)
    {
        var d = SpeedMath.Diagnose(r, SpeedCheckStore.LastHealth);
        int minutes = (int)((DateTimeOffset.UtcNow.ToUnixTimeMilliseconds() / 1000.0 - r.Timestamp) / 60);
        var lead = d.Findings.Count > 0 ? d.Findings[0].Cause : SpeedCause.NoLostSpeed;
        var col = Ui.VStack(14, Title(saved ? $"Your check {(minutes < 1 ? "just now" : $"{minutes} min ago")}" : "Find my lost speed", lead switch
        {
            SpeedCause.PowerSaving => "Battery saver is holding it back", SpeedCause.OnBattery => "Running on battery is holding it back",
            SpeedCause.Heat => "It slowed down from heat", SpeedCause.NoLostSpeed => "No lost speed found",
            _ => "A power setting is holding it back",
        }));
        col.Children.Add(Numbers(r));
        foreach (var f in d.Findings) col.Children.Add(Finding(f));
        if (d.Note != null) col.Children.Add(D.Caption(d.Note));
        if (d.Findings.All(f => f.Cause == SpeedCause.NoLostSpeed))
        {
            // nothing is holding it back: no setting to change — DONE leads, and checking again starts afresh (no comparison)
            col.Children.Add(Ui.VStack(4, Primary("Done", close), D.Quiet("Check again", () => { first = null; _ = Measure(); }, !TestRunning)));
            body.Content = col;
            return;
        }
        if (d.PowerSettingsHelp)
            col.Children.Add(Secondary("Open power settings", () =>
            {
                try { Process.Start(new ProcessStartInfo(SpeedMath.PowerSettingsUri) { UseShellExecute = true }); }
                catch (Exception e) { Sheets.Message("Couldn't open Settings", e.Message); }
            }));
        col.Children.Add(Primary(d.PowerSettingsHelp ? "I changed it — check again" : "Check again", () => _ = Measure(), !TestRunning));
        // a check kept from earlier: start afresh instead of comparing with it
        if (saved) col.Children.Add(D.Link("Start a new check", () => { if (!TestRunning) { first = null; _ = Measure(); } }, D.Ink1).Align(HorizontalAlignment.Center));
        col.Children.Add(Done());
        body.Content = col;
    }

    private static FrameworkElement Numbers(SpeedResult r) => D.Card(Ui.VStack(10,
        Ui.HStack(8, D.Num($"{SpeedMath.Kept(r)}%", 48), D.Body("of its burst speed kept", 16).Align(HorizontalAlignment.Left, VerticalAlignment.Bottom).Pad(0, 0, 0, 9)),
        new Sparkline { Height = 64, Values = r.Rates },
        D.Mono($"Burst {r.Burst.N0()} a second · sustained {r.Sustained.N0()} a second", 14, D.Ink1, Forge.W.Regular)), bg: D.Bg, radius: 22);

    /// <summary>A cause's name in a few plain words (the check's own titles are in capitals).</summary>
    private static string Named(SpeedFinding f) => f.Cause switch
    {
        SpeedCause.PowerSaving => "Battery saver is on",
        SpeedCause.PowerMode => f.Title.Split(':') is [_, var mode] ? $"Power mode: {RunWords.Nice(mode.Trim()).ToLowerInvariant()}" : "Power mode",
        SpeedCause.OnBattery => "It runs on battery", SpeedCause.HeldBackWhileCool => "It slows down while it is still cool",
        SpeedCause.Heat => "It got hot", _ => "Nothing is holding it back",
    };

    private static FrameworkElement Finding(SpeedFinding f)
    {
        var (c, icon) = f.Cause switch
        {
            SpeedCause.NoLostSpeed => (D.Teal, Icons.Check), SpeedCause.Heat => (D.EmberText, Icons.Thermometer), _ => (D.Amber, Icons.Bolt),
        };
        return D.Row(14, D.IconCircle(icon, c).Also(e => e.VerticalAlignment = VerticalAlignment.Top), Ui.VStack(1, D.Title(Named(f)), D.Body(f.Text)).Grow()).Pad(4, 4, 4, 0);
    }

    // ── before and after ──

    private void ShowComparison(SpeedResult a, SpeedResult b)
    {
        var cmp = SpeedMath.Compare(a, b);
        var c = cmp.Change switch { SpeedChange.Faster => D.Teal, SpeedChange.Slower => D.EmberText, _ => D.Ink1 };
        double top = Math.Max(1, new[] { a.Burst, a.Sustained, b.Burst, b.Sustained }.Max());
        var runs = Ui.HStack(14, Run("Before", a, top, D.Ink2).Grow(), Run("After", b, top, c).Grow());
        body.Content = Ui.VStack(14,
            Title("Before and after", cmp.Change switch
            {
                SpeedChange.Faster => $"{cmp.Ratio.ToString("0.00", System.Globalization.CultureInfo.InvariantCulture)}× faster", SpeedChange.Slower => "Slower than before", _ => "No change",
            }),
            D.Body(cmp.Text, 16),
            runs,
            D.Caption($"Work units a second. Sustained speed {b.Sustained.N0()} against {a.Sustained.N0()} before."),
            Primary("Done", close));
    }

    private static FrameworkElement Run(string tag, SpeedResult r, double top, Color c) => D.Card(Ui.VStack(10,
        D.Eyebrow(tag, D.Ink1, 15),
        Pair("Burst", r.Burst, top, c.WithAlpha(0.45)),
        Pair("Sustained", r.Sustained, top, c)), 16, bg: D.Bg, radius: 22);

    private static FrameworkElement Pair(string label, double value, double top, Color c) => Ui.VStack(5,
        Ui.HStack(4, D.Caption(label), Ui.Spacer(), D.Mono(value.N0(), 14, D.Ink0, Forge.W.Bold)),
        new FillBar(c) { Fraction = value / top });

    /// <summary>A thin bar filled to [Fraction].</summary>
    private sealed class FillBar(Color color) : FrameworkElement
    {
        private double fraction;
        public double Fraction { get => fraction; set { fraction = Math.Clamp(value, 0, 1); InvalidateVisual(); } }
        protected override Size MeasureOverride(Size s) => new(0, 8);
        protected override void OnRender(DrawingContext dc)
        {
            double w = ActualWidth;
            dc.DrawRoundedRectangle(D.Track.Brush(), null, new Rect(0, 0, w, 8), 4, 4);
            if (fraction > 0) dc.DrawRoundedRectangle(color.Brush(), null, new Rect(0, 0, Math.Max(8, w * fraction), 8), 4, 4);
        }
    }

    /// <summary>The 30 one-second rates as a line, on a scale from 0 to the fastest second.</summary>
    private sealed class Sparkline : FrameworkElement
    {
        private IReadOnlyList<double> values = [];
        public IReadOnlyList<double> Values { get => values; set { values = value; InvalidateVisual(); } }
        protected override void OnRender(DrawingContext dc)
        {
            double w = ActualWidth, h = ActualHeight;
            dc.DrawRoundedRectangle(D.Interact.Brush(), null, new Rect(0, 0, w, h), 14, 14);
            if (values.Count == 0) return;
            double top = Math.Max(1, values.Max()) * 1.08;
            Point P(int i) => new(6 + (w - 12) * (i + 0.5) / SpeedMath.Seconds, h - 6 - (h - 12) * values[i] / top);
            var g = new StreamGeometry();
            using (var c = g.Open())
            {
                c.BeginFigure(P(0), false, false);
                for (int i = 1; i < values.Count; i++) c.LineTo(P(i), true, true);
            }
            g.Freeze();
            dc.DrawGeometry(null, D.Mint.Pen(2.5, cap: PenLineCap.Round), g);
            // the burst (seconds 1–5) and the sustained window (11–30)
            double x5 = 6 + (w - 12) * 5 / SpeedMath.Seconds, x10 = 6 + (w - 12) * 10 / SpeedMath.Seconds;
            dc.DrawLine(D.Ink2.WithAlpha(0.5).Pen(1, new DashStyle([3, 3], 0)), new Point(x5, 4), new Point(x5, h - 4));
            dc.DrawLine(D.Ink2.WithAlpha(0.5).Pen(1, new DashStyle([3, 3], 0)), new Point(x10, 4), new Point(x10, h - 4));
            dc.DrawEllipse(D.Mint.Brush(), null, P(values.Count - 1), 4, 4);
        }
    }
}
