using System.Globalization;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using ThermoHammer.Engine;

namespace ThermoHammer.UI;

// ─────────────────────────────────────────────────────────────────────────────
// MY PC (Timeline.dc.html) — this PC over time: its benchmark totals, one point
// per run (hollow amber where power saving was on), a marker where Windows
// changed, what the update changed (diverging bars), every run kept on this PC
// (MY RUNS: open its result, add it to the rankings, open its page), and the PC
// check. The history the app keeps — nothing here is uploaded.
// ─────────────────────────────────────────────────────────────────────────────

/// <summary>Where the screens go when one asks for another tab or an earlier run (set by the main window).</summary>
public static class Nav
{
    public static Action ToHome { get; set; } = () => { };
    public static Action ToMyPc { get; set; } = () => { };
    public static Action<bool> ToRankings { get; set; } = _ => { };   // true: the stress test board
    public static Action<BenchmarkRecord> OpenRun { get; set; } = _ => { };
    public static Action RunBenchmark { get; set; } = () => { };
}

/// <summary>The My PC tab. It reads and writes the history itself; [Refresh] when a run was added or sent elsewhere.</summary>
public sealed class MyRunsView : ContentControl, IDisposable
{
    private Guid? open;                         // the run whose sections are showing
    private Guid? submittingId;
    private (Guid id, string text)? note;       // what a run's submit answered

    public MyRunsView()
    {
        HorizontalContentAlignment = HorizontalAlignment.Stretch;
        Loaded += (_, _) => { NetworkMonitor.Shared.Changed += Refresh; Refresh(); };
        Unloaded += (_, _) => NetworkMonitor.Shared.Changed -= Refresh;
        Refresh();
    }

    /// <summary>The leaderboard's "my runs" and other places that used to open MY RUNS go to the My PC tab.</summary>
    public static void Open(Action? changed = null) => Nav.ToMyPc();

    public void Dispose() => NetworkMonitor.Shared.Changed -= Refresh;

    private static string DateTimeText(DateTime t) => t.ToString("d MMM yyyy · HH:mm", CultureInfo.InvariantCulture);
    private static string? Os(string? version) => version is { Length: > 0 } v ? DeviceInfo.OsLabel(DeviceInfo.OsPlatform, v) : null;

    public void Refresh()
    {
        double offset = (Content as ScrollViewer)?.VerticalOffset ?? 0;
        var h = MyRuns.Build(BenchmarkHistoryStore.Shared.Records, DeviceInfo.Model);
        var col = Ui.VStack(18);
        var first = h.Chronological.FirstOrDefault()?.Record;
        col.Children.Add(Ui.VStack(8, D.H1($"My {ShareLinks.Device}"),
            D.Mono(h.Rows.Count == 0 ? PcHealth.Name(ModelStatsCache.Current)
                : $"{PcHealth.Name(ModelStatsCache.Current)} · {h.Rows.Count} run{(h.Rows.Count == 1 ? "" : "s")} since {first!.Timestamp.ToString("MMMM", CultureInfo.InvariantCulture)}", 13)));
        // this PC's cores, clocks and memory; the clock is the highest any run kept here has seen
        int? fastest = h.Rows.Select(r => r.Record.Specs?.CpuMaxMhz).Where(m => m is > 0).Max();
        if (HardwareCard.Of(SpecsText.Rows(DeviceInfo.ReadSpecs(fastest))) is { } hardware) col.Children.Add(hardware);
        if (h.Rows.Count == 0)
        {
            col.Children.Add(D.Card(Ui.VStack(12, D.Title("No benchmark runs yet", 18),
                D.Body($"Run the benchmark and every result is kept here, so you can see how your {ShareLinks.Device} does over time — and what a Windows update changed."),
                D.Small("Run benchmark", Nav.RunBenchmark, D.Teal, filled: true).Align(HorizontalAlignment.Left))));
            foreach (var line in MyRuns.Footnotes(h).SkipLast(1)) col.Children.Add(D.Caption(line, 12, D.Ink2));
        }
        else
        {
            col.Children.Add(Chart(h));
            if (BenchmarkUpdateImpact.For(BenchmarkHistoryStore.Shared.Records, DeviceInfo.Model, DeviceInfo.OsVersion, DeviceInfo.OsBuild) is BenchmarkUpdateImpact.Comparison c)
                col.Children.Add(BenchmarkUpdateCard.Impact(c));
            col.Children.Add(HomeView.MoreRow("✓", D.Ice, $"{ShareLinks.Device} check", "A report for selling or buying this PC, from its newest verified run",
                () => CertificateView.OpenLatest(Nav.RunBenchmark)).Also(b => { b.Background = D.Surface.Brush(); }));
            col.Children.Add(Summary(h));
            col.Children.Add(D.Eyebrow("Every run on this " + ShareLinks.Device).Pad(4, 6, 0, 0));
            foreach (var row in h.Rows) col.Children.Add(RunRow(row));
            foreach (var line in MyRuns.Footnotes(h)) col.Children.Add(D.Caption(line, 12, D.Ink2));
        }
        col.Children.Add(AutoSendUi.SettingRow().Pad(0, 6, 0, 0));   // adding results to the rankings by itself: on or off, any time
        var page = D.Page(col, 760);
        Content = page;
        if (offset > 0) page.Loaded += (_, _) => page.ScrollToVerticalOffset(offset);
    }

    // ── the score over time ──

    private static FrameworkElement Chart(MyRuns.History h)
    {
        var runs = h.Chronological;
        var points = runs.Select(r => new TotalsChart.Point_(r.Record.Score, (r.Record.ValidityFlags & BenchFlag.EnvCapped) != 0, r.Record.OsVersion, r.Record.Timestamp)).ToList();
        var legend = D.Row(16,
            D.Row(6, D.Dot(D.Teal), D.Caption("Normal settings", 12, D.Ink1)),
            points.Any(p => p.PowerSaving) ? D.Row(6, new System.Windows.Shapes.Ellipse { Width = 9, Height = 9, Stroke = D.Amber.Brush(), StrokeThickness = 2 }, D.Caption("Power saving on", 12, D.Ink1)) : null,
            Enumerable.Range(1, Math.Max(0, points.Count - 1)).Any(i => points[i].Os != null && points[i - 1].Os != null && points[i].Os != points[i - 1].Os)
                ? D.Row(6, D.Mono("┆", 13, D.Amber), D.Caption("Windows changed", 12, D.Ink1)) : null);
        return D.Card(Ui.VStack(12, D.Eyebrow("Score over time"), new TotalsChart(points), legend));
    }

    // ── best · latest · runs ──

    private static FrameworkElement Summary(MyRuns.History h)
    {
        static FrameworkElement Cell(string label, string value, string sub, Color color) => Ui.VStack(4,
            D.Eyebrow(label), D.Mono(value, 22, color, Forge.W.Bold), D.Caption(sub, 12, D.Ink2)).Grow();
        var row = Ui.HStack(12,
            h.Best is { } b ? Cell("Best", b.Score.N0(), b.Timestamp.ToString("d MMM yyyy", CultureInfo.InvariantCulture), D.Teal) : null,
            h.Latest is { } l ? Cell("Latest", l.Score.N0(), l.Timestamp.ToString("d MMM yyyy", CultureInfo.InvariantCulture), D.Ink0) : null,
            Cell("Runs", h.Rows.Count.ToString(CultureInfo.InvariantCulture), $"{h.Verified} verified", D.Ink0));
        row.Stretch = false;
        return D.Card(row);
    }

    // ── one run ──

    private FrameworkElement RunRow(MyRuns.Row row)
    {
        var r = row.Record;
        bool isOpen = open == r.Id;
        var score = D.Row(8, D.Mono(r.Score.N0(), 18, D.Ink0, Forge.W.Bold), row.IsBest ? D.Chip("Best", D.Teal).Also(c => c.Margin = new Thickness(0)) : null);
        var meta = D.Caption(string.Join(" · ", new[] { DateTimeText(r.Timestamp), Os(r.OsVersion) }.Where(s => s != null)), 12, D.Ink2);
        var top = D.Row(10, Ui.VStack(4, score, meta).Grow(),
            row.ChangePct is { } pct ? D.Mono(MyRuns.ChangeText(pct), 13, pct >= 0.05 ? D.Teal : pct <= -0.05 ? D.Amber : D.Ink2, Forge.W.Bold) : null,
            Status(row.Status), Ui.Text(isOpen ? "⌃" : "⌄", 16, D.Ink2));
        var col = Ui.VStack(0, top);
        if (isOpen)
        {
            col.Children.Add(Sections(r.Sections()).Pad(0, 14, 0, 0));
            col.Children.Add(D.Caption(string.Join(" · ", new[] { Os(r.OsVersion), r.OsBuild, r.GpuName }.Where(s => !string.IsNullOrEmpty(s))), 12, D.Ink2).Pad(0, 10, 0, 0));
            if (r.ValidityFlags != 0)
                col.Children.Add(D.Caption(BenchmarkResultView.ValidityNote(r.ValidityFlags) + " Only verified runs can go to the rankings.", 13, D.Amber).Pad(0, 8, 0, 0));
            var actions = new WrapPanel { Margin = new Thickness(0, 12, 0, 0) };
            void Add(Button b) { b.Margin = new Thickness(0, 0, 8, 8); actions.Children.Add(b); }
            Add(D.Small("Open its result", () => Nav.OpenRun(r)));
            // Windows sends complete runs only, as the result screen does
            bool sendable = row.CanSubmit && r.Complete;
            if (row.CanSubmit && !r.Complete)
                col.Children.Add(D.Caption("Not every section ran — this run can't go to the rankings.", 13, D.Amber).Pad(0, 8, 0, 0));
            else if (sendable && submittingId == r.Id)
                Add(D.Small("Adding…", () => { }, D.Teal, enabled: false));
            else if (sendable && NetworkMonitor.Shared.IsConnected)
                Add(D.Small("Add to rankings", () => _ = Submit(r), D.Teal, enabled: submittingId == null));
            else if (sendable)
                col.Children.Add(D.Caption("Not in the rankings yet. Turn on the internet to add it.", 13, D.Amber).Pad(0, 8, 0, 0));
            else if (r.Submitted && r.ServerId is { } id)
                Add(D.Small("Open its page ↗", () => D.Open(ShareLinks.Run(id)), D.Teal));
            col.Children.Add(actions);
            if (note is { } n && n.id == r.Id)
                col.Children.Add(D.Caption(n.text, 13, D.Ink1));
        }
        var b = D.Card(col, 16, row.IsBest ? D.Teal.WithAlpha(0.45) : null);
        b.Cursor = Cursors.Hand;
        // a click on a button is the button's (it marks the release handled), so it doesn't fold the run as well
        b.MouseLeftButtonUp += (_, _) => { open = isOpen ? null : r.Id; Refresh(); };
        return b;
    }

    private static FrameworkElement Status(MyRuns.RunStatus status) => status switch
    {
        MyRuns.RunStatus.Submitted => D.Chip("In the rankings", D.Teal).Also(c => c.Margin = new Thickness(0)),
        MyRuns.RunStatus.NotSubmitted => D.Chip("Not sent", D.Amber).Also(c => c.Margin = new Thickness(0)),
        _ => D.Chip("Unverified").Also(c => c.Margin = new Thickness(0)),
    };

    /// <summary>The five section scores, each in its section's colour.</summary>
    private static FrameworkElement Sections(SectionScores s)
    {
        var g = new System.Windows.Controls.Primitives.UniformGrid { Columns = 5 };
        foreach (var key in SectionScores.Keys)
        {
            var cell = Ui.VStack(4, D.Row(6, D.Dot(D.Section(key), 7), D.Mono(SectionScores.Label(key), 11, D.Ink2)), D.Mono(s[key].N0(), 15, D.Ink0, Forge.W.Bold));
            cell.Margin = new Thickness(0, 0, 8, 0);
            g.Children.Add(cell);
        }
        return g;
    }

    private async Task Submit(BenchmarkRecord r)
    {
        if (submittingId != null) return;
        submittingId = r.Id;
        note = null;
        Refresh();
        try
        {
            var res = await BenchmarkUpload.Submit(r);
            BenchmarkHistoryStore.Shared.MarkSubmitted(r.Id, res.Id);
            note = (r.Id, Challenges.WithDuel($"Added · #{res.Rank} in the rankings", res.Duel));   // the duel, when it answered a challenge
        }
        catch (Exception e) { note = (r.Id, $"Couldn't add it: {e.Message}"); }
        submittingId = null;
        Refresh();
    }
}
