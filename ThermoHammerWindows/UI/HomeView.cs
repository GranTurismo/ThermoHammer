using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Shapes;
using ThermoHammer.Engine;

namespace ThermoHammer.UI;

// ─────────────────────────────────────────────────────────────────────────────
// HOME / TEST (Main.dc.html) — one job: start the speed test.
//   "Your PC" and its name, one status line (a mint dot when it is ready, amber
//   with the one thing to fix when not — advice, it never blocks Start), the
//   big round Start, "Speed test · About N minutes", a Heat test row and the
//   last result as one card. The cards that apply only sometimes (a friend's
//   challenge, what an update changed, runs waiting to be sent) sit below; the
//   rest — find my lost speed, what the test runs, live sensors, the PC check,
//   help — is one quiet "More" list, closed until asked. On a wide window the
//   design block is the left column and those cards and the list the right one.
// ─────────────────────────────────────────────────────────────────────────────

public sealed class HomeView : ContentControl
{
    private readonly Action<BenchmarkRecord> openRun;
    private readonly ContentControl lastCheck = new() { HorizontalContentAlignment = HorizontalAlignment.Stretch };
    private readonly ContentControl startArea = new() { HorizontalContentAlignment = HorizontalAlignment.Stretch };
    private readonly ContentControl device = new() { HorizontalContentAlignment = HorizontalAlignment.Stretch };
    private readonly ContentControl status = new() { HorizontalContentAlignment = HorizontalAlignment.Stretch };
    private readonly ContentControl more = new() { HorizontalContentAlignment = HorizontalAlignment.Stretch };
    private readonly Action runBenchmark, openStress, openPcCheck, toPending, help;
    private string key = "", statusKey = "";
    private bool moreOpen;

    /// <summary>
    /// [cards]: the update and challenge cards MainWindow keeps up to date (in that order; an empty one takes no room). [runBenchmark]: Before we
    /// start; [openStress]: the heat test's setup; [openPcCheck]: the PC check; [openRun]: an earlier run's result; [toPending]: Rankings'
    /// stress board, where runs saved offline are sent; [help]: the welcome pages.
    /// </summary>
    public HomeView(IEnumerable<UIElement> cards, Action runBenchmark, Action openStress, Action openPcCheck, Action<BenchmarkRecord> openRun,
        Action toPending, Action help)
    {
        this.openRun = openRun;
        this.runBenchmark = runBenchmark;
        this.openStress = openStress;
        this.openPcCheck = openPcCheck;
        this.toPending = toPending;
        this.help = help;
        HorizontalContentAlignment = HorizontalAlignment.Stretch;
        AutomationProperties.SetLiveSetting(status, AutomationLiveSetting.Polite);

        // the design's block: who, whether it is ready, Start, the heat test, the last result
        var block = Ui.VStack(16, device, status, startArea, HeatRow(), lastCheck);
        // what applies only sometimes, then the quiet list
        var below = Ui.VStack(16);
        foreach (var c in cards) below.Children.Add(c);
        below.Children.Add(PendingBanner());
        below.Children.Add(more);
        block.MaxWidth = below.MaxWidth = 560;
        Content = D.Page(new TwoColumns(block, below) { Threshold = 940, LeftShare = 0.5 }, 1060);
        Loaded += (_, _) =>
        {
            NetworkMonitor.Shared.Changed += Refresh;
            Refresh();
            BenchmarkInfoCard.CheckRayTracing(Refresh);
            _ = Load();
        };
        Unloaded += (_, _) => NetworkMonitor.Shared.Changed -= Refresh;
        BuildMore();
        Refresh();
    }

    private async Task Load()
    {
        await ModelStatsCache.Get();
        Refresh();
    }

    /// <summary>Rebuilds what changes: the status line, the last result (a run ended, the statistics arrived, the connection changed) and the run's length.</summary>
    public void Refresh()
    {
        RefreshStatus();
        var latest = MyRuns.Build(BenchmarkHistoryStore.Shared.Records, DeviceInfo.Model).Latest;
        var update = BenchmarkHistoryStore.Shared.UpdateInsight(DeviceInfo.Model, DeviceInfo.OsVersion, DeviceInfo.OsBuild) as BenchmarkUpdateImpact.Prompt;
        string k = $"{latest?.Id}|{latest?.Submitted}|{latest?.Score}|{ModelStatsCache.Current?.Runs}|{ModelStatsCache.Fetched}|" +
                   $"{NetworkMonitor.Shared.IsConnected}|{PlanWords()}|{update?.Key}|{DateTime.Now:yyyyMMddHH}";
        if (k == key) return;
        key = k;
        lastCheck.Content = LastCheck(latest, update);
        startArea.Content = StartArea();
        device.Content = Device();
    }

    /// <summary>The one status line, from what Windows says about this PC now; only rebuilt when its words or its colour change.</summary>
    public void RefreshStatus()
    {
        var t = Telemetry.Shared.Current;
        var s = HomeStatus.Of(t.Thermal, t.ZoneTempC, t.HasBattery, t.OnAc, t.BatteryPct, t.BatterySaver, t.LowPower);
        string k = $"{s.Fine}|{s.Text}";
        if (k == statusKey) return;
        statusKey = k;
        var text = Ui.Text(s.Text, 14, D.Ink1, ui: true, wrap: true);
        var dot = D.Dot(s.Fine ? D.Teal : D.Amber, 8);
        var row = D.Row(8, dot, text.Grow());
        dot.VerticalAlignment = VerticalAlignment.Top;
        dot.Margin = new Thickness(0, 6, 0, 0);
        status.Content = row;
    }

    /// <summary>"About 9 minutes": the run's planned length (every test it will run, and about a minute getting ready).</summary>
    private static string PlanWords()
    {
        int m = Math.Max(1, (int)Math.Round(BenchmarkInfoCard.PlanSeconds() / 60.0));
        return $"About {m} minute{(m == 1 ? "" : "s")}";
    }

    /// <summary>
    /// This PC: "Your PC" and its name as the board has it (or as the app last saw it there); before that, a model that is only a code
    /// ("21HM0034US") shows the maker, with the code under it ("21HM0034US · Windows 11 · 16 GB").
    /// </summary>
    private static FrameworkElement Device()
    {
        var shown = DeviceTitle.Of(ModelStatsCache.Current?.DeviceModel ?? ModelStatsCache.Remembered, DeviceInfo.Manufacturer, DeviceInfo.Model);
        var title = D.FitTitle(shown.Title, 32, 24);
        if (shown.Code != null) title.ToolTip = DeviceInfo.FullName;
        var col = Ui.VStack(4, Ui.Text($"Your {ShareLinks.Device}", 13, D.Ink2, Forge.W.Medium, ui: true), title);
        if (shown.Code != null)
        {
            string line = string.Join(" · ", new[]
            {
                shown.Code, DeviceInfo.OsLabel(DeviceInfo.OsPlatform, DeviceInfo.OsVersion), DeviceInfo.TotalRamGb > 0 ? $"{DeviceInfo.TotalRamGb} GB" : null,
            }.Where(s => !string.IsNullOrWhiteSpace(s)));
            col.Children.Add(D.Caption(line, 13, D.Ink2));
        }
        return col;
    }

    /// <summary>The big round Start inside its two faint rings, and under it what the speed test is and how long it takes.</summary>
    private FrameworkElement StartArea()
    {
        var rings = new Grid { Width = 200, Height = 200, HorizontalAlignment = HorizontalAlignment.Center };
        rings.Children.Add(new Ellipse { Stroke = D.Teal.WithAlpha(0.16).Brush(), StrokeThickness = 1, IsHitTestVisible = false });
        rings.Children.Add(new Ellipse { Margin = new Thickness(14), Stroke = D.Teal.WithAlpha(0.30).Brush(), StrokeThickness = 1, IsHitTestVisible = false });
        var label = Ui.VStack(4, Icons.Of(Icons.Play, D.OnTeal, 30, 1.6, fill: true).Align(HorizontalAlignment.Center),
            Ui.Text("Start", 24, D.OnTeal, Forge.W.Bold, display: true, align: TextAlignment.Center).Align(HorizontalAlignment.Center));
        label.VerticalAlignment = VerticalAlignment.Center;
        var start = Ui.Button(label, runBenchmark, D.Teal, 74, 0, 0);
        start.Width = start.Height = 148;
        start.HorizontalAlignment = HorizontalAlignment.Center;
        start.VerticalAlignment = VerticalAlignment.Center;
        AutomationProperties.SetName(start, "Start the speed test");
        rings.Children.Add(start);
        var words = Ui.VStack(2,
            Ui.Text("Speed test", 20, D.Ink0, Forge.W.Bold, display: true, wrap: true, align: TextAlignment.Center),
            Ui.Text($"{PlanWords()} · keep this window in front", 14, D.Ink1, ui: true, wrap: true, align: TextAlignment.Center));
        return Ui.VStack(12, rings, words).Pad(0, 4, 0, 4);
    }

    /// <summary>The heat test row: a flame in an ember circle, its name, what it answers and a chevron; the whole row opens its setup (length, load).</summary>
    private FrameworkElement HeatRow()
    {
        var flame = Ui.Box(Icons.Of(Icons.Flame, D.Ember, 24, 1.8).Align(HorizontalAlignment.Center, VerticalAlignment.Center), D.Ember.WithAlpha(0.14), 22).Size(44, 44);
        var row = D.Row(14, flame,
            Ui.VStack(1, D.Label("Heat test", 16, D.Ink0, Forge.W.Bold), D.Caption("5 to 30 min · does it slow when hot?", 13)).Grow(),
            Icons.Of(Icons.ChevronRight, D.Ink2, 20, 2));
        var b = Ui.Button(row, openStress, D.Surface, 20, 16, 14, stroke: D.Hair);
        b.HorizontalContentAlignment = HorizontalAlignment.Stretch;
        b.MinHeight = 72;
        AutomationProperties.SetName(b, "Heat test: 5 to 30 minutes, does it slow when hot?");
        return b;
    }

    /// <summary>
    /// The last result as one card — when, the score, what it was against others of this model — or, with no run yet, what Start does. The
    /// amber line shows only while an update waits for a re-test. The whole card opens the result.
    /// </summary>
    private FrameworkElement LastCheck(BenchmarkRecord? rec, BenchmarkUpdateImpact.Prompt? update)
    {
        if (rec == null)
            return D.Card(Ui.VStack(6, D.Title("No result yet", 17),
                D.Caption($"Tap Start to find out how this {ShareLinks.Device} compares with others of the same model. Plugged in, with nothing else open, gives the fairest result.", 13)));
        var stats = ModelStatsCache.Current;
        var v = RunWords.VerdictFor(rec, stats, RunWords.Counted(rec));
        var score = D.Num(rec.Score.N0(), 22);
        var top = new WrapPanel { Orientation = Orientation.Horizontal };
        score.Margin = new Thickness(0, 0, 10, 0);
        score.VerticalAlignment = VerticalAlignment.Center;
        top.Children.Add(score);
        // with nothing to compare with the verdict's headline is just the score again: say what to do instead
        string? line = v.State == VerdictState.None
            ? (NetworkMonitor.Shared.IsConnected && !ModelStatsCache.Fetched ? $"Comparing with other {PcHealth.Name(stats)}s…" : v.Note)
            : v.Headline;
        if (!string.IsNullOrWhiteSpace(line))
        {
            var t = D.Body(line, 14, D.Ink1);
            t.VerticalAlignment = VerticalAlignment.Center;
            top.Children.Add(t);
        }
        var col = Ui.VStack(3, Ui.Text($"Last result · {D.Relative(rec.Timestamp)}", 12, D.Ink2, Forge.W.Medium, ui: true, wrap: true), top);
        if (rec.ValidityFlags != 0 || !rec.Complete) col.Children.Add(D.Chip("Unverified", D.Amber));
        if (update != null) col.Children.Add(Ui.Text($"{BenchmarkUpdateCard.NewOs(update)} is new. Test again to compare.", 13, D.Amber, Forge.W.Bold, ui: true, wrap: true));
        var content = D.Row(12, col.Grow(), Icons.Of(Icons.ChevronRight, D.Ink2, 20, 2));
        var b = Ui.Button(content, () => openRun(rec), D.Surface, 20, 16, 14, stroke: v.State == VerdictState.Below ? D.Amber.WithAlpha(0.4) : D.Hair);
        b.HorizontalContentAlignment = HorizontalAlignment.Stretch;
        AutomationProperties.SetName(b, $"Last result, {rec.Score.N0()} points{(string.IsNullOrWhiteSpace(line) ? "" : ", " + line)}. Opens the result.");
        return b;
    }

    /// <summary>Runs saved offline: its own card, only while there are some (the banner hides itself otherwise).</summary>
    private PendingRunsBanner PendingBanner() => new(toPending);

    /// <summary>The "More" section: a row that opens and closes the list of the rest — closed until asked.</summary>
    private void BuildMore()
    {
        var head = D.Row(10, Ui.Text("More", 15, D.Ink1, Forge.W.Bold, ui: true).Grow(), Icons.Of(moreOpen ? Icons.ChevronUp : Icons.ChevronDown, D.Ink2, 20, 2));
        var toggle = Ui.Button(head, () => { moreOpen = !moreOpen; BuildMore(); }, Colors.Transparent, 14, 12, 10);
        toggle.HorizontalContentAlignment = HorizontalAlignment.Stretch;
        toggle.MinHeight = 48;
        AutomationProperties.SetName(toggle, moreOpen ? "More, expanded" : "More, collapsed");
        var col = Ui.VStack(4, toggle);
        if (moreOpen)
            col.Children.Add(D.Card(D.Rows(
            [
                MoreRow("⚡", D.Ink1, "Find my lost speed", "A 30-second check of what's slowing it down", SpeedCheckView.Open),
                MoreRow("☰", D.Ink1, "What the speed test runs", "Every test, what it does and how long it takes", BenchmarkInfoCard.OpenTestList),
                MoreRow("◉", D.Ink1, "Live sensors", "Each core's load and the thermal state, right now", LiveSensorsView.Open),
                MoreRow("✓", D.Ink1, $"{ShareLinks.Device} check", "Before you buy or sell", openPcCheck),
                MoreRow("?", D.Ink1, "Help & about", "How ThermoHammer measures, and what it keeps", help),
            ], 4), 10));
        more.Content = col;
    }

    /// <summary>One row of a list: a quiet glyph, a title and a line, and a chevron; the whole row is the button.</summary>
    public static Button MoreRow(string glyph, Color color, string title, string sub, Action onClick)
    {
        var row = D.Row(14,
            Ui.Box(Ui.Text(glyph, 15, color, Forge.W.Bold).Align(HorizontalAlignment.Center, VerticalAlignment.Center), color.WithAlpha(0.1), 12).Size(40, 40),
            Ui.VStack(2, D.Label(title, 15, D.Ink0, Forge.W.Bold), D.Caption(sub, 12, D.Ink2)).Grow(),
            Icons.Of(Icons.ChevronRight, D.Ink2, 18, 2));
        var b = Ui.Button(row, onClick, Colors.Transparent, 14, 10, 8);
        b.HorizontalContentAlignment = HorizontalAlignment.Stretch;
        b.MinHeight = 52;
        AutomationProperties.SetName(b, title);
        return b;
    }
}
