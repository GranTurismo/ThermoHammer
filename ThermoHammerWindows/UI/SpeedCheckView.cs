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
    private const double CardWidth = 500;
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

    private static FrameworkElement Title(string sub) => Ui.VStack(6,
        D.Eyebrow("Find my lost speed", D.Teal),
        sub.Length > 0 ? D.Title(sub, 20) : null);

    private static Button Primary(string label, Action act, bool enabled = true) => D.Primary(label, act, enabled: enabled, height: 52);

    private static Button Secondary(string label, Action act, bool enabled = true) => D.Secondary(label, act, enabled, 52);

    private Button Done() => D.Link("Done", close, D.Ink1).Align(HorizontalAlignment.Center);

    // ── what it is ──

    private void ShowIntro() => body.Content = Ui.VStack(14,
        Title($"How fast does your {ShareLinks.Device} really run?"),
        D.Body($"A 30-second check of how fast your {ShareLinks.Device} really runs, then what's slowing it down."),
        D.Caption("It runs the benchmark's multi-core CPU work on every core and watches whether the speed holds once the first burst is over. " +
                "Close other apps first.", 13),
        TestRunning ? D.Caption("A test is running — the check can start when it has finished.", 13, D.Amber) : null,
        Primary("Start the 30-second check", () => _ = Measure(), !TestRunning),
        Done());

    // ── measuring ──

    private async Task Measure()
    {
        if (TestRunning) { ShowIntro(); return; }
        bool again = first != null;
        var bar = new FillBar(D.Teal);
        var spark = new Sparkline(D.Teal) { Height = 70 };
        var rate = D.Mono("—", 34, D.Ink0, Forge.W.Bold);
        var second = D.Mono($"0 / {SpeedMath.Seconds} s", 13, D.Ink1, Forge.W.Medium);
        cancel = new CancellationTokenSource();
        var token = cancel.Token;
        body.Content = Ui.VStack(14,
            Title(again ? "Checking again" : "Measuring"),
            Ui.HStack(8, Ui.VStack(2, rate, D.Caption("ops/s · all cores", 12, D.Ink2)).Grow(), second.Align(HorizontalAlignment.Right, VerticalAlignment.Bottom)),
            spark, bar,
            D.Caption($"Keep this window in front and leave the {ShareLinks.Device} alone until it's done.", 13),
            Secondary("Cancel", () => { cancel?.Cancel(); if (first != null) ShowDiagnosis(first, saved: true); else ShowIntro(); }));
        SpeedResult result;
        try
        {
            result = await new SpeedCheck().Run(p => Dispatcher.BeginInvoke(() =>
            {
                if (token.IsCancellationRequested) return;
                rate.Text = p.Rate.N0();
                second.Text = $"{p.Second} / {SpeedMath.Seconds} s";
                bar.Fraction = (double)p.Second / SpeedMath.Seconds;
                spark.Values = p.Rates;
            }), token);
        }
        catch (OperationCanceledException) { return; }
        catch (Exception e)
        {
            if (token.IsCancellationRequested) return;
            body.Content = Ui.VStack(14, Title("The check stopped"), D.Body(e.Message, 15, D.EmberText), Done());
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
        var col = Ui.VStack(14, Title(saved ? $"Your check {(minutes < 1 ? "just now" : $"{minutes} min ago")}" : "Result"));
        col.Children.Add(Numbers(r));
        col.Children.Add(new Sparkline(D.Teal) { Height = 46, Values = r.Rates });
        foreach (var f in d.Findings) col.Children.Add(Finding(f));
        if (d.Note != null) col.Children.Add(D.Caption(d.Note, 13));
        if (d.Findings.All(f => f.Cause == SpeedCause.NoLostSpeed))
        {
            // nothing is holding it back: no setting to change — DONE leads, and checking again starts afresh (no comparison)
            col.Children.Add(Primary("Done", close));
            col.Children.Add(Secondary("Check again", () => { first = null; _ = Measure(); }, !TestRunning));
            body.Content = col;
            return;
        }
        if (d.PowerSettingsHelp)
            col.Children.Add(Secondary("Open power settings", () =>
            {
                try { Process.Start(new ProcessStartInfo(SpeedMath.PowerSettingsUri) { UseShellExecute = true }); }
                catch (Exception e) { Sheets.Message("Couldn't open Settings", e.Message); }
            }));
        col.Children.Add(Primary("I changed it — check again", () => _ = Measure(), !TestRunning));
        // a check kept from earlier: start afresh instead of comparing with it
        if (saved) col.Children.Add(D.Link("Start a new check", () => { if (!TestRunning) { first = null; _ = Measure(); } }, D.Ink1).Align(HorizontalAlignment.Center));
        col.Children.Add(Done());
        body.Content = col;
    }

    private static FrameworkElement Numbers(SpeedResult r) => Ui.HStack(8,
        Number(r.Burst.N0(), "burst ops/s", D.Ink0),
        Number(r.Sustained.N0(), "sustained ops/s", D.Ink0),
        Number($"{SpeedMath.Kept(r)}%", "speed kept", Ramp.ForCapacity(SpeedMath.Kept(r))));

    private static FrameworkElement Number(string value, string label, Color c) =>
        Ui.VStack(2, D.Mono(value, 20, c, Forge.W.Bold), D.Caption(label, 12, D.Ink2)).Grow();

    private static FrameworkElement Finding(SpeedFinding f)
    {
        var c = f.Cause switch
        {
            SpeedCause.NoLostSpeed => D.Teal, SpeedCause.Heat => D.EmberText, _ => D.Amber,
        };
        return D.Card(Ui.VStack(4, D.Title(f.Title, 15, c), D.Caption(f.Text, 13, D.Ink1)), 14, c.WithAlpha(0.35), c.WithAlpha(0.07), 14);
    }

    // ── before and after ──

    private void ShowComparison(SpeedResult a, SpeedResult b)
    {
        var cmp = SpeedMath.Compare(a, b);
        var c = cmp.Change switch { SpeedChange.Faster => D.Teal, SpeedChange.Slower => D.EmberText, _ => D.Ink1 };
        double top = Math.Max(1, new[] { a.Burst, a.Sustained, b.Burst, b.Sustained }.Max());
        var runs = Ui.HStack(14, Run("Before", a, top, D.Ink1).Grow(), Run("After", b, top, c).Grow());
        body.Content = Ui.VStack(14,
            Title(""),
            D.H1(cmp.Title, 28, c),
            D.Body(cmp.Text),
            runs,
            D.Caption($"Sustained speed {b.Sustained.N0()} against {a.Sustained.N0()} ops/s before.", 12, D.Ink2),
            Done());
    }

    private static FrameworkElement Run(string tag, SpeedResult r, double top, Color c) => Ui.VStack(6,
        D.Eyebrow(tag),
        Pair("Burst", r.Burst, top, c.WithAlpha(0.6)),
        Pair("Sustained", r.Sustained, top, c));

    private static FrameworkElement Pair(string label, double value, double top, Color c) => Ui.VStack(3,
        Ui.HStack(4, D.Caption(label, 12, D.Ink2), Ui.Spacer(), D.Mono(value.N0(), 13, D.Ink0, Forge.W.Bold)),
        new FillBar(c) { Fraction = value / top });

    /// <summary>A thin bar filled to [Fraction].</summary>
    private sealed class FillBar(Color color) : FrameworkElement
    {
        private double fraction;
        public double Fraction { get => fraction; set { fraction = Math.Clamp(value, 0, 1); InvalidateVisual(); } }
        protected override Size MeasureOverride(Size s) => new(0, 6);
        protected override void OnRender(DrawingContext dc)
        {
            double w = ActualWidth;
            dc.DrawRoundedRectangle(D.Interact.Brush(), null, new Rect(0, 0, w, 6), 3, 3);
            if (fraction > 0) dc.DrawRoundedRectangle(color.Brush(), null, new Rect(0, 0, Math.Max(6, w * fraction), 6), 3, 3);
        }
    }

    /// <summary>The 30 one-second rates as a line, on a scale from 0 to the fastest second.</summary>
    private sealed class Sparkline(Color color) : FrameworkElement
    {
        private IReadOnlyList<double> values = [];
        public IReadOnlyList<double> Values { get => values; set { values = value; InvalidateVisual(); } }
        protected override void OnRender(DrawingContext dc)
        {
            double w = ActualWidth, h = ActualHeight;
            dc.DrawRoundedRectangle(D.Surface.Brush(), null, new Rect(0, 0, w, h), 12, 12);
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
            dc.DrawGeometry(null, color.Pen(2, cap: PenLineCap.Round), g);
            // the burst (seconds 1–5) and the sustained window (11–30)
            double x5 = 6 + (w - 12) * 5 / SpeedMath.Seconds, x10 = 6 + (w - 12) * 10 / SpeedMath.Seconds;
            dc.DrawLine(Forge.Ink2.WithAlpha(0.5).Pen(1, new DashStyle([3, 3], 0)), new Point(x5, 4), new Point(x5, h - 4));
            dc.DrawLine(Forge.Ink2.WithAlpha(0.5).Pen(1, new DashStyle([3, 3], 0)), new Point(x10, 4), new Point(x10, h - 4));
            dc.DrawEllipse(color.Brush(), null, P(values.Count - 1), 3, 3);
        }
    }
}
