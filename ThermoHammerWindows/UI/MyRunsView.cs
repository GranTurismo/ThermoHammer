using System.Globalization;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using ThermoHammer.Engine;

namespace ThermoHammer.UI;

// ─────────────────────────────────────────────────────────────────────────────
// MY PC — this PC and how it has scored. First: its card (name,
// Windows and chip, and the saved hardware rows: Cores, Max clock, Base clock,
// RAM with its type and speed), "Your scores" (a score line, the best, the last
// three runs — a click opens its result) with every run behind one link: the
// detailed chart (hollow amber where power saving was on, a marker where Windows
// changed), best / latest / how many, and each run kept on this PC (open its
// result, add it to the rankings, open its page). Then what an update changed,
// the share switch and the PC check.
// The history the app keeps — nothing here is uploaded unless the switch is on.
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
    private bool history;                       // every run is showing (the link under the scores)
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
        var col = Ui.VStack(16);
        col.Children.Add(D.H1($"My {ShareLinks.Device}", 34).Pad(4, 0, 0, 2));
        // this PC's cores, clocks and memory; the clock is the highest any run kept here has seen
        int? fastest = h.Rows.Select(r => r.Record.Specs?.CpuMaxMhz).Where(m => m is > 0).Max();
        col.Children.Add(DeviceCard(SpecsText.Rows(DeviceInfo.ReadSpecs(fastest))));
        if (h.Rows.Count == 0)
        {
            col.Children.Add(D.Card(Ui.VStack(10, D.Title("No speed tests yet"),
                D.Body($"Run the speed test and every result is kept here, so you can see how your {ShareLinks.Device} does over time — and what a Windows update changed."),
                D.Small("Start the speed test", Nav.RunBenchmark, D.Teal, filled: true).Align(HorizontalAlignment.Left).Pad(0, 4, 0, 0))));
            col.Children.Add(AutoSendUi.SettingRow());   // sharing results with the rankings: on or off, any time
            col.Children.Add(PcCheckRow());
            foreach (var line in MyRuns.Footnotes(h).SkipLast(1)) col.Children.Add(D.Caption(line, align: TextAlignment.Center).Pad(12, 0));
        }
        else
        {
            col.Children.Add(Scores(h));
            if (history)
            {
                col.Children.Add(Chart(h));
                col.Children.Add(Summary(h));
                col.Children.Add(D.ListCard([.. h.Rows.Select(RunRow)]));
            }
            if (BenchmarkUpdateImpact.For(BenchmarkHistoryStore.Shared.Records, DeviceInfo.Model, DeviceInfo.OsVersion, DeviceInfo.OsBuild) is BenchmarkUpdateImpact.Comparison c)
                col.Children.Add(BenchmarkUpdateCard.Impact(c));
            col.Children.Add(AutoSendUi.SettingRow());
            col.Children.Add(PcCheckRow());
            foreach (var line in MyRuns.Footnotes(h)) col.Children.Add(D.Caption(line, align: TextAlignment.Center).Pad(12, 0));
        }
        var page = D.Page(col, 640);
        Content = page;
        if (offset > 0) page.Loaded += (_, _) => page.ScrollToVerticalOffset(offset);
    }

    // ── the PC's card and its scores (the first screen) ──

    /// <summary>The PC's name as the board has it, its Windows and chip, then the hardware rows (none when Windows tells nothing).</summary>
    private static FrameworkElement DeviceCard(IReadOnlyCollection<SpecRow> specs)
    {
        var shown = DeviceTitle.Of(ModelStatsCache.Current?.DeviceModel ?? ModelStatsCache.Remembered, DeviceInfo.Manufacturer, DeviceInfo.Model);
        string line = string.Join(" · ", new[] { shown.Code, Os(DeviceInfo.OsVersion), DeviceInfo.ShortCpu(DeviceInfo.CpuName) }.Where(x => !string.IsNullOrWhiteSpace(x)));
        var col = Ui.VStack(4, D.FitTitle(shown.Title, 24, 19));
        if (line.Length > 0) col.Children.Add(D.Body(line));
        if (HardwareCard.Rows(specs) is { } rows)
        {
            col.Children.Add(Ui.Line(D.Divider).Pad(0, 12, 0, 0));
            col.Children.Add(rows);
        }
        return D.Card(col);
    }

    /// <summary>The PC check: a report for selling or buying this PC, from its newest verified run.</summary>
    private static FrameworkElement PcCheckRow() => D.ListCard(D.ListRow(Icons.Shield, D.Ice, $"{ShareLinks.Device} check",
        $"A report for selling or buying a {ShareLinks.Device}", () => CertificateView.OpenLatest(Nav.RunBenchmark)));

    /// <summary>"Your scores": the line, the best, and the last three runs — each opens its result; the link shows every run.</summary>
    private FrameworkElement Scores(MyRuns.History h)
    {
        var head = D.Row(8, D.Title("Your scores").Grow(),
            h.Best is { } b ? D.Mono($"Best {b.Score.N0()}", 16, D.Teal, Forge.W.Bold) : null);
        var col = Ui.VStack(10, head, new ScoreSpark(h.Chronological.Select(r => (r.Record.Score, r.Record.Timestamp)).ToList()));
        var rows = Ui.VStack(0);
        foreach (var (row, i) in h.Rows.Take(3).Select((r, i) => (r, i))) rows.Children.Add(ScoreRow(row, i == 0));
        col.Children.Add(rows);
        col.Children.Add(D.Link(history ? "Hide the full history" : h.Rows.Count == 1 ? "This run, with its details" : $"All {h.Rows.Count} runs, with changes",
            () => { history = !history; Refresh(); }).Align(HorizontalAlignment.Center));
        return D.Card(col).Also(b => b.Padding = new Thickness(20, 20, 20, 10));
    }

    /// <summary>One of the last runs: its date, its score and where it stands; the whole row opens the result.</summary>
    private static FrameworkElement ScoreRow(MyRuns.Row row, bool first)
    {
        var r = row.Record;
        string date = r.Timestamp.ToString("MMM d", CultureInfo.InvariantCulture);
        var (badge, word) = row.Status switch
        {
            MyRuns.RunStatus.Submitted => (D.Badge("In the rankings", D.Teal), "in the rankings"),
            MyRuns.RunStatus.NotSubmitted => (D.Badge($"Only on this {ShareLinks.Device}"), $"only on this {ShareLinks.Device}"),
            _ => (D.Badge("Unverified", D.Amber), "unverified"),
        };
        var content = D.Row(12, D.Body(date, 16).Size(64), D.Mono(r.Score.N0(), 20, D.Ink0, Forge.W.Bold), Ui.Spacer(), badge);
        var b = Ui.Button(content, () => Nav.OpenRun(r), Colors.Transparent, 14, 8, 8);
        b.HorizontalContentAlignment = HorizontalAlignment.Stretch;
        b.MinHeight = 52;
        System.Windows.Automation.AutomationProperties.SetName(b, $"{date}, {r.Score.N0()} points, {word}. Opens the result.");
        return new Border { Child = b, Margin = new Thickness(-8, 0, -8, 0), BorderBrush = D.Divider.Brush(), BorderThickness = new Thickness(0, first ? 0 : 1, 0, 0) };
    }

    // ── the score over time ──

    private static FrameworkElement Chart(MyRuns.History h)
    {
        var runs = h.Chronological;
        var points = runs.Select(r => new TotalsChart.Point_(r.Record.Score, (r.Record.ValidityFlags & BenchFlag.EnvCapped) != 0, r.Record.OsVersion, r.Record.Timestamp)).ToList();
        var legend = D.Row(16,
            D.Row(6, D.Dot(D.Mint, 9), D.Caption("Normal settings")),
            points.Any(p => p.PowerSaving) ? D.Row(6, new System.Windows.Shapes.Ellipse { Width = 9, Height = 9, Stroke = D.Amber.Brush(), StrokeThickness = 2 }, D.Caption("Power saving on")) : null,
            Enumerable.Range(1, Math.Max(0, points.Count - 1)).Any(i => points[i].Os != null && points[i - 1].Os != null && points[i].Os != points[i - 1].Os)
                ? D.Row(6, new System.Windows.Shapes.Line { X1 = 1, X2 = 1, Y1 = 0, Y2 = 14, Stroke = D.Amber.Brush(), StrokeThickness = 1.5, StrokeDashArray = [2, 2], Width = 3 }, D.Caption("Windows changed")) : null);
        return D.Card(Ui.VStack(12, D.Title("Score over time"), new TotalsChart(points), legend));
    }

    // ── best · latest · runs ──

    private static FrameworkElement Summary(MyRuns.History h)
    {
        static FrameworkElement Cell(string label, string value, string sub, Color color) => Ui.VStack(4,
            D.Eyebrow(label, D.Ink1), D.Num(value, 24, color), D.Caption(sub)).Grow();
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
        var score = D.Row(8, D.Mono(r.Score.N0(), 18, D.Ink0, Forge.W.Bold), row.IsBest ? D.Chip("Best", D.Teal).Pad(0) : null);
        var meta = D.Caption(string.Join(" · ", new[] { DateTimeText(r.Timestamp), Os(r.OsVersion) }.Where(s => s != null)));
        var top = D.Row(12, Ui.VStack(2, score, meta).Grow(),
            row.ChangePct is { } pct ? D.Mono(MyRuns.ChangeText(pct), 15, pct >= 0.05 ? D.Teal : pct <= -0.05 ? D.Amber : D.Ink1, Forge.W.Bold) : null,
            Status(row.Status), Icons.Of(isOpen ? Icons.ChevronUp : Icons.ChevronDown, D.Ink2, 18, 2));
        var head = Ui.Button(top, () => { open = isOpen ? null : r.Id; Refresh(); }, Colors.Transparent, 22, 14, 10);
        head.HorizontalContentAlignment = HorizontalAlignment.Stretch;
        head.MinHeight = 64;
        System.Windows.Automation.AutomationProperties.SetName(head, $"{r.Score.N0()} points, {DateTimeText(r.Timestamp)}, {(isOpen ? "expanded" : "collapsed")}");
        var all = Ui.VStack(0, head);
        if (isOpen)
        {
            var col = Ui.VStack(0).Pad(14, 4, 14, 8);
            all.Children.Add(col);
            col.Children.Add(Sections(r.Sections()));
            col.Children.Add(D.Caption(string.Join(" · ", new[] { Os(r.OsVersion), r.OsBuild, r.GpuName }.Where(s => !string.IsNullOrEmpty(s)))).Pad(0, 10, 0, 0));
            if (r.ValidityFlags != 0)
                col.Children.Add(D.Caption(BenchmarkResultView.ValidityNote(r.ValidityFlags) + " Only verified runs can go to the rankings.", 14, D.Amber).Pad(0, 8, 0, 0));
            var actions = new WrapPanel { Margin = new Thickness(0, 12, 0, 0) };
            void Add(Button b) { b.Margin = new Thickness(0, 0, 8, 8); actions.Children.Add(b); }
            Add(D.Small("Open its result", () => Nav.OpenRun(r)));
            // Windows sends complete runs only, as the result screen does
            bool sendable = row.CanSubmit && r.Complete;
            if (row.CanSubmit && !r.Complete)
                col.Children.Add(D.Caption("Not every section ran — this run can't go to the rankings.", 14, D.Amber).Pad(0, 8, 0, 0));
            else if (sendable && submittingId == r.Id)
                Add(D.Small("Adding…", () => { }, D.Teal, enabled: false));
            else if (sendable && NetworkMonitor.Shared.IsConnected)
                Add(D.Small("Add to rankings", () => _ = Submit(r), D.Teal, enabled: submittingId == null));
            else if (sendable)
                col.Children.Add(D.Caption("Not in the rankings yet. Turn on the internet to add it.", 14, D.Amber).Pad(0, 8, 0, 0));
            else if (r.Submitted && r.ServerId is { } id)
                Add(D.Small("Open its page", () => D.Open(ShareLinks.Run(id)), D.Teal));
            col.Children.Add(actions);
            if (note is { } n && n.id == r.Id)
                col.Children.Add(D.Body(n.text));
        }
        return all;
    }

    private static FrameworkElement Status(MyRuns.RunStatus status) => status switch
    {
        MyRuns.RunStatus.Submitted => D.Chip("In the rankings", D.Teal).Pad(0),
        MyRuns.RunStatus.NotSubmitted => D.Chip("Not sent").Pad(0),
        _ => D.Chip("Unverified", D.Amber).Pad(0),
    };

    /// <summary>The five section scores, each in its section's colour.</summary>
    private static FrameworkElement Sections(SectionScores s)
    {
        var g = new System.Windows.Controls.Primitives.UniformGrid { Columns = 5 };
        foreach (var key in SectionScores.Keys)
        {
            var cell = Ui.VStack(4, D.Row(6, D.Dot(D.Section(key)), D.Caption(D.SectionName(key))), D.Mono(s[key].N0(), 16, D.Ink0, Forge.W.Bold));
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
