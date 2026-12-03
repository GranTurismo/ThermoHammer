using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Media;
using ThermoHammer.Engine;

namespace ThermoHammer.UI;

// ─────────────────────────────────────────────────────────────────────────────
// HOME (Main.dc.html) — this PC, how its last check went (a verdict before a
// number), the update and challenge cards when they apply, Run benchmark with
// how long it takes, the stress test and the PC check, and a short "More" list
// for the run tools: find my lost speed, what the benchmark runs, the live
// sensors, runs waiting to be sent, help. Two columns on a wide window.
// ─────────────────────────────────────────────────────────────────────────────

public sealed class HomeView : ContentControl
{
    private readonly Action<BenchmarkRecord> openRun;
    private readonly ContentControl lastCheck = new() { HorizontalContentAlignment = HorizontalAlignment.Stretch };
    private readonly ContentControl runButton = new() { HorizontalContentAlignment = HorizontalAlignment.Stretch };
    private readonly ContentControl device = new() { HorizontalContentAlignment = HorizontalAlignment.Stretch };
    private readonly Action runBenchmark;
    private string key = "";

    /// <summary>
    /// [cards]: the update and challenge cards MainWindow keeps up to date (in that order; an empty one takes no room). [runBenchmark]: Before we
    /// start; [openStress]: the stress test's setup; [openPcCheck]: the PC check; [openRun]: an earlier run's result; [toPending]: Rankings'
    /// stress board, where runs saved offline are sent; [help]: the welcome pages.
    /// </summary>
    public HomeView(IEnumerable<UIElement> cards, Action runBenchmark, Action openStress, Action openPcCheck, Action<BenchmarkRecord> openRun,
        Action toPending, Action help)
    {
        this.openRun = openRun;
        this.runBenchmark = runBenchmark;
        HorizontalContentAlignment = HorizontalAlignment.Stretch;
        var left = Ui.VStack(16, device, lastCheck);
        foreach (var c in cards) left.Children.Add(c);
        var tiles = Ui.HStack(12,
            Tile("♨", D.EmberText, "Stress test", "5–30 min · heat & throttling", openStress).Grow(),
            Tile("✓", D.Ice, $"{ShareLinks.Device} check", "Before you buy or sell", openPcCheck).Grow());
        var more = D.Card(D.Rows(
        [
            MoreRow("⚡", D.Teal, "Find my lost speed", "A 30-second check of what's slowing it down", SpeedCheckView.Open),
            MoreRow("☰", D.Ink1, "What the benchmark runs", "Every test, what it does and how long it takes", BenchmarkInfoCard.OpenTestList),
            MoreRow("◉", D.Ice, "Live sensors", "Each core's load and the thermal state, right now", LiveSensorsView.Open),
            new PendingRunsBanner(toPending),
            MoreRow("?", D.Ink1, "Help & about", "How ThermoHammer measures, and what it keeps", help),
        ], 4), 10);
        var right = Ui.VStack(16, runButton, tiles, Ui.VStack(8, D.Eyebrow("More").Pad(4, 4, 0, 0), more));
        left.MaxWidth = right.MaxWidth = 720;
        Content = D.Page(new TwoColumns(left, right) { Threshold = 900, LeftShare = 0.55 }, 1060);
        Loaded += (_, _) =>
        {
            NetworkMonitor.Shared.Changed += Refresh;
            Refresh();
            BenchmarkInfoCard.CheckRayTracing(Refresh);
            _ = Load();
        };
        Unloaded += (_, _) => NetworkMonitor.Shared.Changed -= Refresh;
        Refresh();
    }

    private async Task Load()
    {
        await ModelStatsCache.Get();
        Refresh();
    }

    /// <summary>Rebuilds what changes: the last check (a run ended, the statistics arrived, the connection changed) and the run's length.</summary>
    public void Refresh()
    {
        var latest = MyRuns.Build(BenchmarkHistoryStore.Shared.Records, DeviceInfo.Model).Latest;
        string k = $"{latest?.Id}|{latest?.Submitted}|{latest?.Score}|{ModelStatsCache.Current?.Runs}|{ModelStatsCache.Fetched}|" +
                   $"{NetworkMonitor.Shared.IsConnected}|{BenchmarkInfoCard.PlanText()}|{DateTime.Now:yyyyMMddHH}";
        if (k == key) return;
        key = k;
        lastCheck.Content = LastCheck(latest);
        runButton.Content = D.Primary("Run benchmark", runBenchmark, BenchmarkInfoCard.PlanText(), height: 68);
        device.Content = Device();
    }

    /// <summary>
    /// This PC: its name as the board has it (or as the app last saw it there); before that, a model that is only a code
    /// ("21HM0034US") shows the maker, with the code leading the line ("21HM0034US · Windows 11 · 16 GB").
    /// </summary>
    private static FrameworkElement Device()
    {
        var shown = DeviceTitle.Of(ModelStatsCache.Current?.DeviceModel ?? ModelStatsCache.Remembered, DeviceInfo.Manufacturer, DeviceInfo.Model);
        string line = string.Join(" · ", new[]
        {
            shown.Code ?? DeviceInfo.ShortCpu(DeviceInfo.CpuName), DeviceInfo.OsLabel(DeviceInfo.OsPlatform, DeviceInfo.OsVersion),
            DeviceInfo.TotalRamGb > 0 ? $"{Math.Round(DeviceInfo.TotalRamGb):0} GB" : null,
        }.Where(s => !string.IsNullOrWhiteSpace(s)));
        var title = D.FitTitle(shown.Title);
        if (shown.Code != null) title.ToolTip = DeviceInfo.FullName;
        return Ui.VStack(8, D.Eyebrow($"This {ShareLinks.Device}"), title, D.Mono(line, 13, D.Ink1));
    }

    /// <summary>The last check: when, its verdict, its headline, the typical range and its score — or, with no run yet, what a check is.</summary>
    private FrameworkElement LastCheck(BenchmarkRecord? rec)
    {
        if (rec == null)
            return D.Card(Ui.VStack(10, D.Eyebrow("First check"),
                D.Title($"Find out how this {ShareLinks.Device} compares with others of the same model.", 18),
                D.Caption($"Run the benchmark once, plugged in and with nothing else open. {BenchmarkInfoCard.PlanText()}.", 13)));
        var stats = ModelStatsCache.Current;
        var v = RunWords.VerdictFor(rec, stats, RunWords.Counted(rec));
        var head = Ui.HStack(8, D.Eyebrow($"Last check · {D.Relative(rec.Timestamp)}").Align(HorizontalAlignment.Left, VerticalAlignment.Center).Grow(),
            D.Link("Details", () => openRun(rec)));
        var col = Ui.VStack(12, head);
        if (v.Pill != null) col.Children.Add(D.Pill(v.Pill, D.Tone(v.Tone)));
        col.Children.Add(D.Title(v.Headline, 22));
        if (RunWords.Range(rec.Score, v, stats) is { } range) col.Children.Add(range);
        var score = D.Row(8, D.Mono(rec.Score.N0(), 28, D.Ink0, Forge.W.Bold), D.Caption("points", 13, D.Ink2).Pad(0, 6, 0, 0));
        var scoreRow = Ui.HStack(8, score.Grow());
        if (rec.ValidityFlags != 0 || !rec.Complete) scoreRow.Children.Add(D.Chip("Unverified", D.Amber).Align(HorizontalAlignment.Right, VerticalAlignment.Center));
        col.Children.Add(scoreRow);
        if (v.State == VerdictState.None)
            col.Children.Add(D.Caption(NetworkMonitor.Shared.IsConnected && !ModelStatsCache.Fetched ? $"Comparing with other {PcHealth.Name(stats)}s…" : v.Note ?? "", 13, D.Ink2));
        var accent = v.State == VerdictState.Below ? D.Amber.WithAlpha(0.4) : (Color?)null;
        return D.Card(col, 20, accent);
    }

    /// <summary>An action tile: a glyph in its colour, a title and a line under it; the whole tile is the button.</summary>
    private static Button Tile(string glyph, Color color, string title, string sub, Action onClick)
    {
        var col = Ui.VStack(10,
            Ui.Box(Ui.Text(glyph, 18, color, Forge.W.Bold).Align(HorizontalAlignment.Center, VerticalAlignment.Center), color.WithAlpha(0.12), 12).Size(40, 40)
                .Align(HorizontalAlignment.Left),
            Ui.VStack(3, D.Title(title, 16), D.Caption(sub, 12, D.Ink2)));
        var b = Ui.Button(col, onClick, D.Surface, 18, 18, 18, stroke: D.Hair);
        b.HorizontalContentAlignment = HorizontalAlignment.Stretch;
        AutomationProperties.SetName(b, $"{title}: {sub}");
        return b;
    }

    /// <summary>One row of the "More" list: an icon, a title and a line, and a chevron; the whole row is the button.</summary>
    public static Button MoreRow(string glyph, Color color, string title, string sub, Action onClick)
    {
        var row = D.Row(14,
            Ui.Box(Ui.Text(glyph, 15, color, Forge.W.Bold).Align(HorizontalAlignment.Center, VerticalAlignment.Center), color.WithAlpha(0.1), 10).Size(36, 36),
            Ui.VStack(2, D.Title(title, 15), D.Caption(sub, 12, D.Ink2)).Grow(),
            Ui.Text("›", 20, D.Ink2, Forge.W.Bold));
        var b = Ui.Button(row, onClick, Colors.Transparent, 12, 10, 10);
        b.HorizontalContentAlignment = HorizontalAlignment.Stretch;
        AutomationProperties.SetName(b, title);
        return b;
    }
}
