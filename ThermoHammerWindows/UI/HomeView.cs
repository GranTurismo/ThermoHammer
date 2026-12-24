using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Shapes;
using ThermoHammer.Engine;

namespace ThermoHammer.UI;

// ─────────────────────────────────────────────────────────────────────────────
// HOME / TEST — one job: start the speed test. The PC's name, "How fast is your
//   PC?", the big round green Start, how long it takes, and one line saying
//   whether the PC is ready (green, or amber with the one thing to fix —
//   advice, it never blocks Start). Beside it on a wide window, under it on a
//   narrow one: the cards that apply only sometimes (a friend's challenge, what
//   an update changed, runs waiting to be sent), then one card with the heat
//   test, the last result and "More" — find my lost speed, what the test runs,
//   live sensors, the PC check, help — closed until asked.
// ─────────────────────────────────────────────────────────────────────────────

public sealed class HomeView : ContentControl
{
    private readonly Action<BenchmarkRecord> openRun;
    private readonly ContentControl startArea = new() { HorizontalContentAlignment = HorizontalAlignment.Stretch };
    private readonly ContentControl device = new() { HorizontalContentAlignment = HorizontalAlignment.Stretch };
    private readonly ContentControl status = new() { HorizontalContentAlignment = HorizontalAlignment.Stretch };
    private readonly ContentControl list = new() { HorizontalContentAlignment = HorizontalAlignment.Stretch };
    private readonly Action runBenchmark, openStress, openPcCheck, toPending, help;
    private string key = "", statusKey = "";
    private bool moreOpen;
    private BenchmarkRecord? latest;
    private BenchmarkUpdateImpact.Prompt? update;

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

        // the question and its button
        var hero = Glow.Behind(Ui.VStack(0, device, D.H1($"How fast is your {ShareLinks.Device}?", 36, align: TextAlignment.Center).Pad(0, 6, 0, 0), startArea, status), 250, 222);
        // what applies only sometimes, then the list
        var below = Ui.VStack(14);
        foreach (var c in cards) below.Children.Add(c);
        below.Children.Add(PendingBanner());
        below.Children.Add(list);
        hero.MaxWidth = below.MaxWidth = 560;
        Content = D.Page(new TwoColumns(hero, below) { Threshold = 860, LeftShare = 0.48, Centred = true }, 1060);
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

    /// <summary>Rebuilds what changes: the status line, the last result (a run ended, the statistics arrived, the connection changed) and the run's length.</summary>
    public void Refresh()
    {
        RefreshStatus();
        latest = MyRuns.Build(BenchmarkHistoryStore.Shared.Records, DeviceInfo.Model).Latest;
        update = BenchmarkHistoryStore.Shared.UpdateInsight(DeviceInfo.Model, DeviceInfo.OsVersion, DeviceInfo.OsBuild) as BenchmarkUpdateImpact.Prompt;
        string k = $"{latest?.Id}|{latest?.Submitted}|{latest?.Score}|{ModelStatsCache.Current?.Runs}|{ModelStatsCache.Fetched}|" +
                   $"{NetworkMonitor.Shared.IsConnected}|{PlanWords()}|{update?.Key}|{DateTime.Now:yyyyMMddHH}";
        if (k == key) return;
        key = k;
        BuildList();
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
        var color = s.Fine ? D.Teal : D.Amber;
        // a filled disc with a white tick (or !) and the words in the same colour
        var disc = new Grid { Width = 20, Height = 20, VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(0, 1, 0, 0) };
        disc.Children.Add(new Ellipse { Fill = color.Brush() });
        disc.Children.Add(Icons.Of(s.Fine ? Icons.Check : Icons.Alert, D.OnInk, 13, 3).Align(HorizontalAlignment.Center, VerticalAlignment.Center));
        var words = D.Label(s.Text, 15, color);
        var row = D.Snug(D.Row(8, disc, words.Grow()), words, 28);
        row.HorizontalAlignment = HorizontalAlignment.Center;
        status.Content = row.Pad(0, 10, 0, 0);
    }

    /// <summary>"about 9 minutes": the run's planned length (every test it will run, and about a minute getting ready).</summary>
    private static string PlanWords()
    {
        int m = Math.Max(1, (int)Math.Round(BenchmarkInfoCard.PlanSeconds() / 60.0));
        return $"about {m} minute{(m == 1 ? "" : "s")}";
    }

    /// <summary>
    /// This PC's name as the board has it (or as the app last saw it there); before that, a model that is only a code
    /// ("21HM0034US") shows the maker, with the code under it ("21HM0034US · Windows 11 · 16 GB").
    /// </summary>
    private static FrameworkElement Device()
    {
        var shown = DeviceTitle.Of(ModelStatsCache.Current?.DeviceModel ?? ModelStatsCache.Remembered, DeviceInfo.Manufacturer, DeviceInfo.Model);
        var title = Ui.Text(shown.Title, 17, D.Ink1, Forge.W.Medium, ui: true, wrap: true, align: TextAlignment.Center);
        if (shown.Code == null) return title;
        title.ToolTip = DeviceInfo.FullName;
        string line = string.Join(" · ", new[]
        {
            shown.Code, DeviceInfo.OsLabel(DeviceInfo.OsPlatform, DeviceInfo.OsVersion), DeviceInfo.TotalRamGb > 0 ? $"{DeviceInfo.TotalRamGb} GB" : null,
        }.Where(s => !string.IsNullOrWhiteSpace(s)));
        return Ui.VStack(1, title, D.Caption(line, 14, align: TextAlignment.Center));
    }

    /// <summary>The big round Start inside its two green rings, and under it what the speed test is and how long it takes.</summary>
    private FrameworkElement StartArea()
    {
        const double size = 208;
        var rings = new Grid { Width = size + 64, Height = size + 64, HorizontalAlignment = HorizontalAlignment.Center };
        rings.Children.Add(new Ellipse { Fill = D.Mint.WithAlpha(0.07).Brush(), IsHitTestVisible = false });
        rings.Children.Add(new Ellipse { Margin = new Thickness(18), Fill = D.Mint.WithAlpha(0.13).Brush(), IsHitTestVisible = false });
        var word = D.H1("Start", 42, D.OnInk, TextAlignment.Center);
        var start = Ui.Button(word, runBenchmark, D.StartMid, size / 2, 0, 0, soft: Soft.Start);
        var fill = new LinearGradientBrush { StartPoint = new Point(0.5, 0), EndPoint = new Point(0.5, 1) };
        fill.GradientStops.Add(new GradientStop(D.StartTop, 0));
        fill.GradientStops.Add(new GradientStop(D.StartMid, 0.52));
        fill.GradientStops.Add(new GradientStop(D.StartBottom, 1));
        fill.Freeze();
        start.Background = fill;
        start.Width = start.Height = size;
        start.HorizontalAlignment = HorizontalAlignment.Center;
        start.VerticalAlignment = VerticalAlignment.Center;
        AutomationProperties.SetName(start, "Start the speed test");
        rings.Children.Add(start);
        var words = Ui.Text($"Speed test, {PlanWords()}", 17, D.Ink0, Forge.W.Bold, display: true, wrap: true, align: TextAlignment.Center);
        return Ui.VStack(20, rings, words).Pad(0, 18, 0, 0);
    }

    /// <summary>Runs saved offline: its own card, only while there are some (the banner hides itself otherwise).</summary>
    private PendingRunsBanner PendingBanner() => new(toPending);

    /// <summary>One card: the heat test, the last result, and More with its rows under it while it is open.</summary>
    private void BuildList()
    {
        var rows = new List<UIElement?>
        {
            D.ListRow(Icons.Flame, D.Ember, "Heat test", "Does it slow down when hot?", openStress),
            LastResult(),
            D.ListRow(Icons.More, D.Ink1, "More", $"{ShareLinks.Device} check, sensors, help", () => { moreOpen = !moreOpen; BuildList(); },
                chevron: moreOpen ? Icons.ChevronUp : Icons.ChevronDown).Also(b => AutomationProperties.SetName(b, moreOpen ? "More, expanded" : "More, collapsed")),
        };
        if (moreOpen)
        {
            rows.Add(D.ListRow(Icons.Bolt, D.Amber, "Find my lost speed", "A 30-second check of what's slowing it down", SpeedCheckView.Open));
            rows.Add(D.ListRow(Icons.List, D.Ink1, "What the speed test runs", "Every test, what it does and how long it takes", BenchmarkInfoCard.OpenTestList));
            rows.Add(D.ListRow(Icons.Sensors, D.Ink1, "Live sensors", "Each core's load and the heat level, right now", LiveSensorsView.Open));
            rows.Add(D.ListRow(Icons.Shield, D.Ice, $"{ShareLinks.Device} check", "Before you buy or sell", openPcCheck));
            rows.Add(D.ListRow(Icons.Help, D.Ink1, "Help & about", "How ThermoHammer measures, and what it keeps", help));
        }
        list.Content = D.ListCard([.. rows]);
    }

    /// <summary>
    /// The last result as a row — the score, what it was against others of this model and when — or, with no run yet, what Start does. The
    /// whole row opens the result. (An update that waits for a re-test has its own card above.)
    /// </summary>
    private FrameworkElement LastResult()
    {
        if (latest is not { } rec)
            return D.FactLine(Icons.Clock, D.Ink1, "No result yet",
                $"Press Start to see how this {ShareLinks.Device} compares with others of the same model. Plugged in, with nothing else open, is the fairest.");
        var stats = ModelStatsCache.Current;
        var v = RunWords.VerdictFor(rec, stats, RunWords.Counted(rec));
        // with nothing to compare with the verdict's headline is just the score again: say what to do instead
        string? line = v.State == VerdictState.None
            ? (NetworkMonitor.Shared.IsConnected && !ModelStatsCache.Fetched ? $"Comparing with other {PcHealth.Name(stats)}s…" : v.Note)
            : v.Headline;
        string when = D.Relative(rec.Timestamp);
        string sub = string.IsNullOrWhiteSpace(line) ? char.ToUpperInvariant(when[0]) + when[1..] : $"{line.TrimEnd('.')}, {when}";
        var words = Ui.VStack(1, D.Title($"Last result: {rec.Score.N0()}"), D.Body(sub));
        if (rec.ValidityFlags != 0 || !rec.Complete) words.Children.Add(D.Chip("Unverified", D.Amber).Align(HorizontalAlignment.Left).Pad(0, 5, 0, 0));
        words.VerticalAlignment = VerticalAlignment.Center;
        var row = D.Row(14, D.IconCircle(Icons.Clock, v.State == VerdictState.Below ? D.Amber : D.Teal), words.Grow(), Icons.Of(Icons.ChevronRight, D.Ink2, 18, 2));
        var b = Ui.Button(row, () => openRun(rec), Colors.Transparent, 22, 14, 11);
        b.HorizontalContentAlignment = HorizontalAlignment.Stretch;
        b.MinHeight = 68;
        AutomationProperties.SetName(b, $"Last result, {rec.Score.N0()} points, {sub}. Opens the result.");
        return b;
    }
}
